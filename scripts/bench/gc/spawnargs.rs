// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::{sync::mpsc::sync_channel, thread};

#[derive(Clone, Copy)]
struct Payload {
    stamp: usize,
    name: &'static str,
}

fn main() {
    const BATCH: usize = 32;
    const ROUNDS: usize = 256;
    let (send, receive) = sync_channel(BATCH);
    let mut total = 0;
    let mut data = Payload {
        stamp: 0,
        name: "root",
    };
    for i in 0..ROUNDS {
        thread::scope(|scope| {
            for j in 0..BATCH {
                data.stamp = i * BATCH + j;
                let value = data;
                let sender = &send;
                scope.spawn(move || sender.send(value.stamp + j + value.name.len()).unwrap());
            }
            for _ in 0..BATCH {
                total += receive.recv().unwrap();
            }
        });
    }
    println!("{total}");
}
