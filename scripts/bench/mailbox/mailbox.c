// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

enum { PAIRS = 64, BATCHES = 32, REQUESTS = 131 * BATCHES, WIDTH = 64,
       ENTRIES = PAIRS * BATCHES, SLOTS = 75 * 1024 };
struct pair {
    int fd[2], id, sum;
    uint64_t times[BATCHES];
    unsigned char *state;
    pthread_cond_t ready;
    int ack;
};
static struct pair pairs[PAIRS];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t work = PTHREAD_COND_INITIALIZER;
static unsigned char *queue[PAIRS], *journal[ENTRIES];
static int submitted, consumed;

static void check(int error) {
    if (error) abort();
}

static uint64_t now(void) {
    struct timespec t;
    check(clock_gettime(CLOCK_MONOTONIC, &t));
    return (uint64_t)t.tv_sec * 1000000000 + t.tv_nsec;
}

static void send_all(int fd, const unsigned char *p) {
    size_t left = WIDTH;
    while (left) {
        ssize_t n = write(fd, p, left);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) abort();
        p += n;
        left -= n;
    }
}

static unsigned char *read_all(int fd) {
    unsigned char *buf = malloc(WIDTH);
    if (!buf) abort();
    for (size_t got = 0; got < WIDTH;) {
        ssize_t n = read(fd, buf + got, WIDTH - got);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) abort();
        got += n;
    }
    return buf;
}

static void *writer(void *arg) {
    (void)arg;
    for (int i = 0; i < ENTRIES; ++i) {
        check(pthread_mutex_lock(&lock));
        while (consumed == submitted) check(pthread_cond_wait(&work, &lock));
        unsigned char *s = queue[consumed++ % PAIRS];
        journal[i] = s;
        struct pair *p = &pairs[s[2]];
        p->ack = s[0];
        check(pthread_cond_signal(&p->ready));
        check(pthread_mutex_unlock(&lock));
    }
    return NULL;
}

static void *server(void *arg) {
    struct pair *p = arg;
    for (int i = 0; i < REQUESTS; ++i) {
        unsigned char *s = read_all(p->fd[0]);
        int n = s[0] + 256 * s[1], k = n % 75 * 1024 + n / 75;
        if (s[3] == 130) {
            check(pthread_mutex_lock(&lock));
            // Each connection waits for its own reply before submitting again.
            if (submitted - consumed >= PAIRS) abort();
            p->ack = -1;
            queue[submitted++ % PAIRS] = s;
            check(pthread_cond_signal(&work));
            while (p->ack < 0) check(pthread_cond_wait(&p->ready, &lock));
            if (p->ack != s[0]) abort();
            check(pthread_mutex_unlock(&lock));
        } else if (s[3] < 80) {
            p->state[k] = s[WIDTH - 1];
        } else {
            s[WIDTH - 1] = n < 75 ? 0 : p->state[k - 1];
        }
        send_all(p->fd[0], s);
        if (s[3] != 130) free(s);
    }
    check(close(p->fd[0]));
    return NULL;
}

static void *client(void *arg) {
    struct pair *p = arg;
    unsigned char msg[WIDTH];
    for (int i = 0; i < WIDTH; ++i) msg[i] = p->id * 7 + i + 1;
    msg[2] = p->id;
    int sum = 0, count = 0;
    for (int n = 0; n < REQUESTS; ++n) {
        int k = (n + p->id) % 131;
        msg[0] = n;
        msg[1] = n >> 8;
        msg[3] = k;
        msg[WIDTH - 1] = n + 3 * p->id;
        uint64_t start = k == 130 ? now() : 0;
        send_all(p->fd[1], msg);
        unsigned char *reply = read_all(p->fd[1]);
        if (k == 130) p->times[count++] = now() - start;
        if (k >= 80 && k < 130)
            msg[WIDTH - 1] = n < 75 ? 0 : n - 75 + 3 * p->id;
        if (memcmp(reply, msg, WIDTH)) abort();
        sum += reply[WIDTH - 1];
        free(reply);
    }
    if (count != BATCHES) abort();
    p->sum = sum;
    check(close(p->fd[1]));
    return NULL;
}

int main(void) {
    pthread_t log, servers[PAIRS], clients[PAIRS];
    int total = 0;
    for (int i = 0; i < PAIRS; ++i) {
        pairs[i].id = i;
        pairs[i].state = calloc(SLOTS, 1);
        if (!pairs[i].state) abort();
        check(pthread_cond_init(&pairs[i].ready, NULL));
    }
    check(pthread_create(&log, NULL, writer, NULL));
    for (int i = 0; i < PAIRS; ++i) {
        check(socketpair(AF_UNIX, SOCK_STREAM, 0, pairs[i].fd));
        check(pthread_create(&servers[i], NULL, server, &pairs[i]));
        check(pthread_create(&clients[i], NULL, client, &pairs[i]));
    }
    for (int i = 0; i < PAIRS; ++i) {
        check(pthread_join(clients[i], NULL));
        check(pthread_join(servers[i], NULL));
        total += pairs[i].sum;
        free(pairs[i].state);
    }
    check(pthread_join(log, NULL));
    for (int i = 0; i < ENTRIES; ++i) {
        for (int j = 0; j < WIDTH; ++j) total += journal[i][j];
        free(journal[i]);
    }
    printf("%d\n", total);
    for (int i = 0; i < PAIRS; ++i)
        for (int j = 0; j < BATCHES; ++j)
            printf("%llu\n", (unsigned long long)pairs[i].times[j]);
}
