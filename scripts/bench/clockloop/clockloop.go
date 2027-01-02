// Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// One goroutine reads the monotonic clock without a pause while another
// one sleeps 1 ms at a time. usage: clockloop SLEEPS
package main

import (
	"fmt"
	"os"
	"slices"
	"strconv"
	"sync/atomic"
	"time"
)

var stop atomic.Bool

func main() {
	wakes := 200
	if len(os.Args) > 1 {
		wakes, _ = strconv.Atoi(os.Args[1])
	}
	late := make([]int64, 0, wakes)
	done := make(chan bool)
	go func() {
		for i := 0; i < wakes; i++ {
			began := time.Now()
			time.Sleep(time.Millisecond)
			late = append(late, int64(time.Since(began))-1000000)
		}
		stop.Store(true)
		done <- true
	}()
	var reads, back int64
	began := time.Now()
	last := time.Duration(0)
	for !stop.Load() {
		// Since reads the monotonic clock alone.
		n := time.Since(began)
		if n < last {
			back++
		}
		last = n
		reads++
	}
	<-done
	slices.Sort(late)
	fmt.Printf("wakes %d back %d p50 %d p99 %d max %d reads %d ns %d\n", wakes, back,
		late[wakes/2], late[wakes*99/100], late[wakes-1], reads, int64(last))
}
