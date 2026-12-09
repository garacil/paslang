// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Time two successive socketpair echoes, as in first.paslang.
package main

import (
	"bytes"
	"fmt"
	"io"
	"net"
	"os"
	"sync"
	"syscall"
	"time"
)

const msgLen = 64

func pair() (net.Conn, net.Conn) {
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_STREAM, 0)
	if err != nil {
		panic(err)
	}
	conn := func(fd int) net.Conn {
		f := os.NewFile(uintptr(fd), "socketpair")
		c, err := net.FileConn(f)
		f.Close()
		if err != nil {
			panic(err)
		}
		return c
	}
	return conn(fds[0]), conn(fds[1])
}

func readAll(c net.Conn) []byte {
	buf := make([]byte, msgLen)
	if _, err := io.ReadFull(c, buf); err != nil {
		panic(err)
	}
	return buf
}

func sendAll(c net.Conn, buf []byte) {
	if _, err := c.Write(buf); err != nil {
		panic(err)
	}
}

func exchange() (int64, int) {
	var finished sync.WaitGroup
	var replyNs int64
	var sum int
	finished.Add(2)
	start := time.Now()
	a, b := pair()
	go func() {
		sendAll(a, readAll(a))
		a.Close()
		finished.Done()
	}()
	go func() {
		msg := make([]byte, msgLen)
		for i := range msg {
			msg[i] = byte(i + 1)
		}
		sendAll(b, msg)
		reply := readAll(b)
		if !bytes.Equal(reply, msg) {
			panic("echo mismatch")
		}
		replyNs = time.Since(start).Nanoseconds()
		sum = int(reply[0]) + int(reply[msgLen-1])
		b.Close()
		finished.Done()
	}()
	finished.Wait()
	return replyNs, sum
}

func main() {
	first, a := exchange()
	second, b := exchange()
	fmt.Println(first, second)
	fmt.Println(a + b)
}
