// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"bytes"
	"os"
)

func main() {
	book, err := os.ReadFile(os.Args[1])
	if err != nil {
		os.Exit(1)
	}
	_, tail, ok := bytes.Cut(book, []byte("START-INFO-DIR-ENTRY\n"))
	if !ok {
		os.Exit(1)
	}
	entry, _, ok := bytes.Cut(tail, []byte("END-INFO-DIR-ENTRY\n"))
	if !ok || len(entry) == 0 {
		os.Exit(1)
	}
	if _, err := os.Stdout.Write(entry); err != nil {
		os.Exit(1)
	}
}
