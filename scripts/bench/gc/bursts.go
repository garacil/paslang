// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"runtime/debug"
	"sync"
	"time"
)

const waves, workers, batches, batch = 128, 4, 8, 1024

type item struct{ serial, tag, owner, index int }

var done sync.WaitGroup
var sums [workers]int

func work(job int) {
	var items [batch]*item
	sum := 0
	for b := 0; b < batches; b++ {
		for i := 0; i < batch; i++ {
			n := (job*batches+b)*batch + i
			items[i] = &item{n, n*3 + 7, job, i}
		}
		for i := batch - 1; i >= 0; i-- {
			p := items[i]
			sum += p.serial + p.tag + p.owner + p.index
		}
	}
	sums[job%workers] = sum
	done.Done()
}

func main() {
	total := 0
	for wave := 0; wave < waves; wave++ {
		done.Add(workers)
		for id := 0; id < workers; id++ {
			go work(wave*workers + id)
		}
		done.Wait()
		for _, s := range sums {
			total += s
		}
	}
	var q [101]time.Duration
	stats := debug.GCStats{PauseQuantiles: q[:]}
	debug.ReadGCStats(&stats)
	if stats.NumGC != int64(len(stats.Pause)) {
		panic("incomplete pause history")
	}
	fmt.Println(total, stats.NumGC, q[95].Nanoseconds(), q[99].Nanoseconds(), q[100].Nanoseconds())
}
