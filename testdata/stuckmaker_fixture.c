/* This file is part of paslang.
   Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   paslang is free software under the GNU General Public License,
   version 3 or (at your option) any later version; see the file COPYING. */
/* P918. A pthread_create in front of the one of the C library. The first
   thread of a program is its monitor and the second one a worker. The
   worker that makes the third one is kept running here, where it reaches
   no safe point, until it has left its crowded CPU. When a stop of the
   collector takes it from there it finds a narrowed CPU mask in most
   cases, and makes the thread at that moment, which inherits that mask. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <sched.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <time.h>

enum { SECONDS = 2 };

static _Atomic int calls, waiting, inside, missed, narrowed, inherited;
static _Thread_local int monitor;
static int home = -1, other = -1;

struct start {
    void *(*run)(void *);
    void *data;
    int number;
};

static int mask_size(void)
{
    cpu_set_t set;
    return sched_getaffinity(0, sizeof set, &set) ? -1 : CPU_COUNT(&set);
}

/* The program may use two CPUs. The first one is crowded. */
__attribute__((constructor)) static void find(void)
{
    cpu_set_t set;
    if (sched_getaffinity(0, sizeof set, &set))
        abort();
    for (int cpu = 0; cpu < CPU_SETSIZE; cpu++)
        if (CPU_ISSET(cpu, &set)) {
            if (home < 0)
                home = cpu;
            else if (other < 0)
                other = cpu;
        }
}

/* Put the caller on CPU first. It may leave for the second one. */
static void place(int first, int second)
{
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(first, &set);
    sched_setaffinity(0, sizeof set, &set);
    CPU_SET(second, &set);
    sched_setaffinity(0, sizeof set, &set);
}

static time_t seconds(void)
{
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec;
}

static void *trampoline(void *data)
{
    struct start start = *(struct start *)data;
    free(data);
    monitor = start.number == 0;
    if (start.number == 2)
        atomic_store(&inherited, mask_size());
    return start.run(start.data);
}

int pthread_create(pthread_t *thread, const pthread_attr_t *attr, void *(*run)(void *), void *data)
{
    int (*real)(pthread_t *, const pthread_attr_t *, void *(*)(void *), void *);
    struct start *start = malloc(sizeof *start);
    *(void **)&real = dlsym(RTLD_NEXT, "pthread_create");
    if (!real || !start)
        abort();
    *start = (struct start){run, data, atomic_fetch_add(&calls, 1)};
    if (start->number == 2 && monitor)
        atomic_store(&missed, 1);
    else if (start->number == 2) {
        time_t end = seconds() + SECONDS;
        /* an idle CPU would take this thread from the crowded one */
        while (!atomic_load(&waiting) && seconds() < end)
            ;
        place(home, other);
        atomic_store(&inside, 1);
        while (sched_getcpu() != other && seconds() < end)
            ;
        atomic_store(&narrowed, mask_size() == 1);
    }
    return real(thread, attr, trampoline, start);
}

/* The thread of the collector waits on the other CPU for that worker. */
int32_t maker_wait(void)
{
    time_t end = seconds() + SECONDS;
    place(other, home);
    atomic_store(&waiting, 1);
    while (!atomic_load(&inside))
        if (atomic_load(&missed) || seconds() > end)
            return 0;
    return 1;
}

int32_t maker_narrowed(void) { return atomic_load(&narrowed); }
int32_t maker_inherited(void) { return atomic_load(&inherited); }
