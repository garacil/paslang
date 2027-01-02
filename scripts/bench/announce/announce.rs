// Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// A thread announces that it will wait, gives its turn away first in the
// turn case, and waits until the other one has left it a value.
// usage: announce park|turn WAITS
use std::ptr;
use std::sync::atomic::{AtomicI64, AtomicPtr, Ordering};
use std::thread::{self, Thread};
use std::time::Instant;

struct Waiter {
    next: *mut Waiter,
    thread: Thread,
}

static STACK: AtomicPtr<Waiter> = AtomicPtr::new(ptr::null_mut());
static GIVEN: AtomicI64 = AtomicI64::new(0);

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let turn = args[1] == "turn";
    let waits: i64 = args[2].parse().unwrap();
    let began = Instant::now();
    let waiter = thread::spawn(move || {
        let me = Box::into_raw(Box::new(Waiter { next: ptr::null_mut(), thread: thread::current() }));
        let (mut wrong, mut sum) = (0i64, 0i64);
        for i in 1..=waits {
            let mut head = STACK.load(Ordering::Relaxed);
            loop {
                unsafe { (*me).next = head };
                match STACK.compare_exchange_weak(head, me, Ordering::AcqRel, Ordering::Relaxed) {
                    Ok(_) => break,
                    Err(now) => head = now,
                }
            }
            if turn {
                thread::yield_now();
            }
            // park may return for no reason, so look at the value too
            while GIVEN.load(Ordering::Acquire) < i {
                thread::park();
            }
            let given = GIVEN.load(Ordering::Relaxed);
            if given != i {
                wrong += 1;
            }
            sum += given;
        }
        (wrong, sum)
    });
    thread::spawn(move || {
        for i in 1..=waits {
            let mut w = STACK.swap(ptr::null_mut(), Ordering::AcqRel);
            while w.is_null() {
                thread::yield_now();
                w = STACK.swap(ptr::null_mut(), Ordering::AcqRel);
            }
            if turn {
                thread::yield_now();
            }
            GIVEN.store(i, Ordering::Release);
            unsafe { (*w).thread.unpark() };
        }
    });
    let (wrong, sum) = waiter.join().unwrap();
    println!("waits {} wrong {} sum {} ns {}", waits, wrong, sum, began.elapsed().as_nanos());
}
