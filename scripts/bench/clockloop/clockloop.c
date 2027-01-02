/* Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */
/* One thread reads the monotonic clock without a pause while another one
   sleeps 1 ms at a time. usage: clockloop SLEEPS */
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static atomic_int stop;
static long *late, wakes;

static inline long now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000000000L + t.tv_nsec;
}

static void *sleeper(void *arg)
{
    struct timespec ms = {0, 1000000};
    for (long i = 0; i < wakes; i++) {
        long due = now() + 1000000;
        nanosleep(&ms, NULL);
        late[i] = now() - due;
    }
    atomic_store(&stop, 1);
    return arg;
}

static int order(const void *a, const void *b)
{
    long x = *(const long *)a, y = *(const long *)b;
    return (x > y) - (x < y);
}

int main(int argc, char **argv)
{
    pthread_t t;
    long reads = 0, back = 0, last, began;
    wakes = argc > 1 ? atol(argv[1]) : 200;
    late = malloc(wakes * sizeof *late);
    if (!late || wakes < 1 || pthread_create(&t, NULL, sleeper, NULL))
        return 1;
    last = began = now();
    while (!atomic_load(&stop)) {
        long n = now();
        if (n < last)
            back++;
        last = n;
        reads++;
    }
    pthread_join(t, NULL);
    qsort(late, wakes, sizeof *late, order);
    printf("wakes %ld back %ld p50 %ld p99 %ld max %ld reads %ld ns %ld\n", wakes, back,
           late[wakes / 2], late[wakes * 99 / 100], late[wakes - 1], reads, last - began);
    return 0;
}
