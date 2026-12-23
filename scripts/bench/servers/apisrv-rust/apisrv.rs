// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The loopback self-test from examples/apisrv, one async task per
// connection and three sequential HTTP/1.1 requests per client.
use axum::{
    extract::Path,
    http::StatusCode,
    routing::{get, post},
    serve::ListenerExt,
    Json, Router,
};
use serde::{Deserialize, Serialize};
use std::io;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicUsize, Ordering};
use tokio::{
    io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader},
    net::{TcpSocket, TcpStream},
    runtime::Builder,
    sync::oneshot,
};

static SERVED: AtomicUsize = AtomicUsize::new(0);

#[derive(Deserialize, Serialize)]
struct Item {
    id: i64,
    name: String,
}

async fn hello() -> &'static str {
    SERVED.fetch_add(1, Ordering::Relaxed);
    "hello\n"
}

async fn get_item(Path(id): Path<i64>) -> Json<Item> {
    SERVED.fetch_add(1, Ordering::Relaxed);
    Json(Item {
        id,
        name: format!("item {id}"),
    })
}

async fn add_item(Json(mut item): Json<Item>) -> (StatusCode, Json<Item>) {
    SERVED.fetch_add(1, Ordering::Relaxed);
    item.id += 1;
    (StatusCode::CREATED, Json(item))
}

async fn exchange(
    c: &mut BufReader<TcpStream>,
    request: &str,
    status: &str,
    want: &str,
) -> io::Result<()> {
    c.get_mut().write_all(request.as_bytes()).await?;
    let mut line = String::new();
    c.read_line(&mut line).await?;
    assert_eq!(line, status);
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
    assert_eq!(length, Some(want.len()));
    let mut body = vec![0; want.len()];
    c.read_exact(&mut body).await?;
    assert_eq!(body, want.as_bytes());
    Ok(())
}

async fn client(addr: SocketAddr, id: usize) -> io::Result<()> {
    let stream = TcpStream::connect(addr).await?;
    stream.set_nodelay(true)?;
    let mut c = BufReader::with_capacity(1024, stream);
    let ok = "HTTP/1.1 200 OK\r\n";
    exchange(
        &mut c,
        "GET /hello HTTP/1.1\r\nHost: self\r\n\r\n",
        ok,
        "hello\n",
    )
    .await?;
    exchange(
        &mut c,
        &format!("GET /api/items/{id} HTTP/1.1\r\nHost: self\r\n\r\n"),
        ok,
        &format!(r#"{{"id":{id},"name":"item {id}"}}"#),
    )
    .await?;
    let body = format!(r#"{{"id":{id},"name":"new"}}"#);
    let request = format!("POST /api/items HTTP/1.1\r\nHost: self\r\nContent-Type: application/json\r\nContent-Length: {}\r\n\r\n{body}",body.len());
    exchange(
        &mut c,
        &request,
        "HTTP/1.1 201 Created\r\n",
        &format!(r#"{{"id":{},"name":"new"}}"#, id + 1),
    )
    .await
}

async fn run(n: usize) -> io::Result<()> {
    let app = Router::new()
        .route("/hello", get(hello))
        .route("/api/items/{id}", get(get_item))
        .route("/api/items", post(add_item));
    let socket = TcpSocket::new_v4()?;
    socket.set_reuseaddr(true)?;
    socket.bind(([127, 0, 0, 1], 0).into())?;
    let listener = socket.listen(4096)?;
    let addr = listener.local_addr()?;
    let listener = listener.tap_io(|c| c.set_nodelay(true).unwrap());
    let (tx, rx) = oneshot::channel();
    let server = tokio::spawn(async move {
        axum::serve(listener, app)
            .with_graceful_shutdown(async { rx.await.unwrap() })
            .await
    });
    let clients: Vec<_> = (1..=n).map(|id| tokio::spawn(client(addr, id))).collect();
    let mut bad = 0;
    for task in clients {
        if !matches!(task.await, Ok(Ok(()))) {
            bad += 1;
        }
    }
    tx.send(()).unwrap();
    server.await??;
    let served = SERVED.load(Ordering::Relaxed);
    println!(
        "{n} clients, {} requests, {served} served, {bad} bad",
        n * 3
    );
    assert_eq!((served, bad), (3 * n, 0));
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
