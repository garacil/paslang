// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

package main

import (
	"fmt"
	"sync/atomic"
)

var last atomic.Uint64

//go:noinline
func ticket() uint64 { return last.Add(1) }

func main() { fmt.Println(ticket()) }
