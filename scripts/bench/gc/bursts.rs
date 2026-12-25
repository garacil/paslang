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

fn work(job: usize) -> usize {
    let mut sum = 0;
    for b in 0..BATCHES {
        let items: [Box<Item>; BATCH] = std::array::from_fn(|i| {
            let n = (job * BATCHES + b) * BATCH + i;
            Box::new(Item {
                serial: n,
                tag: n * 3 + 7,
                owner: job,
                index: i,
            })
        });
        for p in items.into_iter().rev() {
            sum += p.serial + p.tag + p.owner + p.index;
        }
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
