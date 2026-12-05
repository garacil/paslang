// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Sixteen threads, each 30,000 frames deep with a cell in every frame,
// replace the cells of a ring in the last frame, 2,000,000 times each.
// Rust frees each cell where it is replaced and collects nothing. The
// time is the wall time from the moment all are deep until the last one
// has finished its turns. Arguments: threads, frames, turns.
use std::hint::black_box;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Barrier};
use std::time::Instant;

const RING: usize = 32;

struct Cell {
    value: i64,
    tag: i64,
}

static BAD: AtomicI64 = AtomicI64::new(0);

#[inline(never)]
fn make_cell(n: i64) -> Box<Cell> {
    Box::new(Cell { value: n, tag: n * 3 + 7 })
}

fn churn(turns: i64, deep: &Barrier, start: &Barrier) -> i64 {
    let mut cells: Vec<Box<Cell>> = (0..RING as i64).map(make_cell).collect();
    let mut sum = 0i64;
    deep.wait();
    start.wait();
    for made in RING as i64..RING as i64 + turns {
        let at = (made as usize) % RING;
        sum += cells[at].value + cells[at].tag;
        cells[at] = make_cell(made);
    }
    for c in &cells {
        sum += c.value + c.tag;
    }
    sum
}

#[inline(never)]
fn dive(left: i64, turns: i64, deep: &Barrier, start: &Barrier) -> i64 {
    let keep = black_box(make_cell(left));
    let result = if left == 0 {
        churn(turns, deep, start)
    } else {
        dive(left - 1, turns, deep, start)
    };
    if keep.tag != left * 3 + 7 {
        BAD.fetch_add(1, Ordering::Relaxed);
    }
    result
}

fn argument(n: usize, def: i64) -> i64 {
    match std::env::args().nth(n) {
        None => def,
        Some(s) => match s.parse::<i64>() {
            Ok(v) if v > 0 => v,
            _ => std::process::exit(1),
        },
    }
}

fn main() {
    let threads = argument(1, 16) as usize;
    let frames = argument(2, 30000);
    let turns = argument(3, 2000000);
    let deep = Arc::new(Barrier::new(threads + 1));
    let start = Arc::new(Barrier::new(threads + 1));
    let mut handles = Vec::new();
    for _ in 0..threads {
        let (deep, start) = (deep.clone(), start.clone());
        handles.push(
            std::thread::Builder::new()
                .stack_size(256 << 20)
                .spawn(move || dive(frames, turns, &deep, &start))
                .unwrap(),
        );
    }
    deep.wait();
    let began = Instant::now();
    start.wait();
    let mut total = 0i64;
    for h in handles {
        total += h.join().unwrap();
    }
    let elapsed = began.elapsed().as_nanos();
    if BAD.load(Ordering::Relaxed) != 0 {
        std::process::exit(2);
    }
    println!("checksum {}", total);
    println!("cycles 0");
    println!("paused_ns 0");
    println!("elapsed_ns {}", elapsed);
}
