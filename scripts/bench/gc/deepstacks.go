// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Sixteen goroutines, each 30,000 frames deep with a cell in every
// frame, replace the cells of a ring in the last frame, 2,000,000 times
// each, while the collector runs as the allocation asks. The time is
// the wall time from the moment all are deep until the last one has
// finished its turns. Arguments: goroutines, frames, turns.
package main

import (
	"fmt"
	"os"
	"runtime"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

const ring = 32

type cell struct{ value, tag int64 }

var (
	turns int64
	start atomic.Int32
	bad   atomic.Int64
	deep  sync.WaitGroup
)

//go:noinline
func makeCell(n int64) *cell { return &cell{n, n*3 + 7} }

func churn() int64 {
	var cells [ring]*cell
	for at := range cells {
		cells[at] = makeCell(int64(at))
	}
	var sum int64
	deep.Done()
	for start.Load() == 0 {
		runtime.Gosched()
	}
	for made := int64(ring); made < ring+turns; made++ {
		at := made % ring
		sum += cells[at].value + cells[at].tag
		cells[at] = makeCell(made)
	}
	for at := range cells {
		sum += cells[at].value + cells[at].tag
	}
	return sum
}

//go:noinline
func dive(left int64) int64 {
	keep := makeCell(left)
	var result int64
	if left == 0 {
		result = churn()
	} else {
		result = dive(left - 1)
	}
	if keep.tag != left*3+7 {
		bad.Add(1)
	}
	return result
}

func argument(n int, def int64) int64 {
	if len(os.Args) <= n {
		return def
	}
	v, err := strconv.ParseInt(os.Args[n], 10, 64)
	if err != nil || v <= 0 {
		os.Exit(1)
	}
	return v
}

func main() {
	routines := int(argument(1, 16))
	frames := argument(2, 30000)
	turns = argument(3, 2000000)
	sums := make([]int64, routines)
	var ended sync.WaitGroup
	deep.Add(routines)
	ended.Add(routines)
	for i := 0; i < routines; i++ {
		go func(id int) {
			sums[id] = dive(frames)
			ended.Done()
		}(i)
	}
	deep.Wait()
	var before, after runtime.MemStats
	runtime.ReadMemStats(&before)
	began := time.Now()
	start.Store(1)
	ended.Wait()
	elapsed := time.Since(began).Nanoseconds()
	runtime.ReadMemStats(&after)
	var total int64
	for _, s := range sums {
		total += s
	}
	if bad.Load() != 0 {
		os.Exit(2)
	}
	fmt.Println("checksum", total)
	fmt.Println("cycles", after.NumGC-before.NumGC)
	fmt.Println("paused_ns", after.PauseTotalNs-before.PauseTotalNs)
	fmt.Println("elapsed_ns", elapsed)
}
