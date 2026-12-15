// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bytes"
	"fmt"
	"net"
	"sync/atomic"
)

func main() {
	addr := &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)}
	r, err := net.ListenUDP("udp4", addr)
	if err != nil {
		panic(err)
	}
	defer r.Close()
	s, err := net.ListenUDP("udp4", addr)
	if err != nil {
		panic(err)
	}
	defer s.Close()
	dest := r.LocalAddr().(*net.UDPAddr).AddrPort()
	packet := bytes.Repeat([]byte{65}, 4096)
	buf := make([]byte, 4096)
	var received atomic.Uint32
	total := 0
	for i := 0; i < 8192; i++ {
		if n, err := s.WriteToUDPAddrPort(packet, dest); err != nil || n != 4096 {
			panic("send")
		}
		n, _, err := r.ReadFromUDPAddrPort(buf)
		if err != nil || n != 4096 {
			panic("receive")
		}
		total += n + int(buf[0]) + int(buf[n-1]) + int(received.Add(1)-1)
	}
	fmt.Println(total, received.Load())
}
