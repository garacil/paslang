// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::thread;

const WAVES: usize = 128;
const WORKERS: usize = 4;
const BATCHES: usize = 8;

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

fn work(job: usize, batch: usize, keep: bool) -> (usize, Option<Box<Item>>) {
    let mut slots = Vec::with_capacity(batch);
    slots.resize_with(batch, || None);
    for b in 0..BATCHES {
        for (i, slot) in slots.iter_mut().enumerate() {
            let n = (job * BATCHES + b) * batch + i;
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
    let mut saved = None;
    for (i, slot) in slots.into_iter().enumerate().rev() {
        let p = slot.unwrap();
        sum += p.serial + p.tag + p.owner + p.index;
        if keep && i == 0 {
            saved = Some(p);
        }
    }
    (sum, saved)
}

fn main() {
    let mut args = std::env::args().skip(1);
    let batch: usize = args.next().unwrap().parse().unwrap();
    let mode: usize = args.next().unwrap().parse().unwrap();
    assert!((1..=65536).contains(&batch) && mode <= 1);
    let keep = mode == 1;
    let mut kept = Vec::new();
    let mut total = 0;
    for wave in 0..WAVES {
        let tasks: [_; WORKERS] =
            std::array::from_fn(|id| thread::spawn(move || work(wave * WORKERS + id, batch, keep)));
        for task in tasks {
            let (sum, saved) = task.join().unwrap();
            total += sum;
            if let Some(p) = saved {
                kept.push(p);
            }
        }
    }
    for p in kept {
        total += p.serial + p.tag + p.owner + p.index;
    }
    println!("{total}");
}
