// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "fmt"

func run() {
	a, b := make(chan int64, 1), make(chan int64, 1)
	var sum float64
	for i := int64(1); i <= 1000000; i++ {
		if i%2 != 0 {
			a <- i
		} else {
			b <- i
		}
		var value float64
		select {
		case n := <-a:
			value = float64(n)
		case n := <-b:
			value = float64(n)
		}
		sum += value
	}
	fmt.Println(int64(sum))
}

func main() { run() }
