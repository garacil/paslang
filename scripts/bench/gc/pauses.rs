// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
struct Node {
    left: Option<Box<Node>>,
    right: Option<Box<Node>>,
}
fn make(d: usize) -> Box<Node> {
    let mut n = Box::new(Node {
        left: None,
        right: None,
    });
    if d > 0 {
        n.left = Some(make(d - 1));
        n.right = Some(make(d - 1));
    }
    n
}
fn check(n: &Node) -> usize {
    match &n.left {
        None => 1,
        Some(l) => 1 + check(l) + check(n.right.as_ref().unwrap()),
    }
}
const MAX_DEPTH: usize = 18;
const MIN_DEPTH: usize = 4;
fn main() {
    let mut trees: [Option<Box<Node>>; 32] = std::array::from_fn(|_| None);
    let mut total = 0;
    match std::env::args().nth(1).as_deref() {
        Some("trees") => {
            total = check(&make(MAX_DEPTH + 1));
            trees[0] = Some(make(MAX_DEPTH));
            for d in (MIN_DEPTH..=MAX_DEPTH).step_by(2) {
                for _ in 0..1 << (MAX_DEPTH - d + MIN_DEPTH) {
                    total += check(&make(d));
                }
            }
            total += check(trees[0].as_ref().unwrap());
        }
        Some("heap") => {
            for t in &mut trees {
                *t = Some(make(MAX_DEPTH));
            }
            for t in &mut trees {
                total += check(t.as_ref().unwrap());
                *t = Some(make(MAX_DEPTH));
            }
            for t in &trees {
                total += check(t.as_ref().unwrap());
            }
        }
        _ => std::process::exit(2),
    }
    println!("{total}");
}
