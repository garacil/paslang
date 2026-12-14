// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"math"
	"math/bits"
	"os"
)

const count = 4096
const passes = 8192

var edges = [...]int64{
	-9223372036854775807 - 1, 9223372036854775807,
	-9007199254740995, -9007199254740994, -9007199254740993,
	-9007199254740992, -9007199254740991, 9007199254740991,
	9007199254740992, 9007199254740993, 9007199254740994, 9007199254740995,
}

func sweep(data *[count]int64, initial float64) float64 {
	sum := initial
	for _, x := range data {
		sum += float64(x)
	}
	return sum
}

func main() {
	var data [count]int64
	seed := int64(4294967291 + len(os.Args) - 1)
	for i := range data {
		data[i] = (int64(i) - count/2) * seed
	}
	var fingerprint uint64
	for i, x := range edges {
		data[i] = x
		fingerprint = bits.RotateLeft64(fingerprint, 7) ^ math.Float64bits(float64(data[i]))
	}
	var sum float64
	for range passes {
		sum = sweep(&data, sum)
	}
	fmt.Println(int64(fingerprint))
	fmt.Println(int64(math.Float64bits(sum)))
}
