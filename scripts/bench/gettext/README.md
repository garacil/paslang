# Looking up a compiler diagnostic

This test launches a fresh process for each diagnostic. Each program
reads the same little-endian revision 0 Spanish GNU gettext catalog,
checks its tables, lengths, terminators, UTF-8 and key order, searches
the original strings by binary search and writes the translation of
`cannot assign to a constant` plus a newline to a pipe. The paslang
program calls the reader that ships with the tools. The Go and Rust
programs implement the same operations for this single input format.

From the source root on a GNU/Linux amd64 machine with x86-64-v3,
choose an available CPU in place of 10. Run on an idle machine.

~~~sh
make all
out="$PWD/build/lookup"
mkdir -p "$out"
bin/paslangc -Fu "$PWD/build/v3" -cpu v3 -o "$out/pas" scripts/bench/gettext/lookup.paslang
GOAMD64=v3 go build -trimpath -o "$out/go" scripts/bench/gettext/lookup.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" scripts/bench/gettext/lookup.rs
python3 -IB scripts/bench/helptext/compare.py "$out" --cpu 10 --rounds 300 \
  --catalog "$PWD/build/locale" > "$out/samples.csv"
~~~

The driver uses Python's `gettext.GNUTranslations` as an independent
reference. It checks every output byte, standard error and exit status.
Each language gets six warmups. The 300 measured rounds cycle through
all six possible execution orders on one logical CPU. The CSV records
nanoseconds. The following quartiles are in microseconds.

| Compiler on 14 December 2026 | Q1 | Median | Q3 |
|---|---:|---:|---:|
| paslang | 1,025.2 | 1,134.5 | 1,241.3 |
| Rust 1.100.1 | 1,517.2 | 1,704.6 | 1,804.8 |
| Go 1.27.4 | 1,974.6 | 2,333.5 | 2,450.5 |

The host was an AMD Ryzen 7 4800H running Linux 6.18.67. The catalog
held 1,411 messages in 259,042 bytes. Each binary issued one 36-byte
write. The time includes process startup, file access with a warm
filesystem cache, validation, lookup, output and process termination.
These figures do not isolate search speed or predict the throughput of
a long-running service.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation, with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
