// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::sync::mpsc::{sync_channel, Receiver, SyncSender};
use std::thread;
use std::time::Instant;

const PAIRS: usize = 64;
const BATCHES: usize = 32;
const REQUESTS: usize = BATCHES * 131;
const WIDTH: usize = 64;
const ENTRIES: usize = PAIRS * BATCHES;
const SLOTS: usize = 75 * 1024;

fn read(c: &mut UnixStream) -> Vec<u8> {
    let mut buf = vec![0; WIDTH];
    c.read_exact(&mut buf).unwrap();
    buf
}

fn writer(queue: Receiver<Vec<u8>>, ack: Vec<SyncSender<u8>>) -> Vec<Vec<u8>> {
    let mut journal = Vec::with_capacity(ENTRIES);
    for _ in 0..ENTRIES {
        let item = queue.recv().unwrap();
        let (id, tag) = (item[2] as usize, item[0]);
        journal.push(item);
        ack[id].send(tag).unwrap();
    }
    journal
}

fn server(mut c: UnixStream, mut state: Vec<u8>, queue: SyncSender<Vec<u8>>, ack: Receiver<u8>) {
    for _ in 0..REQUESTS {
        let mut s = read(&mut c);
        let n = s[0] as usize + 256 * s[1] as usize;
        let k = n % 75 * 1024 + n / 75;
        match s[3] {
            130 => {
                queue.send(s.clone()).unwrap();
                assert_eq!(ack.recv().unwrap(), s[0]);
            }
            0..=79 => state[k] = s[WIDTH - 1],
            _ if n < 75 => s[WIDTH - 1] = 0,
            _ => s[WIDTH - 1] = state[k - 1],
        }
        c.write_all(&s).unwrap();
    }
}

fn client(mut c: UnixStream, id: usize) -> (usize, [u128; BATCHES]) {
    let mut msg = [0u8; WIDTH];
    for (i, b) in msg.iter_mut().enumerate() {
        *b = (id * 7 + i + 1) as u8;
    }
    msg[2] = id as u8;
    let (mut sum, mut count) = (0, 0);
    let mut times = [0; BATCHES];
    for n in 0..REQUESTS {
        let k = (n + id) % 131;
        msg[0] = n as u8;
        msg[1] = (n >> 8) as u8;
        msg[3] = k as u8;
        msg[WIDTH - 1] = (n + 3 * id) as u8;
        let start = (k == 130).then(Instant::now);
        c.write_all(&msg).unwrap();
        let reply = read(&mut c);
        if let Some(t) = start {
            times[count] = t.elapsed().as_nanos();
            count += 1;
        }
        if (80..130).contains(&k) {
            msg[WIDTH - 1] = if n < 75 { 0 } else { (n - 75 + 3 * id) as u8 };
        }
        assert_eq!(reply, msg);
        sum += reply[WIDTH - 1] as usize;
    }
    assert_eq!(count, BATCHES);
    (sum, times)
}

fn main() {
    let (tx, rx) = sync_channel(PAIRS);
    let (ack, responses): (Vec<_>, Vec<_>) = (0..PAIRS).map(|_| sync_channel(1)).unzip();
    let states = vec![vec![0u8; SLOTS]; PAIRS];
    let log = thread::spawn(move || writer(rx, ack));
    let mut servers = Vec::new();
    let mut clients = Vec::new();
    for (id, (state, reply)) in states.into_iter().zip(responses).enumerate() {
        let (a, b) = UnixStream::pair().unwrap();
        let q = tx.clone();
        servers.push(thread::spawn(move || server(a, state, q, reply)));
        clients.push(thread::spawn(move || client(b, id)));
    }
    let results: Vec<_> = clients.into_iter().map(|t| t.join().unwrap()).collect();
    for t in servers {
        t.join().unwrap();
    }
    let journal = log.join().unwrap();
    let total = results.iter().map(|r| r.0).sum::<usize>()
        + journal.iter().flatten().map(|&b| b as usize).sum::<usize>();
    let mut out = io::BufWriter::new(io::stdout().lock());
    writeln!(out, "{total}").unwrap();
    for (_, row) in results {
        for ns in row {
            writeln!(out, "{ns}").unwrap();
        }
    }
    out.flush().unwrap();
}
