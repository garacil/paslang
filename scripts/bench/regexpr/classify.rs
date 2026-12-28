// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use regex::Regex;
use std::io::{self, BufRead};
use std::time::Instant;
fn main() {
    let input = io::stdin();
    let mut stream = input.lock().lines().map(Result::unwrap);
    let source = stream.next().unwrap();
    let passes = stream.next().unwrap().parse::<usize>().unwrap();
    let capture = stream.next().unwrap() == "1";
    let lines: Vec<String> = stream.take(2048).collect();
    assert_eq!(lines.len(), 2048);
    let re = Regex::new(&source).unwrap();
    let mut locs = re.capture_locations();
    for s in &lines {
        if capture {
            re.captures_read(&mut locs, s).unwrap();
            for k in 1..4 {
                let (a, b) = locs.get(k).unwrap();
                print!("{a},{b},")
            }
        } else {
            print!("{}", u8::from(re.is_match(s)))
        }
    }
    println!();
    let mut total = 0usize;
    let start = Instant::now();
    if capture {
        for _ in 0..passes {
            for s in &lines {
                re.captures_read(&mut locs, s).unwrap();
                for k in 1..4 {
                    let (a, b) = locs.get(k).unwrap();
                    total += a + b;
                }
            }
        }
    } else {
        for _ in 0..passes {
            for s in &lines {
                total += usize::from(re.is_match(s));
            }
        }
    }
    let elapsed = start.elapsed().as_nanos();
    println!("{}\n{}", total, elapsed);
}
