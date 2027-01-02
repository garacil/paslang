// Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// One thread reads the monotonic clock without a pause while another one
// sleeps 1 ms at a time. usage: clockloop SLEEPS
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration, Instant};

static STOP: AtomicBool = AtomicBool::new(false);

fn main() {
    let wakes: usize = std::env::args().nth(1).map_or(200, |a| a.parse().unwrap());
    let sleeper = thread::spawn(move || {
        let ms = Duration::from_millis(1);
        let mut late = Vec::with_capacity(wakes);
        for _ in 0..wakes {
            let began = Instant::now();
            thread::sleep(ms);
            late.push(began.elapsed().as_nanos() as i64 - 1_000_000);
        }
        STOP.store(true, Ordering::SeqCst);
        late
    });
    let (mut reads, mut back) = (0u64, 0u64);
    let began = Instant::now();
    let mut last = began;
    while !STOP.load(Ordering::SeqCst) {
        let n = Instant::now();
        if n < last {
            back += 1;
        }
        last = n;
        reads += 1;
    }
    let mut late = sleeper.join().unwrap();
    late.sort_unstable();
    println!(
        "wakes {} back {} p50 {} p99 {} max {} reads {} ns {}",
        wakes, back, late[wakes / 2], late[wakes * 99 / 100], late[wakes - 1], reads,
        (last - began).as_nanos()
    );
}
