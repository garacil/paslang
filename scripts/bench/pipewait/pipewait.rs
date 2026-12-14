// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::io::{pipe, Read, Write};
use std::sync::mpsc::sync_channel;
use std::thread;
use std::time::Instant;

const READERS: usize = 64;

fn exchange() -> (usize, u128) {
    let start = Instant::now();
    let (ready, rx) = sync_channel(READERS);
    let mut writers = Vec::with_capacity(READERS);
    let mut handles = Vec::with_capacity(READERS);
    for i in 0..READERS {
        let (mut r, w) = pipe().unwrap();
        writers.push(w);
        let ready = ready.clone();
        handles.push(thread::spawn(move || {
            let mut buf = [0; 8];
            ready.send(i).unwrap();
            assert_eq!(r.read(&mut buf).unwrap(), 1);
            let value = buf[0] as usize;
            assert_eq!(value, i + 1);
            assert_eq!(r.read(&mut buf).unwrap(), 0);
            value
        }));
    }
    drop(ready);
    for _ in 0..READERS {
        rx.recv().unwrap();
    }
    for (i, mut w) in writers.into_iter().enumerate() {
        assert_eq!(w.write(&[(i + 1) as u8]).unwrap(), 1);
    }
    let sum: usize = handles.into_iter().map(|h| h.join().unwrap()).sum();
    let elapsed = start.elapsed();
    assert_eq!(sum, 2080);
    (sum, elapsed.as_nanos())
}

fn main() {
    let (_, first) = exchange();
    let (sum, second) = exchange();
    println!("{sum} {first} {second}");
}
