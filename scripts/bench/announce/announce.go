// Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A goroutine announces that it will wait, gives its turn away first in the
// turn case, and waits until the other one has left it a value.
// usage: announce park|turn WAITS
package main

import (
	"fmt"
	"os"
	"runtime"
	"strconv"
	"sync/atomic"
	"time"
)

type waiter struct {
	next *waiter
	wake chan struct{}
}

var (
	stack             atomic.Pointer[waiter]
	given, wrong, sum int
)

func main() {
	turn := os.Args[1] == "turn"
	waits, _ := strconv.Atoi(os.Args[2])
	done := make(chan bool)
	began := time.Now()
	go func() {
		me := &waiter{wake: make(chan struct{}, 1)}
		for i := 1; i <= waits; i++ {
			for {
				me.next = stack.Load()
				if stack.CompareAndSwap(me.next, me) {
					break
				}
			}
			if turn {
				runtime.Gosched()
			}
			<-me.wake
			if given != i {
				wrong++
			}
			sum += given
		}
		done <- true
	}()
	go func() {
		for i := 1; i <= waits; i++ {
			w := stack.Swap(nil)
			for w == nil {
				runtime.Gosched()
				w = stack.Swap(nil)
			}
			if turn {
				runtime.Gosched()
			}
			given = i
			w.wake <- struct{}{}
		}
	}()
	<-done
	fmt.Printf("waits %d wrong %d sum %d ns %d\n", waits, wrong, sum, int64(time.Since(began)))
}
