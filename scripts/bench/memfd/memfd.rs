// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::fs::File;
use std::os::fd::{AsRawFd, FromRawFd, IntoRawFd};
use std::time::Instant;

extern "C" {
    fn memfd_create(name: *const u8, flags: u32) -> i32;
    fn fcntl(fd: i32, cmd: i32, ...) -> i32;
    fn mmap(addr: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn munmap(addr: *mut u8, len: usize) -> i32;
    fn close(fd: i32) -> i32;
}

fn create(size: usize) -> File {
    // CLOEXEC | ALLOW_SEALING | NOEXEC_SEAL.
    let fd = unsafe { memfd_create(b"paslang\0".as_ptr(), 11) };
    assert!(fd >= 0);
    let file = unsafe { File::from_raw_fd(fd) };
    file.set_len(size as u64).unwrap();
    // F_ADD_SEALS, SEAL | SHRINK | GROW.
    assert_eq!(unsafe { fcntl(fd, 1033, 7i32) }, 0);
    file
}

fn view(file: &File, size: usize, flags: i32) -> *mut u8 {
    let st = file.metadata().unwrap();
    assert!(st.is_file() && st.len() == size as u64);
    let p = unsafe { mmap(std::ptr::null_mut(), size, 3, flags, file.as_raw_fd(), 0) };
    assert!(!p.is_null() && p as isize != -1);
    p
}

unsafe fn send(src: *mut u8, dst: *mut u8, words: usize, value: u64) -> u64 {
    // End the writable borrow before reading through the other mapping.
    std::slice::from_raw_parts_mut(src.cast::<u64>(), words).fill(value);
    std::slice::from_raw_parts(dst.cast::<u64>(), words)
        .iter()
        .sum()
}

fn cycle(size: usize, n: u64) -> u64 {
    let mut total = 0;
    for i in 1..=n {
        let file = create(size);
        // MAP_SHARED on both views, with MAP_POPULATE on the first.
        let a = view(&file, size, 32769);
        let b = view(&file, size, 1);
        assert_ne!(a, b);
        unsafe {
            assert_eq!(close(file.into_raw_fd()), 0);
            total += send(a, b, size / 8, i);
            total += send(b, a, size / 8, i + 1);
            assert_eq!(munmap(b, size), 0);
            assert_eq!(munmap(a, size), 0);
        }
    }
    total
}

fn main() {
    let mut args = std::env::args().skip(1);
    let size: usize = args.next().unwrap().parse().unwrap();
    let n: u64 = args.next().unwrap().parse().unwrap();
    assert!(size > 0 && size % 8 == 0 && size <= 1048576 && n > 0 && n <= 1000000);
    let start = Instant::now();
    let total = cycle(size, n);
    let elapsed = start.elapsed().as_nanos();
    println!("{} {}", total, elapsed);
}
