// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::sync::Barrier;
use std::thread;

const COPIES: usize = 512;

fn work(id: usize, size: usize, count: usize, filled: &Barrier) -> usize {
    let source = char::from(65 + id as u8).to_string().repeat(size);
    let rows: Vec<_> = (0..count).map(|_| source.clone()).collect();
    filled.wait();
    rows.iter()
        .map(|s| {
            let bytes = s.as_bytes();
            bytes.len()
                + usize::from(bytes[0])
                + usize::from(bytes[size / 2])
                + usize::from(bytes[size - 1])
        })
        .sum()
}

fn main() {
    let mut args = std::env::args().skip(1);
    let size = args
        .next()
        .and_then(|v| v.parse::<usize>().ok())
        .unwrap_or(0);
    let workers = args
        .next()
        .and_then(|v| v.parse::<usize>().ok())
        .unwrap_or(0);
    if args.next().is_some()
        || !(1..=1 << 20).contains(&size)
        || !(1..=16).contains(&workers)
        || COPIES % workers != 0
    {
        std::process::exit(2);
    }
    let barrier = &Barrier::new(workers);
    let total: usize = thread::scope(|scope| {
        let handles: Vec<_> = (0..workers)
            .map(|id| scope.spawn(move || work(id, size, COPIES / workers, barrier)))
            .collect();
        handles.into_iter().map(|h| h.join().unwrap()).sum()
    });
    println!("{total}");
}
