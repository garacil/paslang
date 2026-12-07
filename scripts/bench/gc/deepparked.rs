// This file is part of paslang's benchmarks.
// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// GPL version 3 or later. See COPYING.

// Handlers that sleep where they ran. Sixteen threads, each 30,000
// frames deep with a cell in every frame, wait in their last frame for
// a request, replace the cells of a ring for it and answer. One thread
// sends the requests, one at a time, to each handler in turn. Rust
// frees each cell where it is replaced and collects nothing. The time
// is the wall time of all the requests, taken in batches of 256, and
// the longest batch is given too. Arguments: threads, frames, requests.
use std::hint::black_box;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender};
use std::sync::{Arc, Barrier};
use std::time::Instant;

const RING: usize = 32;
const BATCH: i64 = 256;

struct Cell {
    value: i64,
    tag: i64,
}

static BAD: AtomicI64 = AtomicI64::new(0);

#[inline(never)]
fn make_cell(n: i64) -> Box<Cell> {
    Box::new(Cell { value: n, tag: n * 3 + 7 })
}

fn serve(work: &Receiver<i64>, reply: &SyncSender<i64>, deep: &Barrier) -> i64 {
    let mut cells: Vec<Box<Cell>> = (0..RING as i64).map(make_cell).collect();
    let mut done = 0i64;
    deep.wait();
    loop {
        let n = work.recv().unwrap();
        if n < 0 {
            return done;
        }
        let mut sum = 0i64;
        for (at, c) in cells.iter_mut().enumerate() {
            sum += c.value + c.tag;
            *c = make_cell(n + at as i64);
        }
        done += 1;
        reply.send(sum).unwrap();
    }
}

#[inline(never)]
fn dive(left: i64, work: &Receiver<i64>, reply: &SyncSender<i64>, deep: &Barrier) -> i64 {
    let keep = black_box(make_cell(left));
    let result = if left == 0 {
        serve(work, reply, deep)
    } else {
        dive(left - 1, work, reply, deep)
    };
    if keep.tag != left * 3 + 7 {
        BAD.fetch_add(1, Ordering::Relaxed);
    }
    result
}

// The requests, one at a time: the sum of the answers and the longest
// batch.
#[inline(never)]
fn drive(count: i64, work: &[SyncSender<i64>], reply: &Receiver<i64>) -> (i64, u128) {
    let (mut sum, mut longest, mut sent) = (0i64, 0u128, 0i64);
    while sent < count {
        let began = Instant::now();
        for _ in 0..BATCH {
            work[(sent as usize) % work.len()].send(sent).unwrap();
            sum += reply.recv().unwrap();
            sent += 1;
        }
        let took = began.elapsed().as_nanos();
        if took > longest {
            longest = took;
        }
    }
    (sum, longest)
}

fn argument(n: usize, def: i64) -> i64 {
    match std::env::args().nth(n) {
        None => def,
        Some(s) => match s.parse::<i64>() {
            Ok(v) if v > 0 => v,
            _ => std::process::exit(1),
        },
    }
}

fn main() {
    let threads = argument(1, 16) as usize;
    let frames = argument(2, 30000);
    let requests = (argument(3, 400000) + BATCH - 1) / BATCH * BATCH;
    let deep = Arc::new(Barrier::new(threads + 1));
    let (reply_in, reply_out) = sync_channel::<i64>(1);
    let mut work = Vec::new();
    let mut handles = Vec::new();
    for _ in 0..threads {
        let (work_in, work_out) = sync_channel::<i64>(1);
        work.push(work_in);
        let (deep, reply_in) = (deep.clone(), reply_in.clone());
        handles.push(
            std::thread::Builder::new()
                .stack_size(256 << 20)
                .spawn(move || dive(frames, &work_out, &reply_in, &deep))
                .unwrap(),
        );
    }
    deep.wait();
    let began = Instant::now();
    let (total, worst) = drive(requests, &work, &reply_out);
    let elapsed = began.elapsed().as_nanos();
    for w in &work {
        w.send(-1).unwrap();
    }
    let mut served = 0i64;
    for h in handles {
        served += h.join().unwrap();
    }
    if BAD.load(Ordering::Relaxed) != 0 || served != requests {
        std::process::exit(2);
    }
    println!("checksum {}", total);
    println!("cycles 0");
    println!("paused_ns 0");
    println!("pause_max_ns 0");
    println!("worst_batch_ns {}", worst);
    println!("elapsed_ns {}", elapsed);
}
