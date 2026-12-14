// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Only main accesses the pointer. The corresponding String stays alive until the read.
static mut SAVED: *const u8 = std::ptr::null();

fn run(keep_all: bool) -> usize {
    const WIDTH: usize = 64;
    const BATCHES: usize = 64;
    let sizes = [4095, 4096, 8191, 8192, 16387, 65539, 17, 197];
    let templates: [String; 104] = std::array::from_fn(|i| {
        char::from(65 + (i % 26) as u8)
            .to_string()
            .repeat(sizes[i % 8])
    });
    let count = if keep_all { WIDTH * BATCHES } else { WIDTH };
    let mut retained = vec![String::new(); count];
    let mut rows: [String; WIDTH] = std::array::from_fn(|_| String::new());
    let mut displaced = None;
    let (mut current, mut sum) = (0, 0);
    for batch in 0..BATCHES {
        for row in &mut rows {
            *row = templates[current].clone();
            current = (current + 1) % templates.len();
        }
        for (i, row) in rows.iter_mut().enumerate() {
            let slot = (batch * WIDTH + i) % count;
            if !keep_all && batch == 1 && i == 0 {
                displaced = Some(std::mem::take(&mut retained[slot]));
            }
            retained[slot] = std::mem::take(row);
            let bytes = retained[slot].as_bytes();
            let n = bytes.len();
            if batch == 0 && i == 0 {
                unsafe { SAVED = bytes.as_ptr().add(n / 2) };
            }
            let score = 257 * n
                + usize::from(bytes[0]) * 17
                + usize::from(bytes[n / 2]) * 7
                + usize::from(bytes[n - 1]);
            sum = (sum * 31 + score) & 0x7fffffff;
        }
    }
    for i in 0..WIDTH * BATCHES {
        let bytes = retained[i % count].as_bytes();
        sum = (sum * 31 + bytes.len() + usize::from(bytes[0])) & 0x7fffffff;
    }
    let byte = unsafe { *SAVED };
    assert_eq!(byte, b'A');
    drop(displaced);
    (sum * 31 + usize::from(byte)) & 0x7fffffff
}

fn main() {
    println!(
        "4096 {}",
        run(std::env::args().nth(1).as_deref() == Some("all"))
    );
}
