// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bufio"
	"bytes"
	"fmt"
	"io"
	"net"
	"os"
	"sync"
	"syscall"
	"time"
)

const (
	pairs    = 64
	batches  = 32
	requests = 131 * batches
	width    = 64
	entries  = pairs * batches
	slots    = 75 * 1024
)

var (
	state   [pairs][]byte
	journal [entries][]byte
	queue   = make(chan []byte, pairs)
	ack     [pairs]chan byte
	done    sync.WaitGroup
	sums    [pairs]int
	times   [pairs][batches]int64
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

func read(c net.Conn) []byte {
	buf := make([]byte, width)
	if _, err := io.ReadFull(c, buf); err != nil {
		panic(err)
	}
	return buf
}

func send(c net.Conn, buf []byte) {
	if n, err := c.Write(buf); err != nil || n != len(buf) {
		panic("short write")
	}
}

func writer() {
	for i := range journal {
		item := <-queue
		journal[i] = item
		ack[item[2]] <- item[0]
	}
	done.Done()
}

func server(c net.Conn, id int) {
	for i := 0; i < requests; i++ {
		s := read(c)
		n := int(s[0]) + 256*int(s[1])
		k := n%75*1024 + n/75
		switch {
		case s[3] == 130:
			queue <- s
			if <-ack[id] != s[0] {
				panic("ack")
			}
		case s[3] < 80:
			state[id][k] = s[width-1]
		case n < 75:
			s[width-1] = 0
		default:
			s[width-1] = state[id][k-1]
		}
		send(c, s)
	}
	if err := c.Close(); err != nil {
		panic(err)
	}
	done.Done()
}

func client(c net.Conn, id int) {
	msg := make([]byte, width)
	for i := range msg {
		msg[i] = byte(id*7 + i + 1)
	}
	msg[2] = byte(id)
	sum, count := 0, 0
	var start time.Time
	for n := 0; n < requests; n++ {
		k := (n + id) % 131
		msg[0], msg[1], msg[3], msg[width-1] = byte(n), byte(n>>8), byte(k), byte(n+3*id)
		if k == 130 {
			start = time.Now()
		}
		send(c, msg)
		reply := read(c)
		if k == 130 {
			times[id][count] = time.Since(start).Nanoseconds()
			count++
		}
		if k >= 80 && k < 130 {
			msg[width-1] = 0
			if n >= 75 {
				msg[width-1] = byte(n - 75 + 3*id)
			}
		}
		if !bytes.Equal(msg, reply) {
			panic("bad reply")
		}
		sum += int(reply[width-1])
	}
	if count != batches {
		panic("deposit count")
	}
	sums[id] = sum
	if err := c.Close(); err != nil {
		panic(err)
	}
	done.Done()
}

func main() {
	for i := range state {
		ack[i] = make(chan byte, 1)
		state[i] = make([]byte, slots)
	}
	done.Add(pairs*2 + 1)
	go writer()
	for i := 0; i < pairs; i++ {
		a, b := pair()
		go server(a, i)
		go client(b, i)
	}
	done.Wait()
	total := 0
	for _, s := range sums {
		total += s
	}
	for _, item := range journal {
		for _, b := range item {
			total += int(b)
		}
	}
	out := bufio.NewWriter(os.Stdout)
	fmt.Fprintln(out, total)
	for _, row := range times {
		for _, ns := range row {
			fmt.Fprintln(out, ns)
		}
	}
	if err := out.Flush(); err != nil {
		panic(err)
	}
}
