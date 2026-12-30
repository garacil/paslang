// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The resume path alone: four tasks on one processor hand it to one
// another two million times each.
package main

import (
	"fmt"
	"runtime"
	"sync"
)

const tasks, turns = 4, 2000000

func main() {
	var finished sync.WaitGroup
	var sums [tasks]int
	finished.Add(tasks)
	for id := 0; id < tasks; id++ {
		go func(id int) {
			sum := 0
			for n := 1; n <= turns; n++ {
				sum += n ^ id
				runtime.Gosched()
			}
			sums[id] = sum
			finished.Done()
		}(id)
	}
	finished.Wait()
	total := 0
	for _, s := range sums {
		total += s
	}
	fmt.Println(total)
}
