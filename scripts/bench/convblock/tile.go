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
func kernel(x [][2][8]float32, w [][4]float32, dst *[8][8]float32) {
	var a, b, c, d, e, f, g, h vector
	for i := range x {
		lo, hi := load(&x[i][0]), load(&x[i][1])
		weight := &w[i]
		a = step(lo, weight[0], a)
		b = step(hi, weight[0], b)
		c = step(lo, weight[1], c)
		d = step(hi, weight[1], d)
		e = step(lo, weight[2], e)
		f = step(hi, weight[2], f)
		g = step(lo, weight[3], g)
		h = step(hi, weight[3], h)
	}
	store(a, &dst[0])
	store(b, &dst[1])
	store(c, &dst[2])
	store(d, &dst[3])
	store(e, &dst[4])
	store(f, &dst[5])
	store(g, &dst[6])
	store(h, &dst[7])
}

func main() {
	k, _ := strconv.Atoi(os.Args[1])
	rounds, _ := strconv.Atoi(os.Args[2])
	if k < 1 || k > 2304 || rounds < 1 || rounds > 65536 {
		panic("size")
	}
	input := make([][2][8]float32, k+15)
	weight := make([][4]float32, k+15)
	output := make([][8][8]float32, rounds)
	for i := range input {
		for j := 0; j < 16; j++ {
			input[i][j/8][j%8] = float32((i*13+j*47)%251-125) / 127
		}
		for j := range weight[i] {
			weight[i][j] = float32((i*31+j*53)%239-119) / 113
		}
	}
	start := time.Now()
	for i := range output {
		t := i & 15
		kernel(input[t:t+k], weight[t:t+k], &output[i])
	}
	elapsed := time.Since(start)
	var hash uint32
	for i := range output {
		for _, v := range output[i] {
			for _, f := range v {
				hash = (hash*31 + math.Float32bits(f)) & 0x7fffffff
			}
		}
	}
	fmt.Println(hash, elapsed.Nanoseconds())
}
