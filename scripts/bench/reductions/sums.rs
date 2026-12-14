// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
fn main() {
    let mut seed = 116 + std::env::args().count() as i64;
    let mut data = [0i64; 2063];
    for (j, v) in data.iter_mut().enumerate() {
        *v = (seed + j as i64) * 13;
    }
    let mut total = 0i64;
    let t = std::time::Instant::now();
    for _ in 0..100000 {
        seed = (seed * 1664525 + 1013904223) & 2147483647;
        data[(seed & 2047) as usize] = seed;
        let n = 2048 + ((seed >> 16) & 15) as usize;
        let mut x = 0i64;
        for &v in &data[..n] {
            x += v;
        }
        total += x;
    }
    let elapsed = t.elapsed().as_nanos();
    println!("{total} {elapsed}");
}
