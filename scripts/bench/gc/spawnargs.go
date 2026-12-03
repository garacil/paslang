// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "fmt"

type payload struct {
	stamp int
	name  string
}

func main() {
	const batch, rounds = 32, 256
	replies := make(chan int, batch)
	work := func(delta int, value payload) {
		replies <- value.stamp + delta + len(value.name)
	}
	data := payload{name: "root"}
	total := 0
	for i := 0; i < rounds; i++ {
		for j := 0; j < batch; j++ {
			data.stamp = i*batch + j
			go work(j, data)
		}
		for j := 0; j < batch; j++ {
			total += <-replies
		}
	}
	fmt.Println(total)
}
