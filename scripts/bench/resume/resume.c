/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */

/* The resume path alone: four tasks on one processor hand it to one
   another two million times each. */
#define _GNU_SOURCE
#include <pthread.h>
#include <sched.h>
#include <stdio.h>

enum { TASKS = 4, TURNS = 2000000 };
static long sums[TASKS];

static void *task(void *arg)
{
    long id = (long)arg, sum = 0;
    for (long n = 1; n <= TURNS; n++) {
        sum += n ^ id;
        sched_yield();
    }
    sums[id] = sum;
    return NULL;
}

int main(void)
{
    pthread_t thread[TASKS];
    long total = 0;
    for (long id = 0; id < TASKS; id++)
        if (pthread_create(&thread[id], NULL, task, (void *)id)) return 1;
    for (int id = 0; id < TASKS; id++) {
        if (pthread_join(thread[id], NULL)) return 1;
        total += sums[id];
    }
    printf("%ld\n", total);
    return 0;
}
