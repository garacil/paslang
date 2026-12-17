// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::time::Instant;

struct Run {
    count: usize,
}

fn reset(run: &mut Run) {
    run.count = if std::env::args_os().len() > 1 {
        1000
    } else {
        16000000
    };
}

fn seed() -> u64 {
    17
}

#[inline(never)]
fn work() -> u64 {
    let mut run = Run { count: 0 };
    reset(&mut run);
    let mut x = seed();
    for _ in 0..run.count {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
    }
    x & 0x7fff_ffff
}

fn main() {
    let start = Instant::now();
    let answer = work();
    let elapsed = start.elapsed().as_nanos();
    println!("{answer} {elapsed}");
}
