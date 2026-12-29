// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

enum { WAVES = 128, WORKERS = 4, BATCHES = 8 };
struct item { size_t serial, tag, owner, index; };

static struct item *kept[WAVES * WORKERS];
static size_t batch, keep;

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
    struct item **slots = calloc(batch, sizeof *slots);
    if (!slots) abort();
    for (size_t b = 0; b < BATCHES; b++) {
        for (size_t i = 0; i < batch; i++) {
            size_t n = (job * BATCHES + b) * batch + i;
            struct item *p = malloc(sizeof *p);
            if (!p) abort();
            *p = (struct item){n, (n * 13 + 19) & 16383, job, i};
            slots[i] = pick(slots[i], p);
        }
    }
    for (size_t i = batch; i-- > 0;) {
        struct item *p = slots[i];
        sum += p->serial + p->tag + p->owner + p->index;
        if (keep && i == 0) kept[job] = p;
        else free(p);
    }
    free(slots);
    return (void *)(uintptr_t)sum;
}

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    batch = strtoul(argv[1], NULL, 10);
    keep = strtoul(argv[2], NULL, 10);
    if (!batch || batch > 65536 || keep > 1) return 2;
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
    if (keep) {
        for (size_t j = 0; j < WAVES * WORKERS; j++) {
            struct item *p = kept[j];
            total += p->serial + p->tag + p->owner + p->index;
            free(p);
        }
    }
    printf("%zu\n", total);
}
