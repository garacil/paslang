// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
fn main() {
    let first = std::process::id();
    assert!(first > 0);
    for _ in 0..100000 {
        assert_eq!(first, std::process::id());
    }
    println!("100000");
}
