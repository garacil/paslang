// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#define _GNU_SOURCE
#include <errno.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/epoll.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define PARKED (1u << 31)
struct header {
    _Atomic uint32_t req;
    uint32_t pad0;
    _Atomic uint32_t rep;
    uint32_t pad1;
    int64_t input, output;
};

static int64_t now(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts)) abort();
    return ts.tv_sec * 1000000000 + ts.tv_nsec;
}

static int cas(_Atomic uint32_t *p, uint32_t old, uint32_t value) {
    return atomic_compare_exchange_strong_explicit(p, &old, value,
                                                    memory_order_acq_rel, memory_order_acquire);
}

static void publish(int fd, _Atomic uint32_t *p, uint32_t k) {
    while (!cas(p, k - 1, k)) {
        uint32_t seen = atomic_load_explicit(p, memory_order_acquire);
        if (seen == k - 1) continue;
        if (seen != ((k - 1) | PARKED)) abort();
        if (cas(p, seen, k)) {
            uint64_t one = 1;
            while (write(fd, &one, 8) != 8) {
                if (errno == EAGAIN) return;
                if (errno != EINTR) abort();
            }
            return;
        }
    }
}

static void wait_ticket(int ep, int rx, _Atomic uint32_t *p, uint32_t k,
                        int64_t deadline, int spins) {
    uint32_t prev = k - 1;
    for (;;) {
        uint32_t seen = atomic_load_explicit(p, memory_order_acquire);
        if (seen == k) return;
        if (seen != prev || (spins % 64 == 0 && now() >= deadline)) abort();
        if (spins > 0) {
            --spins;
            __builtin_ia32_pause();
            continue;
        }
        if (!cas(p, prev, prev | PARKED)) continue;
        for (;;) {
            uint64_t count;
            if (read(rx, &count, 8) == 8) {
                if (atomic_load_explicit(p, memory_order_acquire) != (prev | PARKED)) break;
                if (now() >= deadline && cas(p, prev | PARKED, prev)) abort();
                continue;
            }
            if (errno == EINTR) continue;
            if (errno != EAGAIN) abort();
            int64_t left = deadline - now();
            if (left <= 0) {
                if (cas(p, prev | PARKED, prev)) abort();
                break;
            }
            struct timespec ts = {left / 1000000000, left % 1000000000};
            struct epoll_event ev;
            if (epoll_pwait2(ep, &ev, 1, &ts, NULL) < 0 && errno != EINTR) abort();
        }
    }
}

int main(int argc, char **argv) {
    if (argc != 8) return 1;
    int side = atoi(argv[1]), mem = atoi(argv[2]), rx = atoi(argv[3]), tx = atoi(argv[4]);
    int tokens = atoi(argv[5]), spins = atoi(argv[6]);
    if (tokens < 1 || tokens > 10000) return 2;
    size_t size = 4096 + tokens * 189 * 8;
    struct header *h = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, mem, 0);
    if (h == MAP_FAILED || close(mem)) return 3;
    int ep = epoll_create1(EPOLL_CLOEXEC);
    struct epoll_event ev = {.events = EPOLLIN};
    if (epoll_ctl(ep, EPOLL_CTL_ADD, rx, &ev)) return 4;
    puts("ready");
    fflush(stdout);
    if (!side && (getchar() != 'g' || getchar() != 'o' || getchar() != '\n')) return 5;
    int64_t deadline = now() + 30000000000;
    if (side) {
        for (int k = 1; k <= tokens * 188; ++k) {
            wait_ticket(ep, rx, &h->req, k, deadline, spins);
            if (h->input != k) abort();
            h->output = h->input * 7;
            publish(tx, &h->rep, k);
        }
    } else {
        int64_t *times = (int64_t *)((char *)h + 4096);
        int64_t *trips = times + tokens;
        int k = 0;
        for (int i = 0; i < tokens; ++i) {
            int64_t start = now();
            for (int j = 0; j < 188; ++j) {
                ++k;
                int64_t stamp = now();
                h->input = k;
                publish(tx, &h->req, k);
                wait_ticket(ep, rx, &h->rep, k, deadline, spins);
                if (h->output != k * 7) abort();
                trips[k - 1] = now() - stamp;
            }
            times[i] = now() - start;
        }
    }
    return munmap(h, size) || close(rx) || close(tx) || close(ep);
}
