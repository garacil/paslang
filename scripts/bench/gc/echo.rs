// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The twin of echo.paslang (its comment says what it does), with a
// thread where the others have a routine: a read that finds nothing
// blocks its thread in the kernel.
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::thread;

const PAIRS: usize = 64;
const MESSAGES: usize = 2000;
const MSG_LEN: usize = 64;

fn server(mut c: UnixStream) {
    loop {
        let mut buf = vec![0u8; MSG_LEN];
        let n = c.read(&mut buf).unwrap();
        if n == 0 {
            break;
        }
        c.write_all(&buf[..n]).unwrap();
    }
}

fn client(mut c: UnixStream, id: usize) -> usize {
    let mut msg = vec![0u8; MSG_LEN];
    for (i, byte) in msg.iter_mut().enumerate() {
        *byte = (id * 7 + i + 1) as u8;
    }
    let mut sum = 0;
    for n in 0..MESSAGES {
        msg[0] = n as u8;
        msg[MSG_LEN - 1] = (n >> 8) as u8;
        c.write_all(&msg).unwrap();
        let mut reply = vec![0u8; MSG_LEN];
        c.read_exact(&mut reply).unwrap();
        sum += reply[0] as usize + reply[MSG_LEN - 1] as usize;
    }
    sum
}

fn main() {
    let mut args = std::env::args().skip(1);
    let mut cache = Vec::new();
    if let Some(flag) = args.next() {
        assert!(flag == "--retained" && args.next().is_none());
        cache.resize(5 * 1024 * 1024, 0u8);
        for (i, slot) in cache.iter_mut().step_by(4096).enumerate() {
            *slot = (i + 1) as u8;
        }
    }
    let mut servers = Vec::new();
    let mut clients = Vec::new();
    for id in 0..PAIRS {
        let (a, b) = UnixStream::pair().unwrap();
        servers.push(thread::spawn(move || server(a)));
        clients.push(thread::spawn(move || client(b, id)));
    }
    let mut total: usize = clients.into_iter().map(|t| t.join().unwrap()).sum();
    for t in servers {
        t.join().unwrap();
    }
    for &byte in cache.iter().step_by(4096) {
        total += byte as usize;
    }
    println!("{total}");
}
