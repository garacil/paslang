// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

use std::io::{ErrorKind, Read, Write};
use std::{env, fs::File, process::exit};

fn fill(file: &mut File, block: &mut [u8]) -> usize {
    let mut used = 0;
    while used < block.len() {
        match file.read(&mut block[used..]) {
            Ok(0) => break,
            Ok(n) => used += n,
            Err(e) if e.kind() == ErrorKind::Interrupted => continue,
            Err(_) => exit(2),
        }
    }
    used
}

fn main() {
    let mut args = env::args_os().skip(1);
    if args.len() != 2 {
        exit(2);
    }
    let mut a = File::open(args.next().unwrap()).unwrap_or_else(|_| exit(2));
    let mut b = File::open(args.next().unwrap()).unwrap_or_else(|_| exit(2));
    let mut left = [0; 65536];
    let mut right = [0; 65536];
    loop {
        let n = fill(&mut a, &mut left);
        if n != fill(&mut b, &mut right) || left[..n] != right[..n] {
            exit(1);
        }
        if n < left.len() {
            break;
        }
    }
    drop((a, b));
    if std::io::stdout().write_all(b"equal\n").is_err() {
        exit(2);
    }
}
