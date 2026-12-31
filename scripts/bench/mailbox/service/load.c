/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later

   Open 4,800 WebSocket sessions and send requests on an external clock.

     load port pid warm seconds deposits seed samples.csv

   Every reply, forwarded signal and delivery page is checked. The sample
   file has one line per operation planned inside the window: its class,
   the lag of the send behind the plan and the time from the send to the
   whole reply, in ns. Standard output gets the process counters. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/tcp.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

enum { SESSIONS = 4800, ALL = 6000, BOXES = 32, ITEMS = 64, SMALL = 320, LARGE = 2136, TEXT = 344 };
enum { SIGNAL, READ, DEPOSIT };
static const char *const names[] = { "signal", "read", "deposit" };
static const int rates[] = { 640, 400 };

struct op { int64_t plan, sent; int kind, from, to, large, answered, delivered; };
struct session { int fd; char *data; size_t used, size; };

static struct session sessions[SESSIONS];
static struct op *ops;
static int nops, answered, delivered, expected;
static char letters[LARGE + 1];
static int64_t from_ns, until_ns;
static FILE *samples;

static void fail(const char *format, ...)
{
    va_list args;
    va_start(args, format);
    fputs("load: ", stderr);
    vfprintf(stderr, format, args);
    fputc('\n', stderr);
    exit(1);
}

static int64_t now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * INT64_C(1000000000) + t.tv_nsec;
}

static uint64_t state;
static unsigned below(unsigned n)      /* splitmix64 */
{
    uint64_t z = state += UINT64_C(0x9e3779b97f4a7c15);
    z = (z ^ z >> 30) * UINT64_C(0xbf58476d1ce4e5b9);
    z = (z ^ z >> 27) * UINT64_C(0x94d049bb133111eb);
    return (z ^ z >> 31) % n;
}

static int by_plan(const void *a, const void *b)
{
    const struct op *x = a, *y = b;
    return x->plan != y->plan ? (x->plan > y->plan) - (x->plan < y->plan) : x->kind - y->kind;
}

static void open_session(int i, int port)
{
    struct sockaddr_in to = { .sin_family = AF_INET, .sin_port = htons(port) };
    char text[1024];
    int one = 1, n, used = 0;
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    to.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (fd < 0 || connect(fd, (struct sockaddr *)&to, sizeof to)) fail("session %d: %s", i, strerror(errno));
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
    n = sprintf(text, "GET /session/%d HTTP/1.1\r\nHost: 127.0.0.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
        "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n", i);
    if (write(fd, text, n) != n) fail("session %d: short request", i);
    do {
        n = read(fd, text + used, sizeof text - 1 - used);
        if (n <= 0) fail("session %d: no handshake", i);
        used += n;
        text[used] = 0;
    } while (!strstr(text, "\r\n\r\n"));
    /* The key and its answer are the example of RFC 6455 section 1.3. */
    if (strncmp(text, "HTTP/1.1 101 ", 13) || !strstr(text, "\r\nSec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n"))
        fail("session %d: %s", i, text);
    sessions[i].fd = fd;
}

static void submit(int id)
{
    struct op *o = &ops[id];
    unsigned char frame[LARGE + 256];
    char text[LARGE + 200];
    int n, k, head;
    uint32_t mask = below(UINT32_MAX) + 1;
    if (o->kind == SIGNAL)
        n = sprintf(text, "{\"t\":\"signal\",\"id\":\"op%d\",\"to\":%d,\"body\":\"%.*s\"}", id, o->to, o->large ? LARGE : SMALL, letters);
    else if (o->kind == READ)
        n = sprintf(text, "{\"t\":\"read\",\"id\":\"op%d\",\"to\":%d}", id, o->to);
    else
        n = sprintf(text, "{\"t\":\"deposit\",\"id\":\"op%d\",\"to\":%d,\"text\":\"%.*s\"}", id, o->to, TEXT, letters);
    frame[0] = 0x81;
    head = n < 126 ? 2 : 4;
    frame[1] = 0x80 | (n < 126 ? n : 126);
    if (n >= 126) { frame[2] = n >> 8; frame[3] = n; }
    memcpy(frame + head, &mask, 4);
    for (k = 0; k < n; k++) frame[head + 4 + k] = text[k] ^ frame[head + (k & 3)];
    n += head + 4;
    o->sent = now();
    if (send(sessions[o->from].fd, frame, n, MSG_DONTWAIT | MSG_NOSIGNAL) != n) fail("operation %d: short send", id);
}

/* The operation whose quoted id starts at P. */
static int op_at(const char *p)
{
    int id;
    char quote;
    if (sscanf(p, "\"op%d%c", &id, &quote) != 2 || quote != '"' || id < 0 || id >= nops || !ops[id].sent)
        fail("unknown operation in %.60s", p);
    return id;
}

static int starts(const char *text, const char *prefix) { return !strncmp(text, prefix, strlen(prefix)); }

static void deliver(int at, int id, int kind)
{
    if (ops[id].kind != kind || ops[id].to != at || ops[id].delivered) fail("operation %d delivered to %d", id, at);
    ops[id].delivered = 1;
    delivered++;
}

static void frame(int at, char *text, int n)
{
    char want[512];
    int64_t end = now();
    if (starts(text, "{\"id\":")) {
        int id = op_at(text + 6);
        struct op *o = &ops[id];
        const char *kind = o->kind == READ ? "record" : o->kind == DEPOSIT ? "stored" : o->to < SESSIONS ? "sent" : "offline";
        int k = sprintf(want, "{\"id\":\"op%d\",\"t\":\"%s\"", id, kind);
        if (o->from != at || o->answered || strncmp(text, want, k)) fail("reply to operation %d: %.80s", id, text);
        if (o->kind == READ) {
            sprintf(want, ",\"record\":{\"session\":%d,\"name\":\"user%d@example.org\",\"keys\":[\"", o->to, o->to);
            if (!starts(text + k, want) || !strstr(text + k, o->to < SESSIONS ? "],\"active\":true}}" : "],\"active\":false}}"))
                fail("record of operation %d: %.200s", id, text);
        } else if (strcmp(text + k, "}")) fail("reply to operation %d: %.80s", id, text);
        o->answered = 1;
        answered++;
        if (o->plan >= from_ns && o->plan < until_ns)
            fprintf(samples, "%s,%ld,%ld\n", names[o->kind], (long)(o->sent - o->plan), (long)(end - o->sent));
    } else if (starts(text, "{\"t\":\"signal\",\"from\":")) {
        char *p = strstr(text, ",\"id\":");
        int id, size, k;
        if (!p) fail("signal without an id");
        id = op_at(p + 6);
        size = ops[id].large ? LARGE : SMALL;
        k = sprintf(want, "{\"t\":\"signal\",\"from\":%d,\"id\":\"op%d\",\"body\":\"", ops[id].from, id);
        if (n != k + size + 2 || strncmp(text, want, k) || memcmp(text + k, letters, size) || strcmp(text + k + size, "\"}"))
            fail("signal %d changed", id);
        deliver(at, id, SIGNAL);
    } else if (starts(text, "{\"t\":\"page\",\"items\":[")) {
        char *p = text, *last = NULL;
        int count = 0;
        while ((p = strstr(p, "{\"id\":"))) { last = p; p += 6; count++; }
        if (count != ITEMS || strcmp(text + n - 3, "}]}")) fail("page with %d items", count);
        count = op_at(last + 6);
        sprintf(want, "{\"id\":\"op%d\",\"from\":%d,\"text\":\"%.*s\",\"time\":", count, ops[count].from, TEXT, letters);
        if (!starts(last, want)) fail("deposit %d changed", count);
        deliver(at, count, DEPOSIT);
    } else fail("unexpected frame: %.80s", text);
}

static void receive(int at)
{
    struct session *s = &sessions[at];
    size_t done = 0;
    ssize_t n;
    if (s->size - s->used < 16384 && !(s->data = realloc(s->data, s->size = s->size * 2 + 32768))) fail("no memory");
    n = recv(s->fd, s->data + s->used, s->size - s->used - 1, MSG_DONTWAIT);
    if (n < 0 && errno == EAGAIN) return;
    if (n <= 0) fail("session %d closed", at);
    s->used += n;
    for (;;) {
        unsigned char *p = (unsigned char *)s->data + done;
        size_t left = s->used - done, size, head = 2;
        char next;
        if (left < 2) break;
        size = p[1];
        if (p[0] != 0x81 || size > 126) fail("frame %02x %02x", p[0], p[1]);
        if (size == 126) {
            if (left < 4) break;
            size = p[2] << 8 | p[3];
            head = 4;
        }
        if (left < head + size) break;
        next = p[head + size];
        p[head + size] = 0;
        frame(at, (char *)p + head, size);
        p[head + size] = next;
        done += head + size;
    }
    memmove(s->data, s->data + done, s->used - done);
    s->used -= done;
}

struct counters { int64_t cpu; long minor, major, rss; };
static struct counters look(int pid)
{
    struct counters c;
    struct timespec t;
    clockid_t clock;
    char path[64], text[1024], *p;
    FILE *f;
    size_t n;
    if (clock_getcpuclockid(pid, &clock) || clock_gettime(clock, &t)) fail("no CPU clock of %d", pid);
    c.cpu = t.tv_sec * INT64_C(1000000000) + t.tv_nsec;
    sprintf(path, "/proc/%d/stat", pid);
    if (!(f = fopen(path, "r"))) fail("no %s", path);
    n = fread(text, 1, sizeof text - 1, f);
    fclose(f);
    text[n] = 0;
    /* proc_pid_stat(5): fields 10, 12 and 24, after the name's parenthesis. */
    if (!(p = strrchr(text, ')')) || sscanf(p + 2, "%*c %*d %*d %*d %*d %*d %*u %ld %*u %ld %*u %*u %*u %*d %*d %*d %*d %*d %*d %*u %*u %ld",
        &c.minor, &c.major, &c.rss) != 3) fail("cannot read %s", path);
    c.rss *= sysconf(_SC_PAGESIZE);
    return c;
}

int main(int argc, char **argv)
{
    int port, pid, warm, seconds, deposits, i, j, next = 0, poll, stage = 0, order[SESSIONS];
    struct counters a = { 0 }, b = { 0 };
    struct rlimit limit;
    int64_t start;
    if (argc != 8) fail("usage: load port pid warm seconds deposits seed samples.csv");
    port = atoi(argv[1]); pid = atoi(argv[2]); warm = atoi(argv[3]); seconds = atoi(argv[4]);
    deposits = atoi(argv[5]); state = strtoull(argv[6], NULL, 10);
    if (port < 1 || pid < 1 || warm < 0 || seconds < 1 || deposits < 1) fail("bad arguments");
    if (!(samples = fopen(argv[7], "wx"))) fail("%s: %s", argv[7], strerror(errno));
    getrlimit(RLIMIT_NOFILE, &limit);
    limit.rlim_cur = limit.rlim_max;
    setrlimit(RLIMIT_NOFILE, &limit);
    prctl(PR_SET_TIMERSLACK, 1UL);
    memset(letters, 'W', LARGE);
    for (i = 0; i < SESSIONS; i++) order[i] = i;
    for (i = SESSIONS - 1; i > 0; i--) { int t = order[i]; j = below(i + 1); order[i] = order[j]; order[j] = t; }
    nops = (warm + seconds) * (rates[0] + rates[1] + deposits);
    if (!(ops = calloc(nops, sizeof *ops))) fail("no memory");
    for (i = 0, j = 0; j < 3; j++) {
        int rate = j == DEPOSIT ? deposits : rates[j], k;
        for (k = 0; k < (warm + seconds) * rate; k++) {
            ops[i].kind = j;
            ops[i++].plan = k * INT64_C(1000000000) / rate;
        }
    }
    qsort(ops, nops, sizeof *ops, by_plan);
    for (i = 0; i < nops; i++) {
        struct op *o = &ops[i];
        o->from = order[i % SESSIONS];
        o->large = below(100) < 48;
        o->to = o->kind == DEPOSIT ? below(BOXES) : o->kind == SIGNAL && below(100) < 46 ? SESSIONS + below(ALL - SESSIONS) : below(SESSIONS);
        expected += o->kind != READ && o->to < SESSIONS;
    }
    poll = epoll_create1(EPOLL_CLOEXEC);
    for (i = 0; i < SESSIONS; i++) {
        struct epoll_event e = { .events = EPOLLIN, .data.u32 = i };
        open_session(i, port);
        if (epoll_ctl(poll, EPOLL_CTL_ADD, sessions[i].fd, &e)) fail("epoll: %s", strerror(errno));
    }
    start = now() + 1000000000;
    from_ns = start + warm * INT64_C(1000000000);
    until_ns = from_ns + seconds * INT64_C(1000000000);
    for (i = 0; i < nops; i++) ops[i].plan += start;
    while (stage < 2 || answered < nops || delivered < expected) {
        struct epoll_event ready[256];
        struct timespec wait;
        int64_t t = now(), wake = until_ns + 10000000000;
        int n;
        if (stage == 0 && t >= from_ns) { a = look(pid); stage = 1; }
        if (stage == 1 && t >= until_ns) { b = look(pid); stage = 2; continue; }   /* all may be answered */
        if (t >= wake) fail("%d of %d replies and %d of %d notices", answered, nops, delivered, expected);
        if (next < nops && ops[next].plan <= t) submit(next++);
        if (next < nops) wake = ops[next].plan;
        if (stage == 0 && from_ns < wake) wake = from_ns;
        if (stage == 1 && until_ns < wake) wake = until_ns;
        if ((t = wake - now()) < 0) t = 0;
        wait.tv_sec = t / 1000000000;
        wait.tv_nsec = t % 1000000000;
        if ((n = epoll_pwait2(poll, ready, 256, &wait, NULL)) < 0 && errno != EINTR) fail("epoll: %s", strerror(errno));
        for (i = 0; i < n; i++) receive(ready[i].data.u32);
    }
    if (fclose(samples)) fail("cannot write the samples");
    printf("replies %d\nnotices %d\ncpu_ns %ld\nminor %ld\nmajor %ld\nrss %ld\n",
        seconds * (rates[0] + rates[1] + deposits), delivered, (long)(b.cpu - a.cpu), b.minor - a.minor, b.major - a.major, b.rss);
    return 0;
}
