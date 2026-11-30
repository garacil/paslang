// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

#include <inttypes.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
extern uint64_t loop(uint64_t count);
enum { max_threads = 8 };
static uint64_t sums[max_threads];
static pthread_barrier_t start;
static unsigned threads;
static const uint64_t count = 24000000;

static void *worker(void *arg) {
    uint64_t *sum = arg;
    pthread_barrier_wait(&start);
    *sum = loop(count / threads);
    return NULL;
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    threads = atoi(argv[1]);
    if (threads != 1 && threads != max_threads) return 2;
    pthread_t children[max_threads];
    if (pthread_barrier_init(&start, NULL, threads) != 0) return 2;
    for (unsigned i = 0; i < threads; ++i) {
        if (pthread_create(&children[i], NULL, worker, &sums[i]) != 0) return 2;
    }
    uint64_t total = 0;
    for (unsigned i = 0; i < threads; ++i) {
        if (pthread_join(children[i], NULL) != 0) return 2;
        total += sums[i];
    }
    printf("%" PRIu64 "\n", total);
    return total != count * (count + 1) / 2;
}
