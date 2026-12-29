/* Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
   SPDX-License-Identifier: GPL-3.0-or-later */
#include <inttypes.h>
#include <stdio.h>

int main(void) {
    int64_t n = 317, total = 0;
    for (int64_t i = 0; i < 50000000; ++i) {
        n = (n % 75) * 1024 + n / 75;
        total += n;
    }
    printf("%" PRId64 " %" PRId64 "\n", n, total);
    return 0;
}
