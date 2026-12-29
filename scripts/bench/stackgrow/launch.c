/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */
#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

extern char **environ;

/* A small native parent keeps the Python driver's resident image out of
   the measured child's peak RSS. The workload takes any arguments, inherits
   standard input and writes its checksum to stdout. */
int main(int argc, char **argv) {
    struct timespec begin, end;
    struct rusage usage;
    int status;
    pid_t pid, got;
    if (argc < 2) return 64;
#ifdef PRIVATE_RSS
    /* glibc's Linux posix_spawn shares the parent's address space.
       Linux exec_mm_put_old carries its high water mark into wait4.
       For small programs use a fresh mm for the child before exec. */
    if (clock_gettime(CLOCK_MONOTONIC, &begin)) return 65;
    pid = fork();
    if (pid < 0) {
        perror("fork");
        return 66;
    }
    if (pid == 0) {
        execv(argv[1], argv + 1);
        _exit(127);
    }
#else
    posix_spawn_file_actions_t actions;
    if (posix_spawn_file_actions_init(&actions) ||
        clock_gettime(CLOCK_MONOTONIC, &begin)) return 65;
    int err = posix_spawn(&pid, argv[1], &actions, NULL, argv + 1, environ);
    if (err) {
        errno = err;
        perror("posix_spawn");
        return 66;
    }
#endif
    do {
        got = wait4(pid, &status, 0, &usage);
    } while (got < 0 && errno == EINTR);
    if (got != pid || clock_gettime(CLOCK_MONOTONIC, &end)) return 67;
#ifndef PRIVATE_RSS
    posix_spawn_file_actions_destroy(&actions);
#endif
    if (!WIFEXITED(status) || WEXITSTATUS(status)) return 68;
    int64_t elapsed = (int64_t)(end.tv_sec - begin.tv_sec) * 1000000000 + end.tv_nsec - begin.tv_nsec;
    fprintf(stderr, "%lld %ld %ld %ld\n", (long long)elapsed, usage.ru_minflt, usage.ru_majflt, usage.ru_maxrss);
    return 0;
}
