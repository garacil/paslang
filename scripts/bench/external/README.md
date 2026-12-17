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
