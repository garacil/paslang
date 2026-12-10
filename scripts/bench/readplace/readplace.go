// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"bufio"
	"fmt"
	"io"
	"os"
)

const batch = 64

type request struct {
	text string
}

func score(s string) int {
	n := len(s)
	if n == 0 {
		return 0
	}
	return n*257 + int(s[0])*17 + int(s[n/2])*7 + int(s[n-1])
}

func readLine(r *bufio.Reader) string {
	s, err := r.ReadString('\n')
	if err != nil {
		panic(err)
	}
	return s[:len(s)-1]
}

func captured(r *bufio.Reader, sum int) int {
	var seed [batch]string
	var saved [batch]func() int
	for i, line := range seed {
		line = readLine(r)
		saved[i] = func() int { return score(line) }
	}
	for _, get := range saved {
		sum = (sum*31 + get()) & 0x7fffffff
	}
	return sum
}

func fields(r *bufio.Reader, sum int) int {
	var rows [batch]request
	for i := range rows {
		rows[i].text = readLine(r)
	}
	for _, row := range rows {
		sum = (sum*31 + score(row.text)) & 0x7fffffff
	}
	return sum
}

func main() {
	r := bufio.NewReader(os.Stdin)
	count, sum := 0, 0
	fieldsOnly := len(os.Args) > 1
	for {
		if _, err := r.Peek(1); err == io.EOF {
			break
		} else if err != nil {
			panic(err)
		}
		if fieldsOnly {
			sum = fields(r, sum)
		} else {
			sum = captured(r, sum)
		}
		count += batch
	}
	fmt.Println(count, sum)
}
