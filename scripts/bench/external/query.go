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
func work(db *C.sqlite3, sql *C.char, rounds int) int64 {
	var sum int64
	var stmt *C.sqlite3_stmt
	for i := 0; i < rounds; i++ {
		if C.sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != 0 {
			os.Exit(2)
		}
		if C.sqlite3_bind_int(stmt, 1, C.int(i)) != 0 {
			os.Exit(3)
		}
		if C.sqlite3_step(stmt) != 100 {
			os.Exit(4)
		}
		sum += int64(C.sqlite3_column_int64(stmt, 0))
		if C.sqlite3_step(stmt) != 101 {
			os.Exit(5)
		}
		if C.sqlite3_finalize(stmt) != 0 {
			os.Exit(6)
		}
	}
	return sum
}

func main() {
	rounds := 256
	if len(os.Args) > 1 {
		rounds = 1
	}
	name := C.CString(":memory:")
	defer C.free(unsafe.Pointer(name))
	var db *C.sqlite3
	if C.sqlite3_open(name, &db) != 0 {
		os.Exit(1)
	}
	sql := C.CString("WITH RECURSIVE t(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM t WHERE n<2048) SELECT sum(n)+?1 FROM t")
	defer C.free(unsafe.Pointer(sql))
	start := time.Now()
	sum := work(db, sql, rounds)
	elapsed := time.Since(start).Nanoseconds()
	if C.sqlite3_close(db) != 0 {
		os.Exit(7)
	}
	n := int64(rounds)
	if sum != n*2098176+n*(n-1)/2 {
		os.Exit(8)
	}
	fmt.Println(sum, elapsed)
}
