// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::time::Instant;

fn main() {
    let owned: Vec<_> = std::env::args().skip(1).collect();
    let args: Vec<_> = owned.iter().map(|s| s.as_bytes()).collect();
    let start = Instant::now();
    let mut score = 0usize;
    for _ in 0..1_000_000 {
        let mut seen = false;
        for arg in &args {
            if arg.is_empty() {
                seen = false;
            } else if arg[0] == b'-' {
                score += 1;
            } else if seen {
                score += 2;
            } else {
                seen = true;
            }
        }
    }
    let elapsed = start.elapsed().as_nanos();
    println!("{} {score} {elapsed}", args.len());
}
