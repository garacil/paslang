// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Threads parked deep in recursion, every frame with a pointer to the
// one cell of its thread. Rust has no collector and reads no stack, and
// its threads are given their whole stack at the start: the program
// does the same work, prints the time the threads took to get there and
// zero for the collections. With ways 2 the recursion goes through two
// functions in turn; with ways 3 every frame keeps forty-eight numbers.
// Arguments: threads, frames, collections, ways.
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Barrier};
use std::time::Instant;

struct Cell {
    value: i64,
    tag: i64,
}

static BAD: AtomicI64 = AtomicI64::new(0);
static WAYS: AtomicI64 = AtomicI64::new(1);

fn rest(own: &Cell, deep: &Barrier, gate: &Barrier) -> i64 {
    deep.wait();
    gate.wait();
    own.value
}

#[inline(never)]
fn dive(left: i64, own: &Cell, deep: &Barrier, gate: &Barrier) -> i64 {
    let result = if left == 0 {
        rest(own, deep, gate)
    } else if WAYS.load(Ordering::Relaxed) == 2 {
        other(left - 1, own, deep, gate)
    } else {
        dive(left - 1, own, deep, gate)
    };
    if own.tag != own.value * 3 + 7 {
        BAD.fetch_add(1, Ordering::Relaxed);
    }
    result
}

#[inline(never)]
fn other(left: i64, own: &Cell, deep: &Barrier, gate: &Barrier) -> i64 {
    let result = if left == 0 {
        rest(own, deep, gate)
    } else {
        dive(left - 1, own, deep, gate)
    };
    if own.tag != own.value * 3 + 7 {
        BAD.fetch_add(1, Ordering::Relaxed);
    }
    result
}

#[inline(never)]
fn broad(left: i64, own: &Cell, deep: &Barrier, gate: &Barrier) -> i64 {
    let mut pad = [0i64; 48];
    for (k, p) in pad.iter_mut().enumerate() {
        *p = left + k as i64;
    }
    std::hint::black_box(&mut pad);
    let result = if left == 0 {
        rest(own, deep, gate)
    } else {
        broad(left - 1, own, deep, gate)
    };
    if own.tag != own.value * 3 + 7 {
        BAD.fetch_add(1, Ordering::Relaxed);
    }
    if pad[(left % 48) as usize] != left + left % 48 {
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
    let _rounds = argument(3, 21);
    let ways = argument(4, 1);
    if ways > 3 {
        std::process::exit(1);
    }
    WAYS.store(ways, Ordering::Relaxed);
    let deep = Arc::new(Barrier::new(threads + 1));
    let gate = Arc::new(Barrier::new(threads + 1));
    let mut handles = Vec::new();
    let started = Instant::now();
    for id in 0..threads as i64 {
        let (deep, gate) = (deep.clone(), gate.clone());
        handles.push(
            std::thread::Builder::new()
                .stack_size(256 << 20)
                .spawn(move || {
                    let own = Box::new(Cell { value: id, tag: id * 3 + 7 });
                    if ways == 3 {
                        broad(frames, &own, &deep, &gate)
                    } else {
                        dive(frames, &own, &deep, &gate)
                    }
                })
                .unwrap(),
        );
    }
    deep.wait();
    let dive = started.elapsed().as_nanos();
    gate.wait();
    let mut total = 0i64;
    for h in handles {
        total += h.join().unwrap();
    }
    if BAD.load(Ordering::Relaxed) != 0 {
        std::process::exit(2);
    }
    println!("checksum {}", total);
    println!("cycles 0");
    println!("paused_ns 0");
    println!("dive_ns {}", dive);
    println!("collect_ns 0");
}
