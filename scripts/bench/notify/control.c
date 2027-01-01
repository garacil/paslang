// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Linux amd64. CPU-only control with the original helper's spin and wake policy.
#define _GNU_SOURCE
#include <errno.h>
#include <linux/futex.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

struct header {
    _Atomic uint32_t request;
    uint32_t pad0;
    _Atomic uint32_t reply;
    uint32_t pad1;
    int64_t input, output;
};

int main(int argc, char **argv) {
    if (argc != 8 || atoi(argv[1]) != 1) return 1;
    int fd = atoi(argv[2]);
    unsigned n = atoi(argv[5]) * 188;
    struct header *h = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (h == MAP_FAILED || close(fd)) return 2;
    puts("ready");
    fflush(stdout);
    for (unsigned i = 0; i < n; ++i) {
        for (int s = 0; atomic_load(&h->request) == i; ++s) {
            if (s < 4000) {
                __builtin_ia32_pause();
                continue;
            }
            struct timespec ts = {1, 0};
            if (syscall(SYS_futex, &h->request, FUTEX_WAIT, i, &ts, NULL, 0) < 0 &&
                errno != EAGAIN && errno != EINTR) return 3;
        }
        if (h->input != i + 1) return 4;
        h->output = h->input * 7;
        atomic_fetch_add(&h->reply, 1);
        if (syscall(SYS_futex, &h->reply, FUTEX_WAKE, 1, NULL, NULL, 0) < 0) return 5;
    }
    return munmap(h, 4096) != 0;
}
