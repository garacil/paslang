// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::{thread, time::Instant};

#[inline(never)]
fn turn(src: &[u8]) -> Vec<u8> {
    let (words, tail) = src.as_chunks::<8>();
    assert!(tail.is_empty());
    let mut dst = vec![0; src.len()];
    let mut prev = u64::from_le_bytes(*words.last().unwrap());
    for (out, &bytes) in dst.as_chunks_mut::<8>().0.iter_mut().zip(words) {
        let word = u64::from_le_bytes(bytes);
        *out = (word << 3 | prev >> 61).to_le_bytes();
        prev = word;
    }
    dst
}

fn main() {
    let size: usize = std::env::args().nth(1).unwrap().parse().unwrap();
    assert!((1..=192).contains(&size));
    let src = vec![b'a'; size << 20];
    let start = Instant::now();
    let (a, b) = thread::scope(|s| {
        let a = s.spawn(|| turn(&src));
        let b = s.spawn(|| turn(&src));
        (a.join().unwrap(), b.join().unwrap())
    });
    let elapsed = start.elapsed();
    assert!(a == b && a == vec![11; src.len()]);
    println!("{} {}", src.len(), elapsed.as_nanos());
}
