// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::borrow::Cow;
const FRESH: u8 = 0;
const ALIAS: u8 = 1;
const REUSE: u8 = 2;

const SIZES: [usize; 8] = [4095, 4096, 8191, 8192, 16387, 65539, 17, 197];

fn run(mode: u8, batches: usize, short: bool) -> usize {
    let templates: [String; 104] = std::array::from_fn(|i| {
        let n = if short { 69 } else { SIZES[i % 8] };
        let letter = (65 + (i % 26) as u8) as char;
        letter.to_string().repeat(n)
    });
    let mut rows: [Cow<'_, str>; 64] = std::array::from_fn(|_| Cow::Borrowed(""));
    let (mut current, mut sum) = (0, 0usize);
    for _ in 0..batches {
        for row in &mut rows {
            let src = &templates[current];
            match mode {
                FRESH => *row = Cow::Owned(src.clone()),
                ALIAS => *row = Cow::Borrowed(src.as_str()),
                _ => {
                    let buf = row.to_mut();
                    buf.clear();
                    buf.push_str(src);
                }
            }
            current += 1;
            if current == templates.len() {
                current = 0;
            }
        }
        for row in &rows {
            let bytes = row.as_bytes();
            let n = bytes.len();
            let score = 257 * n
                + usize::from(bytes[0]) * 17
                + usize::from(bytes[n / 2]) * 7
                + usize::from(bytes[n - 1]);
            sum = (sum * 31 + score) & 0x7fffffff;
        }
    }
    sum
}

fn main() {
    let args: Vec<_> = std::env::args().collect();
    let mode = match args[1].as_str() {
        "alias" => ALIAS,
        "reuse" => REUSE,
        _ => FRESH,
    };
    let batches = if args[2] == "64" { 64 } else { 4 };
    println!(
        "{} {}",
        batches * 64,
        run(mode, batches, args[3] == "short")
    );
}
