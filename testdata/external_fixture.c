/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later
   C oracle for external.paslang. No part of this file enters the runtime. */
#include <complex.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#if defined(__x86_64__)
typedef __float128 binary128;
#else
typedef long double binary128;
#endif
binary128 scale128(binary128 a, binary128 b) { return a * b; }

static int initialized;
static atomic_int entered, released;
static _Thread_local volatile int identity;

__attribute__((constructor)) static void start(void) {
    const char *s = getenv("EXTERNAL_CHECK");
    initialized = s && !strcmp(s, "ready");
}

__attribute__((destructor)) static void finish(void) {
    puts("C finalization");
}

/* The caller's stack pointer before a register-only call. No Pascal
   frame offsets or runtime symbols enter this measurement. */
int callOffset(void) {
    return (uintptr_t)__builtin_dwarf_cfa() & 4095;
}

struct pair { int32_t x, y; };
void exchange(struct pair *p, int32_t *old) {
    *old = p->x;
    p->x = -p->y;
    p->y = 81;
}

int64_t signedWide(int64_t x) { return x; }
uint64_t unsignedWide(uint64_t x) { return x; }
uint32_t natural(uint32_t x) { return x; }
int8_t tiny(int8_t x) { return x; }
uint8_t octet(uint8_t x) { return x; }
int16_t small(int16_t x) { return x; }
uint16_t usmall(uint16_t x) { return x; }
bool truth(bool x) { return !x; }
float addHalf(float x) { return x + .5f; }

double mixed(int a, double p, long b, float q, int c, double r,
             int d, double s, int e, float t, int f, double u, int g, double v,
             int h, double w, int i, float x, int j, double y, int k, void *z) {
    if (a != 1 || b != -2 || c != 3 || d != 4 || e != 5 || f != 6 ||
        g != 7 || h != 8 || i != -9 || j != 10 || k != 11 || z ||
        p != .25 || q != .5 || r != .75 || s != 1 || t != 1.25 ||
        u != 1.5 || v != 1.75 || w != 2 || x != 2.25 || y != 2.5) return -1;
    return y + p;
}

long double extendedValue(long double x) { return 7.25L - x; }
float _Complex complexFloat(float _Complex x) { return x + 3 + I; }
double _Complex complexDouble(double _Complex x) { return x + 5 - 2*I; }
long double _Complex complexLong(long double _Complex x) { return x + 7.25L*I; }
int extendedCheck(long double x, long double _Complex y) {
    return x == 7.25L && creall(y) == 7.25L && cimagl(y) == 7.25L;
}

int boundary(double a, double b, double c, double d, double e, double f,
             double g, double _Complex h, double i, float _Complex j,
             long double k, long double _Complex l) {
    return a+b+c+d+e+f+g == 28 && creal(h) == 8 && cimag(h) == -1 &&
           i == 9 && crealf(j) == 4 && cimagf(j) == 3 && k == 7.25L &&
           creall(l) == k && cimagl(l) == k;
}

static void *child(void *p) {
    char *s = strdup(p);
    if (!s || strcmp(s, "worker") || identity) abort();
    free(s);
    return p;
}

int arrivals(void) { return atomic_load(&entered); }
void releaseAll(void) { atomic_store(&released, 1); }

/* Stay inside C until another pasroutine releases us. A low stack limit,
   shared TLS, a missing alternate stack or a blocked scheduler fails here. */
int waitInC(int id, const char *text, int *out) {
    volatile unsigned char stack[256*1024];
    stack_t alt;
    pthread_t thread;
    void *result, *token = "worker";
    if (!initialized || sigaltstack(NULL, &alt) || (alt.ss_flags & SS_DISABLE)) return 1;
    identity = id;
    if (pthread_create(&thread, NULL, child, token) ||
        pthread_join(thread, &result) || result != token) return 2;
    for (size_t j = 0; j < sizeof stack; j += 4096) stack[j] = id;
    if (raise(SIGURG)) return 3;
    atomic_fetch_add(&entered, 1);
    while (!atomic_load(&released)) usleep(1000);
    if (identity != id || strcmp(text, "live while collecting")) return 4;
    for (size_t j = 0; j < sizeof stack; j += 4096)
        if (stack[j] != id) return 5;
    *out = id;
    return 0;
}

/* Each invocation changes the next result. Keep the arguments alive
   across a signal, a scheduler handoff and a collection in another G. */
int32_t nextValue(int64_t *p, const char *s, int64_t step) {
    if (*p == 0) {
        if (raise(SIGURG)) abort();
        atomic_fetch_add(&entered, 1);
        while (!atomic_load(&released)) usleep(1000);
    }
    if (strcmp(s, "live while collecting")) abort();
    *p += step;
    return *p & 1 ? INT32_MIN : 7;
}

int64_t sixWords(int64_t a, int64_t b, int64_t c, int64_t *d, int64_t e, int64_t f) {
    *d = a + 2*b + 3*c + 5*e + 6*f;
    return *d - INT64_C(4294967296);
}
