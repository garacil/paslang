# A mailbox with one writer

This is the public load test for P896. It measures the cost of serving a
fixed amount of work and the time a client waits when a request also needs
a second routine to commit it. The primary comparisons are the median
elapsed time and the median of the process p99.9 deposit latencies. Each
program also emits every deposit sample so that the tail across whole
runs can be checked separately. Retain faults, CPU and peak RSS.

P897 compares process CPU, peak RSS and minor page faults on both
CPU sets while retaining the elapsed and latency comparisons. Run
both commands on CPUs 7–9 and then on CPUs 11–13 with a fresh
directory. The first 48 rounds across caches left the pooled p99.9
uncertain. Repeat the two commands three more times on CPUs 7–9,
keeping every round for a total of 192 on that layout. Compare
per-process medians and paired differences within a round. Report
the median of the process p99 separately from the pooled p99.
Retain all runs even when a process takes more than 1.5 seconds.

P898 compares elapsed time, deposit p99 and p99.9, with both
process and pooled percentiles. Use the same 192 and 48 rounds as
P897. An additional comparison alternates the current and previous
Paslang binaries in pairs. Count elapsed times strictly above 1.5 s
and compare the discordant pairs with a two-sided exact binomial
test. Keep this experiment separate from the four-language runs.

P899 measures CPU per verified response. Divide `cpu_us` by 268,288
for each launch before comparing the four languages. Repeat the
192 and 48 rounds above and report each layout separately. Check
elapsed time, peak RSS, page faults and deposit tails as for P898.

P900 checks how often a launch takes more than 1.5 seconds and
whether minor page faults fall. Run the 192 and 48 rounds above,
followed by 192 and 48 alternating pairs against P903. Count the
slow launches in each experiment separately. Compare the median
of paired differences, resampling whole rounds or whole pairs
10,000 times with seed 900. For pooled latencies, resample the
rounds and keep all 2,048 deposits from each selected process.
Use nearest ranks. Retain the elapsed, CPU, peak RSS and latency
comparisons on each layout.

The first 192 pairs on CPUs 7–9 had five slow P903 launches and
none in P900. The two-sided exact test on discordant pairs gave
p = 0.0625. Another 192 pairs gave two and one. A separate set
of 768 pairs then tested the reduction. Keep the results of all
three sets and report the last set separately. The control on
CPUs 11–13 has 48 pairs.

P905 checks a busy scheduler with the same four programs, round
counts and metrics. In a separate series run 1,152 alternating pairs
on CPUs 7–9 and 48 on CPUs 11–13 against P902. Require every current
launch to finish within 1.5 s and lower paired CPU across caches.
Resample whole pairs as for P900. Keep instrumented scheduler runs
separate. Repeat the fixed-rate experiment below with P903, P902
and the current SDK. Compare resource use against the pre-P900
service and report read and deposit tails independently.

P907 keeps the P905 workloads and uses P905 as the previous build.
Compare 1,152 alternating pairs on CPUs 7–9 and 48 on CPUs 11–13,
independent of the four-language series. Across caches require
a reduction in peak RSS, minor faults and per-process deposit p99.9
with the upper end of each paired 95% interval below zero. Keep the
1.5 s limit for every candidate launch. Check CPU and elapsed time
against P902 separately. In the fixed-rate experiment use 12 pairs
against P903 per rate, alternating which build runs first. Report
CPU per reply, final RSS, minor faults and each response distribution.
Resample whole pairs 10,000 times with seed 900.

P908 targets the pooled deposit p99 at eight deposits per second.
Run the fixed-rate experiment below with P903, P902, P905 and the
candidate as A, B, C and D. A block uses ABCD, BDAC, CADB and DCBA.
This balances positions and all twelve transitions within rounds.
Start with three blocks at each rate. If an interval is inconclusive,
add complete blocks and keep all observations. Resample whole rounds
10,000 times with seed 900. Require the upper ends of the paired 95%
intervals for deposit p99 changes against both P902 and P905 to be
negative. Require lower CPU per reply, final RSS and minor faults
against P903 at both rates. Report reads separately.

Measure writer queue delay, processing and resumption in separate
instrumented runs. Use uninstrumented builds for the comparison.
Keep all eight comparisons against each language in the 192 and
48 rounds at saturation. Also run 48 alternating pairs on each
layout against P907. The public binary workload checks the scheduler
and channel path. The service builds JSON delivery pages as well.

P914 attributes 2.5 ms between two builds on CPUs 11–13. The
compiler leaves its assembly and the linker's arguments beside each
executable. Apply one change of the runtime at a time to that
assembly, assemble with `as` and link with the arguments of the
`.link` file. Compare each variant in three series of 48 alternating
pairs and resample pairs 10,000 times with seed 914. Count cycles,
system calls and scheduler switches with `perf stat`, rotating the
order of the builds. Neither change cost time alone, and the later
build spent fewer user cycles and made fewer system calls. A control
tells a change from the place its code falls in: the same routines
with and without 22 bytes of NOP in the two lock routines differed
by 2.00 ms [0.03, 4.03], the build that executes fewer instructions
being the slower. Check a paired difference of a few milliseconds
on this layout against such a control before attributing it. P914
stops writing the diagnostic ring of the global lock outside
`-debug` builds and keeps three series of 48 pairs against P723 on
CPUs 11–13.

P910 explains the launches above 1.5 s. Their process CPU matches the
others, so work was not repeated. The processor field of each thread
in `/proc` shows two or three busy workers on one CPU for the whole
launch while another CPU of the mask stays idle. Such launches take
about 0.83 s or 1.55 s in place of 0.55 s. When a futex wakes a thread
Linux looks for an idle CPU in the same last-level cache, and the
balancer counts the idle CPUs of that cache outside the mask. CPUs 7–9
take one CPU of one cache and two of the other. In 800 launches of
P914 on four such sets of three CPUs, 16 took over 0.7 s. The monitor
now moves a worker that shares a CPU, and none of 1,600 did. Check
that no launch exceeds 1.5 s in 1,152 pairs against P914 on CPUs 7–9
and 48 on CPUs 11–13. Report the launches over 0.7 s of every program.
`scripts/check_workerspread.py` puts two busy workers on one CPU and
requires the runtime to separate them and keep their mask.

A separate fixed-rate experiment compares builds of the same Paslang
service on loopback. Keep 4,800 connections open, send 640 signals and
400 reads per second, then add 8 or 128 deposits per second on an
external schedule. Measure process CPU across each window and divide
by the number of verified replies. Use 96 seconds at the lower rate
and 12 seconds at the higher rate after two seconds of warmup. Pair
whole windows when resampling. This experiment includes JSON and a
persistent journal. The public programs below use binary frames and
an in-memory journal.

The comparison with P896 used eight pairs at 8 deposits/s. The first
12 pairs at 128 deposits/s gave a 95% interval of −4.247 to +0.052
µs per reply. We added two complete blocks at the same rate and
retained all 36 pairs. Resample pairs 10,000 times with seed 899.
Report mean CPU per reply, mean final RSS, minor faults per window
and the pooled p99 and p99.9 of each class of reply. Keep the
additional controls against P901 separate. Two pairs at each rate
gave mixed CPU results and higher minor fault counts. We retained
them and expanded the control to four pairs at the lower rate and
twelve at the higher rate.

P900 runs the same service with P901, P903 and the current SDK.
Each block contains the six possible orders of the three builds.
The first block at 8 deposits per second showed higher signal and
read p99 against P903. The first two blocks at 128 left CPU per
reply against P901 uncertain. We doubled both samples, keeping
every window for a total of two and four blocks respectively. Verify
every reply, including successful storage, and resample whole
triples 10,000 times with seed 900. Report latency by operation
and distinguish final RSS from peak RSS at saturation.

## Work

64 Unix stream pairs connect 64 clients to 64 servers. Each pair carries
75 logical sessions with 1 KiB of state each, 4,800 sessions in all.
A client sends one 64-byte frame and checks every byte of its 64-byte
reply before sending the next frame. The server and client each receive
into a new buffer. Each client repeats 32 batches of 131 operations.
The type is staggered by client id. For sequence number n starting at
zero the tag is (n + client id) modulo 131.

* Tags 0 through 79 write one byte to the current session, n modulo 75.
  The offset is the number of previous visits to this session.
* Tags 80 through 129 read the preceding byte, or zero on a first visit.
  These requests follow a write to the same session 75 requests earlier
  whenever n is at least 75.
* Tag 130 sends the frame to one shared writer through a 64-entry FIFO.
  The writer retains the complete frame in an in-memory journal and
  acknowledges it on the submitting connection's channel. Only then can
  the server return the reply. At most one deposit per connection can
  be outstanding. Each client times the full exchange on a monotonic
  clock, starting before the send and ending after the complete reply.

That gives 163,840 signals, 102,400 reads and 2,048 deposits. It reproduces
the 640/400/8 traffic mix at saturation. A separate service experiment uses
4,800 live connections, a rate of eight deposits per second and an external
clock for arrivals. The two experiments have different latency scales.

The sum includes the final byte of every response and all bytes of the
journal. It is independent of the order of writes. The Python driver
calculates the expected bytes from a separate model. The first output
line must equal 50063706. The next 2,048 lines give deposit times in ns
in client order, then batch order. The collector policy check executes
the Paslang program for all four target profiles and checks the result.
It imposes no performance threshold.

## Reproduce

From this directory on a Ryzen 9 5950X with three physical cores available
and the native SDK on PATH, use a fresh output directory for each series.
Keep the machine free of builds, tests and other measurements.

```sh
out=$(mktemp -d)
gcc -std=c17 -Wall -Wextra -Werror -O2 -o "$out/launch" ../stackgrow/launch.c
gcc -std=c17 -Wall -Wextra -Werror -O3 -march=native -pthread -o "$out/c-native" mailbox.c
rustc -O -C target-cpu=native --edition 2021 -o "$out/rust-native" mailbox.rs
GOAMD64=v3 go build -trimpath -o "$out/go-native" mailbox.go
paslangc -cpu native -tune native -o "$out/paslang-native" "$PWD/mailbox.paslang"
taskset -c 7-9 python3 -IB run.py "$out"
taskset -c 7-9 python3 -IB run.py "$out" --reverse
```

The driver checks the topology, sets the Go and Paslang processor counts
to three and runs each of the 24 orders once, shuffled with seed 896.
The second command reverses both the rounds and the order in each round.
In each CSV, the launcher's elapsed time runs from spawn to exit, including
the final checksum and output. CPU includes the launcher. Peak resident
memory in KiB and page faults come from wait4. Per-process percentiles
use the nearest rank rounded up. The companion CSV holds individual times.

Keep all rounds, including outliers. Compare each language against Paslang
within the same round. For a pooled percentile, resample entire rounds,
keeping the samples of all four languages together. On the measurement
host CPUs 7–9 span two L3 caches. A separate control uses CPUs 11–13,
which share one L3 cache. Do not mix their results.

### Comparing two Paslang builds

In another fresh output directory, copy the launcher and
`paslang-native` built as above. Build the unchanged mailbox source
with the preceding SDK and the same options as `previous-native`.
Both binaries use the same driver, CPU set and result checks.

```sh
taskset -c 7-9 python3 -IB run.py "$out" --pairs 7200
```

The previous build starts the first pair and the current build
starts the second. Repeat that order. Each output row identifies
the pair and position. Use fresh directories for each series.
The exploratory comparison used 240 and then 1,200 pairs on CPUs
7–9 and 48 pairs on 11–13. The 7,200 pairs above form an independent
confirmation set. The user CPU mask stays unchanged throughout.

## Building JSON delivery pages

The separate P908 test in the pages directory exercises the library
used for delivery. Build a generic JSON document in memory, then
encode it as compact JSON. The programs use TJsonBuilder, Jansson,
serde_json and Go's encoding/json. Each page contains 64 records with
two strings, including an escaped quote in every eighth record, and
three integers. The driver checks every byte of all 32 distinct pages
against Python before timing. Each process rebuilds the pages 128
times, adding the output length and a different byte per page to a
checked sum.

Run from this mailbox directory with Jansson headers, Cargo and the
same compilers as above. Use the same command with the preceding SDK
in a separate directory for the baseline.

    out=$(mktemp -d)
    gcc -std=c17 -O2 -DPRIVATE_RSS -o "$out/launch" ../stackgrow/launch.c
    gcc -std=c17 -O3 -march=native -Wall -Wextra -Werror -o "$out/c" pages/pages.c -ljansson
    GOAMD64=v3 go build -trimpath -o "$out/go" pages/pages.go
    RUSTFLAGS="-C target-cpu=native" cargo build --release --locked --manifest-path pages/Cargo.toml --target-dir "$out/target"
    cp "$out/target/release/pages" "$out/rust"
    paslangc -cpu native -tune native -o "$out/paslang" "$PWD/pages/pages.paslang"
    taskset -c 10 python3 -IB pages/run.py "$out"

Compare median process elapsed time on one CPU. Check that the
upper end of each paired 95% interval falls below zero. Resample
whole rounds 10,000 times with seed 908. The first 24 rounds cover
every order once and the next 24 reverse the sequence of launches.
Report process CPU, peak RSS and page faults separately.
