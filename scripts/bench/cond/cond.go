// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Same two waiters and broadcast as examples/pasroutines/cond.paslang.
package main

import (
	"fmt"
	"runtime"
	"sync"
)

var (
	mu             sync.Mutex
	ready          = sync.NewCond(&mu)
	wg             sync.WaitGroup
	arrived, total int64
	released       bool
)

func waiter(k int64) {
	mu.Lock()
	arrived++
	for !released {
		ready.Wait()
	}
	total += k
	mu.Unlock()
	wg.Done()
}

func main() {
	wg.Add(2)
	go waiter(1)
	go waiter(2)
	mu.Lock()
	for arrived < 2 {
		mu.Unlock()
		runtime.Gosched()
		mu.Lock()
	}
	released = true
	ready.Broadcast()
	mu.Unlock()
	wg.Wait()
	fmt.Println(total)
}
