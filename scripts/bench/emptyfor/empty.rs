// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// A for loop whose body folds to nothing: a line "if DEBUG" under a
// false constant, 2,000,000,001 times over an inclusive range, the
// limit read at run time. The time is that of the statement; the last
// value is printed, so the loop's result is used.
use std::time::Instant;

const DEBUG: bool = false;

fn main() {
    let n: i64 = 2_000_000_000 + (std::env::args().count() as i64 - 1);
    let t0 = Instant::now();
    let mut last: i64 = 0;
    for i in 0..=n {
        if DEBUG {
            println!("{}", i);
        }
        last = i;
    }
    println!("counter {} ns {}", std::hint::black_box(last), t0.elapsed().as_nanos());
}
