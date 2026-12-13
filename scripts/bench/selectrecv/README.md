# Receiving an integer into a double

Each program alternates a million integers between two buffered channels
of capacity one. Exactly one arm is ready per select. The selected arm
receives an integer, converts it to double and adds it to the sum. All
three programs print 500000500000.

Build from this directory. The Rust twin uses crossbeam-channel 0.5.15
with source-order selection, matching paslang's arm order. Go's select can
choose randomly among ready arms. Here there is exactly one choice.

```sh
paslangc -cpu v3 -o ./select-pas selectrecv.paslang
GOAMD64=v3 go build -o ./select-go selectrecv.go
RUSTFLAGS='-C target-cpu=x86-64-v3' cargo build --locked --release
```

On 2026-12-08, Ryzen 7 4800H, GNU/Linux amd64, CPU 10, one runtime
processor, nine processes per implementation in interleaved order,
wall time including startup and output verification:

| Compiler | Median ms | Range ms |
|---|---:|---:|
| paslangc 1.3.134 | 36.30 | 35.06–39.76 |
| Go 1.27.4 | 84.66 | 82.39–85.69 |
| rustc 1.100.1 | 41.89 | 41.13–44.14 |

The paslang assembly and the Go executable each have two integer receive
slots and convert the selected integer in its arm. Go carries the
converted value in a register into the addition. Paslang stores the
converted double and reads it back for the addition. The Rust executable
has one conversion after dispatch. The disassemblies and REA/Ghidra
decompilations were checked against the three sources. These timings
cover ready buffered channels on one processor.

On the same machine and CPU on 2026-12-08, the two paslang compilers
and the Go and Rust builds above ran in balanced interleaved order.
Each binary had four warmups and 24 timed processes. Every process
printed the expected sum.

| Compiler | Median ms | Range ms |
|---|---:|---:|
| paslangc 1.3.134 | 35.652 | 33.766–38.968 |
| paslangc 1.3.135 | 35.147 | 32.392–36.259 |
| Go 1.27.4 | 79.413 | 77.921–81.050 |
| rustc 1.100.1 | 41.645 | 41.175–43.528 |

Both paslang targets now pass the same integer slot to both arms.
The selector needs no test after the call. A single conversion feeds
the addition in XMM0 on amd64 and D1 on arm64. The Run routine shrank
from 497 to 452 bytes on amd64 and from 544 to 512 on arm64. The two
paslang timing ranges overlap. The arm64 comparison covers code size
and output under QEMU. All timings are native amd64.
