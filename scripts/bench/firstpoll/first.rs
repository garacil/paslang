// Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Time two successive socketpair echoes. Each peer runs on a native thread.
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::thread;
use std::time::Instant;

const MSG_LEN: usize = 64;

fn exchange() -> (u128, usize) {
    let start = Instant::now();
    let (mut a, mut b) = UnixStream::pair().unwrap();
    let server = thread::spawn(move || {
        let mut data = vec![0; MSG_LEN];
        a.read_exact(&mut data).unwrap();
        a.write_all(&data).unwrap();
    });
    let client = thread::spawn(move || {
        let mut msg = vec![0; MSG_LEN];
        for (i, byte) in msg.iter_mut().enumerate() {
            *byte = (i + 1) as u8;
        }
        b.write_all(&msg).unwrap();
        let mut reply = vec![0; MSG_LEN];
        b.read_exact(&mut reply).unwrap();
        assert_eq!(reply, msg);
        let ns = start.elapsed().as_nanos();
        (ns, reply[0] as usize + reply[MSG_LEN - 1] as usize)
    });
    let result = client.join().unwrap();
    server.join().unwrap();
    result
}

fn main() {
    let (first, a) = exchange();
    let (second, b) = exchange();
    println!("{first} {second}");
    println!("{}", a + b);
}
