// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"time"
)

func work(x int) int {
	for j := 1; j <= 32; j++ {
		x = (x*33 + j) & 65535
	}
	return x
}

func publish(i int, c chan int) { c <- work(i) }

func main() {
	mode := os.Args[1]
	c := make(chan int, 1)
	total := 0
	start := time.Now()
	switch mode {
	case "future":
		for i := 1; i <= 2048; i++ {
			c = make(chan int, 1)
			go publish(i, c)
			total += <-c
		}
	case "timer":
		for i := 1; i <= 32; i++ {
			select {
			case <-c:
				panic("unexpected read")
			case <-time.After(time.Millisecond):
				total++
			}
		}
	default:
		os.Exit(2)
	}
	fmt.Println(total, time.Since(start).Nanoseconds())
}
