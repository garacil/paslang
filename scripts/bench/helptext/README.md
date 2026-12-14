# Sending the compiler's short help to a pipe

A terminal command can emit the whole overview with one write. The
previous compiler made 28 writes, one per line. The new `HelpIndex`
passes the text and the variable fields to a single `WriteLn`. On
amd64, `strace -e write,writev paslangc -h` showed a single 1,055-byte
write, including the final newline. The runtime flushes its 4 KiB
buffer at the end of the statement.

## What the comparison measures

The three small programs receive the same complete `paslangc -h` text
as one argument. They write it unchanged to standard output and exit.
The driver checks every byte, stderr and the exit status. It times
process launch, startup, argument access, output through a pipe and
termination. It obtains the text once before timing. These measurements
do not time compilation, help formatting or sustained stream throughput.

From the repository root on GNU/Linux amd64 with x86-64-v3 support and
an installed SDK, choose an available CPU and run on an idle machine.

~~~sh
out=$PWD/build/helptext
mkdir -p "$out"
cd scripts/bench/helptext
paslangc -cpu v3 -o "$out/pas" helptext.paslang
GOAMD64=v3 go build -trimpath -o "$out/go" helptext.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" helptext.rs
python3 compare.py "$out" --cpu 10 --rounds 300 > "$out/samples.csv"
~~~

## Results on 13 December 2026

AMD Ryzen 7 4800H, one logical CPU, Linux kernel 6.18.67, P789,
Go 1.27.4 and Rust 1.100.1. The driver rotates through all six
orders, discards six warmup rounds and sets `PASLANG_MAXPROCS` and
`GOMAXPROCS` to one. Times in microseconds across 300 measured rounds
per language. Lower is faster.

| Program | First quartile | Median | Third quartile |
|---|---:|---:|---:|
| [paslang](helptext.paslang) | 499 | 523 | 553 |
| [Go](helptext.go) | 1,232 | 1,286 | 1,350 |
| [Rust](helptext.rs) | 961 | 1,045 | 1,107 |

All three programs issued one successful write in separate traces.
In the paslang assembly, `pas_main` saves the argument pointer and
length across the stream lock and passes both to `rt_write`. Unlocking
flushes the buffer. Go reads the pair from `os.Args` and calls
`os.(*File).Write` after inlining `WriteString`. Rust iterates over
owned arguments, releases unused storage and calls `Stdout::write_all`.
The elapsed times include each runtime's startup and the launcher.
They cannot isolate the cost of any one instruction or library call.

## Replaying a distribution notice

To measure the same three programs with a real notice, run this from
the same directory after building the programs above.

~~~sh
python3 compare.py "$out" --cpu 10 --rounds 300 --notice ../../../LICENSE-GO
~~~

On 14 December 2026 on the machine above with the same compiler versions,
each program wrote all 1,453 bytes with one write. The launch-to-exit
medians were 532 µs for paslang, 1,184 µs for Rust and 1,625 µs for Go.
The driver reads the file once outside the timed interval. Each child
receives the same bytes in its first argument. These timings include
process startup and do not measure file reads or installation.
