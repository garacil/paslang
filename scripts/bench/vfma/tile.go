// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"math"
	"os"
	"strconv"
	"time"
)

//go:noinline
func kernel(x [][8]float32, w [][6]float32) float32 {
	var a, b, c, d, e, f vector
	for i := range x {
		v := load(&x[i])
		weight := &w[i]
		a = step(v, weight[0], a)
		b = step(v, weight[1], b)
		c = step(v, weight[2], c)
		d = step(v, weight[3], d)
		e = step(v, weight[4], e)
		f = step(v, weight[5], f)
	}
	return sum(a) + sum(b) + sum(c) + sum(d) + sum(e) + sum(f)
}

func main() {
	k, _ := strconv.Atoi(os.Args[1])
	rounds, _ := strconv.Atoi(os.Args[2])
	if k < 1 || k > 2304 || rounds < 1 || rounds > 65536 {
		panic("size")
	}
	input := make([][8]float32, k+15)
	weight := make([][6]float32, k+15)
	output := make([]float32, rounds)
	for i := range input {
		for j := range input[i] {
			input[i][j] = float32((i*13+j*47)%251-125) / 127
		}
		for j := range weight[i] {
			weight[i][j] = float32((i*31+j*53)%239-119) / 113
		}
	}
	start := time.Now()
	for i := range output {
		t := i & 15
		output[i] = kernel(input[t:t+k], weight[t:t+k])
	}
	elapsed := time.Since(start)
	var hash uint32
	for _, v := range output {
		hash = (hash*31 + math.Float32bits(v)) & 0x7fffffff
	}
	fmt.Println(hash, elapsed.Nanoseconds())
}
