// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
const COUNT: usize = 4096;
const PASSES: usize = 8192;
const EDGES: [i64; 12] = [
    -9223372036854775807 - 1,
    9223372036854775807,
    -9007199254740995,
    -9007199254740994,
    -9007199254740993,
    -9007199254740992,
    -9007199254740991,
    9007199254740991,
    9007199254740992,
    9007199254740993,
    9007199254740994,
    9007199254740995,
];

fn sweep(data: &[i64; COUNT], initial: f64) -> f64 {
    let mut sum = initial;
    for &x in data {
        sum += x as f64;
    }
    sum
}

fn main() {
    let mut data = [0i64; COUNT];
    let seed = 4294967291 + std::env::args_os().count() as i64 - 1;
    for (i, x) in data.iter_mut().enumerate() {
        *x = (i as i64 - COUNT as i64 / 2) * seed;
    }
    let mut fingerprint = 0u64;
    for (i, x) in EDGES.into_iter().enumerate() {
        data[i] = x;
        fingerprint = fingerprint.rotate_left(7) ^ (data[i] as f64).to_bits();
    }
    let mut sum = 0.0;
    for _ in 0..PASSES {
        sum = sweep(&data, sum);
    }
    println!("{}", fingerprint as i64);
    println!("{}", sum.to_bits() as i64);
}
