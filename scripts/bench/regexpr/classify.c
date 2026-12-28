/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */
#define _POSIX_C_SOURCE 200809L
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>

enum { rows = 2048 };
static char *lines[rows];
static size_t lengths[rows];
static pcre2_code *pattern;
static pcre2_match_data *data;

static size_t read_line(char **p)
{
    size_t cap = 0;
    ssize_t n = getline(p, &cap, stdin);
    if (n <= 0 || (*p)[n-1] != '\n') exit(2);
    (*p)[--n] = 0;
    return (size_t)n;
}

static int match(int i)
{
    int result = pcre2_jit_match(pattern, (PCRE2_SPTR)lines[i], lengths[i], 0, 0, data, NULL);
    if (result < 0 && result != PCRE2_ERROR_NOMATCH) exit(3);
    return result >= 0;
}

static int64_t now(void)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t)) exit(4);
    return t.tv_sec * INT64_C(1000000000) + t.tv_nsec;
}

int main(void)
{
    int err;
    size_t off;
    char *source = NULL, *count = NULL, *mode = NULL;
    read_line(&source);
    read_line(&count);
    int passes = atoi(count);
    read_line(&mode);
    int capture = atoi(mode);
    for (int i = 0; i < rows; ++i) lengths[i] = read_line(&lines[i]);
    pattern = pcre2_compile((PCRE2_SPTR)source, PCRE2_ZERO_TERMINATED, 0, &err, &off, NULL);
    if (!pattern || pcre2_jit_compile(pattern, PCRE2_JIT_COMPLETE)) return 5;
    data = pcre2_match_data_create_from_pattern(pattern, NULL);
    if (!data) return 6;
    PCRE2_SIZE *v = pcre2_get_ovector_pointer(data);
    for (int i = 0; i < rows; ++i) {
        int ok = match(i);
        if (!capture) putchar('0'+ok);
        else {
            if (!ok || pcre2_get_ovector_count(data) != 4) return 7;
            for (int k = 2; k < 8; ++k) printf("%zu,", v[k]);
        }
    }
    putchar('\n');
    int64_t total = 0, start = now();
    if (capture) {
        for (int j = 0; j < passes; ++j)
            for (int i = 0; i < rows; ++i) {
                if (!match(i)) return 8;
                for (int k = 2; k < 8; ++k) total += v[k];
            }
    } else {
        for (int j = 0; j < passes; ++j)
            for (int i = 0; i < rows; ++i) total += match(i);
    }
    int64_t elapsed = now() - start;
    printf("%ld\n%ld\n", total, elapsed);
    pcre2_match_data_free(data);
    pcre2_code_free(pattern);
    free(mode);
    free(source);
    free(count);
    for (int i = 0; i < rows; ++i) free(lines[i]);
    return 0;
}
