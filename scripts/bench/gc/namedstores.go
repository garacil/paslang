// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as namedstores.paslang and namedstores.rs.
package main

import (
	"fmt"
	"os"
	"runtime"
	"strconv"
	"time"
)

const count = 1024

type node struct{ value, next int }

type holder struct {
	pad  [8]int
	node *node
	text string
}

var (
	nodes []*node
	byID  = map[int]*node{}
	texts = map[int]string{}
	keep  *holder
)

//go:noinline
func overSlice(v **node, passes int) int {
	sum := 0
	for r := 0; r < passes; r++ {
		for _, *v = range nodes {
			sum += (*v).value
		}
	}
	return sum
}

//go:noinline
func overMap(v **node, passes int) int {
	sum, k := 0, 0
	for r := 0; r < passes; r++ {
		for k, *v = range byID {
			sum += (*v).value + k
		}
	}
	return sum
}

//go:noinline
func overGet(v **node, passes int) int {
	sum := 0
	var ok bool
	for r := 0; r < passes; r++ {
		for k := 0; k < count; k++ {
			if *v, ok = byID[k]; ok {
				sum += (*v).value
			}
		}
	}
	return sum
}

//go:noinline
func overText(v *string, passes int) int {
	sum := 0
	var ok bool
	for r := 0; r < passes; r++ {
		for k := 0; k < count; k++ {
			if *v, ok = texts[k]; ok {
				sum += len(*v)
			}
		}
	}
	return sum
}

//go:noinline
func overLocal(passes int) int {
	sum := 0
	for r := 0; r < passes; r++ {
		for _, v := range nodes {
			sum += v.value
		}
		for k, v := range byID {
			sum += v.value + k
		}
		for k := 0; k < count; k++ {
			if v, ok := byID[k]; ok {
				sum += v.value
			}
		}
	}
	return sum
}

func main() {
	mode := os.Args[1]
	passes, _ := strconv.Atoi(os.Args[2])
	for i := 0; i < count; i++ {
		p := &node{value: i * 3}
		nodes = append(nodes, p)
		byID[i] = p
		texts[i] = strconv.Itoa(i * 7)
	}
	keep = &holder{}
	runtime.GC()
	runtime.GC()
	values := count * passes
	sum := 0
	start := time.Now()
	switch mode {
	case "slice":
		sum = overSlice(&keep.node, passes)
	case "map":
		sum = overMap(&keep.node, passes)
	case "get":
		sum = overGet(&keep.node, passes)
	case "text":
		sum = overText(&keep.text, passes)
	case "local":
		sum = overLocal(passes)
		values *= 3
	}
	took := time.Since(start)
	fmt.Println(sum)
	fmt.Printf("%.3f\n", float64(took.Nanoseconds())/float64(values))
}
