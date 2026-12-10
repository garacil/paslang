// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use crossbeam_channel::{bounded, select_biased};

const ITERATIONS: usize = 250_000;

#[derive(Clone, Copy, Default)]
struct Row {
    _tag: usize,
    value: usize,
}

fn slot(calls: &mut usize, salt: usize) -> usize {
    *calls += 1;
    (*calls * 13 + salt) & 31
}

#[inline(never)]
fn run() {
    let (a, ar) = bounded(1);
    let (b, br) = bounded(1);
    let mut rows = [Row::default(); 32];
    let (mut calls, mut sum) = (0, 0);
    for i in 1..=ITERATIONS {
        let salt = if i % 2 != 0 {
            a.send(i).unwrap();
            3
        } else {
            b.send(i).unwrap();
            17
        };
        let left = slot(&mut calls, 3);
        let right = slot(&mut calls, 17);
        select_biased! {
            recv(ar) -> n => rows[left].value = n.unwrap(),
            recv(br) -> n => rows[right].value = n.unwrap(),
        }
        let pass = 2 * i - i % 2;
        let expected = (pass * 13 + salt) & 31;
        assert_eq!(rows[expected].value, i);
        sum = (sum * 31 + rows[expected].value) & 0x7fffffff;
    }
    println!("{calls} {sum}");
}

fn main() {
    run();
}
