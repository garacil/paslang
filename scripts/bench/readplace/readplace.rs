// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::io::{self, BufRead};

const BATCH: usize = 64;

#[derive(Default)]
struct Request {
    text: String,
}

fn score(s: &str) -> usize {
    let b = s.as_bytes();
    if b.is_empty() {
        return 0;
    }
    b.len() * 257 + b[0] as usize * 17 + b[b.len() / 2] as usize * 7 + b[b.len() - 1] as usize
}

fn read_line(r: &mut impl BufRead, dest: &mut String) {
    r.read_line(dest).unwrap();
    assert_eq!(dest.pop(), Some('\n'));
}

fn captured(r: &mut impl BufRead, mut sum: usize) -> usize {
    let saved: [Box<dyn Fn() -> usize>; BATCH] = std::array::from_fn(|_| {
        let mut line = String::new();
        read_line(r, &mut line);
        Box::new(move || score(&line)) as Box<dyn Fn() -> usize>
    });
    for get in &saved {
        sum = (sum * 31 + get()) & 0x7fffffff;
    }
    sum
}

fn fields(r: &mut impl BufRead, mut sum: usize) -> usize {
    let mut rows: [Request; BATCH] = std::array::from_fn(|_| Request::default());
    for row in &mut rows {
        read_line(r, &mut row.text);
    }
    for row in &rows {
        sum = (sum * 31 + score(&row.text)) & 0x7fffffff;
    }
    sum
}

fn main() {
    let stdin = io::stdin();
    let mut r = stdin.lock();
    let fields_only = std::env::args_os().len() > 1;
    let (mut count, mut sum) = (0, 0);
    while !r.fill_buf().unwrap().is_empty() {
        sum = if fields_only {
            fields(&mut r, sum)
        } else {
            captured(&mut r, sum)
        };
        count += BATCH;
    }
    println!("{count} {sum}");
}
