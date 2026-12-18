// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"syscall"
	"time"
	"unsafe"
)

const page = 4096
const size = 64 << 20

func main() {
	mode := os.Args[1]
	var setup, elapsed time.Duration
	total := 0
	if mode == "read" || mode == "direct" {
		flags, reads := syscall.O_RDONLY, 131072
		if mode == "direct" {
			flags |= syscall.O_DIRECT
			reads = 4096
		}
		fd, err := syscall.Open(os.Args[2], flags, 0)
		if err != nil {
			panic(err)
		}
		storage := make([]byte, 2*page)
		off := -uintptr(unsafe.Pointer(&storage[0])) & (page - 1)
		buf := storage[off : off+page]
		start := time.Now()
		for i := 0; i < reads; i++ {
			if n, err := syscall.Pread(fd, buf, int64((i&255)*page)); n != page || err != nil {
				panic("pread")
			}
			total += int(buf[i&4095])
		}
		elapsed = time.Since(start)
		if err := syscall.Close(fd); err != nil {
			panic(err)
		}
	} else {
		buf, err := syscall.Mmap(-1, 0, size, syscall.PROT_READ|syscall.PROT_WRITE, syscall.MAP_PRIVATE|syscall.MAP_ANON)
		if err != nil {
			panic(err)
		}
		if mode == "prefault" {
			start := time.Now()
			const step = 16 << 20
			for i := 0; i < size; i += step {
				if err := syscall.Madvise(buf[i:i+step], 23); err != nil {
					panic(err)
				}
			}
			setup = time.Since(start)
		}
		start := time.Now()
		for i := 0; i < size/page; i++ {
			buf[i*page] = byte(i + 1)
		}
		elapsed = time.Since(start)
		for i := 0; i < size/page; i++ {
			total += int(buf[i*page])
		}
		if err := syscall.Munmap(buf); err != nil {
			panic(err)
		}
	}
	fmt.Println(total, setup.Nanoseconds(), elapsed.Nanoseconds())
}
