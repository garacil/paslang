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
    pub unsafe fn sum(a: V) -> f32 {
        let v = _mm_add_ps(_mm256_castps256_ps128(a), _mm256_extractf128_ps::<1>(a));
        let p = _mm_add_ps(v, _mm_shuffle_ps::<177>(v, v));
        _mm_cvtss_f32(_mm_add_ss(p, _mm_shuffle_ps::<170>(p, p)))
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
    pub unsafe fn sum(a: V) -> f32 {
        vaddvq_f32(vaddq_f32(a[0], a[1]))
    }
}
use simd::*;

#[inline(never)]
unsafe fn kernel(x: &[[f32; 8]], w: &[[f32; 6]]) -> f32 {
    let [mut a, mut b, mut c, mut d, mut e, mut f] = [zero(); 6];
    for (row, weight) in x.iter().zip(w) {
        let v = load(row);
        a = step(v, weight[0], a);
        b = step(v, weight[1], b);
        c = step(v, weight[2], c);
        d = step(v, weight[3], d);
        e = step(v, weight[4], e);
        f = step(v, weight[5], f);
    }
    sum(a) + sum(b) + sum(c) + sum(d) + sum(e) + sum(f)
}

fn main() {
    let k: usize = std::env::args().nth(1).unwrap().parse().unwrap();
    let rounds: usize = std::env::args().nth(2).unwrap().parse().unwrap();
    assert!((1..=2304).contains(&k) && (1..=65536).contains(&rounds));
    let mut input = vec![[0.0; 8]; k + 15];
    let mut weight = vec![[0.0; 6]; k + 15];
    let mut output = vec![0.0f32; rounds];
    for i in 0..k + 15 {
        for j in 0..8 {
            input[i][j] = (((i * 13 + j * 47) % 251) as f32 - 125.0) / 127.0;
        }
        for j in 0..6 {
            weight[i][j] = (((i * 31 + j * 53) % 239) as f32 - 119.0) / 113.0;
        }
    }
    let start = Instant::now();
    for (i, dst) in output.iter_mut().enumerate() {
        let t = i & 15;
        *dst = unsafe { kernel(&input[t..t + k], &weight[t..t + k]) };
    }
    let elapsed = start.elapsed();
    let mut hash = 0u32;
    for v in output {
        hash = hash.wrapping_mul(31).wrapping_add(v.to_bits()) & 0x7fffffff;
    }
    println!("{} {}", hash, elapsed.as_nanos());
}
