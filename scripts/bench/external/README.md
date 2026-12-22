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
