// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// The loop of carry.paslang.
use std::time::Instant;

fn main() {
    let n: i64 = 2_000_000_000 + (std::env::args().count() as i64 - 1);
    let mut x: i64 = 1;
    let t0 = Instant::now();
    for i in 0..=n {
        x = x.wrapping_add(i & x);
    }
    println!("x {} ns {}", x, t0.elapsed().as_nanos());
}
