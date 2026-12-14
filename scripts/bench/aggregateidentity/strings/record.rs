// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::ptr;
use std::sync::atomic::{AtomicPtr, Ordering};
type Group = [String; 64];
struct Published {
    value: AtomicPtr<Group>,
}
static PUBLISHED: Published = Published {
    value: AtomicPtr::new(ptr::null_mut()),
};

fn run(keep_all: bool) -> usize {
    const WIDTH: usize = 64;
    const BATCHES: usize = 64;
    let sizes = [4095, 4096, 8191, 8192, 16387, 65539, 17, 197];
    let templates: [String; 104] = std::array::from_fn(|i| {
        char::from(65 + (i % 26) as u8)
            .to_string()
            .repeat(sizes[i % 8])
    });
    let count = if keep_all { WIDTH * BATCHES } else { WIDTH };
    let mut retained = vec![String::new(); count];
    let mut rows: [String; WIDTH] = std::array::from_fn(|_| String::new());
    PUBLISHED
        .value
        .store(ptr::from_ref(&rows).cast_mut(), Ordering::Relaxed);
    let (mut current, mut sum) = (0, 0);
    for batch in 0..BATCHES {
        for row in &mut rows {
            *row = templates[current].clone();
            current = (current + 1) % templates.len();
        }
        for (i, row) in rows.iter_mut().enumerate() {
            let slot = (batch * WIDTH + i) % count;
            retained[slot] = std::mem::take(row);
            let bytes = retained[slot].as_bytes();
            let n = bytes.len();
            let score = 257 * n
                + usize::from(bytes[0]) * 17
                + usize::from(bytes[n / 2]) * 7
                + usize::from(bytes[n - 1]);
            sum = (sum * 31 + score) & 0x7fffffff;
        }
    }
    for i in 0..WIDTH * BATCHES {
        let bytes = retained[i % count].as_bytes();
        sum = (sum * 31 + bytes.len() + usize::from(bytes[0])) & 0x7fffffff;
    }
    if !ptr::eq(
        PUBLISHED.value.load(Ordering::Relaxed),
        ptr::from_ref(&rows),
    ) {
        std::process::exit(3);
    }
    PUBLISHED.value.store(ptr::null_mut(), Ordering::Relaxed);
    sum
}

fn main() {
    println!(
        "4096 {}",
        run(std::env::args().nth(1).as_deref() == Some("all"))
    );
}
