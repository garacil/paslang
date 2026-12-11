// Copyright (C) 2026 Germán Luis Aracil Boned
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
)

type group [64]uint64
type holder struct{ value *group }

var published holder

//go:noinline
func fill(g *group, seed uint64) {
	for i := range g {
		seed = (seed*33 + uint64(i) + 17) & 0x7fffffff
		g[i] = seed
	}
}

//go:noinline
func score(g *group) uint64 {
	var v uint64
	for _, word := range g {
		v = (v >> 1) ^ word
	}
	return v
}

//go:noinline
func matches(a, b *group) bool { return a == b }

//go:noinline
func publishedStep(seed uint64) uint64 {
	var g group
	published.value = &g
	fill(&g, seed)
	result := score(&g)
	if !matches(published.value, &g) {
		os.Exit(3)
	}
	published.value = nil
	return result
}

//go:noinline
func localStep(seed uint64) uint64 {
	var g group
	h := holder{value: &g}
	fill(&g, seed)
	result := score(&g)
	if !matches(h.value, &g) {
		os.Exit(3)
	}
	return result
}

func main() {
	if len(os.Args) != 3 {
		os.Exit(2)
	}
	mode := os.Args[1]
	rounds, err := strconv.Atoi(os.Args[2])
	if err != nil || rounds < 1 || rounds > 1000000 || (mode != "local" && mode != "global") {
		os.Exit(2)
	}
	seed := uint64(7)
	if mode == "global" {
		for i := 0; i < rounds; i++ {
			seed = publishedStep(seed)
		}
	} else {
		for i := 0; i < rounds; i++ {
			seed = localStep(seed)
		}
	}
	fmt.Println(rounds, seed)
}
