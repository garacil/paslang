// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::sync::mpsc::{sync_channel, RecvTimeoutError};
use std::thread;
use std::time::{Duration, Instant};

fn work(mut x: i64) -> i64 {
    for j in 1..=32 {
        x = (x * 33 + j) & 65535;
    }
    x
}

fn main() {
    let mode = std::env::args().nth(1).unwrap();
    let (_tx, rx) = sync_channel::<i64>(1);
    let mut total = 0;
    let start = Instant::now();
    match mode.as_str() {
        "future" => {
            for i in 1..=2048 {
                total += thread::spawn(move || work(i)).join().unwrap();
            }
        }
        "timer" => {
            for _ in 1..=32 {
                assert_eq!(
                    rx.recv_timeout(Duration::from_millis(1)),
                    Err(RecvTimeoutError::Timeout)
                );
                total += 1;
            }
        }
        _ => std::process::exit(2),
    }
    println!("{total} {}", start.elapsed().as_nanos());
}
