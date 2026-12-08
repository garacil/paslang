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

On 2026-12-08, Ryzen 7 4800H, Linux amd64, CPU 10, one runtime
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
