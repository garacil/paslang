// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::io::{self, Write};
use std::sync::atomic::{AtomicU32, Ordering::*};
use std::time::{Duration, Instant};

extern "C" {
    fn mmap(addr: *mut u8, len: usize, prot: i32, flags: i32, fd: i32, off: i64) -> *mut u8;
    fn munmap(addr: *mut u8, len: usize) -> i32;
    fn read(fd: i32, buf: *mut std::ffi::c_void, n: usize) -> isize;
    fn write(fd: i32, buf: *const std::ffi::c_void, n: usize) -> isize;
    fn close(fd: i32) -> i32;
    fn epoll_create1(flags: i32) -> i32;
    fn epoll_ctl(ep: i32, op: i32, fd: i32, ev: *mut Event) -> i32;
    fn epoll_pwait2(
        ep: i32,
        ev: *mut Event,
        n: i32,
        timeout: *const [i64; 2],
        mask: *const u8,
    ) -> i32;
}

#[repr(C, packed)]
struct Event {
    events: u32,
    data: u64,
}
const PARKED: u32 = 1 << 31;
fn publish(fd: i32, p: &AtomicU32, k: u32) {
    while p.compare_exchange(k - 1, k, AcqRel, Acquire).is_err() {
        let seen = p.load(Acquire);
        if seen == k - 1 {
            continue;
        }
        assert_eq!(seen, (k - 1) | PARKED);
        if p.compare_exchange(seen, k, AcqRel, Acquire).is_ok() {
            loop {
                if unsafe { write(fd, (&1u64 as *const u64).cast(), 8) } == 8 {
                    return;
                }
                match io::Error::last_os_error().raw_os_error() {
                    Some(4) => continue,
                    Some(11) => return,
                    _ => panic!("write"),
                }
            }
        }
    }
}
fn drain(ep: i32, fd: i32, deadline: Instant) -> bool {
    let mut count = 0u64;
    let mut ev = Event { events: 0, data: 0 };
    loop {
        if unsafe { read(fd, (&mut count as *mut u64).cast(), 8) } == 8 {
            return true;
        }
        match io::Error::last_os_error().raw_os_error() {
            Some(4) => continue,
            Some(11) => {}
            _ => panic!("read"),
        }
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return false;
        }
        let ts = [left.as_secs() as i64, left.subsec_nanos() as i64];
        let n = unsafe { epoll_pwait2(ep, &mut ev, 1, &ts, std::ptr::null()) };
        if n == 0 {
            return false;
        }
        if n < 0 && io::Error::last_os_error().raw_os_error() != Some(4) {
            panic!("poll")
        }
    }
}
fn wait(ep: i32, fd: i32, p: &AtomicU32, k: u32, deadline: Instant, mut spins: usize) {
    let prev = k - 1;
    loop {
        let seen = p.load(Acquire);
        if seen == k {
            return;
        }
        assert_eq!(seen, prev);
        if spins % 64 == 0 && Instant::now() >= deadline {
            panic!("timeout")
        }
        if spins > 0 {
            spins -= 1;
            std::hint::spin_loop();
            continue;
        }
        if p.compare_exchange(prev, prev | PARKED, AcqRel, Acquire)
            .is_ok()
        {
            while drain(ep, fd, deadline)
                && p.load(Acquire) == prev | PARKED
                && Instant::now() < deadline
            {}
            if p.load(Acquire) == prev | PARKED
                && p.compare_exchange(prev | PARKED, prev, AcqRel, Acquire)
                    .is_ok()
            {
                panic!("timeout")
            }
        }
    }
}
fn main() {
    let mut args = std::env::args().skip(1).map(|s| s.parse::<i32>().unwrap());
    let mut arg = || args.next().unwrap();
    let (side, mem, rx, tx, tokens, spins) =
        (arg(), arg(), arg(), arg(), arg() as usize, arg() as usize);
    assert!((1..=10000).contains(&tokens));
    let size = 4096 + tokens * 189 * 8;
    let data = unsafe { mmap(std::ptr::null_mut(), size, 3, 1, mem, 0) } as *mut i64;
    assert_ne!(data as isize, -1);
    assert_eq!(unsafe { close(mem) }, 0);
    let req = unsafe { AtomicU32::from_ptr(data.cast()) };
    let rep = unsafe { AtomicU32::from_ptr(data.add(1).cast()) };
    let ep = unsafe { epoll_create1(524288) };
    let mut ev = Event { events: 1, data: 1 };
    assert_eq!(unsafe { epoll_ctl(ep, 1, rx, &mut ev) }, 0);
    println!("ready");
    io::stdout().flush().unwrap();
    if side == 0 {
        let mut gate = String::new();
        io::stdin().read_line(&mut gate).unwrap();
        assert_eq!(gate, "go\n");
    }
    let deadline = Instant::now() + Duration::from_secs(30);
    if side == 1 {
        for k in 1..=tokens * 188 {
            wait(ep, rx, req, k as u32, deadline, spins);
            let x = unsafe { data.add(2).read() };
            assert_eq!(x, k as i64);
            unsafe { data.add(3).write(x * 7) };
            publish(tx, rep, k as u32);
        }
    } else {
        let times = unsafe { std::slice::from_raw_parts_mut(data.add(512), tokens) };
        let trips = unsafe { std::slice::from_raw_parts_mut(data.add(512 + tokens), tokens * 188) };
        let mut k = 0;
        for elapsed in times {
            let start = Instant::now();
            for _ in 0..188 {
                k += 1;
                let stamp = Instant::now();
                unsafe { data.add(2).write(k as i64) };
                publish(tx, req, k as u32);
                wait(ep, rx, rep, k as u32, deadline, spins);
                assert_eq!(unsafe { data.add(3).read() }, (k * 7) as i64);
                trips[k - 1] = stamp.elapsed().as_nanos() as i64;
            }
            *elapsed = start.elapsed().as_nanos() as i64;
        }
    }
    unsafe {
        assert_eq!(munmap(data.cast(), size), 0);
        for fd in [rx, tx, ep] {
            assert_eq!(close(fd), 0)
        }
    }
}
