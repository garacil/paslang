// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

func arg(k int) int {
	n, err := strconv.Atoi(os.Args[k])
	if err != nil || n < 0 {
		panic("argument")
	}
	return n
}

func now() int64 {
	var ts syscall.Timespec
	if _, _, e := syscall.Syscall(syscall.SYS_CLOCK_GETTIME, 1, uintptr(unsafe.Pointer(&ts)), 0); e != 0 {
		panic(e)
	}
	return ts.Nano()
}

func stream(data []int64, mode, words, n, mask int) int64 {
	var total int64
	slot := 0
	for r := 1; r <= n; r++ {
		for k := 0; k <= mask; k++ {
			if mode < 2 {
				slot = k
			} else {
				slot = (slot*1664525 + 1013904223) & mask
			}
			p := data[slot*words : (slot+1)*words]
			if mode&1 == 0 {
				for _, v := range p {
					total += v
				}
			} else {
				for j := range p {
					p[j] = int64(k + r)
				}
			}
		}
	}
	return total
}

func exchange(data []int64, id, words, n int, times []int64) int64 {
	var sum int64
	p := data[16 : 16+words]
	if id == 0 {
		for i := 1; i <= n; i++ {
			stamp := time.Now()
			for j := range p {
				p[j] = int64(i)
			}
			atomic.StoreInt64(&data[0], int64(i))
			for atomic.LoadInt64(&data[8]) != int64(i) {
			}
			times[i-1] = int64(time.Since(stamp))
		}
	} else {
		for i := 1; i <= n; i++ {
			for atomic.LoadInt64(&data[0]) != int64(i) {
			}
			for _, v := range p {
				sum += v
			}
			atomic.StoreInt64(&data[8], int64(i))
		}
	}
	return sum
}

func counter(data []int64, mode, n int) int64 {
	var total int64
	if mode == 5 {
		for k := 0; k < n; k++ {
			total += atomic.AddInt64(&data[0], 1) - 1
		}
	} else {
		for k := 0; k < n; k++ {
			for {
				old := atomic.LoadInt64(&data[0])
				if atomic.CompareAndSwapInt64(&data[0], old, old+1) {
					total += old
					break
				}
			}
		}
	}
	return total
}

func snapshot(data []int64, id, writers, words, n int) (int64, int64) {
	var total, retries int64
	stride := (words + 8) & (-8)
	data = data[(id%writers)*64*stride:]
	if id < writers {
		for i := 1; i <= n; i++ {
			p := data[(i&63)*stride:][:words+1]
			atomic.StoreInt64(&p[0], int64(2*i-1))
			for j := 1; j <= words; j++ {
				atomic.StoreInt64(&p[j], int64(i))
			}
			atomic.StoreInt64(&p[0], int64(2*i))
		}
	} else {
		for i := 1; i <= n; i++ {
			p := data[(i&63)*stride:][:words+1]
			for {
				first := atomic.LoadInt64(&p[0])
				if first != 0 && first&1 == 0 {
					var sum int64
					for j := 1; j <= words; j++ {
						sum += atomic.LoadInt64(&p[j])
					}
					if first == atomic.LoadInt64(&p[0]) {
						if sum != (first>>1)*int64(words) {
							panic("snapshot")
						}
						total += sum
						break
					}
				}
				retries++
			}
		}
	}
	return total, retries
}

func main() {
	size, mode, id, count, writers, words, n, mask := arg(2), arg(3), arg(4), arg(5), arg(6), arg(7), arg(8), arg(9)
	if !strings.HasPrefix(os.Args[1], "paslang-shm-") || strings.Contains(os.Args[1], "/") {
		panic("file")
	}
	if words != 1 && words != 8 && words != 32 && words != 512 && words != 8192 {
		panic("words")
	}
	if mode > 7 || n < 1 || n > 4194304 || mask > 524287 || id >= count || count > 33 || writers > count || (mode == 7 && writers == 0) || (mode == 4 && count != 2) {
		panic("parameters")
	}
	needed := 1
	switch mode {
	case 0, 1, 2, 3:
		needed = (mask + 1) * words
	case 4:
		needed = 16 + words + n
	case 7:
		needed = writers * 64 * ((words + 8) & (-8))
	}
	if size != 4096+needed*8 {
		panic("size")
	}
	file, e := os.OpenFile("/dev/shm/"+os.Args[1], os.O_RDWR, 0)
	if e != nil {
		panic(e)
	}
	st, e := file.Stat()
	if e != nil || st.Size() != int64(size) {
		panic("size")
	}
	buf, e := syscall.Mmap(int(file.Fd()), 0, size, syscall.PROT_READ|syscall.PROT_WRITE, syscall.MAP_SHARED)
	file.Close()
	if e != nil {
		panic(e)
	}
	base := unsafe.Slice((*int64)(unsafe.Pointer(&buf[0])), size/8)
	data := base[512:]
	var times []int64
	if mode == 4 && id == 0 {
		times = make([]int64, n)
	}
	var sum, retries int64
	var gate string
	fmt.Println("ready")
	fmt.Scanln(&gate)
	if gate != "go" {
		panic("gate")
	}
	atomic.AddInt64(&base[0], 1)
	for atomic.LoadInt64(&base[0]) != int64(count) {
	}
	start := now()
	switch mode {
	case 0, 1, 2, 3:
		sum = stream(data, mode, words, n, mask)
	case 4:
		sum = exchange(data, id, words, n, times)
	case 5, 6:
		sum = counter(data, mode, n)
	case 7:
		sum, retries = snapshot(data, id, writers, words, n)
	}
	end := now()
	if len(times) > 0 {
		copy(data[16+words:], times)
	}
	fmt.Println(start, end, sum, retries)
	fmt.Scanln(&gate)
	if e := syscall.Munmap(buf); e != nil {
		panic(e)
	}
}
