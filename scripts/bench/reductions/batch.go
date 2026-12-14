// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
package main

import (
	"fmt"
	"os"
	"time"
)

func fold(a, b, x int64) int64 {
	for i := a; i <= b; i++ {
		x ^= i
	}
	return x
}
func main() {
	seed := int64(116 + len(os.Args))
	x, count := int64(1), int64(0)
	t := time.Now()
	for j := 0; j < 20000; j++ {
		seed = (seed*1664525 + 1013904223) & 2147483647
		a := (seed & 65535) - 32768
		b := a + (seed >> 16) + 32768
		count += b - a + 1
		x = fold(a, b, x)
	}
	elapsed := time.Since(t).Nanoseconds()
	fmt.Println(x, count, elapsed)
}
