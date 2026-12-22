// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
)

func main() {
	first := os.Getpid()
	if first <= 0 {
		panic("pid")
	}
	for i := 0; i < 100000; i++ {
		if os.Getpid() != first {
			panic("pid")
		}
	}
	fmt.Println(100000)
}
