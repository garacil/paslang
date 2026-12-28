// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"sync"
)

const waves, workers, batches, batch = 128, 4, 8, 1024

type item struct{ serial, tag, owner, index int }

var done sync.WaitGroup
var sums [workers]int

func pick(a, b *item) *item {
	if a != nil && a.tag > b.tag {
		return a
	}
	return b
}

func work(job int) {
	slots := make([]*item, batch)
	for b := 0; b < batches; b++ {
		for i := range slots {
			n := (job*batches+b)*batch + i
			slots[i] = pick(slots[i], &item{n, (n*13 + 19) & 16383, job, i})
		}
	}
	sum := 0
	for i := batch - 1; i >= 0; i-- {
		p := slots[i]
		sum += p.serial + p.tag + p.owner + p.index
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
	fmt.Println(total)
}
