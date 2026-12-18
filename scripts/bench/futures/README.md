# Futures and timed channel waits

A single caller launches a computation, waits and adds its answer. It
does this 2,048 times. Each input passes through 32 rounds of the same
integer recurrence. The expected sum is 67,077,120. Paslang uses a
future or a fresh buffered channel. Go uses a fresh buffered channel
and a goroutine. Rust uses a native thread and JoinHandle for each
result. The numbers include launch and join, so they reflect the
different scheduling models.

The timer trial performs 32 waits on a channel with no message and
a one millisecond deadline. Paslang uses select with timeout, Go
uses select with time.After and Rust uses recv_timeout. The Paslang
control starts a routine which sleeps and delivers a buffered signal.
The reported duration includes the requested delay.

On an idle GNU/Linux amd64 host supporting GOAMD64=v3, run from
the source root with paslangc, Go, Rust and Python 3 installed.

```sh
src=$PWD/scripts/bench/futures
out=$(mktemp -d)
make -j$(nproc) -C "$out" -f "$src/bench.mk" programs
cd "$out"
taskset -c 4 python3 -IB "$src/measure.py" > samples.csv
```

Choose an available CPU in place of 4. The script runs a warm-up and
12 measured rounds with rotating order, GOMAXPROCS and PASLANG_MAXPROCS
set to 1. Divide the elapsed nanoseconds by count for a per-operation
time. Use the arm target of bench.mk with RUST_ARM set to a compiler
with aarch64-unknown-linux-gnu support for cross builds. QEMU is a
correctness control only.
