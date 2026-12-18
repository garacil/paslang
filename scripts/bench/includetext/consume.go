// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	_ "embed"
	"fmt"
	"time"
)

//go:embed payload.txt
var text string

func main() {
	start := time.Now()
	h := uint64(0xcbf29ce484222325)
	for pass := 0; pass < 256; pass++ {
		for i := 0; i < len(text); i++ {
			h = (h ^ uint64(text[i])) * 1099511628211
		}
	}
	ns := time.Since(start)
	fmt.Println(len(text), h, ns.Nanoseconds())
}
