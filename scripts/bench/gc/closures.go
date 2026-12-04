// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"strconv"
)

type cell struct{ value, tag int }

func keep(c *cell, s string, n int) func() int {
	return func() int { return c.value + len(s) + n }
}

func main() {
	const slots = 64
	const rounds = 8000000
	var cells [slots]*cell
	var names [slots]string
	var fns [slots]func() int
	for i := range cells {
		cells[i] = &cell{value: i}
		names[i] = "name " + strconv.Itoa(i)
	}
	for i := range fns {
		fns[i] = keep(cells[i], names[i], 0)
	}
	total := 0
	for i := 0; i < rounds; i++ {
		k := i & (slots - 1)
		fns[k] = keep(cells[k], names[k], i)
		total += fns[(i+17)&(slots-1)]()
	}
	fmt.Println(total)
}
