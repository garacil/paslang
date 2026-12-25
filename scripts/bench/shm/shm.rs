// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::fs::OpenOptions;
use std::os::fd::AsRawFd;
use std::sync::atomic::{fence, AtomicU64, Ordering::*};
use std::time::Instant;

extern "C" {
    fn mmap(addr: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn munmap(addr: *mut u8, len: usize) -> i32;
    fn clock_gettime(id: i32, ts: *mut i64) -> i32;
}
fn now() -> i64 {
    let mut t = [0; 2];
    assert_eq!(unsafe { clock_gettime(1, t.as_mut_ptr()) }, 0);
    t[0] * 1000000000 + t[1]
}

fn stream(data: &mut [u64], mode: usize, words: usize, n: usize, mask: usize) -> u64 {
    let mut total = 0;
    let mut slot = 0;
    for r in 1..=n {
        for k in 0..=mask {
            slot = if mode < 2 {
                k
            } else {
                (slot * 1664525 + 1013904223) & mask
            };
            let p = &mut data[slot * words..(slot + 1) * words];
            if mode & 1 == 0 {
                for v in p {
                    total += *v
                }
            } else {
                p.fill((k + r) as u64)
            }
        }
    }
    total
}

// Only the process owning the turn borrows the payload.
unsafe fn exchange(data: *mut u64, id: usize, words: usize, n: usize, times: &mut [u64]) -> u64 {
    let turn = AtomicU64::from_ptr(data);
    let ack = AtomicU64::from_ptr(data.add(8));
    let p = data.add(16);
    let mut sum = 0;
    if id == 0 {
        for i in 1..=n {
            let stamp = Instant::now();
            std::slice::from_raw_parts_mut(p, words).fill(i as u64);
            turn.store(i as u64, Release);
            while ack.load(Acquire) != i as u64 {
                std::hint::spin_loop()
            }
            times[i - 1] = stamp.elapsed().as_nanos() as u64;
        }
    } else {
        for i in 1..=n {
            while turn.load(Acquire) != i as u64 {
                std::hint::spin_loop()
            }
            for v in std::slice::from_raw_parts(p, words) {
                sum += *v
            }
            ack.store(i as u64, Release);
        }
    }
    sum
}

fn counter(p: &AtomicU64, mode: usize, n: usize) -> u64 {
    let mut total = 0;
    if mode == 5 {
        for _ in 0..n {
            total += p.fetch_add(1, AcqRel)
        }
    } else {
        for _ in 0..n {
            loop {
                let old = p.load(Acquire);
                if p.compare_exchange(old, old + 1, AcqRel, Acquire).is_ok() {
                    total += old;
                    break;
                }
            }
        }
    }
    total
}

fn snapshot(data: &[AtomicU64], id: usize, writers: usize, words: usize, n: usize) -> (u64, u64) {
    let mut total = 0;
    let mut retries = 0;
    let stride = (words + 8) & !7;
    let data = &data[(id % writers) * 64 * stride..];
    if id < writers {
        for i in 1..=n {
            let p = &data[(i & 63) * stride..][..words + 1];
            p[0].store((i * 2 - 1) as u64, Release);
            for v in &p[1..] {
                v.store(i as u64, Release)
            }
            p[0].store((i * 2) as u64, Release);
        }
    } else {
        for i in 1..=n {
            let p = &data[(i & 63) * stride..][..words + 1];
            loop {
                let first = p[0].load(Acquire);
                if first != 0 && first & 1 == 0 {
                    let mut sum = 0;
                    for v in &p[1..] {
                        sum += v.load(Acquire)
                    }
                    fence(Acquire);
                    if first == p[0].load(Acquire) {
                        assert_eq!(sum, (first >> 1) * words as u64);
                        total += sum;
                        break;
                    }
                }
                retries += 1;
            }
        }
    }
    (total, retries)
}

fn main() {
    let args: Vec<_> = std::env::args().collect();
    let [size, mode, id, count, writers, words, n, mask]: [usize; 8] =
        std::array::from_fn(|i| args[i + 2].parse().unwrap());
    assert!(args[1].starts_with("paslang-shm-") && !args[1].contains('/'));
    assert!(matches!(words, 1 | 8 | 32 | 512 | 8192));
    assert!(mode <= 7 && (1..=4194304).contains(&n) && mask <= 524287);
    assert!(id < count && count <= 33 && writers <= count);
    assert!((mode != 7 || writers > 0) && (mode != 4 || count == 2));
    let needed = match mode {
        0..=3 => (mask + 1) * words,
        4 => 16 + words + n,
        7 => writers * 64 * ((words + 8) & !7),
        _ => 1,
    };
    assert_eq!(size, 4096 + needed * 8);
    let f = OpenOptions::new()
        .read(true)
        .write(true)
        .open(format!("/dev/shm/{}", args[1]))
        .unwrap();
    assert_eq!(f.metadata().unwrap().len(), size as u64);
    unsafe {
        let addr = mmap(std::ptr::null_mut(), size, 3, 1, f.as_raw_fd(), 0);
        assert_ne!(addr as isize, -1);
        drop(f);
        let data = addr.add(4096).cast::<u64>();
        let len = (size - 4096) / 8;
        let mut times = if mode == 4 && id == 0 {
            vec![0; n]
        } else {
            vec![]
        };
        let mut gate = String::new();
        println!("ready");
        std::io::stdin().read_line(&mut gate).unwrap();
        assert_eq!(gate.trim(), "go");
        let ready = AtomicU64::from_ptr(addr.cast());
        ready.fetch_add(1, AcqRel);
        while ready.load(Acquire) != count as u64 {
            std::hint::spin_loop()
        }
        let start = now();
        let (sum, retries) = match mode {
            0..=3 => (
                stream(
                    std::slice::from_raw_parts_mut(data, len),
                    mode,
                    words,
                    n,
                    mask,
                ),
                0,
            ),
            4 => (exchange(data, id, words, n, &mut times), 0),
            5 | 6 => (counter(AtomicU64::from_ptr(data), mode, n), 0),
            7 => snapshot(
                std::slice::from_raw_parts(data.cast(), len),
                id,
                writers,
                words,
                n,
            ),
            _ => panic!(),
        };
        let end = now();
        if !times.is_empty() {
            data.add(16 + words)
                .copy_from_nonoverlapping(times.as_ptr(), n)
        }

        println!("{} {} {} {}", start, end, sum, retries);
        std::io::stdin().read_line(&mut gate).unwrap();
        assert_eq!(munmap(addr, size), 0);
    }
}
