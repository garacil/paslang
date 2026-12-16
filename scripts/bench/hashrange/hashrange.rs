// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Build with -C target-cpu=x86-64-v3. Use the same three independent
// CRC chains and 1344-byte shift table as the Go and paslang kernels.
use std::arch::x86_64::_mm_crc32_u64;
use std::time::Instant;

const SLOTS: usize = 32768;
const BLOCKS: usize = 870000;
const WORDS: usize = 4096 / 8;
const K: usize = 1344 / 8;
type Shift = [[u32; 256]; 4];

#[target_feature(enable = "sse4.2")]
fn make_shift() -> Shift {
    std::array::from_fn(|b| {
        std::array::from_fn(|i| {
            let mut c = (i as u64) << (b * 8);
            for _ in 0..K {
                c = _mm_crc32_u64(c, 0);
            }
            c as u32
        })
    })
}

fn shift(t: &Shift, c: u64) -> u64 {
    let [a, b, c, d] = (c as u32).to_le_bytes();
    (t[0][a as usize] ^ t[1][b as usize] ^ t[2][c as usize] ^ t[3][d as usize]) as u64
}

#[target_feature(enable = "sse4.2")]
fn crc(t: &Shift, buf: &[u64; WORDS]) -> u32 {
    let (mut a, mut b, mut c) = (u32::MAX as u64, 0, 0);
    for j in 0..K {
        a = _mm_crc32_u64(a, buf[j]);
        b = _mm_crc32_u64(b, buf[K + j]);
        c = _mm_crc32_u64(c, buf[2 * K + j]);
    }
    let mut r = shift(t, shift(t, a) ^ b) ^ c;
    for &w in &buf[3 * K..] {
        r = _mm_crc32_u64(r, w);
    }
    !(r as u32)
}

fn main() {
    let mut buf = vec![[0u64; WORDS]; SLOTS];
    for (i, block) in buf.iter_mut().enumerate() {
        for (k, word) in block.iter_mut().enumerate() {
            *word = u64::from_le_bytes(std::array::from_fn(|b| ((k * 8 + b) * 31 + i) as u8 | 1));
        }
    }
    // SAFETY: x86-64-v3 includes SSE4.2.
    let t = unsafe { make_shift() };
    let mut total = unsafe { crc(&t, &buf[0]) } as u64;
    let start = Instant::now();
    for i in 0..BLOCKS {
        total += unsafe { crc(&t, &buf[i & (SLOTS - 1)]) } as u64;
    }
    println!("{} {}", start.elapsed().as_nanos(), total);
}
