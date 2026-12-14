// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
use std::io::{self, Write};

fn main() -> io::Result<()> {
    let help = std::env::args().nth(1).unwrap();
    io::stdout().write_all(help.as_bytes())
}
