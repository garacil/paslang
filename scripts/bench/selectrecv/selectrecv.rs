// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use crossbeam_channel::{bounded, select_biased};

#[inline(never)]
fn run() {
    let (a, ar) = bounded(1);
    let (b, br) = bounded(1);
    let mut sum = 0.0;
    for i in 1..=1_000_000i64 {
        if i % 2 != 0 {
            a.send(i).unwrap();
        } else {
            b.send(i).unwrap();
        }
        let value = select_biased! {
            recv(ar) -> n => n.unwrap() as f64,
            recv(br) -> n => n.unwrap() as f64,
        };
        sum += value;
    }
    println!("{}", sum as i64);
}

fn main() {
    run();
}
