// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// The same work as namedstores.paslang and namedstores.go. A node is
// shared by a reference, as the program outlives it; a text by an Arc,
// the counted reference that threads share.
use std::collections::HashMap;
use std::hint::black_box;
use std::sync::Arc;
use std::time::Instant;

const COUNT: usize = 1024;

struct Node {
    value: i64,
    _next: i64,
}

struct Holder<'a> {
    _pad: [i64; 8],
    node: Option<&'a Node>,
    text: Arc<str>,
}

#[inline(never)]
fn over_slice<'a>(v: &mut Option<&'a Node>, nodes: &[&'a Node], passes: usize) -> i64 {
    let mut sum = 0;
    for _ in 0..passes {
        for n in nodes {
            *v = Some(n);
            sum += v.unwrap().value;
        }
        black_box(&mut *v);
    }
    sum
}

#[inline(never)]
fn over_map<'a>(v: &mut Option<&'a Node>, by_id: &HashMap<i64, &'a Node>, passes: usize) -> i64 {
    let mut sum = 0;
    for _ in 0..passes {
        for (k, n) in by_id {
            *v = Some(n);
            sum += v.unwrap().value + k;
        }
        black_box(&mut *v);
    }
    sum
}

#[inline(never)]
fn over_get<'a>(v: &mut Option<&'a Node>, by_id: &HashMap<i64, &'a Node>, passes: usize) -> i64 {
    let mut sum = 0;
    for _ in 0..passes {
        for k in 0..COUNT as i64 {
            *v = by_id.get(&k).copied();
            if let Some(n) = v {
                sum += n.value;
            }
        }
        black_box(&mut *v);
    }
    sum
}

#[inline(never)]
fn over_text(v: &mut Arc<str>, texts: &HashMap<i64, Arc<str>>, passes: usize) -> i64 {
    let mut sum = 0;
    for _ in 0..passes {
        for k in 0..COUNT as i64 {
            if let Some(t) = texts.get(&k) {
                *v = t.clone();
                sum += v.len() as i64;
            }
        }
        black_box(&mut *v);
    }
    sum
}

#[inline(never)]
fn over_local(nodes: &[&Node], by_id: &HashMap<i64, &Node>, passes: usize) -> i64 {
    let mut sum = 0;
    for _ in 0..passes {
        for n in black_box(nodes) {
            sum += n.value;
        }
        for (k, n) in by_id {
            sum += n.value + k;
        }
        for k in 0..COUNT as i64 {
            if let Some(n) = by_id.get(&k) {
                sum += n.value;
            }
        }
    }
    sum
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let passes: usize = args[2].parse().unwrap();
    let mut nodes: Vec<&Node> = Vec::new();
    let mut by_id = HashMap::new();
    let mut texts: HashMap<i64, Arc<str>> = HashMap::new();
    for i in 0..COUNT as i64 {
        let n: &Node = Box::leak(Box::new(Node { value: i * 3, _next: 0 }));
        nodes.push(n);
        by_id.insert(i, n);
        texts.insert(i, (i * 7).to_string().into());
    }
    let mut h = Box::new(Holder { _pad: [0; 8], node: None, text: "".into() });
    let mut values = COUNT * passes;
    let start = Instant::now();
    let sum = match args[1].as_str() {
        "slice" => over_slice(&mut h.node, &nodes, passes),
        "map" => over_map(&mut h.node, &by_id, passes),
        "get" => over_get(&mut h.node, &by_id, passes),
        "text" => over_text(&mut h.text, &texts, passes),
        _ => {
            values *= 3;
            over_local(&nodes, &by_id, passes)
        }
    };
    let took = start.elapsed();
    println!("{sum}");
    println!("{:.3}", took.as_nanos() as f64 / values as f64);
}
