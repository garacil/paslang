// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::ffi::{c_char, c_int, c_void};
use std::ptr::null_mut;
use std::time::Instant;

type Handle = *mut c_void;
#[link(name = "sqlite3")]
unsafe extern "C" {
    fn sqlite3_open(name: *const c_char, db: *mut Handle) -> c_int;
    fn sqlite3_get_autocommit(db: Handle) -> c_int;
    fn sqlite3_close(db: Handle) -> c_int;
}

#[inline(never)]
unsafe fn work(db: Handle, rounds: i32) -> i64 {
    let mut sum = 0;
    for _ in 0..rounds {
        sum += i64::from(sqlite3_get_autocommit(db));
    }
    sum
}

fn main() {
    let rounds = if std::env::args_os().len() > 1 {
        1
    } else {
        1_000_000
    };
    let mut db = null_mut();
    unsafe {
        assert_eq!(sqlite3_open(c":memory:".as_ptr(), &mut db), 0);
        let start = Instant::now();
        let sum = work(db, rounds);
        let elapsed = start.elapsed().as_nanos();
        assert_eq!(sqlite3_close(db), 0);
        assert_eq!(sum, i64::from(rounds));
        println!("{sum} {elapsed}");
    }
}
