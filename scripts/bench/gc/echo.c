// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Match echo.rs. Each endpoint has a thread and each read a fresh buffer.
#include <errno.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

enum { PAIRS = 64, MESSAGES = 2000, LENGTH = 64 };
struct pair {
    int fd[2], id, sum;
};

static void send_all(int fd, const unsigned char *p, size_t left) {
    while (left) {
        ssize_t n = write(fd, p, left);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) abort();
        p += n;
        left -= n;
    }
}

static size_t receive(int fd, unsigned char *p, size_t count) {
    ssize_t n;
    do {
        n = read(fd, p, count);
    } while (n < 0 && errno == EINTR);
    if (n < 0) abort();
    return (size_t)n;
}

static void *server(void *arg) {
    int fd = ((struct pair *)arg)->fd[0];
    for (;;) {
        unsigned char *buf = malloc(LENGTH);
        if (!buf) abort();
        size_t n = receive(fd, buf, LENGTH);
        if (n) send_all(fd, buf, n);
        free(buf);
        if (!n) break;
    }
    if (close(fd)) abort();
    return NULL;
}

static void *client(void *arg) {
    struct pair *pair = arg;
    int fd = pair->fd[1], sum = 0;
    unsigned char msg[LENGTH];
    for (int i = 0; i < LENGTH; i++) msg[i] = pair->id * 7 + i + 1;
    for (int i = 0; i < MESSAGES; i++) {
        msg[0] = i;
        msg[LENGTH - 1] = i >> 8;
        send_all(fd, msg, LENGTH);
        unsigned char *reply = malloc(LENGTH);
        if (!reply) abort();
        for (size_t got = 0; got < LENGTH;) {
            size_t n = receive(fd, reply + got, LENGTH - got);
            if (!n) abort();
            got += n;
        }
        sum += reply[0] + reply[LENGTH - 1];
        free(reply);
    }
    if (close(fd)) abort();
    pair->sum = sum;
    return NULL;
}

int main(int argc, char **argv) {
    size_t bytes = 0;
    unsigned char *cache = NULL;
    if (argc > 1) {
        if (argc != 2 || strcmp(argv[1], "--retained")) return 1;
        bytes = 5 * 1024 * 1024;
        cache = calloc(bytes, 1);
        if (!cache) abort();
        for (size_t j = 0; j < bytes; j += 4096)
            cache[j] = (j / 4096 + 1) & 255;
    }
    struct pair pairs[PAIRS];
    pthread_t servers[PAIRS], clients[PAIRS];
    int total = 0;
    for (int i = 0; i < PAIRS; i++) {
        pairs[i].id = i;
        if (socketpair(AF_UNIX, SOCK_STREAM, 0, pairs[i].fd) ||
            pthread_create(&servers[i], NULL, server, &pairs[i]) ||
            pthread_create(&clients[i], NULL, client, &pairs[i])) abort();
    }
    for (int i = 0; i < PAIRS; i++) {
        if (pthread_join(clients[i], NULL)) abort();
        total += pairs[i].sum;
    }
    for (int i = 0; i < PAIRS; i++)
        if (pthread_join(servers[i], NULL)) abort();
    for (size_t j = 0; j < bytes; j += 4096) total += cache[j];
    free(cache);
    printf("%d\n", total);
}
