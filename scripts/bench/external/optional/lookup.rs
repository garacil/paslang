// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::ffi::{c_char, c_int, c_void};
use std::time::Instant;

type Compare = unsafe extern "C" fn(*const u8, *const u8, usize) -> c_int;
unsafe extern "C" {
    fn dlopen(name: *const c_char, flags: c_int) -> *mut c_void;
    fn dlsym(handle: *mut c_void, name: *const c_char) -> *mut c_void;
}

#[inline(never)]
fn work(compare: Compare, a: &[u8], b: &[u8], n: usize, rounds: usize) -> usize {
    let mut count = 0;
    for _ in 0..rounds {
        if unsafe { compare(a.as_ptr(), b.as_ptr(), n) } < 0 {
            count += 1;
        }
    }
    count
}

fn main() {
    let handle = unsafe { dlopen(c"libc.so.6".as_ptr(), 2) };
    assert!(!handle.is_null());
    let addr = unsafe { dlsym(handle, c"memcmp".as_ptr()) };
    assert!(!addr.is_null());
    let compare = unsafe { std::mem::transmute::<*mut c_void, Compare>(addr) };
    let (n, rounds) = if std::env::args_os().len() > 1 {
        (16, 1_000_000)
    } else {
        (65536, 32768)
    };
    let a = vec![0u8; 65536];
    let mut b = vec![0u8; 65536];
    b[n - 1] = 1;
    let start = Instant::now();
    let count = work(compare, &a, &b, n, rounds);
    let elapsed = start.elapsed().as_nanos();
    assert_eq!(count, rounds);
    println!("{count} {elapsed}");
}
