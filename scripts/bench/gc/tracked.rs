// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as tracked.paslang and tracked.go.
const N: usize = 65536;

struct Node {
    #[allow(dead_code)]
    next: *const Node,
    value: i64,
}

fn main() {
    let mode = std::env::args().nth(1).unwrap_or_default();
    let nodes: Vec<Box<Node>> = (0..N)
        .map(|i| Box::new(Node { next: std::ptr::null(), value: i as i64 }))
        .collect();
    let mut slots: Vec<&Node> = vec![&*nodes[0]; N];
    let names: Vec<String> = (0..256).map(|i| format!("name {}", i)).collect();
    let mut lines: Vec<&str> = vec![""; N];
    let mut src = vec![0u8; N + 64];
    let mut dst = vec![0u8; N + 64];
    for i in 0..N {
        src[i] = (i * 7) as u8;
    }
    let mut sum: i64 = 0;
    match mode.as_str() {
        "ptr" => {
            for r in 1..=2000usize {
                for i in 0..N {
                    slots[i] = &*nodes[(i * 7 + r) & (N - 1)];
                }
            }
            for i in 0..N {
                sum += slots[i].value * (i & 15) as i64;
            }
        }
        "str" => {
            for r in 1..=1000usize {
                for i in 0..N {
                    lines[i] = names[(i * 7 + r) & 255].as_str();
                }
            }
            for i in 0..N {
                let b = lines[i].as_bytes();
                sum += (b.len() * (i & 15)) as i64 + b[b.len() - 1] as i64;
            }
        }
        "move" => {
            for r in 1..=2000usize {
                let mut i = 0;
                while i < N {
                    let j = (i * 5 + r) & (N - 1);
                    dst[i..i + 64].copy_from_slice(&src[j..j + 64]);
                    i += 64;
                }
            }
            for i in 0..N {
                sum += dst[i] as i64 * (i & 15) as i64;
            }
        }
        _ => {
            for r in 1..=2000usize {
                let mut i = 0;
                while i < N {
                    dst[i..i + 64].fill((r + i) as u8);
                    i += 64;
                }
            }
            for i in 0..N {
                sum += dst[i] as i64 * (i & 15) as i64;
            }
        }
    }
    println!("{}", sum);
}
