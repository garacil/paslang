// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

// #cgo LDFLAGS: -lsqlite3
// #include <stdlib.h>
// #include <sqlite3.h>
import "C"

import (
	"fmt"
	"os"
	"time"
	"unsafe"
)

//go:noinline
func work(db *C.sqlite3, rounds int) int64 {
	var sum int64
	for i := 0; i < rounds; i++ {
		sum += int64(C.sqlite3_get_autocommit(db))
	}
	return sum
}

func main() {
	rounds := 1000000
	if len(os.Args) > 1 {
		rounds = 1
	}
	name := C.CString(":memory:")
	defer C.free(unsafe.Pointer(name))
	var db *C.sqlite3
	if C.sqlite3_open(name, &db) != 0 {
		os.Exit(1)
	}
	start := time.Now()
	sum := work(db, rounds)
	elapsed := time.Since(start).Nanoseconds()
	if C.sqlite3_close(db) != 0 {
		os.Exit(2)
	}
	if sum != int64(rounds) {
		os.Exit(3)
	}
	fmt.Println(sum, elapsed)
}
