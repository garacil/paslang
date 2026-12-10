/* Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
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
   the measured child's peak RSS. The workload writes its checksum to stdout. */
int main(int argc, char **argv) {
    struct timespec begin, end;
    struct rusage usage;
    posix_spawn_file_actions_t actions;
    int status;
    pid_t pid, got;
    if (argc != 5) return 64;
    if (posix_spawn_file_actions_init(&actions) ||
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0) ||
        clock_gettime(CLOCK_MONOTONIC, &begin)) return 65;
    int err = posix_spawn(&pid, argv[1], &actions, NULL, argv + 1, environ);
    if (err) {
        errno = err;
        perror("posix_spawn");
        return 66;
    }
    do {
        got = wait4(pid, &status, 0, &usage);
    } while (got < 0 && errno == EINTR);
    if (got != pid || clock_gettime(CLOCK_MONOTONIC, &end)) return 67;
    posix_spawn_file_actions_destroy(&actions);
    if (!WIFEXITED(status) || WEXITSTATUS(status)) return 68;
    int64_t elapsed = (int64_t)(end.tv_sec - begin.tv_sec) * 1000000000 + end.tv_nsec - begin.tv_nsec;
    fprintf(stderr, "%lld %ld %ld %ld\n", (long long)elapsed, usage.ru_minflt, usage.ru_majflt, usage.ru_maxrss);
    return 0;
}
