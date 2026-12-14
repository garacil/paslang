// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A client for the fixed, single-continue session in compare.py.
use std::io::{self, BufRead, BufReader, Write};
use std::os::linux::net::SocketAddrExt;
use std::os::unix::net::{SocketAddr, UnixStream};

fn main() -> io::Result<()> {
    let name = std::env::args().nth(1).unwrap();
    let addr = SocketAddr::from_abstract_name(&name.as_bytes()[1..])?;
    let socket = UnixStream::connect_addr(&addr)?;
    let mut input = BufReader::new(&socket);
    let mut line = String::new();
    let mut expect = |text: &str| -> io::Result<()> {
        line.clear();
        input.read_line(&mut line)?;
        assert_eq!(line, text);
        Ok(())
    };
    expect("paslang debugger\n")?;
    (&socket).write_all(b"stopped\n")?;
    expect("g1 stopped at main example.paslang:26\n")?;
    expect("ok\n")?;
    (&socket).write_all(b"list example.paslang:26 1\n")?;
    expect("26\t  work;\n")?;
    expect("ok\n")?;
    print!("paslang debugger: help for the commands\ng1 stopped at main example.paslang:26\n=>   26    work;\n(pasdbg) ");
    io::stdout().flush()?;
    line.clear();
    io::stdin().read_line(&mut line)?;
    assert_eq!(line, "c\n");
    println!("c");
    (&socket).write_all(b"continue g1\n")?;
    line.clear();
    if input.read_line(&mut line)? != 0 {
        assert_eq!(line, "ok\n");
        (&socket).write_all(b"wait 200\n")?;
        line.clear();
        assert_eq!(input.read_line(&mut line)?, 0);
    }
    println!("the program ended");
    Ok(())
}
