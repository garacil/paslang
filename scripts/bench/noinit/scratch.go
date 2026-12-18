// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"time"
)

type block [8192]float32

var backing, source block

//go:noinline
func accept(p *block) {
	if p == nil {
		os.Exit(1)
	}
}

//go:noinline
func globalAddress() { accept(&backing) }

//go:noinline
func localAddress() {
	var a block
	accept(&a)
}

//go:noinline
func ends(a *block) int {
	return int(a[0]) + int(a[8191])
}

//go:noinline
func overwrite(k int) int {
	var a block
	source[0] = float32(k & 255)
	copy(a[:], source[:])
	return ends(&a)
}

func main() {
	count, err := strconv.Atoi(os.Args[2])
	if err != nil || count < 1 {
		os.Exit(2)
	}
	for i := range source {
		source[i] = float32(i & 255)
	}
	sum := overwrite(0) - 255
	start := time.Now()
	switch os.Args[1] {
	case "global":
		for range count {
			globalAddress()
		}
	case "local", "scratch":
		for range count {
			localAddress()
		}
	case "copy":
		for i := range count {
			sum += overwrite(i)
		}
	default:
		os.Exit(2)
	}
	elapsed := time.Since(start)
	fmt.Println(sum, elapsed.Nanoseconds())
}
