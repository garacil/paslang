// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
//go:build linux && amd64

package main

import (
	"fmt"
	"os"
	"strconv"
	"syscall"
	"time"
	"unsafe"
)

func check(e error) {
	if e != nil {
		panic(e)
	}
}

func arg(k int) int {
	n, e := strconv.Atoi(os.Args[k])
	check(e)
	if n < 1 {
		panic("argument")
	}
	return n
}

func create(size int) int {
	// Linux amd64 memfd_create, CLOEXEC | ALLOW_SEALING | NOEXEC_SEAL.
	name := [...]byte{'p', 'a', 's', 'l', 'a', 'n', 'g', 0}
	fd, _, e := syscall.Syscall(319, uintptr(unsafe.Pointer(&name[0])), 11, 0)
	if e != 0 {
		panic(e)
	}
	check(syscall.Ftruncate(int(fd), int64(size)))
	// F_ADD_SEALS, SEAL | SHRINK | GROW.
	if _, _, e = syscall.Syscall(syscall.SYS_FCNTL, fd, 1033, 7); e != 0 {
		panic(e)
	}
	return int(fd)
}

func view(fd, size, flags int) []byte {
	var st syscall.Stat_t
	check(syscall.Fstat(fd, &st))
	if st.Mode&syscall.S_IFMT != syscall.S_IFREG || st.Size != int64(size) {
		panic("file")
	}
	b, e := syscall.Mmap(fd, 0, size, syscall.PROT_READ|syscall.PROT_WRITE, flags)
	check(e)
	return b
}

func send(src, dst []int64, v int64) int64 {
	for j := range src {
		src[j] = v
	}
	var sum int64
	for _, x := range dst {
		sum += x
	}
	return sum
}

func cycle(size, n int) int64 {
	var total int64
	for i := 1; i <= n; i++ {
		fd := create(size)
		a, b := view(fd, size, syscall.MAP_SHARED|syscall.MAP_POPULATE), view(fd, size, syscall.MAP_SHARED)
		check(syscall.Close(fd))
		if &a[0] == &b[0] {
			panic("mapping")
		}
		p := unsafe.Slice((*int64)(unsafe.Pointer(&a[0])), size/8)
		q := unsafe.Slice((*int64)(unsafe.Pointer(&b[0])), size/8)
		total += send(p, q, int64(i))
		total += send(q, p, int64(i+1))
		check(syscall.Munmap(b))
		check(syscall.Munmap(a))
	}
	return total
}

func main() {
	size, n := arg(1), arg(2)
	if size%8 != 0 || size > 1048576 || n > 1000000 {
		panic("size")
	}
	start := time.Now()
	total := cycle(size, n)
	elapsed := time.Since(start)
	fmt.Println(total, elapsed.Nanoseconds())
}
