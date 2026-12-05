// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Goroutines parked deep in recursion while collections are forced:
// what a collection pays to read stacks. Every frame holds a pointer to
// the one cell of its goroutine, so the heap behind the stacks is a cell
// a goroutine. With ways 2 the recursion goes through two functions in
// turn and the return addresses alternate; with ways 3 every frame keeps
// forty-eight numbers beside its pointer. It prints the time the
// goroutines took to get there, their stacks growing on the way, and the
// median time of a forced collection. Arguments: goroutines, frames,
// collections, ways.
package main

import (
	"fmt"
	"os"
	"runtime"
	"runtime/debug"
	"sort"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

type cell struct{ value, tag int64 }

var (
	ways int64
	bad  atomic.Int64
	deep sync.WaitGroup
	gate = make(chan int64)
)

func rest(own *cell) int64 {
	deep.Done()
	return <-gate + own.value
}

//go:noinline
func dive(left int64, own *cell) int64 {
	var result int64
	if left == 0 {
		result = rest(own)
	} else if ways == 2 {
		result = other(left-1, own)
	} else {
		result = dive(left-1, own)
	}
	if own.tag != own.value*3+7 {
		bad.Add(1)
	}
	return result
}

//go:noinline
func other(left int64, own *cell) int64 {
	var result int64
	if left == 0 {
		result = rest(own)
	} else {
		result = dive(left-1, own)
	}
	if own.tag != own.value*3+7 {
		bad.Add(1)
	}
	return result
}

//go:noinline
func broad(left int64, own *cell) int64 {
	var pad [48]int64
	for k := range pad {
		pad[k] = left + int64(k)
	}
	mine := own
	var result int64
	if left == 0 {
		result = rest(own)
	} else {
		result = broad(left-1, own)
	}
	if mine.tag != mine.value*3+7 {
		bad.Add(1)
	}
	if pad[left%48] != left+left%48 {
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
	rounds := int(argument(3, 21))
	ways = argument(4, 1)
	if ways > 3 {
		os.Exit(1)
	}
	debug.SetGCPercent(-1)
	sums := make([]int64, routines)
	var ended sync.WaitGroup
	deep.Add(routines)
	ended.Add(routines)
	started := time.Now()
	for i := 0; i < routines; i++ {
		go func(id int) {
			own := &cell{int64(id), int64(id)*3 + 7}
			if ways == 3 {
				sums[id] = broad(frames, own)
			} else {
				sums[id] = dive(frames, own)
			}
			ended.Done()
		}(i)
	}
	deep.Wait()
	diveNs := time.Since(started).Nanoseconds()
	time.Sleep(20 * time.Millisecond)
	runtime.GC()
	var before, after runtime.MemStats
	runtime.ReadMemStats(&before)
	times := make([]int64, rounds)
	for i := range times {
		began := time.Now()
		runtime.GC()
		times[i] = time.Since(began).Nanoseconds()
	}
	runtime.ReadMemStats(&after)
	for i := 0; i < routines; i++ {
		gate <- 0
	}
	ended.Wait()
	var total int64
	for _, s := range sums {
		total += s
	}
	if bad.Load() != 0 {
		os.Exit(2)
	}
	sort.Slice(times, func(a, b int) bool { return times[a] < times[b] })
	fmt.Println("checksum", total)
	fmt.Println("cycles", after.NumGC-before.NumGC)
	fmt.Println("paused_ns", after.PauseTotalNs-before.PauseTotalNs)
	fmt.Println("dive_ns", diveNs)
	fmt.Println("collect_ns", times[rounds/2])
}
