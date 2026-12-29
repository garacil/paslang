// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
fn main() {
    let (mut n, mut total) = (317_i64, 0_i64);
    for _ in 0..50_000_000 {
        n = (n % 75) * 1024 + n / 75;
        total += n;
    }
    println!("{n} {total}");
}
