// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "fmt"

func main() {
	var n, total int64 = 317, 0
	for i := 0; i < 50000000; i++ {
		n = (n%75)*1024 + n/75
		total += n
	}
	fmt.Println(n, total)
}
