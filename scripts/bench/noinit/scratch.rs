// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::{hint::black_box, mem::MaybeUninit, time::Instant};

type Block = [f32; 8192];
static BACKING: Block = [0.; 8192];

#[inline(never)]
fn accept(p: *const Block) {
    if black_box(p).is_null() {
        std::process::exit(1);
    }
}

#[inline(never)]
fn global_address() {
    accept(&BACKING);
}

#[inline(never)]
fn local_address() {
    let a = [0.; 8192];
    accept(&a);
}

#[inline(never)]
fn scratch_address() {
    let a = MaybeUninit::<Block>::uninit();
    accept(a.as_ptr());
}

#[inline(never)]
fn ends(a: &Block) -> i64 {
    a[0] as i64 + a[8191] as i64
}

#[inline(never)]
fn overwrite(source: &mut Block, k: usize) -> i64 {
    let mut a = MaybeUninit::<Block>::uninit();
    source[0] = (k & 255) as f32;
    // The whole array is written before the first reference to its contents.
    unsafe {
        a.as_mut_ptr().copy_from_nonoverlapping(source, 1);
        ends(black_box(a.assume_init_ref()))
    }
}

fn main() {
    let mode = std::env::args().nth(1).unwrap();
    let count: usize = std::env::args().nth(2).unwrap().parse().unwrap();
    let mut source: Block = std::array::from_fn(|i| (i & 255) as f32);
    let mut sum = overwrite(&mut source, 0) - 255;
    let start = Instant::now();
    match mode.as_str() {
        "global" => (0..count).for_each(|_| global_address()),
        "local" => (0..count).for_each(|_| local_address()),
        "scratch" => (0..count).for_each(|_| scratch_address()),
        "copy" => (0..count).for_each(|i| sum += overwrite(&mut source, i)),
        _ => std::process::exit(2),
    }
    let elapsed = start.elapsed().as_nanos();
    println!("{sum} {elapsed}");
}
