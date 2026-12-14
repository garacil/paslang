// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A client for the fixed, single-continue session in compare.py.
package main

import (
	"bufio"
	"fmt"
	"io"
	"net"
	"os"
)

func main() {
	c, err := net.Dial("unix", os.Args[1])
	if err != nil {
		panic(err)
	}
	defer c.Close()
	in := bufio.NewReader(c)
	send := func(s string) {
		if _, err := io.WriteString(c, s); err != nil {
			panic(err)
		}
	}
	expect := func(s string) {
		if line, err := in.ReadString('\n'); err != nil || line != s {
			panic("unexpected reply")
		}
	}
	expect("paslang debugger\n")
	send("stopped\n")
	expect("g1 stopped at main example.paslang:26\n")
	expect("ok\n")
	send("list example.paslang:26 1\n")
	expect("26\t  work;\n")
	expect("ok\n")
	fmt.Print("paslang debugger: help for the commands\ng1 stopped at main example.paslang:26\n=>   26    work;\n(pasdbg) ")
	if cmd, err := bufio.NewReader(os.Stdin).ReadString('\n'); err != nil || cmd != "c\n" {
		panic("expected c")
	}
	fmt.Println("c")
	send("continue g1\n")
	line, err := in.ReadString('\n')
	if err == nil && line == "ok\n" {
		send("wait 200\n")
		line, err = in.ReadString('\n')
	}
	if err != io.EOF || line != "" {
		panic("expected end of stream")
	}
	fmt.Println("the program ended")
}
