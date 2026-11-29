// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

package main

import (
	"fmt"
	"runtime"
	"runtime/debug"
	"sync"
	"time"
)

func main() {
	const n = 100000
	debug.SetGCPercent(-1)
	gate := make(chan struct{})
	var ready, done sync.WaitGroup
	ready.Add(n)
	done.Add(n)
	for i := 0; i < n; i++ {
		go func() {
			ready.Done()
			<-gate
			done.Done()
		}()
	}
	ready.Wait()
	time.Sleep(20 * time.Millisecond)
	runtime.GC()
	var stats debug.GCStats
	debug.ReadGCStats(&stats)
	previous := stats.NumGC
	for i := 0; i < 7; i++ {
		start := time.Now()
		runtime.GC()
		call := time.Since(start)
		debug.ReadGCStats(&stats)
		if stats.NumGC != previous+1 || len(stats.Pause) == 0 {
			panic("expected one completed forced cycle")
		}
		previous = stats.NumGC
		fmt.Printf("%d parked: pause_ns=%d gc_call_ns=%d\n", n, stats.Pause[0], call)
	}
	close(gate)
	done.Wait()
}
