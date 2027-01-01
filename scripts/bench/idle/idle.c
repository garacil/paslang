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
#include <unistd.h>

enum { CONNS = 4800, ROUNDS = 2, WIDTH = 64 };
static int peer[CONNS];

static void check(int error) {
    if (error) abort();
}

/* 1 for N bytes, 0 at the end of the stream before the first. */
static int read_all(int fd, unsigned char *buf, size_t n) {
    for (size_t got = 0; got < n;) {
        ssize_t k = read(fd, buf + got, n - got);
        if (k < 0 && errno == EINTR) continue;
        if (k == 0 && got == 0) return 0;
        if (k <= 0) abort();
        got += k;
    }
    return 1;
}

/* Two bytes of length and the body. */
static unsigned char *read_frame(int fd, size_t *n) {
    unsigned char head[2], *data;
    if (!read_all(fd, head, 2)) return NULL;
    *n = head[0] << 8 | head[1];
    if (*n > WIDTH || !(data = malloc(*n)) || !read_all(fd, data, *n)) abort();
    return data;
}

static void write_frame(int fd, const unsigned char *data, size_t n) {
    unsigned char *frame = malloc(n + 2);
    if (!frame) abort();
    frame[0] = n >> 8;
    frame[1] = n;
    memcpy(frame + 2, data, n);
    if (write(fd, frame, n + 2) != (ssize_t)n + 2) abort();
    free(frame);
}

/* Answers each frame with its first byte inverted and, in the second,
   how many frames of its class the connection has seen. */
static void *server(void *arg) {
    int fd = (int)(intptr_t)arg;
    int64_t seen[24] = {0};
    unsigned char *data;
    size_t n;
    while ((data = read_frame(fd, &n))) {
        data[0] ^= 255;
        data[1] = ++seen[data[2] / 2 % 24];
        write_frame(fd, data, n);
        free(data);
    }
    check(close(fd));
    return NULL;
}

int main(void) {
    static pthread_t threads[CONNS];
    unsigned char msg[WIDTH];
    int total = 0;
    for (int i = 0; i < CONNS; ++i) {
        int fd[2];
        check(socketpair(AF_UNIX, SOCK_STREAM, 0, fd));
        peer[i] = fd[1];
        check(pthread_create(&threads[i], NULL, server, (void *)(intptr_t)fd[0]));
    }
    for (int r = 1; r <= ROUNDS; ++r)
        for (int i = 0; i < CONNS; ++i) {
            size_t n;
            for (int k = 0; k < WIDTH; ++k) msg[k] = i * 7 + r + k + 1;
            write_frame(peer[i], msg, WIDTH);
            unsigned char *reply = read_frame(peer[i], &n);
            if (!reply || n != WIDTH) abort();
            reply[0] ^= 255;
            msg[1] = r == 2 && ((i * 7 + 4) & 255) / 2 % 24 == ((i * 7 + 5) & 255) / 2 % 24 ? 2 : 1;
            if (memcmp(reply, msg, WIDTH)) abort();
            for (int k = 0; k < WIDTH; ++k) total += reply[k];
            free(reply);
        }
    for (int i = 0; i < CONNS; ++i) check(close(peer[i]));
    for (int i = 0; i < CONNS; ++i) check(pthread_join(threads[i], NULL));
    printf("%d\n", total);
}
