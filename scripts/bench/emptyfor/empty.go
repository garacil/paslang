// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// A for loop whose body folds to nothing: a line "if debug" under a
// false constant, 2,000,000,001 times, the limit read at run time. The
// time is that of the statement; the counter is printed, so the loop's
// result is used.
package main

import (
	"fmt"
	"os"
	"time"
)

const debug = false

func main() {
	n := int64(2000000000 + len(os.Args) - 1)
	t0 := time.Now()
	var i int64
	for i = 0; i <= n; i++ {
		if debug {
			fmt.Println(i)
		}
	}
	fmt.Println("counter", i-1, "ns", time.Since(t0).Nanoseconds())
}
