// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"bytes"
	"io"
	"os"
)

func fill(f *os.File, block []byte) int {
	n, err := io.ReadFull(f, block)
	if err != nil && err != io.EOF && err != io.ErrUnexpectedEOF {
		os.Exit(2)
	}
	return n
}

func main() {
	if len(os.Args) != 3 {
		os.Exit(2)
	}
	a, err := os.Open(os.Args[1])
	if err != nil {
		os.Exit(2)
	}
	b, err := os.Open(os.Args[2])
	if err != nil {
		os.Exit(2)
	}
	var left, right [65536]byte
	for {
		n := fill(a, left[:])
		if n != fill(b, right[:]) || !bytes.Equal(left[:n], right[:n]) {
			os.Exit(1)
		}
		if n < len(left) {
			break
		}
	}
	a.Close()
	b.Close()
	if _, err := os.Stdout.WriteString("equal\n"); err != nil {
		os.Exit(2)
	}
}
