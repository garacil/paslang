// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
fn fold(a: i64, b: i64, mut x: i64) -> i64 {
    for i in a..=b {
        x ^= i;
    }
    x
}
fn main() {
    let mut seed = 116 + std::env::args().count() as i64;
    let (mut x, mut count) = (1i64, 0i64);
    let t = std::time::Instant::now();
    for _ in 0..20000 {
        seed = (seed * 1664525 + 1013904223) & 2147483647;
        let a = (seed & 65535) - 32768;
        let b = a + (seed >> 16) + 32768;
        count += b - a + 1;
        x = fold(a, b, x);
    }
    let elapsed = t.elapsed().as_nanos();
    println!("{x} {count} {elapsed}");
}
