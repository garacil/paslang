// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "os"

func main() {
	if _, err := os.Stdout.WriteString(os.Args[1]); err != nil {
		panic(err)
	}
}
