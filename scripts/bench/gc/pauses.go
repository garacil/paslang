// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"runtime/debug"
	"time"
)

type node struct{ left, right *node }

func make1(d int) *node {
	n := &node{}
	if d > 0 {
		n.left = make1(d - 1)
		n.right = make1(d - 1)
	}
	return n
}
func check(n *node) int {
	if n.left == nil {
		return 1
	}
	return 1 + check(n.left) + check(n.right)
}

const maxDepth = 18
const minDepth = 4

var trees [32]*node

func main() {
	total := 0
	if len(os.Args) != 2 {
		os.Exit(2)
	}
	switch os.Args[1] {
	case "trees":
		total = check(make1(maxDepth + 1))
		trees[0] = make1(maxDepth)
		for d := minDepth; d <= maxDepth; d += 2 {
			for i := 0; i < 1<<(maxDepth-d+minDepth); i++ {
				total += check(make1(d))
			}
		}
		total += check(trees[0])
	case "heap":
		for i := range trees {
			trees[i] = make1(maxDepth)
		}
		for i := range trees {
			total += check(trees[i])
			trees[i] = make1(maxDepth)
		}
		for i := range trees {
			total += check(trees[i])
		}
	default:
		os.Exit(2)
	}
	var quantiles [101]time.Duration
	stats := debug.GCStats{PauseQuantiles: quantiles[:]}
	debug.ReadGCStats(&stats)
	if stats.NumGC != int64(len(stats.Pause)) {
		panic("incomplete pause history")
	}
	fmt.Println(total, stats.NumGC, stats.PauseTotal.Nanoseconds(), quantiles[100].Nanoseconds(),
		quantiles[50].Nanoseconds(), quantiles[95].Nanoseconds(), quantiles[99].Nanoseconds())
}
