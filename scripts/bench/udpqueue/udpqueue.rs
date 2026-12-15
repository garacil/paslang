// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::net::UdpSocket;
use std::sync::atomic::{AtomicU32, Ordering};
fn main() {
    let r = UdpSocket::bind("127.0.0.1:0").unwrap();
    let s = UdpSocket::bind("127.0.0.1:0").unwrap();
    let dest = r.local_addr().unwrap();
    let packet = [65u8; 4096];
    let mut buf = [0u8; 4096];
    let received = AtomicU32::new(0);
    let mut total = 0usize;
    for _ in 0..8192 {
        assert_eq!(s.send_to(&packet, dest).unwrap(), 4096);
        let (n, _) = r.recv_from(&mut buf).unwrap();
        assert_eq!(n, 4096);
        total += n
            + buf[0] as usize
            + buf[n - 1] as usize
            + received.fetch_add(1, Ordering::AcqRel) as usize;
    }
    println!("{} {}", total, received.load(Ordering::Acquire));
}
