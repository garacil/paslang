// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"sync"
)

const copies = 512

func work(id, size, count int, filled *sync.WaitGroup, replies chan<- int) {
	source := strings.Repeat(string(byte(65+id)), size)
	rows := make([]string, count)
	for i := range rows {
		rows[i] = strings.Clone(source)
	}
	filled.Done()
	filled.Wait()
	sum := 0
	for _, s := range rows {
		sum += len(s) + int(s[0]) + int(s[size/2]) + int(s[size-1])
	}
	replies <- sum
}

func main() {
	if len(os.Args) != 3 {
		os.Exit(2)
	}
	size, e := strconv.Atoi(os.Args[1])
	workers, w := strconv.Atoi(os.Args[2])
	if e != nil || w != nil || size < 1 || size > 1<<20 || workers < 1 || workers > 16 || copies%workers != 0 {
		os.Exit(2)
	}
	var filled sync.WaitGroup
	filled.Add(workers)
	replies := make(chan int, workers)
	for i := 0; i < workers; i++ {
		go work(i, size, copies/workers, &filled, replies)
	}
	sum := 0
	for i := 0; i < workers; i++ {
		sum += <-replies
	}
	fmt.Println(sum)
}
