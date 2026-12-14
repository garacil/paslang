// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::{env, fs, io::Write, process::exit};

fn entry(book: &[u8]) -> Option<&[u8]> {
    let start = b"START-INFO-DIR-ENTRY\n";
    let end = b"END-INFO-DIR-ENTRY\n";
    let first = book.windows(start.len()).position(|w| w == start)? + start.len();
    let tail = &book[first..];
    let stop = tail.windows(end.len()).position(|w| w == end)?;
    (stop > 0).then_some(&tail[..stop])
}

fn main() {
    let Ok(book) = fs::read(env::args_os().nth(1).unwrap()) else {
        exit(1);
    };
    let Some(line) = entry(&book) else { exit(1) };
    if std::io::stdout().write_all(line).is_err() {
        exit(1);
    }
}
