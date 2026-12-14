// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
// Same two waiters and broadcast as examples/pasroutines/cond.paslang.
use std::sync::{Condvar, Mutex};
use std::thread;

#[derive(Default)]
struct State {
    arrived: i64,
    released: bool,
    total: i64,
}

fn waiter(mu: &Mutex<State>, ready: &Condvar, k: i64) {
    let mut state = mu.lock().unwrap();
    state.arrived += 1;
    while !state.released {
        state = ready.wait(state).unwrap();
    }
    state.total += k;
}

fn main() {
    let mu = Mutex::new(State::default());
    let ready = Condvar::new();
    thread::scope(|scope| {
        scope.spawn(|| waiter(&mu, &ready, 1));
        scope.spawn(|| waiter(&mu, &ready, 2));
        let mut state = mu.lock().unwrap();
        while state.arrived < 2 {
            drop(state);
            thread::yield_now();
            state = mu.lock().unwrap();
        }
        state.released = true;
        ready.notify_all();
    });
    println!("{}", mu.into_inner().unwrap().total);
}
