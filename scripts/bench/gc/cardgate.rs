// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Barrier;
use std::thread;
use std::time::Instant;

const WORKERS: usize = 4;
const ROUNDS: usize = 2048;
const JOBS: usize = 64;
const PAGES: usize = JOBS * 64;
const STEP: usize = 1024;

fn reader(slots: &[usize], next: &[AtomicUsize], gate: &[Barrier]) -> usize {
    let mut sum = 0;
    for r in 0..ROUNDS {
        loop {
            let job = next[r].fetch_add(1, Ordering::SeqCst);
            if job >= JOBS {
                break;
            }
            for j in job * 64..job * 64 + 64 {
                sum += slots[j * STEP];
            }
            if job < WORKERS {
                gate[r].wait();
            }
        }
    }
    sum
}

fn main() {
    let mut slots = vec![0; PAGES * STEP];
    for i in 0..PAGES {
        slots[i * STEP] = i + 1;
    }
    let next: Vec<_> = (0..ROUNDS).map(|_| AtomicUsize::new(0)).collect();
    let gate: Vec<_> = (0..ROUNDS).map(|_| Barrier::new(WORKERS)).collect();
    let start = Instant::now();
    let sums = thread::scope(|s| {
        let handles: [_; WORKERS] =
            std::array::from_fn(|_| s.spawn(|| reader(&slots, &next, &gate)));
        handles.map(|h| h.join().unwrap())
    });
    let elapsed = start.elapsed();
    assert!(sums.iter().all(|&s| s != 0));
    let total: usize = sums.iter().sum();
    assert_eq!(total, ROUNDS * PAGES * (PAGES + 1) / 2);
    println!("{} {}", total, elapsed.as_nanos());
}
