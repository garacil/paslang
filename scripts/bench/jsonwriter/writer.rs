// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use serde::ser::{SerializeMap, Serializer};
use std::time::Instant;

fn checked(bytes: &[u8]) -> &str {
    if bytes.is_ascii() {
        // SAFETY: ASCII is a subset of I-JSON's Unicode repertoire.
        return unsafe { std::str::from_utf8_unchecked(bytes) };
    }
    let s = std::str::from_utf8(bytes).unwrap();
    assert!(!s
        .chars()
        .any(|c| matches!(c as u32, 0xfdd0..=0xfdef) || (c as u32 & 0xffff) >= 0xfffe));
    s
}
struct Group<'a> {
    keys: &'a [Vec<u8>],
    values: &'a [Vec<u8>],
}

impl serde::Serialize for Group<'_> {
    fn serialize<S: Serializer>(&self, ser: S) -> Result<S::Ok, S::Error> {
        let mut m = ser.serialize_map(Some(self.keys.len()))?;
        for (i, (key, value)) in self.keys.iter().zip(self.values).enumerate() {
            let name = checked(key);
            // serde_json accepts duplicates. Match the other writers' policy.
            assert!(!self.keys[..i].contains(key));
            m.serialize_entry(name, checked(value))?;
        }
        m.end()
    }
}

fn encode(buf: &mut Vec<u8>, keys: &[Vec<u8>], values: &[Vec<u8>], nested: bool) {
    let mut w = serde_json::Serializer::new(&mut *buf);
    if nested {
        let mut m = w.serialize_map(Some(2)).unwrap();
        m.serialize_entry(
            "source",
            &Group {
                keys: &keys[..6],
                values: &values[..6],
            },
        )
        .unwrap();
        m.serialize_entry(
            "target",
            &Group {
                keys: &keys[6..],
                values: &values[6..],
            },
        )
        .unwrap();
        m.end().unwrap();
    } else {
        serde::Serialize::serialize(&Group { keys, values }, &mut w).unwrap();
    }
    buf.push(b'\n');
}

fn main() {
    let mut args = std::env::args_os().skip(1);
    let rounds: usize = args.next().unwrap().to_str().unwrap().parse().unwrap();
    let nested = args.next().unwrap() == "nested";
    let mut keys = Vec::new();
    let mut values = Vec::new();
    for _ in 0..12 {
        keys.push(args.next().unwrap().into_encoded_bytes());
        values.push(args.next().unwrap().into_encoded_bytes());
    }
    values.extend_from_within(..);
    let mut buf = Vec::new();
    let mut s = Vec::new();
    let mut hash = 0;
    let start = Instant::now();
    for r in 0..rounds {
        buf.clear();
        let shift = r % 12;
        encode(&mut buf, &keys, &values[shift..shift + 12], nested);
        s.clone_from(&buf);
        hash += s.len() + s[r & 255] as usize;
        if rounds <= 12 {
            print!("{}", std::str::from_utf8(&s).unwrap())
        }
    }
    println!("{} {}", hash, start.elapsed().as_nanos());
}
