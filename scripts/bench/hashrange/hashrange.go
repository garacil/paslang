// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"hash/crc32"
	"time"
)

const chunk, slots, blocks = 4096, 32768, 870000

func main() {
	table := crc32.MakeTable(crc32.Castagnoli)
	buf := make([]byte, slots*chunk)
	for j := range buf {
		buf[j] = byte((j*31 + (j >> 12)) | 1)
	}
	total := uint64(crc32.Checksum(buf[:chunk], table))
	start := time.Now()
	for i := 0; i < blocks; i++ {
		off := (i & (slots - 1)) * chunk
		total += uint64(crc32.Checksum(buf[off:off+chunk], table))
	}
	fmt.Println(time.Since(start).Nanoseconds(), total)
}
