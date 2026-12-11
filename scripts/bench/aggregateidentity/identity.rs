// Copyright (C) 2026 Germán Luis Aracil Boned
// SPDX-License-Identifier: GPL-3.0-or-later
use std::ptr;
use std::sync::atomic::{AtomicPtr, Ordering};

type Group = [u64; 64];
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
    let mut group = [0; 64];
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
    let mut group = [0; 64];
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

fn main() {
    let mut args = std::env::args().skip(1);
    let mode = args.next();
    let rounds = args
        .next()
        .and_then(|v| v.parse::<usize>().ok())
        .unwrap_or(0);
    if args.next().is_some()
        || !matches!(mode.as_deref(), Some("local" | "global"))
        || !(1..=1000000).contains(&rounds)
    {
        std::process::exit(2);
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
