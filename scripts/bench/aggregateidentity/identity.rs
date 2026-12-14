// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::ptr;
use std::sync::atomic::{AtomicPtr, Ordering};

use std::time::{Duration, Instant};

const WIDTH: usize = 64;
type Group = [u64; WIDTH];
struct Holder {
    value: *const Group,
}
struct Published {
    value: AtomicPtr<Group>,
}
static PUBLISHED: Published = Published {
    value: AtomicPtr::new(ptr::null_mut()),
};

#[inline(never)]
fn fill(group: &mut Group, mut seed: u64) {
    for (i, dst) in group.iter_mut().enumerate() {
        seed = (seed * 33 + i as u64 + 17) & 0x7fffffff;
        *dst = seed;
    }
}

#[inline(never)]
fn score(group: &Group) -> u64 {
    let mut value = 0;
    for &word in group {
        value = (value >> 1) ^ word;
    }
    value
}

#[inline(never)]
fn matches(a: *const Group, b: *const Group) -> bool {
    ptr::eq(a, b)
}

#[inline(never)]
fn published_step(seed: u64) -> u64 {
    let mut group = [0; WIDTH];
    PUBLISHED
        .value
        .store(ptr::from_ref(&group).cast_mut(), Ordering::Relaxed);
    fill(&mut group, seed);
    let result = score(&group);
    if !matches(
        PUBLISHED.value.load(Ordering::Relaxed),
        ptr::from_ref(&group),
    ) {
        std::process::exit(3);
    }
    PUBLISHED.value.store(ptr::null_mut(), Ordering::Relaxed);
    result
}

#[inline(never)]
fn local_step(seed: u64) -> u64 {
    let mut group = [0; WIDTH];
    let h = Holder {
        value: ptr::from_ref(&group),
    };
    fill(&mut group, seed);
    let result = score(&group);
    if !matches(h.value, ptr::from_ref(&group)) {
        std::process::exit(3);
    }
    result
}

fn measure_phases(rounds: usize) {
    const CAPACITY: usize = 128;
    let mut rows = vec![[0; WIDTH]; CAPACITY];
    let mut scores = [0; CAPACITY];
    let (mut fill_time, mut score_time) = (Duration::ZERO, Duration::ZERO);
    let mut digest = 7u64;
    let mut done = 0;
    while done < rounds {
        let count = CAPACITY.min(rounds - done);
        let start = Instant::now();
        for (lane, row) in rows[..count].iter_mut().enumerate() {
            fill(row, (7 + done + lane) as u64);
        }
        fill_time += start.elapsed();
        let start = Instant::now();
        for (out, row) in scores[..count].iter_mut().zip(&rows[..count]) {
            *out = score(row);
        }
        score_time += start.elapsed();
        for (&sum, row) in scores[..count].iter().zip(&rows[..count]) {
            digest = ((digest ^ sum) * 16777619) & 0x7fffffff;
            for &word in row {
                digest = ((digest ^ word) * 16777619) & 0x7fffffff;
            }
        }
        done += count;
    }
    println!("{rounds} {digest}");
    println!(
        "fill_ns {} score_ns {}",
        fill_time.as_nanos(),
        score_time.as_nanos()
    );
}

fn main() {
    let mut args = std::env::args().skip(1);
    let mode = args.next();
    let rounds = args
        .next()
        .and_then(|v| v.parse::<usize>().ok())
        .unwrap_or(0);
    if args.next().is_some()
        || !matches!(mode.as_deref(), Some("local" | "global" | "phases"))
        || !(1..=1000000).contains(&rounds)
    {
        std::process::exit(2);
    }
    if mode.as_deref() == Some("phases") {
        measure_phases(rounds);
        return;
    }
    let mut seed = 7;
    if mode.as_deref() == Some("global") {
        for _ in 0..rounds {
            seed = published_step(seed);
        }
    } else {
        for _ in 0..rounds {
            seed = local_step(seed);
        }
    }
    println!("{rounds} {seed}");
}
