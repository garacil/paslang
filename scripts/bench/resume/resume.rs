// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The resume path alone: four tasks on one processor hand it to one
// another two million times each.
use std::thread;

const TASKS: i64 = 4;
const TURNS: i64 = 2_000_000;

fn main() {
    let handles: Vec<_> = (0..TASKS)
        .map(|id| {
            thread::spawn(move || {
                let mut sum = 0i64;
                for n in 1..=TURNS {
                    sum += n ^ id;
                    thread::yield_now();
                }
                sum
            })
        })
        .collect();
    let total: i64 = handles.into_iter().map(|h| h.join().unwrap()).sum();
    println!("{total}");
}
