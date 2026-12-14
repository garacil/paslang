// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// The loop of carry.paslang.
package main

import (
	"fmt"
	"os"
	"time"
)

func main() {
	n := int64(2000000000 + len(os.Args) - 1)
	x := int64(1)
	t0 := time.Now()
	for i := int64(0); i <= n; i++ {
		x = x + (i & x)
	}
	fmt.Println("x", x, "ns", time.Since(t0).Nanoseconds())
}
