// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

use std::time::Instant;

const PAGES: usize = 6000;
const PAGE_WORDS: usize = 1024;

struct Cell {
    value: usize,
    child: Option<Box<Cell>>,
}

fn main() {
    let mut slots: Vec<Option<Box<Cell>>> = (0..PAGES * PAGE_WORDS).map(|_| None).collect();
    for epoch in 1..=7 {
        let started = Instant::now();
        for (j, slot) in slots.iter_mut().step_by(PAGE_WORDS).enumerate() {
            *slot = Some(Box::new(Cell {
                value: epoch,
                child: Some(Box::new(Cell {
                    value: j,
                    child: None,
                })),
            }));
        }
        let elapsed = started.elapsed();
        for (j, slot) in slots.iter().step_by(PAGE_WORDS).enumerate() {
            let p = slot.as_ref().unwrap();
            assert_eq!(p.value, epoch);
            assert_eq!(p.child.as_ref().unwrap().value, j);
        }
        println!("{epoch} elapsed_ns {}", elapsed.as_nanos());
    }
}
