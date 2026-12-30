// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use serde_json::{Map, Value};

fn page(first: usize) -> Vec<u8> {
    let mut rows = Vec::with_capacity(64);
    for id in first..first + 64 {
        let body = if id & 7 == 0 {
            "new \"message\""
        } else {
            "received"
        };
        let mut row = Map::new();
        row.insert("body".into(), body.into());
        row.insert("id".into(), id.into());
        row.insert("sender".into(), "test@example.org".into());
        row.insert("size".into(), (64 + (id & 255)).into());
        row.insert("time".into(), (1700000000 + id).into());
        rows.push(Value::Object(row));
    }
    serde_json::to_vec(&rows).unwrap()
}

fn main() {
    let count = if std::env::args().len() > 1 { 32 } else { 4096 };
    let mut total = 0;
    for i in 0..count {
        let text = page((i & 31) * 64);
        if count == 32 {
            println!("{}", std::str::from_utf8(&text).unwrap());
        }
        total += text.len() + usize::from(text[i]);
    }
    println!("{total}");
}
