// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

use std::time::Instant;
struct Cell {
    value: i64,
    tag: i64,
}
fn make_cell(n: i64) -> Box<Cell> {
    Box::new(Cell {
        value: n,
        tag: n * 3 + 7,
    })
}
fn main() {
    let mut slots: Vec<_> = (1..=100_000).map(make_cell).collect();
    let mut seq = slots.len() as i64;
    let mut total = 0_i64;
    let mut hot = 0_usize;
    let mut timings = [0_u128; 256];
    for t in &mut timings {
        let start = Instant::now();
        for _ in 0..8192 {
            hot = (hot + 197) % 1000;
            let idx = hot * 97;
            total += slots[idx].value + slots[idx].tag;
            seq += 1;
            slots[idx] = make_cell(seq);
        }
        *t = start.elapsed().as_nanos();
    }
    for s in &slots {
        total += s.value + s.tag
    }
    println!("checksum {total}");
    for t in timings {
        println!("{t}")
    }
}
