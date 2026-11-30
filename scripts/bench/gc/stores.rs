// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as stores.paslang and stores.go.
const SIZE: usize = 65536;

fn main() {
    let mode = std::env::args().nth(1).unwrap_or_default();
    let mut buf = vec![0u8; SIZE];
    let mut x: u64 = 88172645463325252;
    if mode == "word" {
        for _ in 0..20000 {
            let mut i = 0;
            while i < SIZE {
                x ^= x << 13;
                x ^= x >> 7;
                x ^= x << 17;
                buf[i..i + 8].copy_from_slice(&x.to_le_bytes());
                i += 8;
            }
        }
    } else {
        for _ in 0..4000 {
            let mut i = 0;
            while i < SIZE {
                x ^= x << 13;
                x ^= x >> 7;
                x ^= x << 17;
                buf[i] = x as u8;
                i += 1;
            }
        }
    }
    let mut sum: u64 = 0;
    let mut i = 0;
    while i < SIZE {
        sum ^= u64::from_le_bytes(buf[i..i + 8].try_into().unwrap());
        i += 8;
    }
    println!("{}", sum as i64);
}
