// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

/*
#include <dlfcn.h>
#include <stddef.h>
static int (*compare)(const void *, const void *, size_t);
static int resolve(void) {
    void *h = dlopen("libc.so.6", RTLD_NOW | RTLD_LOCAL);
    if (!h) return 0;
    compare = dlsym(h, "memcmp");
    return compare != NULL;
}
static int invoke(void *a, void *b, size_t n) { return compare(a,b,n); }
*/
import "C"

import (
	"fmt"
	"os"
	"time"
	"unsafe"
)

//go:noinline
func work(a, b unsafe.Pointer, n, rounds int) int {
	count := 0
	for i := 0; i < rounds; i++ {
		if C.invoke(a, b, C.size_t(n)) < 0 {
			count++
		}
	}
	return count
}

func main() {
	if C.resolve() == 0 {
		os.Exit(2)
	}
	n, rounds := 65536, 32768
	if len(os.Args) > 1 {
		n, rounds = 16, 1000000
	}
	a, b := new([65536]byte), new([65536]byte)
	b[n-1] = 1
	start := time.Now()
	count := work(unsafe.Pointer(a), unsafe.Pointer(b), n, rounds)
	elapsed := time.Since(start).Nanoseconds()
	if count != rounds {
		os.Exit(1)
	}
	fmt.Println(count, elapsed)
}
