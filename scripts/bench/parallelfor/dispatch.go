// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"fmt"
	"os"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

const n = 16

type pool struct {
	gate       sync.Mutex
	ready      *sync.Cond
	epoch      atomic.Int64
	_          [64]byte
	done       sync.WaitGroup
	_          [64]byte
	start      time.Time
	work, spin time.Duration
	entries    [n]int64
}

func (p *pool) body(slot int) {
	s := time.Now()
	p.entries[slot] = s.Sub(p.start).Nanoseconds()
	for time.Since(s) < p.work {
	}
}

func (p *pool) worker(slot int) {
	var seen int64
	for {
		if p.epoch.Load() == seen {
			p.gate.Lock()
			for p.epoch.Load() == seen {
				p.ready.Wait()
			}
			p.gate.Unlock()
		}
		seen = p.epoch.Load()
		if seen < 0 {
			return
		}
		p.body(slot)
		p.done.Done()
		start := time.Now()
		for p.epoch.Load() == seen && time.Since(start) < p.spin {
		}
	}
}

func (p *pool) publish(value int64) {
	p.gate.Lock()
	p.epoch.Store(value)
	p.ready.Broadcast()
	p.gate.Unlock()
}

func arg(i int) int {
	v, err := strconv.Atoi(os.Args[i])
	if err != nil || v < 0 {
		panic("expected a nonnegative argument")
	}
	return v
}

func main() {
	p := &pool{work: time.Duration(arg(1)) * time.Microsecond, spin: time.Duration(arg(3)) * time.Microsecond}
	gap, warm, rounds := time.Duration(arg(2))*time.Microsecond, arg(4), arg(5)
	samples := make([][2]int64, rounds)
	p.ready = sync.NewCond(&p.gate)
	for i := 1; i < n; i++ {
		go p.worker(i)
	}
	for j := 0; j < warm+rounds; j++ {
		before := time.Now()
		for time.Since(before) < gap {
		}
		p.start = time.Now()
		p.done.Add(n - 1)
		p.publish(int64(j + 1))
		p.body(0)
		p.done.Wait()
		elapsed := time.Since(p.start).Nanoseconds()
		if j >= warm {
			var latest int64
			for _, v := range p.entries {
				if v > latest {
					latest = v
				}
			}
			samples[j-warm] = [2]int64{latest, elapsed}
		}
	}
	p.publish(-1)
	for _, s := range samples {
		fmt.Println(s[0], s[1])
	}
}
