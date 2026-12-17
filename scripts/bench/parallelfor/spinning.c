/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later
   Latency reference only. The waiting workers never park. */
#include <pthread.h>
#include <stdalign.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

enum { N = 16 };
static alignas(64) _Atomic long epoch;
static alignas(64) _Atomic long left;
static alignas(64) long entries[N];
static long origin, duration;

static long now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return 1000000000L * t.tv_sec + t.tv_nsec;
}

static void body(int slot) {
    long start = now();
    entries[slot] = start - origin;
    while (now() - start < duration) {}
}

static void *worker(void *arg) {
    long seen = 0;
    for (;;) {
        long next;
        while ((next = atomic_load_explicit(&epoch, memory_order_acquire)) == seen) {
#ifdef __x86_64__
            __builtin_ia32_pause();
#endif
        }
        if (next < 0) return NULL;
        seen = next;
        body((intptr_t)arg);
        atomic_fetch_sub_explicit(&left, 1, memory_order_acq_rel);
    }
}

int main(int argc, char **argv) {
    if (argc != 6) return 2;
    duration = atol(argv[1]) * 1000;
    long gap = atol(argv[2]) * 1000;
    int warm = atoi(argv[4]), rounds = atoi(argv[5]);
    if (rounds < 1 || warm < 0) return 2;
    struct sample { long last, total; } *out = calloc(rounds, sizeof *out);
    if (!out) return 1;
    pthread_t threads[N];
    for (intptr_t i = 1; i < N; i++)
        if (pthread_create(&threads[i], NULL, worker, (void *)i)) return 1;
    for (int j = 0; j < warm + rounds; j++) {
        long before = now();
        while (now() - before < gap) {}
        origin = now();
        atomic_store_explicit(&left, N-1, memory_order_relaxed);
        atomic_store_explicit(&epoch, j+1, memory_order_release);
        body(0);
        while (atomic_load_explicit(&left, memory_order_acquire)) {}
        long elapsed = now() - origin;
        if (j < warm) continue;
        long last = 0;
        for (int i = 0; i < N; i++)
            if (entries[i] > last) last = entries[i];
        out[j-warm] = (struct sample){last, elapsed};
    }
    atomic_store_explicit(&epoch, -1, memory_order_release);
    for (int i = 1; i < N; i++) pthread_join(threads[i], NULL);
    for (int j = 0; j < rounds; j++)
        printf("%ld %ld\n", out[j].last, out[j].total);
    free(out);
    return 0;
}
