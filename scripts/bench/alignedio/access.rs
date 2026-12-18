// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::fs::File;
use std::os::unix::fs::{FileExt, OpenOptionsExt};
use std::time::Instant;

const PAGE: usize = 4096;
const SIZE: usize = 64 << 20;

#[repr(align(4096))]
struct Block([u8; PAGE]);

extern "C" {
    fn mmap(p: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn madvise(p: *mut u8, len: usize, advice: i32) -> i32;
    fn munmap(p: *mut u8, len: usize) -> i32;
}

fn main() {
    let mode = std::env::args().nth(1).unwrap();
    let mut setup = 0;
    let elapsed;
    let mut total = 0u64;
    if mode == "read" || mode == "direct" {
        let direct = if cfg!(target_arch = "aarch64") {
            65536
        } else {
            16384
        };
        let (flags, reads) = if mode == "direct" {
            (direct, 4096)
        } else {
            (0, 131072)
        };
        let f = File::options()
            .read(true)
            .custom_flags(flags)
            .open(std::env::args().nth(2).unwrap())
            .unwrap();
        let mut buf = Block([0; PAGE]);
        let start = Instant::now();
        for i in 0..reads {
            assert_eq!(
                f.read_at(&mut buf.0, ((i & 255) * PAGE) as u64).unwrap(),
                PAGE
            );
            total += buf.0[i & 4095] as u64;
        }
        elapsed = start.elapsed().as_nanos();
    } else {
        unsafe {
            let p = mmap(std::ptr::null_mut(), SIZE, 3, 34, -1, 0);
            assert_ne!(p as isize, -1);
            let buf = std::slice::from_raw_parts_mut(p, SIZE);
            if mode == "prefault" {
                let start = Instant::now();
                for part in buf.chunks_mut(16 << 20) {
                    assert_eq!(madvise(part.as_mut_ptr(), part.len(), 23), 0);
                }
                setup = start.elapsed().as_nanos();
            }
            let start = Instant::now();
            for i in 0..SIZE / PAGE {
                buf[i * PAGE] = (i + 1) as u8;
            }
            elapsed = start.elapsed().as_nanos();
            for i in 0..SIZE / PAGE {
                total += buf[i * PAGE] as u64;
            }
            assert_eq!(munmap(p, SIZE), 0);
        }
    }
    println!("{total} {setup} {elapsed}");
}
