// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::arch::x86_64::{_mm256_loadu_si256, _mm256_stream_si256, _mm_sfence};
use std::time::Instant;

fn aligned(b: &mut [u8]) -> &mut [u8] {
    let n = b.len() - 4095;
    let off = b.as_ptr().align_offset(4096);
    &mut b[off..off + n]
}

#[inline(never)]
fn stream(src: &[u8], dst: &mut [u8]) {
    assert_eq!(src.len(), dst.len());
    assert_eq!(dst.as_ptr().align_offset(32), 0);
    assert_eq!(dst.len() % 32, 0);
    // SAFETY: disjoint slices, complete words, aligned destination, AVX
    // build and a store fence before the caller can read the block.
    unsafe {
        for j in (0..src.len()).step_by(32) {
            let v = _mm256_loadu_si256(src.as_ptr().add(j).cast());
            _mm256_stream_si256(dst.as_mut_ptr().add(j).cast(), v);
        }
        _mm_sfence();
    }
}

fn main() {
    let args: Vec<_> = std::env::args().collect();
    let (span, chunk) = if args[1] == "hot" {
        (65536, 65536)
    } else {
        (128 << 20, 2 << 20)
    };
    let nt = args.get(2).is_none_or(|s| s != "move");
    let passes = (1 << 30) / chunk;
    let mut a = vec![0u8; span + 4095];
    let mut b = vec![0u8; span + 4095];
    let src = aligned(&mut a);
    let dst = aligned(&mut b);
    for (k, v) in src.iter_mut().enumerate() {
        *v = (k * 31 + (k >> 12)) as u8;
    }
    dst.fill(165);
    dst[..chunk].copy_from_slice(&src[..chunk]);
    let mut total = 0u64;
    let start = Instant::now();
    for k in 0..passes {
        let off = (k * chunk) & (span - 1);
        src[off] = k as u8;
        let s = &src[off..off + chunk];
        let d = &mut dst[off..off + chunk];
        if nt {
            stream(s, d)
        } else {
            d.copy_from_slice(s)
        }
        total += d[0] as u64;
    }
    let elapsed = start.elapsed().as_nanos();
    assert!(src == dst);
    println!("{elapsed} {total}");
}
