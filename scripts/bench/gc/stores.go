// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as stores.paslang and stores.rs.
package main

import (
	"encoding/binary"
	"fmt"
	"os"
)

const size = 65536

func main() {
	mode := ""
	if len(os.Args) > 1 {
		mode = os.Args[1]
	}
	buf := make([]byte, size)
	x := uint64(88172645463325252)
	if mode == "word" {
		for r := 0; r < 20000; r++ {
			for i := 0; i < size; i += 8 {
				x ^= x << 13
				x ^= x >> 7
				x ^= x << 17
				binary.LittleEndian.PutUint64(buf[i:], x)
			}
		}
	} else {
		for r := 0; r < 4000; r++ {
			for i := 0; i < size; i++ {
				x ^= x << 13
				x ^= x >> 7
				x ^= x << 17
				buf[i] = byte(x)
			}
		}
	}
	sum := uint64(0)
	for i := 0; i < size; i += 8 {
		sum ^= binary.LittleEndian.Uint64(buf[i:])
	}
	fmt.Println(int64(sum))
}
