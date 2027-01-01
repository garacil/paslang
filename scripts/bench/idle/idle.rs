// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::io::{ErrorKind, Read, Write};
use std::os::unix::net::UnixStream;
use std::thread;

const CONNS: usize = 4800;
const ROUNDS: usize = 2;
const WIDTH: usize = 64;

/// Two bytes of length and the body.
fn read_frame(c: &mut UnixStream) -> Option<Vec<u8>> {
    let mut head = [0; 2];
    match c.read_exact(&mut head) {
        Err(e) if e.kind() == ErrorKind::UnexpectedEof => return None,
        r => r.unwrap(),
    }
    let n = u16::from_be_bytes(head) as usize;
    assert!(n <= WIDTH);
    let mut data = vec![0; n];
    c.read_exact(&mut data).unwrap();
    Some(data)
}

fn write_frame(c: &mut UnixStream, data: &[u8]) {
    let mut frame = Vec::with_capacity(data.len() + 2);
    frame.extend_from_slice(&(data.len() as u16).to_be_bytes());
    frame.extend_from_slice(data);
    c.write_all(&frame).unwrap();
}

/// Answers each frame with its first byte inverted and, in the second,
/// how many frames of its class the connection has seen.
fn server(mut c: UnixStream) {
    let mut seen = [0i64; 24];
    while let Some(mut data) = read_frame(&mut c) {
        data[0] ^= 255;
        let k = (data[2] / 2 % 24) as usize;
        seen[k] += 1;
        data[1] = seen[k] as u8;
        write_frame(&mut c, &data);
    }
}

fn main() {
    let mut peers = Vec::with_capacity(CONNS);
    let mut threads = Vec::with_capacity(CONNS);
    for _ in 0..CONNS {
        let (a, b) = UnixStream::pair().unwrap();
        peers.push(b);
        threads.push(thread::spawn(move || server(a)));
    }
    let mut msg = [0u8; WIDTH];
    let mut total = 0usize;
    for r in 1..=ROUNDS {
        for (i, c) in peers.iter_mut().enumerate() {
            for (k, b) in msg.iter_mut().enumerate() {
                *b = (i * 7 + r + k + 1) as u8;
            }
            write_frame(c, &msg);
            let mut reply = read_frame(c).unwrap();
            reply[0] ^= 255;
            let same = ((i * 7 + 4) & 255) / 2 % 24 == ((i * 7 + 5) & 255) / 2 % 24;
            msg[1] = if r == 2 && same { 2 } else { 1 };
            assert_eq!(reply, msg);
            total += reply.iter().map(|&b| b as usize).sum::<usize>();
        }
    }
    drop(peers);
    for t in threads {
        t.join().unwrap();
    }
    println!("{total}");
}
