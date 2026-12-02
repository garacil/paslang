// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

package main

import (
	"fmt"
	"runtime"
	"runtime/debug"
	"time"
)

const pages, pageWords = 6000, 1024

type cell struct {
	value int
	child *cell
}

func main() {
	debug.SetGCPercent(-1)
	slots := make([]*cell, pages*pageWords)
	runtime.GC()
	for epoch := 1; epoch <= 7; epoch++ {
		started := time.Now()
		for j := 0; j < pages; j++ {
			slots[j*pageWords] = &cell{value: epoch, child: &cell{value: j}}
		}
		runtime.GC()
		elapsed := time.Since(started)
		for j := 0; j < pages; j++ {
			p := slots[j*pageWords]
			if p.value != epoch || p.child.value != j {
				panic("lost edge")
			}
		}
		fmt.Println(epoch, "elapsed_ns", elapsed.Nanoseconds())
	}
}
