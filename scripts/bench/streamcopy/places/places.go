// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"time"
	"unsafe"
)

func arg(i int) int {
	v, err := strconv.Atoi(os.Args[i])
	if err != nil {
		os.Exit(2)
	}
	return v
}

func main() {
	if len(os.Args) != 7 {
		os.Exit(2)
	}
	n, passes, x, y, pages, slots := arg(1), arg(2), arg(3), arg(4), arg(5), arg(6)
	if n < 1 || n > 1048576 || passes < slots || passes > 1000000000 || x < 0 || x > 4095 ||
		y < 0 || y > 4095 || pages < -32768 || pages > 32768 || slots < 1 || slots > 1024 || slots&(slots-1) != 0 {
		os.Exit(2)
	}
	pitch := (n + 4095) & -4096
	span := pitch*slots + 4095
	gap := pages * 4096
	if gap < 0 {
		gap = -gap
	}
	if gap < span {
		os.Exit(2)
	}
	raw := make([]byte, gap+span+4095)
	base := int(-uintptr(unsafe.Pointer(&raw[0])) & 4095)
	lo, hi := raw[base:base+span], raw[base+gap:base+gap+span]
	if pages < 0 {
		lo, hi = hi, lo
	}
	src, dst := lo[x:], hi[y:]
	for j := 0; j < slots; j++ {
		off := j * pitch
		for k := 0; k < n; k++ {
			src[off+k] = byte(k*31 + (k >> 12) + j)
		}
		for k := 0; k < n; k++ {
			dst[off+k] = 165
		}
	}
	copy(dst[:n], src[:n])
	total := 0
	start := time.Now()
	for k := 0; k < passes; k++ {
		off := (k & (slots - 1)) * pitch
		src[off] = byte(k)
		copy(dst[off:off+n], src[off:off+n])
		total += int(dst[off])
	}
	elapsed := time.Since(start)
	for j := 0; j < slots; j++ {
		off := j * pitch
		for k := 0; k < n; k++ {
			if dst[off+k] != src[off+k] {
				panic(k)
			}
		}
	}
	fmt.Println(elapsed.Nanoseconds(), total)
}
