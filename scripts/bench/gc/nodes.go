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

type cell struct{ value, tag int64 }

func makeCell(n int64) *cell { return &cell{n, n*3 + 7} }
func main() {
	debug.SetGCPercent(-1)
	slots := make([]*cell, 100000)
	for i := range slots {
		slots[i] = makeCell(int64(i + 1))
	}
	runtime.GC()
	debug.SetGCPercent(50)
	var before, after runtime.MemStats
	runtime.ReadMemStats(&before)
	var timings [256]int64
	seq := int64(len(slots))
	var hot int
	var total int64
	for r := range timings {
		start := time.Now()
		for j := 0; j < 8192; j++ {
			hot = (hot + 197) % 1000
			idx := hot * 97
			total += slots[idx].value + slots[idx].tag
			seq++
			slots[idx] = makeCell(seq)
		}
		timings[r] = time.Since(start).Nanoseconds()
	}
	runtime.ReadMemStats(&after)
	for _, s := range slots {
		total += s.value + s.tag
	}
	fmt.Println("checksum", total)
	fmt.Println("cycles", after.NumGC-before.NumGC)
	fmt.Println("paused_ns", after.PauseTotalNs-before.PauseTotalNs)
	for _, v := range timings {
		fmt.Println(v)
	}
}
