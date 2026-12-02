// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

package main

import (
	"bufio"
	"fmt"
	"os"
	"runtime"
	"runtime/debug"
)

const perWave, waves, stride = 32768, 12, 64

type cell struct{ words [6]int64 }

var current [perWave]*cell
var keep [waves * perWave / stride]*cell

func buildAndDrop(w int) int64 {
	for j := range current {
		p := new(cell)
		p.words[0] = int64(w*perWave + j)
		p.words[5] = int64(j % 11)
		current[j] = p
	}
	var sum int64
	for j, p := range current {
		sum += p.words[0] + p.words[5]
		if j%stride == 0 {
			keep[(w*perWave+j)/stride] = p
		}
		current[j] = nil
	}
	return sum
}

func main() {
	input := bufio.NewScanner(os.Stdin)
	debug.SetGCPercent(-1)
	runtime.GC()
	fmt.Println(0, 0)
	input.Scan()
	var sum int64
	for w := 0; w < waves; w++ {
		sum += buildAndDrop(w)
		runtime.GC()
		fmt.Println(w+1, sum)
		input.Scan()
	}
	var retained int64
	for _, p := range keep {
		retained += p.words[0] + p.words[5]
	}
	fmt.Println("sum", retained)
}
