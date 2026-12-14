// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
package main

import (
	"fmt"
	"os"
	"time"
)

func main() {
	seed := int64(116 + len(os.Args))
	var data [2063]int64
	for j := range data {
		data[j] = (seed + int64(j)) * 13
	}
	var total int64
	t := time.Now()
	for j := 0; j < 100000; j++ {
		seed = (seed*1664525 + 1013904223) & 2147483647
		data[seed&2047] = seed
		n := 2048 + ((seed >> 16) & 15)
		var x int64
		for _, v := range data[:n] {
			x += v
		}
		total += x
	}
	elapsed := time.Since(t).Nanoseconds()
	fmt.Println(total, elapsed)
}
