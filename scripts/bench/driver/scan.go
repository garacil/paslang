// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"time"
)

func main() {
	args := os.Args[1:]
	start := time.Now()
	score := 0
	for pass := 0; pass < 1000000; pass++ {
		seen := false
		for _, arg := range args {
			if len(arg) == 0 {
				seen = false
			} else if arg[0] == '-' {
				score++
			} else if seen {
				score += 2
			} else {
				seen = true
			}
		}
	}
	elapsed := time.Since(start)
	fmt.Println(len(args), score, elapsed.Nanoseconds())
}
