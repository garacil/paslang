// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The loopback workload of examples/httpd. Each task checks three
// responses over one connection, then a fresh client reads the counts.
use axum::{routing::get, serve::ListenerExt, Json, Router};
use serde::{Deserialize, Serialize};
use std::io;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
use tokio::{
    io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader},
    net::{TcpSocket, TcpStream},
    runtime::Builder,
};

static OPENED: AtomicUsize = AtomicUsize::new(0);
static SERVED: AtomicUsize = AtomicUsize::new(0);
static BAD: AtomicUsize = AtomicUsize::new(0);

#[derive(Deserialize, Serialize)]
struct Stats {
    connections: usize,
    requests: usize,
    bad: usize,
}

async fn hello() -> &'static str {
    SERVED.fetch_add(1, Relaxed);
    "hello\n"
}

async fn stats() -> Json<Stats> {
    SERVED.fetch_add(1, Relaxed);
    Json(Stats {
        connections: OPENED.load(Relaxed),
        requests: SERVED.load(Relaxed),
        bad: BAD.load(Relaxed),
    })
}

async fn connect(addr: SocketAddr) -> io::Result<BufReader<TcpStream>> {
    let c = TcpStream::connect(addr).await?;
    c.set_nodelay(true)?;
    Ok(BufReader::with_capacity(1024, c))
}

async fn exchange(c: &mut BufReader<TcpStream>, request: &[u8]) -> io::Result<Vec<u8>> {
    c.get_mut().write_all(request).await?;
    let mut line = String::new();
    c.read_line(&mut line).await?;
    assert_eq!(line, "HTTP/1.1 200 OK\r\n");
    let mut length = None;
    loop {
        line.clear();
        if c.read_line(&mut line).await? == 0 {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        if line == "\r\n" {
            break;
        }
        let (key, value) = line.split_once(':').unwrap();
        if key.eq_ignore_ascii_case("content-length") {
            assert!(length.is_none());
            length = Some(value.trim().parse::<usize>().unwrap());
        }
    }
    let mut body = vec![0; length.unwrap()];
    c.read_exact(&mut body).await?;
    Ok(body)
}

async fn client(addr: SocketAddr) -> io::Result<()> {
    let mut c = connect(addr).await?;
    for _ in 0..3 {
        let body = exchange(&mut c, b"GET /hello HTTP/1.1\r\nHost: self\r\n\r\n").await?;
        assert_eq!(body, b"hello\n");
    }
    Ok(())
}

async fn run(n: usize) -> io::Result<()> {
    let app = Router::new()
        .route("/hello", get(hello))
        .route("/stats.json", get(stats));
    let socket = TcpSocket::new_v4()?;
    socket.set_reuseaddr(true)?;
    socket.bind(([127, 0, 0, 1], 0).into())?;
    let listener = socket.listen(4096)?;
    let addr = listener.local_addr()?;
    let listener = listener.tap_io(|c| {
        c.set_nodelay(true).unwrap();
        OPENED.fetch_add(1, Relaxed);
    });
    let server = tokio::spawn(async move { axum::serve(listener, app).await });
    let clients: Vec<_> = (0..n).map(|_| tokio::spawn(client(addr))).collect();
    for task in clients {
        if !matches!(task.await, Ok(Ok(()))) {
            BAD.fetch_add(1, Relaxed);
        }
    }
    let served = SERVED.load(Relaxed);
    let bad = BAD.load(Relaxed);
    println!(
        "{n} clients, {} requests, {served} served, {bad} bad",
        n * 3
    );
    assert_eq!((served, bad), (3 * n, 0));
    let mut c = connect(addr).await?;
    let request = b"GET /stats.json HTTP/1.1\r\nHost: self\r\nConnection: close\r\n\r\n";
    let counts: Stats = serde_json::from_slice(&exchange(&mut c, request).await?)?;
    println!(
        "stats.json: {} connections, {} requests, {} bad",
        counts.connections, counts.requests, counts.bad
    );
    assert_eq!(
        (counts.connections, counts.requests, counts.bad),
        (n + 1, served + 1, 0)
    );
    server.abort();
    Ok(())
}
fn main() -> io::Result<()> {
    let mut args = std::env::args().skip(1);
    assert_eq!(args.next().as_deref(), Some("-selftest"));
    let n = args
        .next()
        .unwrap_or_else(|| "2000".into())
        .parse()
        .unwrap();
    Builder::new_multi_thread()
        .enable_all()
        .build()?
        .block_on(run(n))
}
