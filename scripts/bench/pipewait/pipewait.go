// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"fmt"
	"io"
	"os"
	"sync"
	"time"
)

const readers = 64

func exchange() (int, int64) {
	start := time.Now()
	ready := make(chan int, readers)
	var joined sync.WaitGroup
	var writers [readers]*os.File
	var values [readers]int
	joined.Add(readers)
	for i := range writers {
		r, w, err := os.Pipe()
		if err != nil {
			panic(err)
		}
		writers[i] = w
		go func(i int, r *os.File) {
			var buf [8]byte
			ready <- i
			if n, err := r.Read(buf[:]); err != nil || n != 1 || int(buf[0]) != i+1 {
				panic("pipe data")
			}
			values[i] = int(buf[0])
			if n, err := r.Read(buf[:]); n != 0 || err != io.EOF {
				panic("pipe EOF")
			}
			if err := r.Close(); err != nil {
				panic(err)
			}
			joined.Done()
		}(i, r)
	}
	for range writers {
		<-ready
	}
	for i, w := range writers {
		if n, err := w.Write([]byte{byte(i + 1)}); err != nil || n != 1 {
			panic("pipe write")
		}
		if err := w.Close(); err != nil {
			panic(err)
		}
	}
	joined.Wait()
	sum := 0
	for _, v := range values {
		sum += v
	}
	elapsed := time.Since(start)
	if sum != 2080 {
		panic("checksum")
	}
	return sum, elapsed.Nanoseconds()
}

func main() {
	_, first := exchange()
	sum, second := exchange()
	fmt.Println(sum, first, second)
}
