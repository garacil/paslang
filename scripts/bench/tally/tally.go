// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// A for loop counted in a variable of the package: 2,000,000,001 passes
// that fold the counter into one variable, the limit read at run time.
// The time is that of the statement; the counter and the fold are
// printed.
package main

import (
	"fmt"
	"os"
	"time"
)

var tally int64

func main() {
	n := int64(2000000000 + len(os.Args) - 1)
	var x int64
	t0 := time.Now()
	for tally = 0; tally <= n; tally++ {
		x ^= tally
	}
	fmt.Println("counter", tally-1, "x", x, "ns", time.Since(t0).Nanoseconds())
}
