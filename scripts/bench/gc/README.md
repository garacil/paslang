# Object replacement and collector pauses

The replacement workload holds 100,000 two-word objects. One routine replaces
objects in 1,000 slots, for 256 batches of 8,192 replacements. It reads both
fields before replacing an object and reads every remaining object at the end.
The timed batches exclude setup, the final checksum and process teardown.
Paslang and Go set the heap growth target to 50%. Rust owns each object in a
`Box` and releases the old object when the slot is overwritten.

The parked workload starts 100,000 routines waiting on a channel, then forces
one warm-up collection and seven measured full collections. Each sample
contains the total time the runtime reports the world stopped during that
cycle and the elapsed time of the collection call. Each program checks the
cycle counter and joins every routine before exit.

## Concurrent allocation bursts

Select four CPUs on separate physical cores, and two installed SDKs
for the same machine. Run on a quiet machine with no suite in progress.
Use a fresh output directory for each comparison.

```sh
taskset -c 11-14 python3 -I scripts/bench/gc/bursts.py /tmp/bursts-run \
  --previous /path/to/previous/bin/paslangc --candidate /path/to/new/bin/paslangc \
  --go-level v3
```

Each process starts and joins four tasks per wave for 128 waves. Each
task allocates eight batches of 1,024 separate 32-byte records. It reads
all four fields in reverse record order before starting the next batch.
The 4,194,304 records sum to 35,187,610,091,520. C uses pthreads and
malloc/free, Rust uses threads and Box, Go uses goroutines and Paslang
uses pasroutines. This includes thread creation, allocation, scheduling,
release and process overhead. It does not isolate allocator speed.

The runner balances launch positions and immediate neighbours, then
reverses the series. Each round starts with the program that ended the
previous round. These transitions balance the pairs within rounds. With
seven programs each ordered pair occurs eight times per block, counting
the transition to the following block. Only the very first launch lacks
a predecessor. By default each executable runs 20 times per series with
five programs. The CSV preserves every launch. The JSON file records
compiler commands, versions, hashes, affinity
and runtime settings. The p95 and p99 columns give nanoseconds of total
stopped time per completed collection, computed separately in each
process with the same quantile index in Go and Paslang. With fewer
than 100 cycles p99 equals the maximum. Empty GC fields in C and Rust
indicate that they have no tracing collector. Throughput uses the median
elapsed time of complete processes.

For the [longest pauses](https://github.com/garacil/paslang/wiki/Allocation-bursts#longest-cycles),
use `--blocks 200` with two SDKs. This gives 200 launches per block
and 8,000 per executable. To repeat P891 with the two extra controls,
use the P890 SDK as the previous compiler and P891 as the candidate.
Add these options to the command above.

```sh
  --controls p888=/path/to/p888/bin/paslangc p889=/path/to/p889/bin/paslangc --blocks 150
```

`--controls` takes an even number of earlier compilers, each with a name
for its rows. `bursttails.py` compares one or more output directories,
each an independent set of blocks. It prints the p99 and the worst of
the longest pauses, how many launches passed 0.3, 0.5 and 1 ms, and the
paired intervals of the candidate against every other program.

```sh
python3 -I scripts/bench/gc/bursttails.py /tmp/bursts-run-1 /tmp/bursts-run-2
```

With seven programs each series has 28 rounds. A block comprises both
series and 392 launches. Each program runs 8,400 times. The runner
builds each executable once. The timer surrounds the child process.
The parent samples `getrusage(RUSAGE_CHILDREN)` outside that interval,
with only one child at a time. The differences give user and system CPU
time in microseconds and the counts of voluntary and involuntary context
switches. CPU time sums the work of all threads and can exceed elapsed time.

For each program with a collector, sort its `max_ns` values and take
rank 8,316 of 8,400 (7,920 of 8,000 with two SDKs) for the 99th
percentile across processes. In 99% of launches the longest cycle took
that long or less. The median of `p99_ns` describes a typical launch.
Resample whole blocks with the same draws for each program to preserve
the pairing.

## Cycle pauses

`make -j$(nproc) bench-gc-pauses BENCH_GO_NATIVE_LEVEL=v3` runs the
pause pair on a Linux amd64 host with x86-64-v3 support. Choose the
highest Go level your machine supports. The same pair runs with
`make bench` when the Go selection includes b30gc. Allow at least
two CPUs and run on an otherwise idle machine.

The trees workload follows b30gc at depth 18. The heap workload
retains 32 depth-18 trees, about 256 MiB of two-pointer nodes. It
counts every node before replacing each tree and counts all their
replacements. The checksums are 68,332,206 and 33,554,368 respectively.
Both collectors use their default growth policy. Each fresh process
reports completed cycles, total, maximum, p50, p95 and p99 in ns.
The mean is total divided by cycles. Each sample sums the stops in
one cycle. The runner rejects empty or truncated histories.

Both Paslang builds (native and base) compete against the same
host-optimized Go build with normal runtime dispatch. This measures
pauses separately from the instruction-set controls of the ordinary
time and space suite. For each workload and build, the median paired
ratio and the ratio of the two medians must both be at most 0.99 for
each of the mean and maximum. The eight rounds alternate the order.
Raw samples and verdicts go to `build/bench/pauses/pauses.json`.

For an additional elapsed-time comparison from the build directory,
put the new compiler on PATH and run the following command using the
script's path in the source tree.

```sh
python3 -I scripts/bench/gc/pauses.py build/bench/three --go-native-level v3 --rust
```

This runs each order twice. Rust drops its boxes and has no tracing
collector pause to report. Its process time includes destruction.

## Running on GNU/Linux amd64 with x86-64-v3 support

Run from the repository root with the Paslang SDK, Go, Rust and Python 3
installed. Choose one logical CPU from each of four different physical cores
using the socket and core columns of `lscpu -e=CPU,SOCKET,CORE`. The example
uses logical CPUs 0, 2, 4 and 6.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
for name in nodes parked; do
    paslangc -cpu v3 -o "$out/$name-paslang" "$src/$name.paslang"
    GOAMD64=v3 go build -o "$out/$name-go" "$src/$name.go"
done
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/nodes-rust" "$src/nodes.rs"
taskset -c 0,2,4,6 python3 "$src/compare.py" "$out"
```

The runner checks affinity, all 256 batch timings, the checksum and the
collection samples. It reports medians from eight interleaved replacement
runs per binary after warm-up and 21 full cycles per collector across three
fresh processes.

## P698 measurements

On the shared amd64 host, the same workloads produced the following medians
on four physical cores. The experiment used the P698 generational collector
with three young cycles between full cycles for replacements, and a
concurrent full collection on every measured parked cycle.

| Implementation | 2,097,152 object replacements (ms) | Global pause per full cycle (ms) |
|---|---:|---:|
| Paslang at `caa1438` | 26.97 | 12.261 |
| P698 prototype | 61.18 | 0.245 |
| Go 1.27.4 | 52.99 | 0.058 |
| Rust 1.100 | 21.93 | N/A |

A separate P698 node run with 40,000 TLS sessions completed 43,200 deposits,
page requests and acknowledgements each. Deposit p99 reached 324.9 ms. The
27 collections accumulated 15.76 ms of global pauses. A focused test with
100,000 parked routines measured a median of 41.07 ms for a batch of 256
allocations that triggered a full collection, including 0.25 ms of global
pauses. Attributing node request latency to that delay requires a trace of
the node's writer. P698's acceptance target is a request p99 below 10 ms
with 100,000 TLS sessions.

### The collector of 1.3.107

The same two workloads, measured again in one session on 2026-11-29 on
the same host and the same four cores. Paslang 1.3.107 has the
generations, a full mark that runs with the program and is helped by
the threads that have nothing to run, and a pointer store that tests
the age of its destination in a short assembly routine.

| Implementation | 2,097,152 object replacements (ms) | Global pause per full cycle (ms) |
|---|---:|---:|
| Paslang 1.3.106 | 26.65 | 13.289 |
| Paslang 1.3.107 | 38.19 | 0.201 |
| Go 1.27.4 | 49.85 | 0.051 |
| Rust 1.100.0 | 21.48 | N/A |

The pause no longer grows with the parked routines: 66 times shorter
than in 1.3.106, and four times Go's. Replacing objects costs 43% more
than in 1.3.106, the price of the store's test, and 23% less than in
Go; Rust, which frees each object as it is replaced, takes 56% of the
time. The store's test is the open work described below.

## Full marking with 100,000 TLS sessions (P707)

On 2026-12-02 the original node fixture ran on an AMD Ryzen 7 4800H.
The server used logical CPUs 0, 2, 4 and 6, the Go driver used 12 and 14,
and the observer used 8. Each fresh process held 100,000 loopback
TLS 1.3 sessions open, warmed 96 senders and forced one full
collection before the 140-second load at 3,600 page requests per
second. The fixture checked the active session count during collection
and verified the original ping payload on 1,024 held connections
after the load.

| Run | Scheduler log entries at the first stop | Stops | Longest stop (ms) | All stops combined (ms) |
|---|---:|---:|---:|---:|
| Original report, Nov 30 | 20,214 | 5 | 3.444 | 3.653 |
| Reproduction | 6,226 | 5 | 1.306 | 1.648 |
| Reproduction with phase timers | 23,629 | 5 | 4.180 | 4.323 |
| Updated collector, run 1 | 6,036 | 5 | 0.194 | 0.320 |
| Updated collector, run 2 | 21,534 | 5 | 0.190 | 0.320 |
| Updated collector, run 3 | 22,133 | 5 | 0.192 | 0.334 |

The instrumented build stored timestamps in a fixed buffer and wrote
them after the collection. The five measured durations reproduced both
the total and the maximum reported by the collector. During the first
stop, waiting for the other threads took 0.113 ms. Updating the stack
page index for 23,625 changed routines took 3.834 ms, before the
budgeted root batches began. Each of the four later stops lasted less
than 0.085 ms.

The full mark now indexes each parked stack when it owns that stack
for scanning. Across the three updated runs, all 15 stops
of the forced collections were within the 0.500 ms per-stop budget.
The node's lifetime maximum also includes young collections and earlier
cycles during connection setup.

In the separate four-core comparison above, median pause totals for
100,000 parked routines were 0.170 ms in Paslang and
0.051 ms in Go 1.27.4. The 2,097,152 replacements took
38.67 ms in Paslang, 53.43 ms in Go and 21.33 ms in Rust 1.100.0.
Rust releases each replaced `Box` at the store.

## Stores a collector may track

`stores` writes 64-bit words (`word`, 163,840,000 stores) or single bytes
(`byte`, 262,144,000 stores) through a pointer into a 64 KiB buffer. A
collector has nothing to follow in them. `tracked` makes the stores a
generational or concurrent collector must see, and two block operations on
memory that holds no pointer: `ptr` stores 131,072,000 pointers into a slice,
`str` stores 65,536,000 strings into a slice, `move` copies 64 bytes
2,048,000 times and `fill` clears 64 bytes 2,048,000 times. `frame` stores
65,536,000 pointers and as many strings into an array of records of a
routine's own frame, which a collector need not hear of. Every program
prints a checksum of the memory it wrote, and the three languages print the
same one for a mode.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
for name in stores tracked frame; do
    paslangc -cpu v3 -o "$out/$name-paslang" "$src/$name.paslang"
    GOAMD64=v3 go build -o "$out/$name-go" "$src/$name.go"
    rustc --edition 2021 -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/$name-rust" "$src/$name.rs"
done
for mode in word byte; do
    taskset -c 2 python3 "$src/storetime.py" 7 $mode "$out"/stores-rust "$out"/stores-go "$out"/stores-paslang
done
for mode in ptr str move fill; do
    taskset -c 2 python3 "$src/storetime.py" 7 $mode "$out"/tracked-rust "$out"/tracked-go "$out"/tracked-paslang
done
taskset -c 2 python3 "$src/storetime.py" 7 frame "$out"/frame-rust "$out"/frame-go "$out"/frame-paslang
```

The runner interleaves the binaries, reports each one's median wall time for
the whole process and fails when the checksums differ.

### Measurements of 2026-11-30

AMD Ryzen 7 4800H, one logical CPU, medians of seven runs in milliseconds.
Paslang 1.3.106 is the release before the generational collector.

| Mode | Rust 1.100.0 | Go 1.27.4 | Paslang 1.3.106 | Paslang 1.3.107 |
|---|---:|---:|---:|---:|
| `word` | 243.2 | 244.3 | 241.9 | 243.1 |
| `byte` | 371.9 | 385.1 | 385.1 | 386.6 |
| `ptr` | 86.7 | 119.3 | 115.3 | 503.3 |
| `str` | 30.0 | 66.9 | 146.2 | 631.4 |
| `move` | 9.7 | 13.3 | 8.0 | 10.3 |
| `fill` | 9.2 | 39.9 | 7.0 | 9.5 |
| `frame` | 77.0 | 85.6 | 169.1 | 169.7 |

Integer stores, the block operations and the stores into a routine's own
frame cost what they cost in 1.3.106; a candidate that tracked the frame's
stores took 712.7 ms in `frame`. The frame's stores take twice Go's time in
both releases, the same in 1.3.106: that gap is older than the collector.
A pointer store now calls a short assembly routine that tests the
destination's generation before it writes, and a string store calls a
routine of the collector: 4.2 and 9.4 times Go's time. Go compiles the test
of its write barrier into the store itself, one compare and a branch not
taken outside a marking phase (`cmd/compile/internal/ssacompile/writebarrier.go`).
Compiling paslang's test into the store the same way is the open work.

### Main-block counters shadowed by a routine (P703)

The original reproducer adds a function with locals named `i` and `r` to
`tracked.paslang`. Its `ptr` branch still performs the same 131,072,000
stores. This smaller declaration produces the same inner loop as that
reproducer on both architectures. Run the two programs with `ptr`.

```sh
out=$(mktemp -d)
sed '/^begin$/i function Shadow(r: Integer): Integer; var i: Integer; begin i := r; Result := i; end;' \
    scripts/bench/gc/tracked.paslang > "$out/shadow.paslang"
paslangc -cpu base -o "$out/plain" scripts/bench/gc/tracked.paslang
paslangc -cpu base -o "$out/shadow" "$out/shadow.paslang"
taskset -c 10 python3 scripts/bench/gc/storetime.py 9 ptr "$out/plain" "$out/shadow"
```

On 2026-12-02, each executable ran once to warm up and nine times in
interleaved order on CPU 10 of a Ryzen 7 4800H. Every run printed
`16106029056`. The table gives median whole-process milliseconds for Paslang 1.3.111
and 1.3.112 alongside the Go and Rust controls.
The arm64 executables ran under QEMU 11.1.1 with the Cortex-A53 CPU
model. Rust used optimization level 3 and Go used its base CPU target.

| Target | Before, plain | Before, shadow | Fixed, plain | Fixed, shadow | Go 1.27.4 | Rust 1.100.0 |
|---|---:|---:|---:|---:|---:|---:|
| amd64 | 492.0 | 516.8 | 492.4 | 493.0 | 105.7 | 82.7 |
| arm64 | 7,882.0 | 7,939.9 | 7,879.4 | 7,881.7 | 541.7 | 409.7 |

The median paired shadow/plain ratio on the fixed compiler was **0.9995**
on amd64 and **1.0005** under arm64 emulation. The instructions from
the inner loop header through both backedges matched between variants,
including register assignments. Before the fix, the shadowed build
reloaded the counter from the global slot to test the inner backedge.
Paslang still calls `rt_gcstorep` for each pointer store. In the amd64
executables Go branches to its barrier when marking requires it, and
Rust unrolls two pointer loads and stores per iteration. P701 tracks
the absolute cost of pointer stores.

## Vacant slots in promoted spans (P709)

Twelve waves of 32,768 allocations of 48 bytes, keeping one object in 64,
left the same 294,912 live bytes on each SDK. The first collection had
1,581,056 bytes in spans. With the single-generation collector the peak
was 1,851,392 bytes. It grew to 18,972,672 after generations were added.
Reusing holes in old spans restores the 1,851,392-byte peak. The
`gcspanreuse` regression also allocates a wave into these holes and drops
it. A young collection reclaims the new objects while keeping the old
occupants and the children of newly reachable objects.

The `sparse` benchmark holds all 32,768 six-word records of a wave,
reads their contents, keeps one in 64 and drops the rest. Paslang and
Go force a collection after each wave. Rust drops the unreferenced
boxes. With the program waiting at each cut, the parent reads Linux
`Pss_Anon` from `smaps_rollup` and checks every wave's checksum and
the final survivors. Startup footprints differ. The measurements below
show the largest increase over each process's own starting footprint,
across the twelve cuts. Each result is the median of five interleaved
runs on four cores of the Ryzen 7 4800H on 2026-12-02.

| Compiler | Peak increase in anonymous resident memory (KiB) |
|---|---:|
| Paslang before old-span reuse | 19,436 |
| Paslang with old-span reuse | 2,224 |
| Go 1.27.4 | 2,860 |
| Rust 1.100.0 | 2,656 |

Run the following from the repository root. Additional paths to
`sparse` binaries built with earlier SDKs can be passed to the runner.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
paslangc -cpu v3 -o "$out/sparse-paslang" "$src/sparse.paslang"
GOAMD64=v3 go build -o "$out/sparse-go" "$src/sparse.go"
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/sparse-rust" "$src/sparse.rs"
taskset -c 0,2,4,6 python3 "$src/sparse.py" "$out/sparse-paslang" "$out/sparse-go" "$out/sparse-rust"
```

On the Ryzen 7 4800H, the NODE7 TLS fixture held 100,000 connections
and ran 96 senders at 3,600 requests/s for 140 seconds on four server
cores. The same driver checked 1,024 held connections after each run.

| NODE7 measurement | Before (P707 run 3) | With old-span reuse |
|---|---:|---:|
| Held RSS above baseline per connection (KiB) | 36.76 | 28.08 |
| Live bytes after forced full collection | 860,334,024 | 860,325,528 |
| Longest stop of that collection (ms) | 0.192 | 0.154 |
| Request p99 (ms) | 6.67 | 8.34 |

A second NODE7 comparison held 10,000 loopback TLS connections and
replaced them round-robin at 51.2/s for 30 minutes per compiler. Both
runs completed 92,160 replacements and checked 1,024 held connections
by ping. In minutes 15 through 30 the median anonymous footprint was
513.2 MiB before and 345.8 MiB with reuse. This figure adds Linux
`Pss_Anon` and `SwapPss` at each cut because memory pressure moved
pages to swap during the control. Live heap at the final full collection
was 104,345,936 and 104,362,224 bytes respectively.

The four-core `nodes` benchmark above took 38.79 ms in
Paslang, 53.50 ms in Go and 21.82 ms in Rust for
2,097,152 replacements. The parked-routine median pause total was
0.165 ms in Paslang and 0.054 ms in Go. NODE16
uses a different session topology, adds 10,000 waiters and measures
30 minutes of session turnover. That acceptance run remains open.

## Distributing remembered pages in a young collection (P710)

On 2026-12-02, a Ryzen 7 4800H ran seven young collections in each
of five fresh processes per setting. One slot per 8 KiB page in an
old array of pointers received a new parent and child. Each cycle
checked both objects in all 6,000 slots. The control added only the
per-worker page counters to P709. The table gives medians over the
35 cycles, on four physical cores with either one or four mark workers
allowed. Mark time covers all marking in the cycle.

| Collector | Worker limit | Workers scanning pages (median) | Most pages on one worker (median) | Mark (ms) | Pause (ms) |
|---|---:|---:|---:|---:|---:|
| P709 control | 1 | 1 | 6,001 | 6.78 | 6.99 |
| P710 | 1 | 1 | 6,001 | 7.74 | 7.92 |
| P709 control | 4 | 1 | 6,001 | 7.35 | 7.51 |
| P710 | 4 | 4 | 1,536 | 4.39 | 4.53 |

One worker handled every page in all 35 control cycles at a limit of
four. P710 used all four page readers in every cycle of this series.
At a limit of one, the same work took longer. The young mark still
stops the program while it traces the pages.

The `cards` programs time the writes and memory management together.
Each version allocates and replaces the same 6,000 pairs, reads both
fields after timing and checks their values. Across five interleaved
processes per binary, seven cycles each, medians were 7.85 ms for the
P709 control, 5.37 ms for P710, 7.14 ms for Go 1.27.4 and 0.17 ms
for Rust 1.100.0. Paslang requests a young collection, Go requests
a full collection, and Rust releases each displaced pair through its
owning `Box` when the slot is overwritten. Only Paslang has a remembered-page reader count.

```sh
(
set -e
out=$(mktemp -d)
trap 'rm -rf -- "$out"' EXIT
src=scripts/bench/gc
paslangc -cpu native -o "$out/cards-paslang" "$src/cards.paslang"
GOAMD64=v3 go build -o "$out/cards-go" "$src/cards.go"
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/cards-rust" "$src/cards.rs"
for workers in 1 4; do
    PASLANG_MAXPROCS=4 PASLANG_GCWORKERS="$workers" taskset -c 0,2,4,6 "$out/cards-paslang"
done
GOMAXPROCS=4 taskset -c 0,2,4,6 "$out/cards-go"
taskset -c 0,2,4,6 "$out/cards-rust"
)
```

The NODE7 TLS fixture held 100,000 sessions, completed 504,000
scheduled requests and verified 1,024 held connections per run. Each
binary was run twice with the same driver. The full-stop column is
the longest stop in the full collection forced before the request load.

| Run | Held KiB/seat above baseline | Full live bytes | Longest forced full stop (ms) | Request p99 (ms) |
|---|---:|---:|---:|---:|
| P709, first | 28.08 | 860,325,528 | 0.154 | 8.34 |
| P710, first | 28.52 | 860,338,944 | 0.246 | 16.72 |
| P709, repeat | 28.48 | 860,325,088 | 0.230 | 18.27 |
| P710, repeat | 27.25 | 860,317,640 | 0.317 | 10.03 |

Both binaries exceeded the 10 ms request target in at least one held
run. Service request latency therefore remains an open measurement.
The separate NODE16 workload adds 10,000 waiters and replaces
512 sessions per second for 30 minutes.

## Captured arguments of a spawned call (P716)

The three `spawnargs` programs send 8,192 replies in batches of 32.
Each worker receives an integer and a record containing a string by
value. All four executables produced the checksum 33,710,080. On
2026-12-03, eight interleaved runs on four physical cores of the
Ryzen 7 4800H gave the following median process times, including
startup and exit. Other validation jobs shared the host.

| Implementation | Elapsed (ms) |
|---|---:|
| P710 | 11.260 |
| P716 | 12.067 |
| Go 1.27.4 | 21.091 |
| Rust 1.100.0 | 311.340 |

The Paslang disassembly has a store barrier for each captured cell
pointer in the closure. Go passes one environment to `runtime.newproc`
and emits a conditional write barrier. The Rust benchmark creates a
scoped OS thread per call and waits for each batch. Run the programs
with four cores, `PASLANG_MAXPROCS=4` and `GOMAXPROCS=4`. Compile
Paslang with `-cpu native`, Go with `GOAMD64=v3`, and Rust with
`-C opt-level=3 -C target-cpu=x86-64-v3`.

## Retained closures on the Ryzen 9 5950X (P748)

On December 22, 2026, replacing eight million closures and calling
another slot each time took **33.565 ms** in Paslang. It took
567.200 ms before the change. All three source programs are unchanged
from P746. The second benchmark retains each of 64 input lines until
the end of its batch and then calls each closure in order. All builds
printed `31999926751128` and `32768 826288598`, respectively.

Median process times in milliseconds, forward / reverse

| Workload | Paslang | Previous (P868) | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 8 million replacements | 33.565 / 33.539 | 567.200 / 567.206 | 198.804 / 198.301 | 97.279 / 97.412 |
| 32,768 short lines in closures | 1.768 / 1.772 | 5.175 / 5.175 | 4.079 / 4.082 | 4.503 / 4.523 |

Peak resident memory in KiB / minor page faults, first series medians

| Workload | Paslang | Previous | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 8 million replacements | 1,692 / 47 | 6,184 / 2,201 | 8,298 / 737.5 | 2,288 / 83 |
| 32,768 short lines in closures | 1,692 / 49 | 3,864 / 1,084 | 7,808 / 144 | 2,268 / 85.5 |

The first-series middle halves for replacements were 33.529–33.672 ms
in Paslang, 96.795–98.201 in Rust and 198.381–199.450 in Go. For input
they were 1.763–1.793, 4.480–4.526 and 4.047–4.112 ms, respectively.
The intervals stayed separate when the run order reversed.

### What the executables do

In the replacement loop, Go inlines the factory and allocates 40 bytes
per closure, including a code pointer. Rust increments two reference
counts and replaces a 32-byte boxed environment. It drops the old box
and calls through the table. The previous Paslang factory allocated
40 bytes and the caller used a locked block copy. The new loop keeps
the indirect call and the string sharing check. It uses 64 typed
32-byte environments and 64 code and link pairs in the caller's frame.
A copied or published closure keeps independent storage.

For the input test, Go allocates a 24-byte environment per line and
Rust boxes a three-word string. The previous Paslang loop allocates
both a cell and a scope box on every iteration. The new loop reads
into the private array and calls the consumer directly in the second
pass. It preserves the timing of the call and all input checks.
See [the reader](../readplace/README.md) and [collector contracts](../../../docs/GC.md).

A separate [Paslang control](heapstore.paslang) replaces references in
a heap slice after a collection. The sources exist before the loop.
Each of the 64 slots occupies 16 bytes. Both loops use the same
pointer barrier at offset eight. The callback also stores a static
code word, keeping the pair in registers while the pointer loop
uses stack temporaries. Eight million callback stores took
34.199 / 34.201 ms against 37.538 / 37.531 ms for pointer stores.
Both modes check all slots and print `2080`.

### Reproduce

The machine ran Linux 7.3.8 on native amd64 with boost off, CPU 10,
one scheduler processor, x86-64-v3, the base Paslang SDK, Go 1.27.5
and Rust 1.100.1. ARM64 under QEMU served for correctness only.
Run from the repository root on an idle host.

```sh
set -eu
out=$(mktemp -d)
for name in closures readplace; do
    src=scripts/bench/gc/closures
    if test "$name" = readplace; then src=scripts/bench/readplace/readplace; fi
    paslangc -cpu v3 -o "$out/$name-paslang" "$src.paslang"
    GOAMD64=v3 go build -trimpath -o "$out/$name-go" "$src.go"
    rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/$name-rust" "$src.rs"
done
paslangc -cpu v3 -o "$out/heapstore" scripts/bench/gc/heapstore.paslang
cc -std=c17 -O2 -Wall -Wextra -Werror -o "$out/launch" scripts/bench/stackgrow/launch.c
python3 scripts/bench/readplace/input.py 512 > "$out/short"
python3 scripts/bench/gc/closures.py "$out" "$out/results.csv" --cpu 10
```

For the published comparison, add `closures-previous` and
`readplace-previous` built with the preceding SDK to the output
directory and pass `--previous`. Each series includes four warmups
and 48 measured rounds. All 24 program orders occur twice. The second
series reverses the rounds and the order within each round. The
launcher measures from before process creation through `wait4`,
including startup and exit. [All 1,040 observations](p748.csv)
include the separate store control. Exclude negative rounds, group
by series, case and program, and divide `ns` by one million.

## Closures that keep their routine's parameters (P746)

The three `closures` programs make 8,000,000 closures. Each keeps a
pointer, a string (a `const` parameter in Paslang) and a number of the
routine that makes it and goes into one of 64 places of an array, and
one of the others is called each time. The cells and the strings are
made before the loop; Rust shares them with `Rc` and frees a closure
when its place is overwritten. All four executables printed
31,999,926,751,128. On 2026-12-04, 31 runs of each in turn on four
physical cores of the Ryzen 7 4800H gave these median process times,
startup and exit included.

| Implementation | Elapsed (ms) | A closure (ns) |
|---|---:|---:|
| Paslang 1.3.122 | 616.00 | 77.0 |
| Paslang 1.3.123 | 672.93 | 84.1 |
| Go 1.27.4 | 183.28 | 22.9 |
| Rust 1.100.0 | 91.75 | 11.5 |

1.3.123 stores the pointer and the string into the closure's block
through the collector. 1.3.122 moved them with the machine and lost
them to a collection that marked meanwhile. The pointer costs 4 ns and
the string 4.5 ns.

In P746, Paslang took 3.7 times as long as Go, and 3.4 times before
the change. Keeping only the number took 536 ms in 1.3.122. A sampler
attributed 55 to 60% of the process to storing the routine value in
the array and 13% to allocating the block. The two-word store used
a locked block move where a pointer used a short stub. Go stored one
word after testing `runtime.writeBarrier`. The P748 comparison above
measures the revised stores and allocation. Build and pin the three
programs as for `spawnargs` above.

## Concurrent young marking (P711)

On 2026-12-03, the four-core runs on AMD Ryzen 7 4800H with Radeon Graphics used the same
6,000-page workload and launch commands as P710. Each row covers five
processes and seven cycles per process. Elapsed time includes replacing
the objects and requesting a collection. The mark and aggregate pause
columns give medians. The last column gives the longest individual stop
across all 35 cycles. On P716 each young collection had one stop.

| Runtime | Worker limit | Elapsed (ms) | Mark (ms) | Aggregate pause (ms) | Longest stop (ms) |
|---|---:|---:|---:|---:|---:|
| P716 | 1 | 7.842 | 7.123 | 7.268 | 13.617 |
| P711 | 1 | 8.074 | 6.616 | 0.125 | 0.182 |
| P716 | 4 | 5.078 | 4.374 | 4.515 | 5.503 |
| P711 | 4 | 5.969 | 4.471 | 0.133 | 0.141 |

Go 1.27.4-X:nodwarf5 took 7.036 ms and Rust 1.100.0 took
0.165 ms at the median for the same replacements
and read-back. Go requests a full collection. Rust's owning slots drop
the displaced boxes at each assignment. In the Rust executable the
replacement loop calls the cell destructor directly. Paslang's page
worker calls the typed scanner for each remembered array page. Moving
that scan outside the pause allows other routines to run while the
collection continues.

`changedstacks.paslang` parks 100,000 routines, wakes 30,000 to
allocate private objects, requests a young collection and validates the
objects after resumption. With four cores and four workers, P716 stopped
for 12.387, 11.101, 8.955 ms in three fresh processes. P711's
longest young stops were 0.317, 0.326, 0.332 ms. Its
preceding full collections had longest stops of 0.081, 0.264, 0.089 ms.

With the `overflow` argument, 70,000 routines wake after marking
starts. All three runs exceeded the scheduler log capacity, validated
their private objects, and returned to scanning only changed roots two
cycles later. The longest young stops were
0.106, 0.289, 0.084 ms.

The NODE7 TLS run held 100,000 sessions, completed 504,000 requests
and checked 1,024 held connections. It measured 28.30 KiB
per seat above the parked baseline, 860,332,664 live bytes after
the forced full collection, a longest forced full stop of
0.199 ms and request p99 of 8.802 ms.
The paired P716 control recorded 27.93 KiB per seat,
860,342,640 live bytes, 0.204 ms for the longest
forced full stop and 8.262 ms request p99.

## Young allocation budget (P712)

The optional argument to `nodes.paslang` is the young allocation
budget in bytes. Each run replaces 2,097,152 cells among 100,000
retained slots and checks the final sum of 9,654,973,596,576. On
2026-12-03, nine interleaved runs on four physical cores of the
Ryzen 7 4800H produced these medians after one warm-up per setting.

| Runtime and budget | Timed replacement work (ms) | Collections |
|---|---:|---:|
| P711, default | 46.69 | 20 |
| P712, default | 46.61 | 20 |
| P712, 1 MiB | 56.10 | 31 |
| P712, 8 MiB | 38.49 | 3 |
| Go 1.27.4 | 59.76 | 24 |
| Rust 1.100.0 | 23.82 | 0 |

Paslang and Go trace the surviving heap. The Rust loop allocates a
16-byte box and calls its deallocator directly when replacing the
owning slot. The Paslang budget comparison runs on an allocator
refill. Individual allocations from the current cache keep their
existing path. Build and pin the three programs as for `nodes` above.

## Words of remembered pages tested where they are read (P726)

On 2026-12-04 the three `nodes` programs ran nine times in turn after
one warm-up on four physical cores of the Ryzen 7 4800H, whose clock
source is the HPET. Each run replaces 2,097,152 cells among 100,000
retained slots and checks the sum 9,654,973,596,576.

| Implementation | Timed replacement work (ms) | Collections | Median batch of 8,192 (us) |
|---|---:|---:|---:|
| Paslang 1.3.120 | 37.98 | 20 | 87.3 |
| Paslang 1.3.121 | 29.56 | 20 | 87.6 |
| Go 1.27.4 | 51.31 | 24 | 110.1 |
| Rust 1.100.0 | 21.18 | 0 | 81.9 |

With sixteen times as many batches the timed work took 585.4, 479.3,
804.1 and 341.1 ms in the same order.

In 1.3.120 a young collection of this workload took about 790 us, 698
of them marking. The 1,000 slots in use lie 776 bytes apart, so about
95 of the array's 8 KiB pages are remembered at each collection, and
the mark read their 97,000 words through a call to `MarkPtr` and one to
`TraceSpan` each to find 1,000 young cells. 1.3.121 finds the span of a
word and tests its generation where it reads the word, and keeps the
bounds of the last all-old span while it reads a range. The mark takes
about 250 us.

The test in place adds 3,386 bytes to the text of a program: `hello`,
which links the runtime and the collector alone, went from 219,678 to
223,064 bytes.

A batch without a collection takes 7% longer than in Rust. The rest of
the difference is the twenty collections, about 355 us each: Rust frees
a cell when its slot is overwritten and collects nothing. A sampler
gave these shares of each process with sixteen times the batches,
529 ms of wall time in Paslang and 364 ms in Rust.

| Paslang 1.3.121 | Share | Rust 1.100.0 | Share |
|---|---:|---|---:|
| Program loop and `MakeCell` | 44.1% | Program loop | 63.9% |
| Allocation, with clearing a span at refill (10.5%) | 17.3% | `malloc` and its wrappers | 14.9% |
| Pointer store | 13.0% | `free` and its wrappers | 16.3% |
| Reading remembered pages | 8.7% | | |
| Rest of the collections | 9.6% | | |
| Kernel, mostly the program's clock reads | 7.3% | Kernel | 4.6% |

The two loops take the same time, 233 ms. Paslang's allocation and
store take 160 ms against 113 ms for Rust's `malloc` and `free`, and
its collections 97 ms. One thread took 99.9% of Paslang's samples. Go
spread its marking over four threads. P701 and P736 to P740 track the
store, the page reader, the clearing, the allocation call, the thread
that collects and the fixed work of a collection. Build and pin the
three programs as for `nodes` above.

## Readying a routine while a collection reads its list (P747)

Whoever makes a routine, readies one or gives one a thread notes it in
the list a young collection reads again. 1.3.124 changes how the
collector reads that list: it waits for a place that was taken and is
not yet written, and clears what it reads. The scheduler's side is the
same code as before. On 2026-12-04 the programs below ran 21 times in
turn after two warm-ups on four physical cores of the Ryzen 7 4800H,
whose clock source is the HPET. The times are whole processes, with
startup and exit.

| Program | Paslang 1.3.123 | Paslang 1.3.124 | Go 1.27.4 | Rust 1.100.0 |
|---|---:|---:|---:|---:|
| `echo` (ms) | 241.60 | 240.06 | 283.79 | 309.87 |
| `spawnargs` (ms) | 7.92 | 7.90 | 12.70 | 162.35 |
| `../b4chan` (ms) | 79.67 | 79.66 | 1,080.06 | |
| `../b16net unix` (ms) | 526.06 | 524.65 | 254.52 | |

The three `echo` programs open 64 pairs of connected Unix sockets. One
routine of each pair sends back what it reads; the other sends 2,000
messages of 64 bytes and reads each reply into a new buffer. Every read
that finds nothing waits for the poller, which readies its routine. All
of them print 16,437,760. Rust has a thread where the others have a
routine. `b4chan` passes a number a million times between two routines
through two channels. `b16net unix` moves 1 GiB through a pair of
sockets in 64 KiB writes; each read of the Paslang program returns a
new string, and P244 tracks that difference with Go.

`changedstacks.paslang` reports the stops of a young collection after
30,000 of 100,000 parked routines ran, and with `overflow` after 70,000
ran beside the mark, more than the list holds.

| Longest stop of the young collection (us), median and best of 21 | Paslang 1.3.123 | Paslang 1.3.124 |
|---|---:|---:|
| 30,000 routines noted | 385.5, 252.4 | 447.0, 294.7 |
| List filled beside the mark | 82.1, 70.1 | 189.4, 160.6 |

Other processors wrote the places of the list, and reading 30,000 of
them took 1.3.123 about 200 us of that stop. 1.3.124 also clears each
place it reads, so that a place taken again reads empty until it is
written: about 2 ns for each routine noted. When the list fills,
1.3.123 put its count back to zero; 1.3.124 reads and clears its 65,536
places first. P749 tracks taking the list without reading it in the
stop.

Build the programs as for `nodes` above, `echo.rs` with
`--edition 2021`, and run them with four cores, `PASLANG_MAXPROCS=4`
and `GOMAXPROCS=4`.

## Publishing work after a global queue transfer (P845)

On 17 December 2026 the unmodified two-processor `gcrootnote` program
reached the four-second mark deadline 44 times in 7,200 runs under
load on AArch64 QEMU. In the captured failures one worker was asleep
in the poller and a routine was waiting in the collector's local queue.
The worker moving a batch now publishes the entire tail and asks for
a worker when there is extra work. The original gate passed 8,000
loaded runs after this change. QEMU checks correctness only.

For a scheduler control, `spawnargs` ran on four physical cores of a
Ryzen 9 5950X with four processors for Paslang and Go. Each series
used two warm-ups and 24 rotating rounds per program, including
startup and exit. All programs produced 33,710,080. The builds used
`-cpu v3`, `GOAMD64=v3` and `-O -C target-cpu=x86-64-v3`.

| Whole process in ms, median [Q1, Q3] | First series | Second series |
|---|---:|---:|
| Paslang 1.3.173 | 3.54 [2.93, 4.06] | 3.73 [3.12, 4.21] |
| Paslang 1.3.174 | 3.57 [3.15, 4.46] | 3.62 [2.95, 4.07] |
| Go 1.27.5 | 4.48 [4.30, 5.28] | 4.39 [4.15, 5.44] |
| Rust 1.100.1 | 143.78 [142.55, 144.53] | 143.80 [142.43, 145.17] |

The Paslang distributions overlap. Go's first series also overlaps
the new compiler's. Rust starts a scoped OS thread per reply, so this
comparison includes the cost of that choice. The test exercises
routine creation and scheduling. It does not isolate a queue operation.

## The end of a young mark beside routines that run (P733)

On 2026-12-05 the three `deepstacks` programs ran on the sixteen
processors of the Ryzen 7 4800H. Sixteen routines, each 30,000 frames
deep with a cell in every frame, replace the cells of a ring of 32 in
their last frame, 20,000 or 2,000,000 times each; the time runs from
the moment all are deep. The table gives medians of seven runs, three
for Paslang 1.3.124 at 20,000 turns and one at 2,000,000.

| Implementation | 20,000 turns (ms) | Collections | Stopped (ms) | 2,000,000 turns (ms) | Collections | Stopped (ms) |
|---|---:|---:|---:|---:|---:|---:|
| Paslang 1.3.124 | 8,508.2 | 1 | 8,461.4 | no end in 300 s | | |
| Paslang 1.3.125 | 38.7 | 1 | 32.5 | 1,318.2 | 42 | 1,150.6 |
| Go 1.27.4 | 4.2 | 0 | 0.0 | 191.3 | 18 | 7.0 |
| Rust 1.100.0 | 16.1 | 0 | 0.0 | 45.9 | 0 | 0.0 |

In 1.3.124 a young mark could not end while eight or more deep routines
ran. Its last loop reads again the stack of every routine that ran
since the mark read it, eight to a stop under the half-millisecond
budget, and every start put the running ones back on its list: the
single collection of the short run kept the program stopped for
8,461.4 ms. 1.3.125 reads under the budget only the routines that
do not run, and reads the stacks of all that run in the one stop that
finds no others left: the same collection stops the program for
32.5 ms.

Paslang still takes 6.9 times Go's time on the long run, nearly all
of it stopped: 27.4 ms a collection, in which one thread reads
sixteen stacks of 30,000 frames twice. Go reads each stack once, beside
the program, and its goal gives it a collection every 28 MB of
cells where Paslang's young budget gives one every 12 MB. Rust frees
each cell at the store. P734 tracks the search of each frame's map,
P741 the second reading, P742 the fifteen threads that wait while one
reads, P743 the frames a routine has not returned into, and P744 the
budget.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
paslangc -cpu v3 -o "$out/deep-paslang" "$src/deepstacks.paslang"
GOAMD64=v3 go build -o "$out/deep-go" "$src/deepstacks.go"
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/deep-rust" "$src/deepstacks.rs"
for name in paslang go rust; do
    PASLANG_MAXPROCS=16 GOMAXPROCS=16 "$out/deep-$name" 16 30000 2000000
done
```

Each prints its checksum, its collections, the nanoseconds it was
stopped and the nanoseconds of the timed part.

The stops of a young collection in `changedstacks` are what they were,
on four cores with four workers, 21 fresh processes of each in turn:

| Longest stop of the young collection (us), median and best of 21 | Paslang 1.3.124 | Paslang 1.3.125 |
|---|---:|---:|
| 30,000 routines noted | 455.2, 379.7 | 449.9, 339.1 |
| List filled beside the mark | 189.8, 167.0 | 185.0, 162.0 |

`testdata/stackpool` under the collector stress of `make check` took
5.1, 4.5, 5.1 s natively in 1.3.124 and 3.6, 3.1, 2.3 s in 1.3.125, and
under QEMU for arm64 255.3 s and 54.2, 120.3, 131.5 s.

## Concurrent recursion on Ryzen 9 (P752, 23 December 2026)

Sixteen independent routines start from cold stacks. Each keeps one
cell alive through every call and checks it on return. Narrow uses
30,000 calls to one function. Alternating uses the same depth through
two functions. Wide uses 6,000 calls with 48 extra integers apiece.
The three sources are unchanged. Rust reserves 256 MiB per thread,
or 4 GiB for these sixteen, and keeps the array materialized using
`black_box`. Go and Rust keep recursive calls out of line.

The table reports median `dive_ns` in milliseconds. It includes starting
the routines and reaching the barrier. Unwinding and collection happen
afterwards. Every process had to return 120 and report the expected
collection count. Each series has four sets of five rotations of the
five binaries. The second series reverses the rounds and launch order.
The pooled medians use 40 processes per cell after two warm-ups.
The [historical compiler](https://github.com/garacil/paslang/commit/1528948110d7b719b089c768fd8eae095b8f3422)
was rebuilt for this host and used `-cpu v3`. The
[previous compiler](https://github.com/garacil/paslang/commit/f104fd67c4ad3b71dc4377c845e733fec8181450)
and the current one used native tuning.

| CPUs | Recursion | Historical | Previous | Paslang | Go | Rust |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Narrow | 24.505 | 7.434 | **3.544** | 40.261 | 11.663 |
| 1 | Alternating | 24.163 | 7.631 | **3.332** | 39.885 | 11.453 |
| 1 | Wide | 17.588 | 11.030 | **8.823** | 15.263 | 20.204 |
| 16 | Narrow | 7.323 | 3.123 | **1.576** | 7.493 | 1.725 |
| 16 | Alternating | 7.609 | 3.195 | **1.516** | 7.207 | 1.870 |
| 16 | Wide | 11.087 | 7.936 | **2.495** | 8.954 | 2.674 |

Go grows its stacks by copying them and uses the average scanned
stack size to set the starting size after collection. None of these
routines benefits from that estimate before the first collection.
Rust keeps the stack at one address. Paslang now skips three copies
for a routine that goes from a 32 KiB stack to more than 2 MiB.
It shares a reservation across sixteen ranges and installs one guard
per stack. Small initial stacks and the compact recursive frames of
`b28stack` keep their previous policy.

The 16-CPU descent improved in all three cases. Rust still used less
resident memory and incurred fewer minor faults in those processes.
Go's parallel collector finished the later forced collection sooner
on 16 CPUs. Rust has no corresponding collection.

[Individual measurements](https://raw.githubusercontent.com/wiki/garacil/paslang/p752-recursion.csv) · [Separate series and controls](https://github.com/garacil/paslang/wiki/Concurrent-recursion)

### Repeating the descent

The host was a Ryzen 9 5950X with boost off, Linux 7.3.8, transparent
huge pages set to `always`, Go 1.27.5 and Rust 1.100.1. Physical page
availability matters, particularly on one CPU. Run from a clean build
directory with `src` pointing to the absolute path of this directory.

```sh
paslangc -cpu native -tune native -o scan-paslang "$src/stackscan.paslang"
GOAMD64=v3 go build -trimpath -o scan-go "$src/stackscan.go"
rustc --edition 2021 -O -C target-cpu=native -o scan-rust "$src/stackscan.rs"
for cpus in 1 16; do
  mask=2
  if test "$cpus" = 16; then mask=0-15; fi
  export GOMAXPROCS=$cpus PASLANG_MAXPROCS=$cpus
  for way in 1 2 3; do
    frames=30000
    if test "$way" = 3; then frames=6000; fi
    for program in scan-paslang scan-go scan-rust; do
      taskset -c "$mask" "./$program" 16 "$frames" 1 "$way"
    done
  done
done
```

## The walk of a deep stack (P734)

On 2026-12-05 the three `stackscan` programs ran on the Ryzen 7 4800H.
Sixteen routines go deep in recursion and park there, every frame with
a pointer to its routine's one cell; the program then forces 21
collections and prints the median time of one. `narrow` is 30,000
frames of 48 bytes through one function, `two` the same through two
functions in turn, `wide` 6,000 frames of 448 bytes, forty-eight
numbers beside the pointer. The table gives the median of five
processes, in milliseconds a collection, on one processor and on
sixteen.

| Implementation | narrow, 1 | narrow, 16 | two, 1 | two, 16 | wide, 1 | wide, 16 |
|---|---:|---:|---:|---:|---:|---:|
| Paslang 1.3.125 | 14.05 | 14.16 | 13.77 | 13.83 | 27.12 | 26.89 |
| Paslang 1.3.126 | 7.88 | 8.26 | 8.01 | 8.30 | 3.27 | 3.06 |
| Go 1.27.4 | 28.78 | 4.79 | 29.02 | 4.42 | 6.15 | 1.33 |

Rust has no collector: its threads are given their whole stack at the
start and nothing reads it.

1.3.125 searched the table of frame descriptors by halves for the
return address of every frame. 1.3.126 keeps the descriptors of the
last two return addresses at hand and the last eight in the record of
the worker that walks, reads a frame's map from one set bit to the
next, and asks ahead for the words it will read sixteen frames above
when the frames are 128 bytes or wider. One part at a time, on one
processor, in nanoseconds a frame:

| Heap unit | narrow | two | wide |
|---|---:|---:|---:|
| 1.3.125 | 29.3 | 28.7 | 282.5 |
| descriptors kept | 14.9 | 15.0 | 253.1 |
| and maps read by their set bits | 15.3 | 15.7 | 182.2 |
| and the frames above asked for, 1.3.126 | 16.4 | 16.7 | 34.1 |
| Go 1.27.4 | 60.0 | 60.5 | 64.1 |

The descriptors kept take away the search, half of a walk of narrow
frames. The map of a wide frame names two words of 54, and bit by bit
it took 53 steps to read. What was left was the wait for memory, a
miss a frame, which the words asked for ahead take away. Narrow frames
ask nothing and pay 1.1 ns a frame for the test.

On one processor Paslang walks the stacks in 27 to 53 % of Go's
time. On sixteen, Go's workers read the sixteen stacks at once, and
Paslang's collection, which marks beside the program, reads the stacks
that sleep on its own thread: it takes what it takes on one processor,
1.7 to 2.3 times Go's time. P750 tracks it.

The same programs print the time the routines take to get that deep,
their stacks moving as they grow, in milliseconds:

| Implementation | narrow, 1 | narrow, 16 | two, 1 | two, 16 | wide, 1 | wide, 16 |
|---|---:|---:|---:|---:|---:|---:|
| Paslang 1.3.125 | 26.6 | 16.3 | 33.6 | 15.5 | 52.6 | 30.0 |
| Paslang 1.3.126 | 26.7 | 15.5 | 27.0 | 15.0 | 40.6 | 27.0 |
| Go 1.27.4 | 52.8 | 22.8 | 52.9 | 23.4 | 50.5 | 27.9 |
| Rust 1.100.0 | 13.7 | 4.3 | 13.9 | 4.5 | 24.2 | 7.8 |

Rust's threads are the system's and no variable limits them: on one
processor they are held to it with `taskset`. The walk of a stack that
moved keeps two descriptors where it kept one, and reads its maps by
their set bits. Paslang is ahead of Go in every case and takes
1.7 to 3.6 times Rust's time: a Rust thread is given its whole stack
at the start and never moves it. See P752 above for the later comparison.

Under QEMU for arm64, an emulator with no cache to miss, three
processes of five collections each, in milliseconds a collection:

| Implementation | narrow, 1 | narrow, 16 | two, 1 | two, 16 | wide, 1 | wide, 16 |
|---|---:|---:|---:|---:|---:|---:|
| Paslang 1.3.125 | 143.3 | 144.2 | 138.9 | 139.0 | 74.6 | 75.6 |
| Paslang 1.3.126 | 83.1 | 82.7 | 82.3 | 84.8 | 42.7 | 43.4 |
| Go 1.27.4 | 298.3 | 38.7 | 306.7 | 45.0 | 62.9 | 10.0 |

```sh
out=$(mktemp -d)
src=scripts/bench/gc
paslangc -cpu v3 -o "$out/scan-paslang" "$src/stackscan.paslang"
GOAMD64=v3 go build -o "$out/scan-go" "$src/stackscan.go"
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/scan-rust" "$src/stackscan.rs"
for name in paslang go rust; do
    for procs in 1 16; do
        hold=
        # no variable limits Rust's threads
        if [ $name = rust ] && [ $procs = 1 ]; then hold="taskset -c 2"; fi
        PASLANG_MAXPROCS=$procs GOMAXPROCS=$procs $hold "$out/scan-$name" 16 30000 21 1
        PASLANG_MAXPROCS=$procs GOMAXPROCS=$procs $hold "$out/scan-$name" 16 30000 21 2
        PASLANG_MAXPROCS=$procs GOMAXPROCS=$procs $hold "$out/scan-$name" 16 6000 21 3
    done
done
```

Each prints its checksum, its collections, the nanoseconds it was
stopped, the nanoseconds the routines took to get deep and the median
nanoseconds of a collection. The arguments are the routines, the
frames, the collections and the kind of recursion: one function, two in
turn, or one with wide frames.

The young collection of `changedstacks`, 100,000 routines parked with
shallow stacks, is what it was, on four cores with four workers, 21
fresh processes of each in turn:

| Median and best of 21 (us) | Paslang 1.3.125 | Paslang 1.3.126 |
|---|---:|---:|
| Longest stop, 30,000 routines noted | 323.6, 256.2 | 334.8, 205.3 |
| Mark, 30,000 routines noted | 16747.5, 13042.8 | 16700.7, 13765.6 |
| Longest stop, list filled beside the mark | 181.8, 157.2 | 178.1, 164.1 |
| Mark, list filled beside the mark | 42829.0, 34059.0 | 40641.2, 39544.6 |

`testdata/stackpool` under the collector stress of `make check` took
7.0, 6.5, 6.3 s natively in 1.3.125 and 1.7, 4.2, 4.2 s in 1.3.126, and
under QEMU for arm64 133.0, 141.8, 134.4 s and 62.1, 76.9, 66.7 s.

## Handlers that sleep where they ran (P765)

On 2026-12-07 the three `deepparked` programs ran on the Ryzen 7 4800H.
Sixteen routines, each 30,000 frames deep with a cell in every frame,
wait in their last frame for a request, replace the cells of a ring of
32 and answer. One routine sends 400,000 requests, one at a time, to
each handler in turn: one of the sixteen runs and the others sleep, as
the handlers of a service do. The table gives medians of seven rounds,
the programs run in turn, in milliseconds. The last column is the most
one collection stopped the program in the timed part.

| Sixteen processors | Timed part | Longest batch of 256 | Collections | Stopped | Most by one collection |
|---|---:|---:|---:|---:|---:|
| Paslang 1.3.130 | 521.7 | 16.3 | 27 | 176.5 | 7.90 |
| Paslang 1.3.131 | 371.4 | 10.1 | 27 | 36.6 | 1.77 |
| Go 1.27.4 | 790.1 | 7.0 | 9 | 1.6 | 0.22 |
| Rust 1.100.1 | 6,599.9 | 7.6 | 0 | 0.0 | 0.00 |

| Four processors | Timed part | Longest batch of 256 | Collections | Stopped | Most by one collection |
|---|---:|---:|---:|---:|---:|
| Paslang 1.3.130 | 353.6 | 9.9 | 27 | 53.3 | 2.59 |
| Paslang 1.3.131 | 330.6 | 8.6 | 27 | 28.4 | 1.37 |
| Go 1.27.4 | 729.7 | 12.2 | 9 | 0.9 | 0.16 |
| Rust 1.100.1 | 5,565.3 | 4.5 | 0 | 0.0 | 0.00 |

A thread's record names the routine it ran last. When a handler went to
sleep and its thread found nothing else to run, 1.3.130 took it for a
routine that runs, and the last stop of each young mark read its 30,000
frames. 1.3.131 asks the routine's state. The time a collection stops
the program, in milliseconds, medians of five runs on sixteen
processors, by handlers and frames:

| Handlers, frames | 1, 30,000 | 4, 30,000 | 16, 30,000 | 32, 30,000 | 16, 7,500 | 16, 15,000 | 16, 60,000 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Paslang 1.3.130 | 1.37 | 2.38 | 7.00 | 6.56 | 1.83 | 3.71 | 12.76 |
| Paslang 1.3.131 | 1.58 | 1.64 | 1.50 | 1.26 | 0.67 | 1.06 | 2.84 |

The stop no longer grows with the handlers that sleep. It still grows
with the depth of the one that runs, and there Go is ahead: it reads a
running routine's stack once, with that routine alone held, and stops
the program 0.17 ms a collection. P741 tracks the second reading of a
running stack and P743 the frames a routine has not returned into.

With handlers of one frame the two versions are alike: 169.8 and
168.9 ms, stopped 14.6 and 14.6 ms in 51 collections; Go takes 738.3 ms,
stopped 7.1 ms in 57, and Rust 6,702.7 ms. `deepstacks`, whose routines
never sleep, is as it was: 749.6 and 741.7 ms at 2,000,000 turns,
stopped 584.7 and 578.8 ms.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
paslangc -cpu v3 -o "$out/parked-paslang" "$src/deepparked.paslang"
GOAMD64=v3 go build -o "$out/parked-go" "$src/deepparked.go"
rustc --edition 2021 -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/parked-rust" "$src/deepparked.rs"
python3 "$src/deepparked.py" 7 paslang="$out/parked-paslang" go="$out/parked-go" \
    rust="$out/parked-rust" -- 16 30000 400000
```

For four processors run it with `PASLANG_MAXPROCS=4` under
`taskset -c 0,2,4,6`: no variable limits Rust's threads.

## Values stored through a reference (P764)

The three `namedstores` programs write 1,024 values a pass through a
reference to a field of an object of the heap: the element of a loop
over a slice, the value of a loop over a map, and the value of a look-up
in a map, a pointer (`get`) and a string (`text`). `local` does the
first three with a local variable. The object is old before the loop
begins, as what a service keeps is. On 2026-12-07, 21 runs of each in
turn on one processor of the Ryzen 7 4800H, 20,000 passes, gave these
medians, in nanoseconds a value. The four executables printed the same
sums.

| Mode | Paslang 1.3.131 | Paslang 1.3.132 | Go 1.27.4 | Rust 1.100.1 |
|---|---:|---:|---:|---:|
| slice | 1.095 | 3.230 | 0.520 | 0.533 |
| map | 12.630 | 14.299 | 9.623 | 1.089 |
| get | 13.364 | 14.607 | 7.497 | 9.795 |
| text | 16.977 | 20.509 | 7.483 | 10.786 |
| local | 8.754 | 8.762 | 5.717 | 3.773 |

1.3.131 made these stores with the machine and did not tell the
collector, which then freed values that only the object named. 1.3.132
makes the store an assignment makes, 1.2 to 3.5 ns more, and the code of
a loop over a local variable is the same.

Go tests `runtime.writeBarrier` in the loop and stores. Paslang calls
`rt_gcstorep` for a pointer, which also asks whether the place is in the
routine's stack, in a young object or on a page already remembered, and
`GcProbeStringAssign` for a string. P701 and P700 track the two. The
look-up itself calls the map's general routine where Go has one for
64-bit keys (`mapaccess2_fast64`); P605 and P609 track the map.

Build the programs as for `spawnargs` above and run each with a mode and
a number of passes: `taskset -c 6 namedstores get 20000`.

## Replacing a cache on Ryzen 9 (P768, 23 December 2026)

The three programs build and discard a cache of 3,072 entries twenty
times. Each entry is 16 KiB, with three short-lived buffers of the same
size. The program writes one byte per buffer and reads a byte chosen
by a second index. It reads all the retained entries before dropping
the cache. A run must return the sum 61,460. A 48 MiB logical cache can occupy
less resident memory when some of its pages have never been written.

The Paslang source is unchanged. Go may now inline `fresh`, and Rust
may optimize through the vector constructor. The earlier comparison
used `//go:noinline` and `black_box`. Those restrictions made the Go
time especially sensitive to the benchmark source. The earlier
programs and the previous Paslang compiler are available at
[f1ec3474](https://github.com/garacil/paslang/tree/f1ec34742474b6d4877bc5a2c39f480e08a2c257).

All four binaries ran on CPUs 0, 2, 4 and 6 of a Ryzen 9 5950X with
boost off, Linux 7.3.8 and transparent huge pages set to `always`.
We used native tuning for Paslang and Rust 1.100.1, and
`GOAMD64=v3` for Go 1.27.5. Paslang and Go used four processors.
The busy case adds four workers that compute until the cache work
finishes. Each series starts with an unmeasured round for each case,
then runs all 24 orders. The second series reverses the cases,
rounds and launch order. These medians cover 48 runs per cell.
The timed loop excludes startup and shutdown. Linux `wait4` reports
peak resident memory and minor faults over the entire process.

| Other workers | Metric | Previous | Paslang | Go | Rust |
| ---: | --- | ---: | ---: | ---: | ---: |
| 0 | Time (ms) | 665.0 | **129.0** | 149.0 | 568.5 |
| 0 | Peak MiB | 210.5 | **45.7** | 97.6 | 50.2 |
| 0 | Minor faults | 192,508.0 | 40,763.0 | **17,324.5** | 248,913.0 |
| 4 | Time (ms) | 1,253.5 | **180.0** | 309.0 | 774.5 |
| 4 | Peak MiB | 212.0 | **45.5** | 99.2 | 50.4 |
| 4 | Minor faults | 227,056.5 | 40,779.0 | **13,642.0** | 248,851.0 |

Go puts the three temporary arrays on the stack and clears them.
Rust allocates zeroed vectors and drops each after the read.
Paslang can use a stack array for private, constant-length integer
buffers up to 32 KiB in simple leaf routines. For one store followed
by one read, when both indices are known to be in range, the read
returns the stored constant if the indices agree and zero otherwise.
This removes the three temporary buffers in this loop. It leaves all
cache allocations and the final pass over their contents intact.

With automatic pacing, the collector detects when at least 4 MiB
and half the surviving bytes are in pointer-free single-object spans
of two or more heap pages in the ordinary small size classes. It checks
for turnover after a quarter of the growth allowance. After at least
4 MiB of growth since the last full collection, the next trace can
reclaim old entries. It keeps a bounded range at the low end available
for reuse for up to four sweeps and coalesces cold spans for release.
This trades some page faults for a smaller resident set. The result
depends on how much of each buffer the program writes.

[Individual measurements](https://raw.githubusercontent.com/wiki/garacil/paslang/p768-cache.csv) · [Separate series and controls](https://github.com/garacil/paslang/wiki/Cache-replacement)

### Repeating the cache comparison

Build the previous revision in a separate directory and point
`OLD` at its installed compiler. To compare only the current
languages, omit the previous build and both `--previous` options.
That gives six orders per series. Round −1 is the warm-up.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
cc -std=c17 -O2 -o "$out/launch" scripts/bench/stackgrow/launch.c
paslangc -cpu native -tune native -o "$out/latefull-paslang" "$src/latefull.paslang"
"$OLD" -cpu native -tune native -o "$out/latefull-previous" "$src/latefull.paslang"
GOAMD64=v3 go build -trimpath -o "$out/latefull-go" "$src/latefull.go"
rustc --edition 2021 -O -C target-cpu=native -o "$out/latefull-rust" "$src/latefull.rs"
taskset -c 0,2,4,6 python3 "$src/cache.py" "$out" --previous "$out/latefull-previous" > "$out/first.csv"
taskset -c 0,2,4,6 python3 "$src/cache.py" "$out" --previous "$out/latefull-previous" --reverse > "$out/second.csv"
```

## A cache that fills beside routines that compute (P767)

`latefull.paslang`, `latefull.go` and `latefull.rs` fill a cache to 48 MiB
with entries of 16 KiB, three of garbage with each, and drop it, round
after round, beside routines that compute without a pause. The arguments
are the rounds and the computing routines. The peak is the resident
memory `wait4` gives. Each program is built for x86-64-v3 and held to the
same four processors, with `PASLANG_MAXPROCS=4` and `GOMAXPROCS=4`.

2026-12-07, Ryzen 7 4800H, paslang 1.3.132 and 1.3.133, Go 1.27.4, Rust
1.100.1, twenty rounds, median of fifteen processes each, run in turn:

| | alone, ms | alone, peak MiB | beside four that compute, ms | peak MiB |
|---|---:|---:|---:|---:|
| paslang 1.3.132 | 1218 | 222 | 1811 | 240 |
| paslang 1.3.133 | 1210 | 223 | 1874 | 231 |
| Go | 1088 | 103 | 1802 | 97 |
| Rust | 638 | 50 | 805 | 50 |

1.3.133 bounds what a program takes between the moment a full collection
is due and its end (P767, `testdata/gcmajorbound`); these rounds seldom
reach that bound and the two versions are alike here. The peak is twice
Go's for another reason: the goal is twice what was alive after the last
collection, and after a young one that counts the cache that was dropped,
which only a full one frees. Every cycle of Go is a full one. See the P768 measurements above
for the later change and the revised benchmark.

## Sharing a page queue on a busy processor (P766)

`cardgate` isolates the queue and the wait after the first claim. Four
readers share 64 jobs of 64 pages per round. Each job reads one integer
every 8 KiB. A reader must finish one job and meet the other three
readers before taking another. Each of the 2,048 rounds has its own
counter and gate. All three programs check the sum 17,184,063,488.
The timer covers starting the readers, processing the queue and joining
them. The separate `gccardwork` regression exercises actual collection,
including the edges from old pages to new objects.

On 2026-12-13 UTC a Ryzen 7 4800H ran four readers with a fixed processor
limit of four in paslang and Go. Rust used four threads. These are medians
in milliseconds from 20 interleaved runs after two warmups per binary.

| Available CPUs | paslang 1.3.155 | paslang 1.3.156 | Go 1.27.4 | Rust 1.100.1 |
|---|---:|---:|---:|---:|
| One (CPU 2) | 148.973 | 152.288 | 112.232 | 104.696 |
| Four (CPUs 0, 2, 4, 6) | 69.328 | 69.089 | 83.020 | 71.484 |

The two paslang builds have overlapping middle halves on each setting.
The four-core result favors paslang. With four workers competing for one
CPU, Rust finishes first. The three binaries claim jobs with `lock xadd`.
Go and Rust inline it and paslang calls `rt_xadd`. Rust advances the index
by 1,024 words per load. Go and paslang scale the index on each pass.
Paslang and Go use a wait group per round and Rust uses a barrier.

A second series pinned the same four readers to CPU 2 and varied only
the scheduler limit in paslang and Go. At a limit of one, the medians
were 78.508 ms for paslang, 89.707 ms for Go and 104.741 ms for Rust.
With four logical processors on that CPU the medians were 152.164,
112.841 and 105.044 ms. Rust kept four threads in both runs. The
paslang process spent a median 8.316 ms in the kernel at a limit of
one and 51.559 ms at four. [P787](#four-readers-on-one-cpu-p787) addresses the extra time
spent with four Ps on one CPU. The collector test still asks for four processors
in every case.

```sh
src=scripts/bench/gc/cardgate
out=build/cardgate
mkdir -p "$out"
paslangc -cpu v3 -o "$out/pas" "$src.paslang"
GOAMD64=v3 go build -o "$out/go" "$src.go"
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/rust" "$src.rs"
for cpus in 2 0,2,4,6; do
    for language in pas go rust; do
        PASLANG_MAXPROCS=4 GOMAXPROCS=4 taskset -c "$cpus" "$out/$language"
    done
done
```

## Four readers on one CPU (P787)

The same `cardgate` programs ran on 2026-12-13 UTC on an AMD Ryzen 7
4800H with GNU/Linux amd64 and the HPET clock source. Each row gives the
median elapsed milliseconds from [24 interleaved rounds](cardgate.csv)
after two warmups per binary. The earlier paslang binary is the one
measured in P766. All four readers worked in every run and the sum
was 17,184,063,488. The limit selects Ps in paslang and Go. Rust always
uses four threads.

| Affinity and scheduler limit | paslang before | paslang P787 | Go 1.27.4 | Rust 1.100.1 |
|---|---:|---:|---:|---:|
| 1 CPU, limit 4 | 167.308 | 109.780 | 126.782 | 117.126 |
| 1 CPU, limit 1 | 87.854 | 85.321 | 95.017 | 114.085 |
| 4 CPUs, limit 4 | 74.191 | 74.522 | 85.311 | 77.298 |

With four Ps on one CPU the median fell by 34%. The process spent
23.437 ms in the kernel, down from 62.991 ms. These CPU times include
startup and teardown. On four cores the middle halves of the elapsed
times overlapped at 71.819–76.777 ms before and 73.002–76.810 ms after.

Two controls isolated the wait. In a separate run with the previous
compiler, removing the barrier cut the median on one CPU with four Ps
from 154.863 to 81.550 ms. With contiguous words the corresponding
times were 8.522 and 4.049 ms. Both controls kept the sum. Without the
barrier one reader could take the whole queue.

An idle thread used to ask for the time before every search of other
queues. Like Go, paslang now waits until it finds a nonempty timer heap.
On a single CPU it also cuts the search from 32 passes to one and skips
the delay before trying to take another P's next routine. The final
check after the thread stops counting itself as a searcher still runs.
A separate trace on one CPU with four Ps counted 149 `clock_gettime`
calls, down from 5,889, and 4,129 `futex` calls, up from 202. Tracing
changes how often the threads switch. The table uses untraced runs.

Build as above for x86-64-v3. Set both `PASLANG_MAXPROCS` and
`GOMAXPROCS` to the row's limit. Pin the process to CPU 2 for the
single-CPU rows and to 0, 2, 4 and 6 for the four-core row. Rotate
which binary goes first after every round. The CSV records each
program's second output field in nanoseconds.

## Unix socket echo on one and four physical cores (P892)

Each of 64 clients sends 2,000 messages of 64 bytes over a connected
Unix stream socket. Its server echoes the bytes it reads. Each client
waits for the complete reply before sending again. Paslang and Go
schedule routines. C and Rust use one blocking thread per endpoint.
C and Rust join both ends. Paslang and Go wait for all clients to finish.
The client checks the first and last bytes through an aggregate sum.
The measured interval includes startup, transfer and process exit.

From this directory on the Ryzen 9 5950X, with the compiler on PATH,
run the following commands. Use four distinct physical cores. The
largest CPU number in the set supplies the single-core run.

```sh
out=$(mktemp -d)
gcc -std=c17 -O2 -o "$out/launch" ../stackgrow/launch.c
gcc -std=c17 -O3 -march=native -pthread -o "$out/c-native" echo.c
rustc -O -C target-cpu=native --edition 2021 -o "$out/rust-native" echo.rs
GOAMD64=v3 go build -trimpath -o "$out/go-native" echo.go
paslangc -cpu native -tune native -o "$out/paslang-native" echo.paslang
taskset -c 11-14 python3 echo.py "$out" > "$out/results.csv"
taskset -c 11-14 python3 echo.py --reverse "$out" > "$out/reverse.csv"
```

The driver runs all 24 permutations per CPU count, alternating which
count goes first. The second pass reverses all 192 launches. The
driver sets the scheduler limits for Go and Paslang to
the CPU count and checks every output against 16,437,760. The launcher
measures wall time in nanoseconds, page faults and peak RSS in KiB.
CPU time in microseconds includes the small launcher. The
[wiki](https://github.com/garacil/paslang/wiki/Socket-pairs) gives
the medians and the raw data.

### Echo with a retained cache (P894)

Use the same builds with `--retained` on both driver invocations.
Each program allocates a zeroed 5 MiB cache before opening the
sockets. It writes one byte per 4 KiB page and sums those bytes
after the replies. The expected sum rises by 163,200 to 16,600,960.
The cache keeps a live set larger than the minimum heap throughout
the exchange. With one P, paslang still collects synchronously.

```sh
taskset -c 11-14 python3 echo.py --retained "$out" > "$out/retained.csv"
taskset -c 11-14 python3 echo.py --retained --reverse "$out" > "$out/retained-reverse.csv"
```
