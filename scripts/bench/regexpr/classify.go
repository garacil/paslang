// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bufio"
	"fmt"
	"os"
	"regexp"
	"strconv"
	"time"
)

func main() {
	in := bufio.NewScanner(os.Stdin)
	line := func() string {
		if !in.Scan() {
			panic("short input")
		}
		return in.Text()
	}
	source := line()
	passes, err := strconv.Atoi(line())
	if err != nil {
		panic(err)
	}
	capture := line() == "1"
	var lines [2048]string
	for i := range lines {
		lines[i] = line()
	}
	re := regexp.MustCompile(source)
	for _, s := range lines {
		if capture {
			m := re.FindStringSubmatchIndex(s)
			for _, i := range m[2:8] {
				fmt.Printf("%d,", i)
			}
		} else if re.MatchString(s) {
			fmt.Print(1)
		} else {
			fmt.Print(0)
		}
	}
	fmt.Println()
	total := 0
	start := time.Now()
	if capture {
		for j := 0; j < passes; j++ {
			for _, s := range lines {
				m := re.FindStringSubmatchIndex(s)
				for _, i := range m[2:8] {
					total += i
				}
			}
		}
	} else {
		for j := 0; j < passes; j++ {
			for _, s := range lines {
				if re.MatchString(s) {
					total++
				}
			}
		}
	}
	elapsed := time.Since(start)
	fmt.Println(total)
	fmt.Println(elapsed.Nanoseconds())
}
