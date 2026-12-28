// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

enum { WAVES = 128, WORKERS = 4, BATCHES = 8, BATCH = 1024 };
struct item { size_t serial, tag, owner, index; };

static struct item *pick(struct item *a, struct item *b) {
    if (a && a->tag > b->tag) {
        free(b);
        return a;
    }
    free(a);
    return b;
}

static void *work(void *arg) {
    size_t job = (uintptr_t)arg, sum = 0;
    struct item *slots[BATCH] = {0};
    for (size_t b = 0; b < BATCHES; b++) {
        for (size_t i = 0; i < BATCH; i++) {
            size_t n = (job * BATCHES + b) * BATCH + i;
            struct item *p = malloc(sizeof *p);
            if (!p) abort();
            *p = (struct item){n, (n * 13 + 19) & 16383, job, i};
            slots[i] = pick(slots[i], p);
        }
    }
    for (size_t i = BATCH; i-- > 0;) {
        struct item *p = slots[i];
        sum += p->serial + p->tag + p->owner + p->index;
        free(p);
    }
    return (void *)(uintptr_t)sum;
}

int main(void) {
    size_t total = 0;
    for (size_t wave = 0; wave < WAVES; wave++) {
        pthread_t threads[WORKERS];
        for (size_t i = 0; i < WORKERS; i++)
            if (pthread_create(&threads[i], NULL, work, (void *)(uintptr_t)(wave * WORKERS + i)))
                abort();
        for (size_t i = 0; i < WORKERS; i++) {
            void *sum;
            if (pthread_join(threads[i], &sum)) abort();
            total += (uintptr_t)sum;
        }
    }
    printf("%zu\n", total);
}
