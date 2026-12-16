// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::ffi::{c_char, c_int, c_void};
use std::ptr::null_mut;
use std::time::Instant;

type Handle = *mut c_void;
#[link(name = "sqlite3")]
unsafe extern "C" {
    fn sqlite3_open(name: *const c_char, db: *mut Handle) -> c_int;
    fn sqlite3_prepare_v2(
        db: Handle,
        sql: *const c_char,
        size: c_int,
        stmt: *mut Handle,
        tail: *mut *const c_char,
    ) -> c_int;
    fn sqlite3_bind_int(stmt: Handle, index: c_int, value: c_int) -> c_int;
    fn sqlite3_step(stmt: Handle) -> c_int;
    fn sqlite3_column_int64(stmt: Handle, col: c_int) -> i64;
    fn sqlite3_finalize(stmt: Handle) -> c_int;
    fn sqlite3_close(db: Handle) -> c_int;
}

#[inline(never)]
unsafe fn work(db: Handle, sql: *const c_char, rounds: i32) -> i64 {
    let mut sum = 0;
    let mut stmt = null_mut();
    for i in 0..rounds {
        assert_eq!(sqlite3_prepare_v2(db, sql, -1, &mut stmt, null_mut()), 0);
        assert_eq!(sqlite3_bind_int(stmt, 1, i), 0);
        assert_eq!(sqlite3_step(stmt), 100);
        sum += sqlite3_column_int64(stmt, 0);
        assert_eq!(sqlite3_step(stmt), 101);
        assert_eq!(sqlite3_finalize(stmt), 0);
    }
    sum
}

fn main() {
    let rounds = if std::env::args_os().len() > 1 {
        1
    } else {
        256
    };
    let mut db = null_mut();
    unsafe {
        assert_eq!(sqlite3_open(c":memory:".as_ptr(), &mut db), 0);
        let sql = c"WITH RECURSIVE t(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM t WHERE n<2048) SELECT sum(n)+?1 FROM t";
        let start = Instant::now();
        let sum = work(db, sql.as_ptr(), rounds);
        let elapsed = start.elapsed().as_nanos();
        assert_eq!(sqlite3_close(db), 0);
        let n = rounds as i64;
        assert_eq!(sum, n * 2098176 + n * (n - 1) / 2);
        println!("{sum} {elapsed}");
    }
}
