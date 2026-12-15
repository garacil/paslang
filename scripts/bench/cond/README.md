# Two waiters and one broadcast

The [paslang example](../../../examples/pasroutines/cond.paslang),
[Go program](cond.go) and [Rust program](cond.rs) start two workers.
Each holds a mutex while recording its arrival and checking the release
flag. Waiting releases the mutex and takes it back on return. The main
routine yields until both workers have arrived, sets the flag under
the same mutex and wakes all waiters. The workers add 1 and 2 to a
protected sum. The program waits for both workers and prints `3`.

## Reproduce the comparison

Use an idle GNU/Linux amd64 machine with x86-64-v3 support and an
installed paslang SDK. Run from the repository root and select an
available logical CPU. The output directory must be writable.

```sh
set -eu
out=$PWD/build/cond
mkdir -p "$out/v3"
sdk=$(dirname "$(dirname "$(readlink -f "$(command -v paslangc)")")")
cp "$sdk/lib/paslang/"*.pi "$sdk/lib/paslang/v3/"*.o "$out/v3/"
"$sdk/bin/paslangc" -Fu "$out/v3" -cpu v3 -o "$out/pas" examples/pasroutines/cond.paslang
GOAMD64=v3 go build -trimpath -o "$out/go" scripts/bench/cond/cond.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" scripts/bench/cond/cond.rs
timeout 60 python3 scripts/bench/cond/compare.py "$out" --cpu 10 --rounds 300 > "$out/samples.csv"
```

The driver pins itself and its children to one CPU, sets `GOMAXPROCS`
and `PASLANG_MAXPROCS` to 1, and cycles through all six launch orders.
It discards six warmup rounds. Every run must exit successfully with
[the expected bytes](../../../examples/pasroutines/cond.out) on stdout
and an empty stderr. The CSV records nanoseconds. A single outer timeout
avoids polling for each child to exit.

## Offline installation test on 15 December 2026

The installed SDK from `ebf7275` compiled the same program for x86-64-v3.
The commands above select the optimized unit objects explicitly. The
offline correctness test runs this example separately with the base
objects. On an AMD Ryzen 7 4800H, Linux 6.18.67, CPU 10, with Go 1.27.4
and Rust 1.100.1, the 300 measured runs gave these process times in
microseconds.

| Program | First quartile | Median | Third quartile |
|---|---:|---:|---:|
| paslang | 489 | 537 | 632 |
| Rust | 1,152 | 1,444 | 1,512 |
| Go | 1,591 | 1,658 | 2,019 |

The compiler output and disassembly show the same wait loop in all
three workers. paslang saves the argument on the stack, Go reloads it
after waiting and Rust keeps it in a preserved register. Separate traces
showed one thread creation in paslang, two in Rust and three in Go. These
are single-run observations. The timings cover launch through exit.

## Results on 13 December 2026

AMD Ryzen 7 4800H, Linux 6.18.67, CPU 10, paslang at `390ed4c`, Go 1.27.4
and Rust 1.100.1. Elapsed microseconds per process over 300 measured
rounds, rounded to the nearest microsecond. Lower is faster.

| Program | First quartile | Median | Third quartile |
|---|---:|---:|---:|
| paslang | 463 | 510 | 642 |
| Go | 1,569 | 1,650 | 2,043 |
| Rust | 1,118 | 1,397 | 1,468 |

These numbers include process launch, runtime startup, two workers,
synchronization, output through a pipe and exit. They do not measure
the latency of a broadcast in isolation or sustained server throughput.

In the generated amd64 assembly, paslang checks the stack guard and
saves the worker's argument across the call to `PasCondWait`. The
[condition implementation](../../../src/lib/pasroutines.paslang)
reserves a ticket before unlocking the mutex. It can skip parking if
the notification has already arrived. Go inlines the uncontended mutex
operations and calls `sync.(*Cond).Wait`, which also uses tickets.
Rust uses scoped OS threads. Its worker checks for mutex poisoning
and calls the futex-based condition wait. The paslang and Go workers
run on their respective schedulers. Separate system call traces showed
a single two-byte stdout write from each program.
