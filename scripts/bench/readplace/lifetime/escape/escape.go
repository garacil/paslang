// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"fmt"
	"os"
	"strings"
	"unsafe"
)

var saved *byte

func run(keepAll bool) int {
	const width, batches = 64, 64
	sizes := [...]int{4095, 4096, 8191, 8192, 16387, 65539, 17, 197}
	var templates [104]string
	var rows [width]string
	count := width
	if keepAll {
		count *= batches
	}
	retained := make([]string, count)
	for i := range templates {
		templates[i] = strings.Repeat(string(byte(65+i%26)), sizes[i%8])
	}
	current, sum := 0, 0
	for batch := 0; batch < batches; batch++ {
		for i := range rows {
			rows[i] = strings.Clone(templates[current])
			current = (current + 1) % len(templates)
		}
		for i, row := range rows {
			retained[(batch*width+i)%count] = row
			n := len(row)
			if batch == 0 && i == 0 {
				saved = (*byte)(unsafe.Add(unsafe.Pointer(unsafe.StringData(row)), n/2))
			}
			score := 257*n + int(row[0])*17 + int(row[n/2])*7 + int(row[n-1])
			sum = (sum*31 + score) & 0x7fffffff
		}
	}
	for i := 0; i < width*batches; i++ {
		row := retained[i%count]
		sum = (sum*31 + len(row) + int(row[0])) & 0x7fffffff
	}
	if *saved != 'A' {
		panic("previous byte changed")
	}
	return (sum*31 + int(*saved)) & 0x7fffffff
}

func main() {
	fmt.Println(4096, run(len(os.Args) > 1 && os.Args[1] == "all"))
}
