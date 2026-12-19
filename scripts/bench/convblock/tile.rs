// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::time::Instant;

#[cfg(target_arch = "x86_64")]
mod simd {
    use std::arch::x86_64::*;
    pub type V = __m256;
    pub unsafe fn zero() -> V {
        _mm256_setzero_ps()
    }
    pub unsafe fn load(x: &[f32; 8]) -> V {
        _mm256_loadu_ps(x.as_ptr())
    }
    pub unsafe fn step(x: V, w: f32, a: V) -> V {
        _mm256_fmadd_ps(x, _mm256_set1_ps(w), a)
    }
    pub unsafe fn store(a: V, dst: &mut [f32; 8]) {
        _mm256_storeu_ps(dst.as_mut_ptr(), a);
    }
}
#[cfg(target_arch = "aarch64")]
mod simd {
    use std::arch::aarch64::*;
    pub type V = [float32x4_t; 2];
    pub unsafe fn zero() -> V {
        [vdupq_n_f32(0.0); 2]
    }
    pub unsafe fn load(x: &[f32; 8]) -> V {
        [vld1q_f32(x.as_ptr()), vld1q_f32(x.as_ptr().add(4))]
    }
    pub unsafe fn step(x: V, w: f32, a: V) -> V {
        [vfmaq_n_f32(a[0], x[0], w), vfmaq_n_f32(a[1], x[1], w)]
    }
    pub unsafe fn store(a: V, dst: &mut [f32; 8]) {
        vst1q_f32(dst.as_mut_ptr(), a[0]);
        vst1q_f32(dst.as_mut_ptr().add(4), a[1]);
    }
}
use simd::*;

#[inline(never)]
unsafe fn kernel(x: &[[[f32; 8]; 2]], w: &[[f32; 4]], dst: &mut [[f32; 8]; 8]) {
    let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h] = [zero(); 8];
    for (row, weight) in x.iter().zip(w) {
        let lo = load(&row[0]);
        let hi = load(&row[1]);
        a = step(lo, weight[0], a);
        b = step(hi, weight[0], b);
        c = step(lo, weight[1], c);
        d = step(hi, weight[1], d);
        e = step(lo, weight[2], e);
        f = step(hi, weight[2], f);
        g = step(lo, weight[3], g);
        h = step(hi, weight[3], h);
    }
    store(a, &mut dst[0]);
    store(b, &mut dst[1]);
    store(c, &mut dst[2]);
    store(d, &mut dst[3]);
    store(e, &mut dst[4]);
    store(f, &mut dst[5]);
    store(g, &mut dst[6]);
    store(h, &mut dst[7]);
}

fn main() {
    let k: usize = std::env::args().nth(1).unwrap().parse().unwrap();
    let rounds: usize = std::env::args().nth(2).unwrap().parse().unwrap();
    assert!((1..=2304).contains(&k) && (1..=65536).contains(&rounds));
    let mut input = vec![[[0f32; 8]; 2]; k + 15];
    let mut weight = vec![[0f32; 4]; k + 15];
    let mut output = vec![[[0f32; 8]; 8]; rounds];
    for i in 0..k + 15 {
        for j in 0..16 {
            input[i][j / 8][j % 8] = (((i * 13 + j * 47) % 251) as f32 - 125.0) / 127.0;
        }
        for j in 0..4 {
            weight[i][j] = (((i * 31 + j * 53) % 239) as f32 - 119.0) / 113.0;
        }
    }
    let start = Instant::now();
    for (i, dst) in output.iter_mut().enumerate() {
        let t = i & 15;
        unsafe { kernel(&input[t..t + k], &weight[t..t + k], dst) }
    }
    let elapsed = start.elapsed();
    let mut hash = 0u32;
    for v in output.iter().flatten().flatten() {
        hash = hash.wrapping_mul(31).wrapping_add(v.to_bits()) & 0x7fffffff;
    }
    println!("{} {}", hash, elapsed.as_nanos());
}
