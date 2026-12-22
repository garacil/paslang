# SQLite through the C ABI

Each program opens an in-memory database and times 256 complete queries.
Each query prepares the same recursive SQL expression, binds the iteration
number, sums the integers 1 through 2,048, reads the result, checks for
the end of the rows and finalizes the statement. Opening and closing the
database are outside the timed interval. The output is the checksum
(`537165696`) and elapsed nanoseconds. Pass any argument for a single
verification run with checksum `2098176`.

On Linux x86-64-v3 with SQLite development files installed, build from
this directory with the installed compiler and run on the same core.

```sh
paslangc -cpu v3 -o /tmp/query-paslang query.paslang
GOAMD64=v3 CGO_ENABLED=1 go build -p "$(nproc)" -trimpath -o /tmp/query-go query.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o /tmp/query-rust query.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for lang in paslang rust go
do
    taskset -c 10 /tmp/query-"$lang"
done
```

Choose an available CPU on your machine, keep its SMT sibling idle and
verify that all three programs load the same libsqlite3.so.0. Warm up each
program twice, then rotate execution order over all six permutations four
times. Report the median and quartiles of the internal times. This measures
a complete SQLite workload, including the cost of the calls across the ABI.
Use emulation for correctness checks only.

## Using a generated binding

Run this from the same directory with Clang and the SQLite header installed.
The temporary client uses the same loop and queries. The generated interface
uses `Pointer` for the two output arguments, so the client supplies their
addresses. Review the diagnostics. SQLite also declares callbacks and
variadic functions that this workload does not use.

```sh
(
  set -eu
  d=$(mktemp -d)
  trap 'rm -rf "$d"' EXIT
  sed -e '/^function sqlite3_open/,/^function sqlite3_close/c\uses sqlapi;' \
      -e 's/-1, stmt, nil/-1, @stmt, nil/' -e 's/), db)/), @db)/' \
      query.paslang > "$d/query.paslang"
  cd "$d"
  pasbind -unit sqlapi -lib libsqlite3.so.0 -prefix sqlite3_ /usr/include/sqlite3.h
  paslangc -c -cpu v3 sqlapi.paslang
  paslangc -Fu . -cpu v3 -o query query.paslang
  PASLANG_MAXPROCS=1 ./query one
  PASLANG_MAXPROCS=1 ./query
)
```

## Full SQLite queries on the Ryzen 9 5950X (P873)

On December 22, 2026, the three original clients above ran the same
256 queries on CPU 4 with boost off, one process at a time. Paslang
and Go each used one scheduler processor. The SQLite builds used x86-64-v3
on native amd64 with glibc 2.44 and the same SQLite 3.55.0 shared
library. Each batch returned 537165696. The memcmp tests used native
tuning for Paslang and Rust. Rust 1.100.1 used `-O` and Go 1.27.5
used v3 with cgo throughout. QEMU checked the arm64 results.

Medians are in series order. The memcmp control requires the import.

| Median | Paslang | Go | Rust | Control |
| --- | ---: | ---: | ---: | ---: |
| 256 SQLite queries, ms | 89.861 / 90.138 | 91.801 / 91.869 | 90.771 / 90.802 | 90.871 / 90.794 |
| Autocommit, ns/call | 9.325 / 9.317 | 42.737 / 42.750 | 9.554 / 9.554 | 10.679 / 10.680 |
| Optional memcmp, 16 bytes, ns/call | 2.836 / 2.833 | 70.409 / 70.497 | 3.022 / 3.027 | 2.838 / 2.835 |
| Optional memcmp, 64 KiB, ns/call | 1217.703 / 1217.994 | 1343.424 / 1348.979 | 1218.263 / 1218.847 | 1217.959 / 1217.913 |

Each series starts with two warm-ups. For the main query runs, shuffle
all permutations of Paslang, Rust, Go and the control once with Python's
`random.Random(873).shuffle`. Repeat this sequence four times, giving
96 rounds. Reverse each round in series 2. The SQLite control starts
and joins a Rust thread before opening the database. The paired run uses
Paslang, previous Paslang, Rust and the thread control for 48 rounds
per series. The other comparisons use 24 rounds.

Paslang used 1.00% and 0.73% less time than Rust in the main query
series and 2.11% and 1.88% less than Go. Paslang beat Rust in 80 and
67 of 96 rounds. Their middle halves overlapped in both series. In
the paired runs Paslang took 90.071 and 90.004 ms, compared with
91.099 and 91.304 ms for the previous compiler and 90.990 and
90.940 ms for Rust. Including process startup and exit, the main
series took 92.157 and 92.401 ms in Paslang, 93.043 and 93.079 ms in
Rust and 95.028 and 95.045 ms in Go.

The separate C control, compiled with GCC at `-O3`,
`-march=x86-64-v3` and `-fno-plt`, performed every prepare, bind,
step, read, second step and finalize in the shared helper. Its medians
were 90.967 and 90.738 ms for Paslang, 90.859 and 90.922 ms for Go
and 90.490 and 90.738 ms for Rust. The lead on the original clients
does not carry over to that call layout.

An initial profile attributed 94.3% of user cycle samples to SQLite
and 5.4% to libc. Moving the six calls per query to a common C loop
and entering it once still left overlapping times. Go made seven
pointer checks per query. Rust kept the statement slot on its stack
and the loop counter and sum in registers. Paslang keeps all 1,536
transitions, including the stack maps and scheduler checks.

On amd64 the compiler now positions the initial system stack at offset
3,200 within a 4 KiB page for dynamically linked programs. Two separate
sweeps of stack positions on this workload favored this offset. The
adjustment runs once, before the clock starts. It keeps the 16-byte
ABI alignment, fixes the low twelve bits of this stack pointer and uses
at most 4,080 extra bytes. The other worker stacks, static programs
and arm64 are unchanged. The effect can depend on the processor,
library build and data layout.

[All 3,056 samples](p873.csv) include warm-ups. Exclude negative rounds.
Group by `run`, `test`, `series` and `client`. Divide `ns` by one million
for milliseconds per batch in `bench` and its single-entry C control
`batch`. For `16`, `64k` and `short`, divide by `count` for nanoseconds
per call. The grid uses `main`, series 1. The `process_ns` column also
includes Python launching the child, reading the output and waiting
for exit. The `baseline` runs preceded tuning. The `control` run repeats
the C loop with the new compiler.

The longer startup sequence initially moved the short-call loops by
32 bytes. On amd64 the compiler now aligns the eight-call loop to
64 bytes, keeping its calls in the same positions within instruction
cache lines. This recovered about 0.04 ns per call on both short
tests. The long query binary was byte-identical before and after this
loop alignment change.

## Fixed-signature calls on the Ryzen 9 5950X (P849)

On December 22, 2026, the same programs ran on logical CPU 4 with
boost disabled, one process at a time, and one scheduler processor in
Paslang and Go. Linux ran natively on amd64 with glibc 2.44 and
SQLite 3.55.0. The optional test used native tuning for Paslang and
Rust. SQLite used x86-64-v3. Go 1.27.5 used v3 throughout. Rust
1.100.1 used `-O`. The arm64 runs under QEMU checked the results.

Each series has two warm-ups and 24 timed rounds. All four clients
ran in each possible order once. Series 2 reverses each round's
launch order. To reproduce the order, start with Paslang, Rust, Go
and the control. Shuffle the list of permutations once with Python's
`random.Random(849).shuffle`. The table gives medians in series order.

| Workload | Paslang | Go | Rust | Control |
| --- | ---: | ---: | ---: | ---: |
| Optional memcmp, 16 bytes, ns/call | 2.835 / 2.836 | 70.722 / 70.629 | 3.026 / 3.024 | 2.875 / 2.875 |
| Optional memcmp, 64 KiB, ns/call | 1218.338 / 1217.994 | 1348.179 / 1347.439 | 1218.916 / 1218.864 | 1218.168 / 1217.928 |
| SQLite autocommit, ns/call | 9.323 / 9.328 | 43.407 / 43.658 | 9.536 / 9.544 | 10.679 / 10.674 |
| SQLite, 256 full queries, ms | 90.814 / 91.188 | 91.955 / 91.586 | 90.786 / 90.475 | 91.047 / 90.546 |

The memcmp control uses a required Paslang import. The SQLite control
starts and joins one Rust thread before opening the database. For both
short tests, the upper quartile of Paslang times fell below the lower
quartiles of Go and Rust in both series. The 64 KiB ranges overlap
Rust. For the 256 queries Rust led by 0.03% and 0.79%. The middle
halves of those times overlap in both series, including 90.483–91.340 ms
for Paslang and 90.285–91.258 ms for Rust in series 1.

With the previous compiler in the rotation, the 16-byte call fell
from 9.264 to 2.833 ns and autocommit from 15.709 to 9.318 ns in
the first series. When the arguments stay fixed and only a private
sum or sign count changes, the compiler switches to the system stack
once. It keeps the arguments, accumulator and count in registers.
Each call runs in order, eight per full group. A missing optional entry still raises on the Pascal stack
before the first call. An empty loop needs no lookup at the call site.

The 256 queries still use all 1,536 transitions and check every
return code. Each call now enters its adapter from the caller's
mapped frame. Paslang publishes the frame, switches stacks and checks
for collection or a scheduler handoff on return. Rust makes direct
calls. Go enters cgo on each iteration.

[All 1,872 samples](p849.csv) include warm-ups. Exclude rounds below
zero. Group by `run`, `test`, `series` and
`client`. Divide `ns` by `count` for `16`, `64k` and `short`.
For `bench`, divide by one million to get milliseconds per batch.
The grid uses `main`, series 1. In `paired`, the previous Paslang
compiler replaces Go. In `threaded`, Rust after joining one thread
replaces the required import in the 16-byte comparison.

## Short calls and monitor wakeups (P846)

Repeat the build and run commands from `short/` to measure a million
calls to `sqlite3_get_autocommit` on a fresh connection. Each program
adds every return value. The checksum is 1,000,000 or 1 with an argument.
The reported nanoseconds divided by one million give nanoseconds per
call including the loop. SQLite takes the connection mutex in this test.

On 17 December 2026 a Ryzen 9 5950X ran Linux amd64, x86-64-v3,
SQLite 3.55.0, Go 1.27.5 and Rust 1.100.1. CPU 10 ran each child with
one P. Each series used two warm-ups followed by 24 balanced rounds.
The first two series used the three languages. Two further series
included the previous paslang executable and used each of the 24 orders
once. Both versions ran identical queries and made 1,536 calls inside
the timed interval. These are elapsed milliseconds for the 256 queries.

| Series | Previous paslang | Updated paslang | Rust | Go |
| --- | ---: | ---: | ---: | ---: |
| 1 | | 90.950 | 90.324 | 91.695 |
| 2 | | 90.440 | 90.145 | 91.397 |
| 3 | 92.680 | 90.675 | 90.337 | 91.786 |
| 4 | 92.262 | 90.458 | 90.322 | 91.424 |

The original 2.3% gap fell to 0.15–0.69%. The interquartile ranges
overlap Rust in all four series. In the last two, the updated ranges
(90.30–91.47 and 90.17–90.93 ms) lie below the previous ones
(91.96–93.84 and 91.83–93.26 ms). Median voluntary context switches
per process dropped from 268 and 265.5 to 21 in both. The sole worker
kept its P across the calls. Resetting the monitor delay on every wake
caused repeated fast scans. Keeping the delay until a handoff removed
that cost. The preemption deadline and GC protocol are unchanged.

Short calls cost 16.14–16.15 ns each for paslang, 9.53–9.54 for Rust
and 43.49–43.51 for Go. Rust calls the target directly. The paslang
adapter still publishes the frame, switches stacks and checks the P
on return. The short loop also changed code placement. Its previous
16.73 ns cannot be attributed to monitor wakeups alone.

A separate control placed the same loop in one C function compiled
with GCC at `-O3 -march=x86-64-v3 -fno-plt`. Each language opened
the connection and invoked that function once. The full loop took
90.31–90.52 ms in paslang, 90.15 ms in Rust and 90.42–90.78 ms in
Go. The short loop took 10.15–10.16, 8.95 and 10.11–10.12 ns per
iteration respectively. Starting and joining a Rust thread before
opening the database raised its short C loop to 10.08 ns. The remaining
difference includes the caller loop and transition costs. All three
programs produced the same checksums on emulated arm64.
