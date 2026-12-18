// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::time::Instant;

const TEXT: &str = include_str!("payload.txt");

fn main() {
    let start = Instant::now();
    let mut h = 0xcbf29ce484222325u64;
    for _ in 0..256 {
        for &b in TEXT.as_bytes() {
            h = (h ^ u64::from(b)).wrapping_mul(1099511628211);
        }
    }
    let ns = start.elapsed().as_nanos();
    println!("{} {h} {ns}", TEXT.len());
}
