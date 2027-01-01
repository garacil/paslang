// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bytes"
	"fmt"
	"io"
	"net"
	"os"
	"sync"
	"syscall"
)

const (
	conns  = 4800
	rounds = 2
	width  = 64
)

func pair() (net.Conn, net.Conn) {
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_STREAM, 0)
	if err != nil {
		panic(err)
	}
	var c [2]net.Conn
	for i, fd := range fds {
		// FileConn takes a copy of the descriptor.
		f := os.NewFile(uintptr(fd), "pair")
		if c[i], err = net.FileConn(f); err != nil {
			panic(err)
		}
		f.Close()
	}
	return c[0], c[1]
}

// Two bytes of length and the body.
func readFrame(c net.Conn) []byte {
	head := make([]byte, 2)
	if _, err := io.ReadFull(c, head); err == io.EOF {
		return nil
	} else if err != nil {
		panic(err)
	}
	n := int(head[0])<<8 | int(head[1])
	if n > width {
		panic("frame size")
	}
	data := make([]byte, n)
	if _, err := io.ReadFull(c, data); err != nil {
		panic(err)
	}
	return data
}

func writeFrame(c net.Conn, data []byte) {
	frame := make([]byte, 0, len(data)+2)
	frame = append(frame, byte(len(data)>>8), byte(len(data)))
	frame = append(frame, data...)
	if _, err := c.Write(frame); err != nil {
		panic(err)
	}
}

// Answers each frame with its first byte inverted and, in the second,
// how many frames of its class the connection has seen.
func server(c net.Conn, done *sync.WaitGroup) {
	var seen [24]int
	for data := readFrame(c); data != nil; data = readFrame(c) {
		data[0] ^= 255
		seen[data[2]/2%24]++
		data[1] = byte(seen[data[2]/2%24])
		writeFrame(c, data)
	}
	c.Close()
	done.Done()
}

func main() {
	var done sync.WaitGroup
	peers := make([]net.Conn, conns)
	done.Add(conns)
	for i := range peers {
		a, b := pair()
		peers[i] = b
		go server(a, &done)
	}
	msg := make([]byte, width)
	total := 0
	for r := 1; r <= rounds; r++ {
		for i, c := range peers {
			for k := range msg {
				msg[k] = byte(i*7 + r + k + 1)
			}
			writeFrame(c, msg)
			reply := readFrame(c)
			reply[0] ^= 255
			msg[1] = 1
			if r == 2 && ((i*7+4)&255)/2%24 == ((i*7+5)&255)/2%24 {
				msg[1] = 2
			}
			if !bytes.Equal(reply, msg) {
				panic("bad reply")
			}
			for _, b := range reply {
				total += int(b)
			}
		}
	}
	for _, c := range peers {
		c.Close()
	}
	done.Wait()
	fmt.Println(total)
}
