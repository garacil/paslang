// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Benchmark input: one little-endian revision 0 catalog of singular messages.
package main

import (
	"bytes"
	"encoding/binary"
	"os"
	"unicode/utf8"
)

type catalog []byte

func (c catalog) word(p int) int { return int(binary.LittleEndian.Uint32(c[p:])) }

func (c catalog) entry(p int) []byte {
	n, off := c.word(p), c.word(p+4)
	return c[off : off+n]
}

func (c catalog) lookup(id []byte) []byte {
	if len(c) < 28 || len(c) > 4<<20 || c.word(0) != 0x950412de || c.word(4) != 0 {
		return id
	}
	count, ids, values, h := c.word(8), c.word(12), c.word(16), c.word(20)
	if count == 0 || ids < 28 || values < 28 || ids+8*count > len(c) || values+8*count > len(c) ||
		(h > 0 && c.word(24)+4*h > len(c)) {
		return id
	}
	total := 0
	var prev []byte
	for k := 0; k < 2*count; k++ {
		p := ids + k*8
		if k >= count {
			p = values + (k-count)*8
		}
		n, off := c.word(p), c.word(p+4)
		total += n
		if total > len(c)*2 || off+n >= len(c) || c[off+n] != 0 {
			return id
		}
		text := c[off : off+n]
		if bytes.IndexByte(text, 0) >= 0 || !utf8.Valid(text) {
			return id
		}
		if k < count {
			if k > 0 && bytes.Compare(prev, text) >= 0 {
				return id
			}
			prev = text
		}
	}
	lo, hi := 0, count
	for lo < hi {
		mid := (lo + hi) / 2
		cmp := bytes.Compare(c.entry(ids+8*mid), id)
		if cmp == 0 {
			if value := c.entry(values + 8*mid); len(value) > 0 {
				return value
			}
			break
		}
		if cmp < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return id
}

func main() {
	path := os.Getenv("PASLANG_LOCALEDIR") + "/" + os.Getenv("LC_ALL") + "/LC_MESSAGES/paslang.mo"
	data, err := os.ReadFile(path)
	if err != nil {
		panic(err)
	}
	out := catalog(data).lookup([]byte(os.Args[1]))
	if _, err = os.Stdout.Write(append(out, '\n')); err != nil {
		panic(err)
	}
}
