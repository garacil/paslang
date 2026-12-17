// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::time::Instant;

fn main() {
    let a: Vec<_> = std::env::args()
        .skip(1)
        .map(|s| s.parse::<i64>().unwrap())
        .collect();
    let [n, passes, x, y, pages, slots] = <[i64; 6]>::try_from(a).unwrap();
    assert!(
        (1..=1048576).contains(&n)
            && (slots..=1000000000).contains(&passes)
            && (0..4096).contains(&x)
            && (0..4096).contains(&y)
            && (-32768..=32768).contains(&pages)
            && (1..=1024).contains(&slots)
            && slots & (slots - 1) == 0
    );
    let (n, passes, slots) = (n as usize, passes as usize, slots as usize);
    let pitch = (n + 4095) & !4095;
    let span = pitch * slots + 4095;
    let gap = pages.unsigned_abs() as usize * 4096;
    assert!(gap >= span);
    let mut raw = vec![0u8; gap + span + 4095];
    let base = raw.as_ptr().align_offset(4096);
    let (lo, hi) = raw[base..base + gap + span].split_at_mut(gap);
    let (lo, hi) = if pages < 0 { (hi, lo) } else { (lo, hi) };
    let src = &mut lo[x as usize..span];
    let dst = &mut hi[y as usize..span];
    for j in 0..slots {
        let off = j * pitch;
        for k in 0..n {
            src[off + k] = (k * 31 + (k >> 12) + j) as u8;
        }
        dst[off..off + n].fill(165);
    }
    dst[..n].copy_from_slice(&src[..n]);
    let mut total = 0usize;
    let start = Instant::now();
    for k in 0..passes {
        let off = (k & (slots - 1)) * pitch;
        src[off] = k as u8;
        dst[off..off + n].copy_from_slice(&src[off..off + n]);
        total += usize::from(dst[off]);
    }
    let elapsed = start.elapsed().as_nanos();
    for j in 0..slots {
        let off = j * pitch;
        assert_eq!(dst[off..off + n], src[off..off + n]);
    }
    println!("{elapsed} {total}");
}
