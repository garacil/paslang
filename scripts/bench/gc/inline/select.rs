// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::thread;

const WAVES: usize = 128;
const WORKERS: usize = 4;
const BATCHES: usize = 8;
const BATCH: usize = 1024;

struct Item {
    serial: usize,
    tag: usize,
    owner: usize,
    index: usize,
}

fn pick(a: Option<Box<Item>>, b: Box<Item>) -> Box<Item> {
    match a {
        Some(p) if p.tag > b.tag => p,
        _ => b,
    }
}

fn work(job: usize) -> usize {
    let mut slots: [Option<Box<Item>>; BATCH] = [const { None }; BATCH];
    for b in 0..BATCHES {
        for (i, slot) in slots.iter_mut().enumerate() {
            let n = (job * BATCHES + b) * BATCH + i;
            let p = Box::new(Item {
                serial: n,
                tag: (n * 13 + 19) & 16383,
                owner: job,
                index: i,
            });
            *slot = Some(pick(slot.take(), p));
        }
    }
    let mut sum = 0;
    for slot in slots.into_iter().rev() {
        let p = slot.unwrap();
        sum += p.serial + p.tag + p.owner + p.index;
    }
    sum
}

fn main() {
    let mut total = 0;
    for wave in 0..WAVES {
        let tasks: [_; WORKERS] =
            std::array::from_fn(|id| thread::spawn(move || work(wave * WORKERS + id)));
        for task in tasks {
            total += task.join().unwrap()
        }
    }
    println!("{total}");
}
