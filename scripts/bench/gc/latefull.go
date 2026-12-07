// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The twin of latefull.paslang (P767): a cache fills with 16 KiB entries
// to 48 MiB and is dropped, beside goroutines that compute without a
// pause; each entry comes with three of garbage.
// usage: latefull rounds computing-goroutines
package main

import (
	"fmt"
	"os"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

const (
	entry   = 16384
	entries = 3072
)

var (
	workers sync.WaitGroup
	cache   [][]byte
	stop    atomic.Int64
	turns   atomic.Int64
	sum     int
)

func compute() {
	x := int64(1)
	for stop.Load() == 0 {
		x = x*5 + 1
	}
	turns.Add(x & 1)
	workers.Done()
}

//go:noinline
func fresh() []byte { return make([]byte, entry) }

func garbage(seed int) int {
	b := fresh()
	b[seed&(entry-1)] = 1
	return int(b[(seed*7)&(entry-1)])
}

func main() {
	rounds, _ := strconv.Atoi(os.Args[1])
	others, _ := strconv.Atoi(os.Args[2])
	workers.Add(others)
	for i := 0; i < others; i++ {
		go compute()
	}
	t0 := time.Now()
	for r := 0; r < rounds; r++ {
		cache = nil
		cache = make([][]byte, entries)
		for e := range cache {
			cache[e] = fresh()
			cache[e][e&(entry-1)] = 1
			sum += garbage(e) + garbage(e+1) + garbage(e+2)
		}
		for e := range cache {
			sum += int(cache[e][e&(entry-1)])
		}
	}
	took := time.Since(t0)
	stop.Store(1)
	workers.Wait()
	fmt.Println("latefull ms", took.Milliseconds(), "sum", sum)
}
