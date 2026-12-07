// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Handlers that sleep where they ran. Sixteen goroutines, each 30,000
// frames deep with a cell in every frame, wait in their last frame for
// a request, replace the cells of a ring for it and answer. One
// goroutine sends the requests, one at a time, to each handler in
// turn, while the collector runs as the allocation asks. The time is
// the wall time of all the requests, taken in batches of 256, and the
// longest batch is given too. Arguments: goroutines, frames, requests.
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

const (
	ring  = 32
	batch = 256
)

type cell struct{ value, tag int64 }

var (
	bad   atomic.Int64
	deep  sync.WaitGroup
	work  []chan int64
	reply chan int64
)

//go:noinline
func makeCell(n int64) *cell { return &cell{n, n*3 + 7} }

func serve(id int) int64 {
	var cells [ring]*cell
	for at := range cells {
		cells[at] = makeCell(int64(at))
	}
	var done int64
	deep.Done()
	for {
		n := <-work[id]
		if n < 0 {
			return done
		}
		var sum int64
		for at := range cells {
			sum += cells[at].value + cells[at].tag
			cells[at] = makeCell(n + int64(at))
		}
		done++
		reply <- sum
	}
}

//go:noinline
func dive(left int64, id int) int64 {
	keep := makeCell(left)
	var result int64
	if left == 0 {
		result = serve(id)
	} else {
		result = dive(left-1, id)
	}
	if keep.tag != left*3+7 {
		bad.Add(1)
	}
	return result
}

// The requests, one at a time: the sum of the answers and the longest
// batch.
//
//go:noinline
func drive(count int64, handlers int) (sum, longest int64) {
	for sent := int64(0); sent < count; {
		began := time.Now()
		for k := 0; k < batch; k++ {
			work[sent%int64(handlers)] <- sent
			sum += <-reply
			sent++
		}
		if took := time.Since(began).Nanoseconds(); took > longest {
			longest = took
		}
	}
	return sum, longest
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
	requests := (argument(3, 400000) + batch - 1) / batch * batch
	counts := make([]int64, routines)
	reply = make(chan int64, 1)
	work = make([]chan int64, routines)
	for i := range work {
		work[i] = make(chan int64, 1)
	}
	var ended sync.WaitGroup
	deep.Add(routines)
	ended.Add(routines)
	for i := 0; i < routines; i++ {
		go func(id int) {
			counts[id] = dive(frames, id)
			ended.Done()
		}(i)
	}
	deep.Wait()
	var before, after runtime.MemStats
	runtime.ReadMemStats(&before)
	began := time.Now()
	total, worst := drive(requests, routines)
	elapsed := time.Since(began).Nanoseconds()
	runtime.ReadMemStats(&after)
	for i := range work {
		work[i] <- -1
	}
	ended.Wait()
	var served int64
	for _, c := range counts {
		served += c
	}
	if bad.Load() != 0 || served != requests {
		os.Exit(2)
	}
	// the longest stop of the collections of the timed part (the
	// runtime keeps the last 256)
	var longest uint64
	first := before.NumGC + 1
	if after.NumGC >= 256 && first < after.NumGC-255 {
		first = after.NumGC - 255
	}
	for c := first; c <= after.NumGC; c++ {
		if p := after.PauseNs[(c+255)%256]; p > longest {
			longest = p
		}
	}
	fmt.Println("checksum", total)
	fmt.Println("cycles", after.NumGC-before.NumGC)
	fmt.Println("paused_ns", after.PauseTotalNs-before.PauseTotalNs)
	fmt.Println("pause_max_ns", longest)
	fmt.Println("worst_batch_ns", worst)
	fmt.Println("elapsed_ns", elapsed)
}
