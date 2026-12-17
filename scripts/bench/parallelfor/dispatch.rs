// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::hint::spin_loop;
use std::sync::atomic::{AtomicU64, Ordering::*};
use std::sync::{Condvar, Mutex};
use std::thread;
use std::time::Instant;

const N: usize = 16;
#[repr(align(64))]
struct Cell(AtomicU64);

struct Pool {
    epoch: Cell,
    left: Cell,
    gate: Mutex<()>,
    changed: Condvar,
    origin: Instant,
    start: AtomicU64,
    entries: [AtomicU64; N],
    work: u64,
    spin: u64,
}

impl Pool {
    fn now(&self) -> u64 {
        self.origin.elapsed().as_nanos() as u64
    }
    fn body(&self, slot: usize) {
        let s = self.now();
        self.entries[slot].store(s - self.start.load(Relaxed), Relaxed);
        while self.now() - s < self.work {}
    }
    fn worker(&self, slot: usize, caller: thread::Thread) {
        let mut seen = 0;
        loop {
            if self.epoch.0.load(Acquire) == seen {
                let mut g = self.gate.lock().unwrap();
                while self.epoch.0.load(Acquire) == seen {
                    g = self.changed.wait(g).unwrap();
                }
            }
            seen = self.epoch.0.load(Acquire);
            if seen == u64::MAX {
                return;
            }
            self.body(slot);
            if self.left.0.fetch_sub(1, AcqRel) == 1 {
                caller.unpark();
            }
            let start = self.now();
            while self.epoch.0.load(Acquire) == seen && self.now() - start < self.spin {
                spin_loop();
            }
        }
    }
    fn publish(&self, value: u64) {
        let _g = self.gate.lock().unwrap();
        self.epoch.0.store(value, Release);
        self.changed.notify_all();
    }
}

fn main() {
    let args: Vec<u64> = std::env::args()
        .skip(1)
        .map(|a| a.parse().unwrap())
        .collect();
    let p = &Pool {
        epoch: Cell(AtomicU64::new(0)),
        left: Cell(AtomicU64::new(0)),
        gate: Mutex::new(()),
        changed: Condvar::new(),
        origin: Instant::now(),
        start: AtomicU64::new(0),
        entries: std::array::from_fn(|_| AtomicU64::new(0)),
        work: args[0] * 1000,
        spin: args[2] * 1000,
    };
    let (gap, warm, rounds) = (args[1] * 1000, args[3], args[4]);
    let mut samples = Vec::with_capacity(rounds as usize);
    thread::scope(|scope| {
        for slot in 1..N {
            let caller = thread::current();
            scope.spawn(move || p.worker(slot, caller));
        }
        for j in 0..warm + rounds {
            let before = p.now();
            while p.now() - before < gap {}
            let start = p.now();
            p.start.store(start, Relaxed);
            p.left.0.store((N - 1) as u64, Relaxed);
            p.publish(j + 1);
            p.body(0);
            let join = p.now();
            while p.left.0.load(Acquire) != 0 {
                if p.now() - join < p.spin.min(32000) {
                    spin_loop()
                } else {
                    thread::park();
                }
            }
            let elapsed = p.now() - start;
            if j >= warm {
                let last = p.entries.iter().map(|v| v.load(Relaxed)).max().unwrap();
                samples.push((last, elapsed));
            }
        }
        p.publish(u64::MAX);
    });
    for (last, total) in samples {
        println!("{last} {total}");
    }
}
