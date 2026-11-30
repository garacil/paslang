// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as frame.paslang and frame.rs.
package main

import (
	"fmt"
	"strconv"
)

const n = 65536

type node struct {
	next  *node
	value int
}

type pair struct {
	node *node
	name string
}

func fill(nodes []*node, names []string) int {
	var cells [64]pair
	for r := 1; r <= 1000; r++ {
		for k := 0; k < n; k++ {
			j := (k*7 + r) & (n - 1)
			cells[k&63].node = nodes[j]
			cells[k&63].name = names[j&255]
		}
	}
	sum := 0
	for k := 0; k < 64; k++ {
		sum += cells[k].node.value*(k&15) + len(cells[k].name)
	}
	return sum
}

func main() {
	nodes := make([]*node, n)
	names := make([]string, 256)
	for i := 0; i < n; i++ {
		nodes[i] = &node{value: i}
	}
	for i := 0; i < 256; i++ {
		names[i] = "name " + strconv.Itoa(i)
	}
	fmt.Println(fill(nodes, names))
}
