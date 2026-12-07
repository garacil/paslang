// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The twin of latefull.paslang (P767): a cache fills with 16 KiB entries
// to 48 MiB and is dropped, beside threads that compute without a pause;
// each entry comes with three of garbage.
// usage: latefull rounds computing-threads
use std::hint::black_box;
use std::sync::atomic::{AtomicI64, Ordering};
use std::time::Instant;

const ENTRY: usize = 16384;
const ENTRIES: usize = 3072;
static STOP: AtomicI64 = AtomicI64::new(0);
static TURNS: AtomicI64 = AtomicI64::new(0);

fn compute() {
    let mut x: i64 = 1;
    while STOP.load(Ordering::SeqCst) == 0 {
        x = x.wrapping_mul(5).wrapping_add(1);
    }
    TURNS.fetch_add(x & 1, Ordering::SeqCst);
}

fn fresh() -> Vec<u8> {
    black_box(vec![0u8; ENTRY])
}

fn garbage(seed: usize) -> usize {
    let mut b = fresh();
    b[seed & (ENTRY - 1)] = 1;
    b[(seed * 7) & (ENTRY - 1)] as usize
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let rounds: usize = args[1].parse().unwrap();
    let others: usize = args[2].parse().unwrap();
    let workers: Vec<_> = (0..others).map(|_| std::thread::spawn(compute)).collect();
    let t0 = Instant::now();
    let mut sum = 0usize;
    for _ in 0..rounds {
        let mut cache: Vec<Vec<u8>> = Vec::with_capacity(ENTRIES);
        for e in 0..ENTRIES {
            let mut b = fresh();
            b[e & (ENTRY - 1)] = 1;
            cache.push(b);
            sum += garbage(e) + garbage(e + 1) + garbage(e + 2);
        }
        for e in 0..ENTRIES {
            sum += cache[e][e & (ENTRY - 1)] as usize;
        }
    }
    let took = t0.elapsed();
    STOP.store(1, Ordering::SeqCst);
    for w in workers {
        w.join().unwrap();
    }
    println!("latefull ms {} sum {}", took.as_millis(), sum);
}
