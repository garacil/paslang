// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"time"
)

type run struct{ count int }

func reset(r *run) {
	r.count = 16000000
	if len(os.Args) > 1 {
		r.count = 1000
	}
}
func seed() uint64 { return 17 }

//go:noinline
func work() uint64 {
	var r run
	reset(&r)
	x := seed()
	for i := 0; i < r.count; i++ {
		x ^= x << 13
		x ^= x >> 7
		x ^= x << 17
	}
	return x & 0x7fff_ffff
}
func main() {
	start := time.Now()
	answer := work()
	elapsed := time.Since(start).Nanoseconds()
	fmt.Println(answer, elapsed)
}
