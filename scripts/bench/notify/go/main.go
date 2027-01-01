// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

func pause()

const parked uint32 = 1 << 31

func publish(fd int, p *uint32, k uint32) {
	for !atomic.CompareAndSwapUint32(p, k-1, k) {
		seen := atomic.LoadUint32(p)
		if seen == k-1 {
			continue
		}
		if seen != (k-1)|parked {
			panic("stale")
		}
		if atomic.CompareAndSwapUint32(p, seen, k) {
			for {
				n, e := syscall.Write(fd, []byte{1, 0, 0, 0, 0, 0, 0, 0})
				if e == syscall.EINTR {
					continue
				}
				if n != 8 && e != syscall.EAGAIN {
					panic("write")
				}
				return
			}
		}
	}
}

func wait(f *os.File, p *uint32, k uint32, deadline time.Time, spins int) {
	prev := k - 1
	for {
		seen := atomic.LoadUint32(p)
		if seen == k {
			return
		}
		if seen != prev {
			panic("stale")
		}
		if spins%64 == 0 && time.Until(deadline) <= 0 {
			panic("timeout")
		}
		if spins > 0 {
			spins--
			pause()
			continue
		}
		if atomic.CompareAndSwapUint32(p, prev, prev|parked) {
			var buf [8]byte
			for {
				n, e := f.Read(buf[:])
				if e != nil || n != 8 {
					if atomic.CompareAndSwapUint32(p, prev|parked, prev) {
						panic("read")
					}
					break
				}
				if atomic.LoadUint32(p) != prev|parked {
					break
				}
				if time.Until(deadline) <= 0 && atomic.CompareAndSwapUint32(p, prev|parked, prev) {
					panic("timeout")
				}
			}
		}
	}
}

func arg(i int) int {
	n, e := strconv.Atoi(os.Args[i])
	if e != nil || n < 0 {
		panic("arg")
	}
	return n
}

func main() {
	side, mem, rx, tx, tokens, spins := arg(1), arg(2), arg(3), arg(4), arg(5), arg(6)
	if tokens < 1 || tokens > 10000 {
		panic("tokens")
	}
	b, e := syscall.Mmap(mem, 0, 4096+tokens*189*8, 3, syscall.MAP_SHARED)
	if e != nil || syscall.Close(mem) != nil {
		panic("mmap")
	}
	data := unsafe.Slice((*int64)(unsafe.Pointer(&b[0])), len(b)/8)
	req, rep := (*uint32)(unsafe.Pointer(&b[0])), (*uint32)(unsafe.Pointer(&b[8]))
	f := os.NewFile(uintptr(rx), "receive")
	fmt.Println("ready")
	if side == 0 {
		var gate string
		if _, e := fmt.Scanln(&gate); e != nil || gate != "go" {
			panic("gate")
		}
	}
	deadline := time.Now().Add(30 * time.Second)
	if e := f.SetReadDeadline(deadline); e != nil {
		panic(e)
	}
	if side == 1 {
		for k := 1; k <= tokens*188; k++ {
			wait(f, req, uint32(k), deadline, spins)
			if data[2] != int64(k) {
				panic("request")
			}
			data[3] = data[2] * 7
			publish(tx, rep, uint32(k))
		}
	} else {
		times, trips := data[512:512+tokens], data[512+tokens:]
		k := 0
		for i := range times {
			start := time.Now()
			for j := 0; j < 188; j++ {
				k++
				stamp := time.Now()
				data[2] = int64(k)
				publish(tx, req, uint32(k))
				wait(f, rep, uint32(k), deadline, spins)
				if data[3] != int64(k*7) {
					panic("reply")
				}
				trips[k-1] = time.Since(stamp).Nanoseconds()
			}
			times[i] = time.Since(start).Nanoseconds()
		}
	}
	if syscall.Munmap(b) != nil || f.Close() != nil || syscall.Close(tx) != nil {
		panic("close")
	}
}
