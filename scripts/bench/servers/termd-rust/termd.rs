// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The loopback self-test from examples/termd. Every session has a
// reader task, a bounded channel and a separate writer task.
use std::collections::HashMap;
use std::io;
use std::net::SocketAddr;
use std::sync::{LazyLock, Mutex};
use std::time::Duration;
use tokio::{
    io::{AsyncBufReadExt, AsyncWriteExt, BufReader},
    net::{tcp::OwnedWriteHalf, TcpSocket, TcpStream},
    runtime::Builder,
    sync::mpsc,
    time::timeout,
};

#[derive(Default)]
struct State {
    next_id: usize,
    sessions: HashMap<usize, (String, mpsc::Sender<String>)>,
    quit: usize,
}

static STATE: LazyLock<Mutex<State>> = LazyLock::new(|| Mutex::new(State::default()));

async fn writer(mut socket: OwnedWriteHalf, mut rx: mpsc::Receiver<String>) {
    while let Some(mut line) = rx.recv().await {
        if line == "\n" {
            break;
        }
        line.push('\n');
        if socket.write_all(line.as_bytes()).await.is_err() {
            break;
        }
    }
}

async fn session(socket: TcpStream) {
    let (reader, output) = socket.into_split();
    let (tx, rx) = mpsc::channel(64);
    let (id, mut name) = {
        let mut state = STATE.lock().unwrap();
        state.next_id += 1;
        let id = state.next_id;
        let name = format!("guest{id}");
        state.sessions.insert(id, (name.clone(), tx.clone()));
        (id, name)
    };
    tokio::spawn(writer(output, rx));
    let mut input = BufReader::with_capacity(256, reader);
    let mut line = String::new();
    let mut reply = format!("welcome {name}, type help");
    let mut quit = false;
    while tx.send(reply).await.is_ok() {
        line.clear();
        if !matches!(input.read_line(&mut line).await, Ok(n) if n > 0) {
            break;
        }
        let text = line.trim_end_matches(['\r', '\n']);
        let (cmd, arg) = text.split_once(' ').unwrap_or((text, ""));
        reply = match cmd {
            "help" => "help name who echo say count quit".to_string(),
            "name" => {
                if !arg.is_empty() {
                    name = arg.to_owned();
                    STATE.lock().unwrap().sessions.get_mut(&id).unwrap().0 = name.clone();
                }
                format!("you are {name}")
            }
            "echo" => arg.to_string(),
            "count" => STATE.lock().unwrap().sessions.len().to_string(),
            "who" => {
                let mut names = String::new();
                for (other, _) in STATE.lock().unwrap().sessions.values() {
                    names.push_str(other);
                    names.push(' ');
                }
                names
            }
            "say" => {
                let targets: Vec<_> = STATE
                    .lock()
                    .unwrap()
                    .sessions
                    .iter()
                    .filter(|(k, _)| **k != id)
                    .map(|(_, (_, sender))| sender.clone())
                    .collect();
                for target in targets {
                    let _ = target.send(format!("[{name}] {arg}")).await;
                }
                "said".to_string()
            }
            "quit" => {
                quit = true;
                break;
            }
            _ => format!("what? {cmd}"),
        };
    }
    {
        let mut state = STATE.lock().unwrap();
        state.sessions.remove(&id);
        if quit {
            state.quit += 1;
        }
    }
    if quit {
        let _ = tx.send("bye".to_string()).await;
    }
    let _ = tx.send("\n".to_string()).await;
}

async fn greeted(addr: SocketAddr) -> io::Result<BufReader<TcpStream>> {
    for _ in 0..5 {
        let Ok(socket) = TcpStream::connect(addr).await else {
            continue;
        };
        socket.set_nodelay(true)?;
        let mut input = BufReader::with_capacity(256, socket);
        let mut line = String::new();
        if matches!(
            timeout(Duration::from_secs(3), input.read_line(&mut line)).await,
            Ok(Ok(_))
        ) && line.starts_with("welcome ")
            && line.ends_with('\n')
        {
            return Ok(input);
        }
    }
    Err(io::ErrorKind::TimedOut.into())
}

async fn expect(input: &mut BufReader<TcpStream>, cmd: &str, want: &str) -> io::Result<()> {
    input.get_mut().write_all(cmd.as_bytes()).await?;
    let mut line = String::new();
    input.read_line(&mut line).await?;
    assert_eq!(line, want);
    Ok(())
}

async fn client(addr: SocketAddr, id: usize) -> io::Result<()> {
    let mut c = greeted(addr).await?;
    expect(
        &mut c,
        &format!("name user{id}\n"),
        &format!("you are user{id}\n"),
    )
    .await?;
    expect(
        &mut c,
        &format!("echo hello {id}\n"),
        &format!("hello {id}\n"),
    )
    .await?;
    expect(&mut c, "nothing\n", "what? nothing\n").await?;
    expect(&mut c, "quit\n", "bye\n").await
}

async fn run(n: usize) -> io::Result<()> {
    let socket = TcpSocket::new_v4()?;
    socket.set_reuseaddr(true)?;
    socket.bind(([127, 0, 0, 1], 0).into())?;
    let listener = socket.listen(4096)?;
    let addr = listener.local_addr()?;
    let server = tokio::spawn(async move {
        loop {
            let (socket, _) = listener.accept().await.unwrap();
            socket.set_nodelay(true).unwrap();
            tokio::spawn(session(socket));
        }
    });
    let clients: Vec<_> = (1..=n).map(|id| tokio::spawn(client(addr, id))).collect();
    let mut bad = 0;
    for task in clients {
        if !matches!(task.await, Ok(Ok(()))) {
            bad += 1;
        }
    }
    let quit = STATE.lock().unwrap().quit;
    println!("{n} sessions, {quit} quit, {bad} bad");
    assert_eq!((quit, bad), (n, 0));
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
