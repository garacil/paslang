// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"fmt"
	"os"
	"strings"
	"unsafe"
)

const (
	fresh = iota
	alias
	reuse
)

var sizes = [...]int{4095, 4096, 8191, 8192, 16387, 65539, 17, 197}

func run(mode, batches int, short bool) int {
	var templates [104]string
	var rows [64]string
	var buffers [64][]byte
	for i := range templates {
		n := sizes[i%8]
		if short {
			n = 69
		}
		templates[i] = strings.Repeat(string(byte(65+i%26)), n)
	}
	templateIndex, sum := 0, 0
	for j := 0; j < batches; j++ {
		for i := range rows {
			src := templates[templateIndex]
			switch mode {
			case fresh:
				rows[i] = strings.Clone(src)
			case alias:
				rows[i] = src
			case reuse:
				if len(buffers[i]) != len(src) {
					buffers[i] = make([]byte, len(src))
				}
				// Drop the previous view before reusing this private byte buffer.
				rows[i] = ""
				copy(buffers[i], src)
				rows[i] = unsafe.String(unsafe.SliceData(buffers[i]), len(src))
			}
			templateIndex++
			if templateIndex == len(templates) {
				templateIndex = 0
			}
		}
		for _, row := range rows {
			n := len(row)
			score := 257*n + int(row[0])*17 + int(row[n/2])*7 + int(row[n-1])
			sum = (sum*31 + score) & 0x7fffffff
		}
	}
	return sum
}

func main() {
	mode, batches := fresh, 4
	if os.Args[1] == "alias" {
		mode = alias
	} else if os.Args[1] == "reuse" {
		mode = reuse
	}
	if os.Args[2] == "64" {
		batches = 64
	}
	fmt.Println(batches*64, run(mode, batches, os.Args[3] == "short"))
}
