// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The twin of echo.paslang (its comment says what it does).
package main

import (
	"fmt"
	"io"
	"net"
	"os"
	"sync"
	"syscall"
)

const (
	pairs    = 64
	messages = 2000
	msgLen   = 64
)

func pair() (net.Conn, net.Conn) {
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_STREAM, 0)
	if err != nil {
		panic(err)
	}
	// FileConn takes a copy of the descriptor: the file is closed after,
	// or the other end would never see this one closed.
	fa, fb := os.NewFile(uintptr(fds[0]), "a"), os.NewFile(uintptr(fds[1]), "b")
	a, err := net.FileConn(fa)
	if err != nil {
		panic(err)
	}
	b, err := net.FileConn(fb)
	if err != nil {
		panic(err)
	}
	fa.Close()
	fb.Close()
	return a, b
}

func server(c net.Conn) {
	for {
		buf := make([]byte, msgLen)
		n, err := c.Read(buf)
		if n > 0 {
			if _, err := c.Write(buf[:n]); err != nil {
				panic(err)
			}
		}
		if err != nil {
			break
		}
	}
	c.Close()
}

func client(c net.Conn, id int, sums []int, finished *sync.WaitGroup) {
	msg := make([]byte, msgLen)
	for i := range msg {
		msg[i] = byte(id*7 + i + 1)
	}
	sum := 0
	for n := 0; n < messages; n++ {
		msg[0] = byte(n)
		msg[msgLen-1] = byte(n >> 8)
		if _, err := c.Write(msg); err != nil {
			panic(err)
		}
		reply := make([]byte, msgLen)
		if _, err := io.ReadFull(c, reply); err != nil {
			panic(err)
		}
		sum += int(reply[0]) + int(reply[msgLen-1])
	}
	c.Close()
	sums[id] = sum
	finished.Done()
}

func main() {
	var finished sync.WaitGroup
	sums := make([]int, pairs)
	finished.Add(pairs)
	for i := 0; i < pairs; i++ {
		a, b := pair()
		go server(a)
		go client(b, i, sums, &finished)
	}
	finished.Wait()
	total := 0
	for _, sum := range sums {
		total += sum
	}
	fmt.Println(total)
}
