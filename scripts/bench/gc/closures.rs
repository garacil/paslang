// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::rc::Rc;

struct Cell {
    value: usize,
    #[allow(dead_code)]
    tag: usize,
}

fn keep(c: &Rc<Cell>, s: &Rc<str>, n: usize) -> Box<dyn Fn() -> usize> {
    let c = Rc::clone(c);
    let s = Rc::clone(s);
    Box::new(move || c.value + s.len() + n)
}

fn main() {
    const SLOTS: usize = 64;
    const ROUNDS: usize = 8000000;
    let cells: Vec<Rc<Cell>> = (0..SLOTS).map(|i| Rc::new(Cell { value: i, tag: 0 })).collect();
    let names: Vec<Rc<str>> = (0..SLOTS).map(|i| Rc::from(format!("name {i}"))).collect();
    let mut fns: Vec<Box<dyn Fn() -> usize>> = (0..SLOTS).map(|i| keep(&cells[i], &names[i], 0)).collect();
    let mut total = 0usize;
    for i in 0..ROUNDS {
        let k = i & (SLOTS - 1);
        fns[k] = keep(&cells[k], &names[k], i);
        total += fns[(i + 17) & (SLOTS - 1)]();
    }
    println!("{total}");
}
