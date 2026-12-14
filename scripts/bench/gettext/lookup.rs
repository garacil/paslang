// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Benchmark input: one little-endian revision 0 catalog of singular messages.
use std::{cmp::Ordering, env, fs, str};

fn lookup<'a>(c: &'a [u8], id: &'a [u8]) -> &'a [u8] {
    let word = |p: usize| u32::from_le_bytes(c[p..p + 4].try_into().unwrap()) as usize;
    if c.len() < 28 || c.len() > 4 << 20 || word(0) != 0x950412de || word(4) != 0 {
        return id;
    }
    let (count, ids, values, h) = (word(8), word(12), word(16), word(20));
    if count == 0
        || ids < 28
        || values < 28
        || ids + 8 * count > c.len()
        || values + 8 * count > c.len()
        || (h > 0 && word(24) + 4 * h > c.len())
    {
        return id;
    }
    let mut total = 0;
    let mut prev = &c[..0];
    for k in 0..2 * count {
        let p = if k < count {
            ids + 8 * k
        } else {
            values + (k - count) * 8
        };
        let (n, off) = (word(p), word(p + 4));
        total += n;
        if total > 2 * c.len() || off + n >= c.len() || c[off + n] != 0 {
            return id;
        }
        let text = &c[off..off + n];
        if text.contains(&0) || str::from_utf8(text).is_err() {
            return id;
        }
        if k < count {
            if k > 0 && prev >= text {
                return id;
            }
            prev = text;
        }
    }
    let entry = |p: usize| {
        let (n, off) = (word(p), word(p + 4));
        &c[off..off + n]
    };
    let (mut lo, mut hi) = (0, count);
    while lo < hi {
        let mid = (lo + hi) / 2;
        match entry(ids + 8 * mid).cmp(id) {
            Ordering::Less => lo = mid + 1,
            Ordering::Greater => hi = mid,
            Ordering::Equal => {
                let value = entry(values + 8 * mid);
                if !value.is_empty() {
                    return value;
                }
                break;
            }
        }
    }
    id
}

fn main() {
    let path = format!(
        "{}/{}/LC_MESSAGES/paslang.mo",
        env::var("PASLANG_LOCALEDIR").unwrap(),
        env::var("LC_ALL").unwrap()
    );
    let data = fs::read(path).unwrap();
    let id = env::args().nth(1).unwrap();
    let result = lookup(&data, id.as_bytes());
    println!("{}", str::from_utf8(result).unwrap());
}
