/* Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */
/* A thread announces that it will wait, gives its turn away first in the
   turn case, and waits until the other one has left it a value.
   usage: announce park|turn WAITS */
#define _GNU_SOURCE
#include <linux/futex.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

struct waiter {
    struct waiter *next;
    _Atomic unsigned token; /* 0 none, 1 woken, 2 asleep */
};

static _Atomic(struct waiter *) stack;
static long waits, given, wrong, sum;
static int turn;

static void *wait_all(void *arg)
{
    static struct waiter me;
    for (long i = 1; i <= waits; i++) {
        struct waiter *head = atomic_load_explicit(&stack, memory_order_relaxed);
        unsigned none = 0;
        do
            me.next = head;
        while (!atomic_compare_exchange_weak(&stack, &head, &me));
        if (turn)
            sched_yield();
        if (atomic_compare_exchange_strong(&me.token, &none, 2))
            while (atomic_load(&me.token) == 2)
                syscall(SYS_futex, &me.token, FUTEX_WAIT_PRIVATE, 2, NULL);
        atomic_store_explicit(&me.token, 0, memory_order_relaxed);
        if (given != i)
            wrong++;
        sum += given;
    }
    return arg;
}

static void *wake_all(void *arg)
{
    for (long i = 1; i <= waits; i++) {
        struct waiter *w = atomic_exchange(&stack, NULL);
        while (!w) {
            sched_yield();
            w = atomic_exchange(&stack, NULL);
        }
        if (turn)
            sched_yield();
        given = i;
        if (atomic_exchange(&w->token, 1) == 2)
            syscall(SYS_futex, &w->token, FUTEX_WAKE_PRIVATE, 1);
    }
    return arg;
}

static long now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000000000L + t.tv_nsec;
}

int main(int argc, char **argv)
{
    pthread_t a, b;
    if (argc != 3)
        return 2;
    turn = !strcmp(argv[1], "turn");
    waits = atol(argv[2]);
    long began = now();
    if (pthread_create(&a, NULL, wait_all, NULL) || pthread_create(&b, NULL, wake_all, NULL))
        return 1;
    pthread_join(a, NULL);
    printf("waits %ld wrong %ld sum %ld ns %ld\n", waits, wrong, sum, now() - began);
    pthread_join(b, NULL);
    return 0;
}
