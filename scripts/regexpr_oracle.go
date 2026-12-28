// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Read three hex lines for each example, so even malformed UTF-8,
// embedded NULs and newlines reach both engines unchanged.
package main

import (
	"bufio"
	"encoding/hex"
	"fmt"
	"os"
	"regexp"
)

func main() {
	in := bufio.NewScanner(os.Stdin)
	in.Buffer(nil, 1<<25)
	w := bufio.NewWriter(os.Stdout)
	defer w.Flush()
	decode := func() string {
		b, e := hex.DecodeString(in.Text())
		if e != nil {
			panic(e)
		}
		return string(b)
	}
	for in.Scan() {
		pattern := decode()
		if !in.Scan() {
			panic("missing input")
		}
		s := decode()
		if !in.Scan() {
			panic("missing replacement")
		}
		tpl := decode()
		r, e := regexp.Compile(pattern)
		if e != nil {
			fmt.Fprintln(w, "error")
			continue
		}
		m := 0
		if r.MatchString(s) {
			m = 1
		}
		first := r.FindStringSubmatchIndex(s)
		longest := r.Copy()
		longest.Longest()
		fmt.Fprintf(w, "%d|%v|%v|", m, first, longest.FindStringSubmatchIndex(s))
		for _, v := range r.FindAllStringSubmatchIndex(s, -1) {
			fmt.Fprint(w, v)
		}
		fmt.Fprintf(w, "|%x|", r.ReplaceAllString(s, tpl))
		for _, v := range r.Split(s, -1) {
			fmt.Fprintf(w, "%x,", v)
		}
		fmt.Fprintln(w)
	}
	if in.Err() != nil {
		panic(in.Err())
	}
}
