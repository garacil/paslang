// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as frame.paslang and frame.go.
const N: usize = 65536;

struct Node {
    #[allow(dead_code)]
    next: *const Node,
    value: i64,
}

#[inline(never)]
fn fill(nodes: &[Box<Node>], names: &[String]) -> i64 {
    let mut cells: [(&Node, &str); 64] = [(&*nodes[0], ""); 64];
    for r in 1..=1000usize {
        for k in 0..N {
            let j = (k * 7 + r) & (N - 1);
            cells[k & 63].0 = &*nodes[j];
            cells[k & 63].1 = names[j & 255].as_str();
        }
    }
    let mut sum: i64 = 0;
    for k in 0..64 {
        sum += cells[k].0.value * (k & 15) as i64 + cells[k].1.len() as i64;
    }
    sum
}

fn main() {
    let nodes: Vec<Box<Node>> = (0..N)
        .map(|i| Box::new(Node { next: std::ptr::null(), value: i as i64 }))
        .collect();
    let names: Vec<String> = (0..256).map(|i| format!("name {}", i)).collect();
    println!("{}", fill(&nodes, &names));
}
