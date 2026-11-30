// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as tracked.paslang and tracked.rs.
package main

import (
	"fmt"
	"os"
	"strconv"
)

const n = 65536

type node struct {
	next  *node
	value int
}

func main() {
	mode := ""
	if len(os.Args) > 1 {
		mode = os.Args[1]
	}
	nodes := make([]*node, n)
	slots := make([]*node, n)
	names := make([]string, 256)
	lines := make([]string, n)
	src := make([]byte, n+64)
	dst := make([]byte, n+64)
	for i := 0; i < n; i++ {
		nodes[i] = &node{value: i}
		src[i] = byte(i * 7)
	}
	for i := 0; i < 256; i++ {
		names[i] = "name " + strconv.Itoa(i)
	}
	sum := 0
	switch mode {
	case "ptr":
		for r := 1; r <= 2000; r++ {
			for i := 0; i < n; i++ {
				slots[i] = nodes[(i*7+r)&(n-1)]
			}
		}
		for i := 0; i < n; i++ {
			sum += slots[i].value * (i & 15)
		}
	case "str":
		for r := 1; r <= 1000; r++ {
			for i := 0; i < n; i++ {
				lines[i] = names[(i*7+r)&255]
			}
		}
		for i := 0; i < n; i++ {
			sum += len(lines[i])*(i&15) + int(lines[i][len(lines[i])-1])
		}
	case "move":
		for r := 1; r <= 2000; r++ {
			for i := 0; i < n; i += 64 {
				j := (i*5 + r) & (n - 1)
				copy(dst[i:i+64], src[j:j+64])
			}
		}
		for i := 0; i < n; i++ {
			sum += int(dst[i]) * (i & 15)
		}
	default:
		for r := 1; r <= 2000; r++ {
			for i := 0; i < n; i += 64 {
				b := byte(r + i)
				d := dst[i : i+64]
				for k := range d {
					d[k] = b
				}
			}
		}
		for i := 0; i < n; i++ {
			sum += int(dst[i]) * (i & 15)
		}
	}
	fmt.Println(sum)
}
