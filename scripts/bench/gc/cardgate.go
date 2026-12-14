// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"fmt"
	"sync"
	"sync/atomic"
	"time"
)

const workers, rounds, jobs, step = 4, 2048, 64, 1024
const pages = jobs * 64

var slots = make([]int64, pages*step)
var next [rounds]atomic.Int64
var gate [rounds]sync.WaitGroup
var done sync.WaitGroup
var sums [workers]int64

func reader(id int) {
	var sum int64
	for r := 0; r < rounds; r++ {
		for {
			job := next[r].Add(1) - 1
			if job >= jobs {
				break
			}
			for j := job * 64; j < job*64+64; j++ {
				sum += slots[j*step]
			}
			if job < workers {
				gate[r].Done()
				gate[r].Wait()
			}
		}
	}
	sums[id] = sum
	done.Done()
}

func main() {
	for i := 0; i < pages; i++ {
		slots[i*step] = int64(i + 1)
	}
	for i := range gate {
		gate[i].Add(workers)
	}
	done.Add(workers)
	start := time.Now()
	for i := 0; i < workers; i++ {
		go reader(i)
	}
	done.Wait()
	elapsed := time.Since(start)
	var total int64
	for _, s := range sums {
		if s == 0 {
			panic("idle reader")
		}
		total += s
	}
	if total != rounds*pages*(pages+1)/2 {
		panic("page sum")
	}
	fmt.Println(total, elapsed.Nanoseconds())
}
