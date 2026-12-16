// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"time"
	"unsafe"
)

func buffer(n int) []byte {
	b := make([]byte, n+4095)
	off := -uintptr(unsafe.Pointer(&b[0])) & 4095
	return b[off : off+uintptr(n)]
}

func main() {
	span, chunk := 128<<20, 2<<20
	if os.Args[1] == "hot" {
		span, chunk = 65536, 65536
	}
	passes := (1 << 30) / chunk
	src, dst := buffer(span), buffer(span)
	for k := range src {
		src[k] = byte(k*31 + (k >> 12))
	}
	for k := range dst {
		dst[k] = 165
	}
	copy(dst[:chunk], src[:chunk])
	total := 0
	start := time.Now()
	for k := 0; k < passes; k++ {
		off := (k * chunk) & (span - 1)
		src[off] = byte(k)
		copy(dst[off:off+chunk], src[off:off+chunk])
		total += int(dst[off])
	}
	elapsed := time.Since(start)
	for k := range src {
		if dst[k] != src[k] {
			panic(k)
		}
	}
	fmt.Println(elapsed.Nanoseconds(), total)
}
