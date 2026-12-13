// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// A loop counted in a static of the program: 2,000,000,001 passes that
// fold the counter into one variable, the limit read at run time. The
// time is that of the statement; the counter and the fold are printed.
use std::time::Instant;

static mut TALLY: i64 = 0;

fn main() {
    let n: i64 = 2_000_000_000 + (std::env::args().count() as i64 - 1);
    let mut x: i64 = 0;
    let t0 = Instant::now();
    let last: i64;
    unsafe {
        TALLY = 0;
        while TALLY <= n {
            x ^= TALLY;
            TALLY += 1;
        }
        last = TALLY - 1;
    }
    println!("counter {} x {} ns {}", last, std::hint::black_box(x), t0.elapsed().as_nanos());
}
