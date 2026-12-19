// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"os"
	"strconv"
	"sync"
	"time"
)

// Each word gets three high bits from its predecessor, with wrap at zero.
func turn(src []byte) []byte {
	dst := make([]byte, len(src))
	prev := binary.LittleEndian.Uint64(src[len(src)-8:])
	for i := 0; i < len(src); i += 8 {
		word := binary.LittleEndian.Uint64(src[i:])
		binary.LittleEndian.PutUint64(dst[i:], word<<3|prev>>61)
		prev = word
	}
	return dst
}

func main() {
	size, err := strconv.Atoi(os.Args[1])
	if err != nil || size < 1 || size > 192 {
		os.Exit(2)
	}
	src := bytes.Repeat([]byte{'a'}, size<<20)
	var dst [2][]byte
	var wg sync.WaitGroup
	start := time.Now()
	wg.Add(2)
	for i := range dst {
		go func() { dst[i] = turn(src); wg.Done() }()
	}
	wg.Wait()
	elapsed := time.Since(start)
	if !bytes.Equal(dst[0], dst[1]) || !bytes.Equal(dst[0], bytes.Repeat([]byte{11}, len(src))) {
		os.Exit(1)
	}
	fmt.Println(len(src), elapsed.Nanoseconds())
}
