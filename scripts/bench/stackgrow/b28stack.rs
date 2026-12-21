// This file is part of paslang.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// GPL version 3 or later; see COPYING. No warranty.
// Standard-library twin of ../b28stack.paslang and ../b28stack.go.
//
// A Rust stack does not move. A thread reserves its whole stack when it
// starts and the kernel gives it pages as they are touched, so deep
// asks for the 256 MiB its million frames need and many starts 2000
// threads of 2 MiB each. black_box keeps the call a call: without it
// the compiler turns the recursion into a loop and no stack is used.

use std::hint::black_box;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::Arc;
use std::thread;

#[inline(never)]
fn down(n: i64) -> i64 {
    if n == 0 {
        0
    } else {
        black_box(down(n - 1)) + (n & 3)
    }
}

fn main() {
    let arg = std::env::args().nth(1).unwrap_or_default();
    let total = match arg.as_str() {
        "deep" => thread::Builder::new()
            .stack_size(256 << 20)
            .spawn(|| {
                let mut sum = 0i64;
                for _ in 0..20 {
                    sum += down(1_000_000);
                }
                sum
            })
            .unwrap()
            .join()
            .unwrap(),
        "many" => {
            let total = Arc::new(AtomicI64::new(0));
            let workers: Vec<_> = (0..2000)
                .map(|_| {
                    let total = Arc::clone(&total);
                    thread::Builder::new()
                        .stack_size(2 << 20)
                        .spawn(move || {
                            total.fetch_add(down(20_000), Ordering::Relaxed);
                        })
                        .unwrap()
                })
                .collect();
            for worker in workers {
                worker.join().unwrap();
            }
            total.load(Ordering::Relaxed)
        }
        _ => {
            println!("b28stack: deep or many");
            std::process::exit(2);
        }
    };
    println!("{}", total);
}
