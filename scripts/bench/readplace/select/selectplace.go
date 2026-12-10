// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "fmt"

const iterations = 250000

type row struct {
	tag, value int
}

func slot(calls *int, salt int) int {
	*calls++
	return (*calls*13 + salt) & 31
}

func run() {
	a, b := make(chan int, 1), make(chan int, 1)
	var rows [32]row
	var calls, sum int
	for i := 1; i <= iterations; i++ {
		salt := 17
		if i%2 != 0 {
			a <- i
			salt = 3
		} else {
			b <- i
		}
		left, right := slot(&calls, 3), slot(&calls, 17)
		select {
		case rows[left].value = <-a:
		case rows[right].value = <-b:
		}
		pass := 2*i - i%2
		expected := (pass*13 + salt) & 31
		if rows[expected].value != i {
			panic("selected destination")
		}
		sum = (sum*31 + rows[expected].value) & 0x7fffffff
	}
	fmt.Println(calls, sum)
}

func main() { run() }
