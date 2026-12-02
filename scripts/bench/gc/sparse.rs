// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

use std::io::{self, BufRead};

const PER_WAVE: usize = 32768;
const WAVES: usize = 12;
const STRIDE: usize = 64;
struct Cell {
    words: [i64; 6],
}

fn build_and_drop(
    w: usize,
    current: &mut [Option<Box<Cell>>],
    keep: &mut [Option<Box<Cell>>],
) -> i64 {
    for (j, slot) in current.iter_mut().enumerate() {
        let mut p = Box::new(Cell { words: [0; 6] });
        p.words[0] = (w * PER_WAVE + j) as i64;
        p.words[5] = (j % 11) as i64;
        *slot = Some(p);
    }
    let mut sum = 0;
    for (j, slot) in current.iter_mut().enumerate() {
        let p = slot.take().unwrap();
        sum += p.words[0] + p.words[5];
        if j % STRIDE == 0 {
            keep[(w * PER_WAVE + j) / STRIDE] = Some(p);
        }
    }
    sum
}

fn main() {
    let mut input = io::stdin().lock().lines();
    let mut current: Vec<_> = (0..PER_WAVE).map(|_| None).collect();
    let mut keep: Vec<_> = (0..WAVES * PER_WAVE / STRIDE).map(|_| None).collect();
    println!("0 0");
    input.next().unwrap().unwrap();
    let mut sum = 0;
    for w in 0..WAVES {
        sum += build_and_drop(w, &mut current, &mut keep);
        println!("{} {}", w + 1, sum);
        input.next().unwrap().unwrap();
    }
    let retained: i64 = keep.iter().flatten().map(|p| p.words[0] + p.words[5]).sum();
    println!("sum {}", retained);
}
