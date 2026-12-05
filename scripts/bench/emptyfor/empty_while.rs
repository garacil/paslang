// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The loop of empty.rs written as a while, the counter stepped by hand:
// the form nearest to what a for of Pascal does.
use std::time::Instant;

const DEBUG: bool = false;

fn main() {
    let n: i64 = 2_000_000_000 + (std::env::args().count() as i64 - 1);
    let t0 = Instant::now();
    let mut i: i64 = 0;
    while i <= n {
        if DEBUG {
            println!("{}", i);
        }
        i += 1;
    }
    println!("counter {} ns {}", std::hint::black_box(i - 1), t0.elapsed().as_nanos());
}
