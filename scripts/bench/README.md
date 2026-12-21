# Benchmark comparisons

The goal is lower time and peak memory than each reference on equal work.
A failing comparison exits nonzero. Matching output, a single fast sample
or an old result does not establish an overall advantage.

The ordinary Go suite has 47 programs and 224 sections. Rust has 12 audited standard-library
twins covering 29 sections:
b1loop, b2str, b5map, b6smap, b7narrow, b8ptr, b10rot, b14sort, b24math,
b26slice, b31map and b44fma. The other 35 programs and 195 sections still
need audited Rust twins. An explicitly requested unsupported Rust section is
refused before building. It is never counted as a win.

## Command help (P789)

[Help output](helptext/README.md) compares starting a process and
writing the same short help text to a pipe in paslang, Go and Rust.

## Stack growth (P869)

[`b28stack`](stackgrow/README.md) recurses a million calls deep in one
routine and 20,000 deep in each of 2000, in paslang, Go and Rust, with
what the three binaries show of one call and of a stack that moves.

## Assignment diagnostics (P763)

On 2026-12-12 the [build probe](build.py) generated 32 functions with
seeds 763000 through 763023. For the rejection case, add an integer
identity function `F` before the first function and insert `F(1) := 2`
immediately before the final print, using each language's spelling.
The valid case uses the original generator and its checksum.

Median wall time in milliseconds on a Ryzen 7 4800H, GNU/Linux amd64, CPUs
2–5. Each round shuffled the eight compiler and input combinations.
Two warmups preceded the 24 rounds. The clock covers compiler invocation
through link or rejection. Running the valid binaries and verifying
their output took place outside the clock.

| Input | Previous paslang | paslang | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Valid program | 158.601 | 157.133 | 202.603 | 218.867 |
| Invalid destination | 65.165 | 56.291 | 55.789 | 58.727 |

Both paslang builds used `-cpu v3`. Go 1.27.4 used `GOAMD64=v3` and a
warm build cache. Rust 1.100.1 used optimization level 3 and
`target-cpu=x86-64-v3`. The middle halves of the rejection times for
paslang and Go overlap. Each valid paslang build produced identical
assembly, object and executable bytes before and after the change.

## Channel selection and integer-to-Double conversion

- **P762 and P772.** Two buffered channels alternate a million integer receives into a Double. The comparison records the sum, native amd64 timings and the size of the select routine on both targets. [Selected receives](selectrecv/README.md)
- **P773 through P775.** An ordered sum exercises signed conversion, loop unrolling and scheduler wakeups. Separate measurements cover the full process and the 8,192 passes over the array. [Ordered sum and scheduler measurements](inttodouble/README.md)

## Line input and structured receive destinations

The line replay compares captured loop variables with direct record-field
input. A buffered-channel workload checks the evaluated indices and every
value delivered into a field. [Programs and measurements](readplace/README.md)

## Attached debugger

[The final resume reply](debugattach/README.md) measures the time from
the peer's decision to close or acknowledge `continue` until the console
reports that the program ended. The driver checks the full transcript.

## First network poll and socket echo

The firstpoll programs time two successive 64-byte echoes on separate Unix
socketpairs in one process. The first exchange includes any lazy poller
initialization. The second uses the same process after both peers have
finished. [Workload and measurements](firstpoll/README.md)

## Routine ID reservation (P702)

On GNU/Linux amd64, this comparison uses the instructions that reserve one 64-bit
ID in the linked Paslang scheduler, Go's `atomic.Uint64.Add(1)` and Rust's
`AtomicU64::fetch_add(1, SeqCst) + 1`. Each sequence runs in the same loop
with a fresh aligned counter. The driver sums the 24 million returned IDs
and checks the result. The runner rotates the three executables over nine
rounds and reports the samples and median for one and eight threads.
Thread creation and process startup are included. Go's per-P ID batching
and the rest of each scheduler are outside the measured operation.

Build the comparison with GNU objdump, a C compiler, Go, Rust and a Paslang
SDK. Run from the repository root on an x86-64-v3 machine. Select logical
CPUs available on that host. The arguments below are those used on the
Ryzen 7 4800H.

```sh
out=$(mktemp -d)
src=scripts/bench/routineids
paslangc -cpu native -o "$out/paslang" testdata/routineids.paslang
GOAMD64=v3 go build -o "$out/go" "$src/ticket.go"
rustc --edition=2021 -O -C target-cpu=native -o "$out/rust" "$src/ticket.rs"
python3 -I "$src/compare.py" "$out" --one-cpu 10 --eight-cpus 0 1 2 3 4 5 6 7
```

P702 passed the concurrent-ID regression tests on amd64 and arm64 in
commit `ed257cc`. On 2026-11-30 the Ryzen 7 4800H ran the comparison above
with that build, Go 1.27.4-X:nodwarf5 and Rust 1.100.0. Each entry is the
median wall time for reserving 24 million IDs across all workers.

| Workers | Paslang (ms) | Go (ms) | Rust (ms) |
|---:|---:|---:|---:|
| 1 | 99.655 | 100.340 | 99.976 |
| 8 | 204.759 | 205.007 | 214.321 |

## A `for` loop with no body (P753)

`emptyfor/` holds one loop in the three languages: 2,000,000,001 passes
of a `for` whose body is a line under a false constant, its limit read
at run time and its counter printed after it. Go and Rust keep the
loop, an increment and a test a pass, and so did paslang 1.3.128, in
runs of 1,023 passes. Since 1.3.129 a `for` whose body folded to
nothing is no loop: the counter takes the limit when the first value
does not pass it, and what is timed is the two readings of the clock
around the statement.

Build the five programs and run them on one logical CPU of a GNU/Linux
amd64 host; `compare.py` fails when paslang is behind any of the others.

```sh
out=$(mktemp -d)
src=scripts/bench/emptyfor
paslangc -cpu native -o "$out/paslang" "$src/empty.paslang"
go build -o "$out/go" "$src/empty.go"
GOAMD64=v3 go build -o "$out/go-v3" "$src/empty.go"
rustc --edition=2021 -O -C target-cpu=native -o "$out/rust" "$src/empty.rs"
rustc --edition=2021 -O -C target-cpu=native -o "$out/rust-while" "$src/empty_while.rs"
python3 -I "$src/compare.py" "$out" --cpu 2 --rounds 9
```

On 2026-12-05 the Ryzen 7 4800H (its clock source the HPET) ran it with
Go 1.27.4-X:nodwarf5 and Rust 1.100.0. Each entry is the median of nine
rounds, in milliseconds.

| paslangc | Paslang | Go | Go, `GOAMD64=v3` | Rust, `0..=n` | Rust, `while` |
|---|---:|---:|---:|---:|---:|
| 1.3.128 | 510.443 | 945.815 | 474.108 | 470.764 | 472.695 |
| 1.3.129 | 0.002 | | | | |

The other four programs are the same binaries in both rows. Go's loop
is the same four instructions in its two builds (`inc`, a `nop`, `cmp`,
`jle`). As Go ships, the loop lies across a 64-byte boundary of the
code (0x49a578 to 0x49a585) and takes twice the time of the build for
`v3`, where it does not (0x499ad8 to 0x499ae5); nothing else differs
between them. `make check` reads the assembly paslangc writes for
`empty.paslang` on both machines (`check-forgone`,
`scripts/check_forgone.py`): its main block has no branch back.

## Counted loops with a body (P756)

[`plainfor/`](plainfor/) compares two loops from 0 through a runtime
limit of 2,000,000,000. Each starts with `x = 1`. The timer covers the
loop and the program prints its final value. The runner checks every
result, discards one warm-up per binary and rotates the execution order.
On an x86-64-v3 host with an installed SDK, run from the repository root
on an otherwise quiet machine.

```sh
out=$PWD/build/plainfor-bench
src=scripts/bench/plainfor
mkdir -p "$out/paslang" "$out/go" "$out/rust"
for case_name in xor carry; do
  paslangc -cpu v3 -o "$out/paslang/$case_name" "$src/$case_name.paslang"
  GOAMD64=v3 go build -o "$out/go/$case_name" "$src/$case_name.go"
  rustc --edition=2021 -O -C target-cpu=x86-64-v3 -o "$out/rust/$case_name" "$src/$case_name.rs"
done
python3 -I "$src/compare.py" "$out" --cpu 2 --rounds 16
```

Median milliseconds on 2026-12-12, Ryzen 7 4800H, logical CPU 2, HPET,
16 measured runs per binary. The original comparison also rotated the
previous paslang build into the same rounds. Neither paslang nor Go
crossed a 64-byte fetch boundary in either hot loop.

| Update | Before P756 | P756 | Go 1.27.4-X:nodwarf5 | Rust 1.100.1 |
|---|---:|---:|---:|---:|
| `x := x xor i` | 507.485 | 471.473 | 471.790 | 80.033 |
| `x := x + (i and x)` | 940.195 | 940.261 | 940.456 | 939.202 |

In P756 the scalar XOR loop stepped, combined, compared and branched in four
instructions. Removing the extra work every 1,024 iterations cut its
median by 7.1%, bringing it level with Go. Rust's vector loop combines
16 values per iteration. The second loop depends on the preceding sum
at every step. Its median changed by less than 0.01% and the middle
halves of the two paslang samples overlap.

## Integer reductions (P757)

[Integer reductions](reductions/README.md) repeats the original XOR with a
runtime limit, then measures 20,000 varying intervals and 100,000 sums of
a changing array. In the batch, paslang used the endpoints and took
0.080 ms against 38.101 ms in Rust and 237.731 ms in Go. A Rust formula
written by hand took 0.035 ms. For array sums, paslang and Rust emitted
four AVX2 accumulators and their middle halves overlapped. The runner
checks every answer and keeps the individual timings and binaries.

## Collector comparison (P698)

The [collector benchmarks](gc/README.md) measure object replacement in Paslang,
Go and Rust and full-collection pauses with 100,000 parked routines in Paslang
and Go.

## TLS server comparison (P628)

`tls_server.py` compares Paslang's HTTPS server and Go's `net/http` with
`crypto/tls` over loopback. Each server uses one runtime worker on one
logical CPU. The same verified Go client runs on a disjoint CPU set. The
servers use the same P-256 certificate, X25519, HTTP/1.1 ALPN and TLS
version. Native uses AES-128-GCM. Base uses ChaCha20-Poly1305 and disables
Go's optional CPU features. The client checks the negotiated options and
every response byte.

The connections/s workload opens a new connection for each short HTTPS
request and verifies that it completed a full handshake. The bytes/s
workload warms a connection per client and verifies its reuse for
4 MiB responses of the same file. Startup, warm-up and Go client setup
are outside each timed round. Rounds alternate the server order.

```sh
python3 -I scripts/bench/tls_server.py --compiler "$(command -v paslangc)" \
  --go-amd64 v3 --server-cpu 2 --client-cpus 4 6 8 10 \
  --json build/bench/tls-server.json
```

The affinity and Go level in the example match the Ryzen 7 4800H run.
Pass `--units build` with an uninstalled compiler built in the project.
The JSON records the sample times and exact work counts, the fixture
hashes and the TLS and cipher objects linked by Paslang. Exit 0 requires
Paslang's median paired rate to exceed Go's in every requested row.
Exit 1 records a valid comparison below that goal. Exit 2 records an
invalid comparison. The TLS checks in `make check` exercise the client's
response and connection validation on both architectures.

The first comparison used source commit `91a1050` and Go 1.27.4 on
the Ryzen 7 4800H. Each row has seven paired rounds. These are median
rates for each side. The comparison returned exit 1.

| Profile | TLS | Go connections/s | Paslang connections/s | Go MiB/s | Paslang MiB/s |
|---|---|---:|---:|---:|---:|
| native | 1.3 | 1817 | 1689 | 643 | 282 |
| native | 1.2 | 1805 | 1729 | 674 | 298 |
| base | 1.3 | 1791 | 1542 | 293 | 154 |
| base | 1.2 | 1815 | 1625 | 303 | 163 |

P628 tracks the throughput requirement separately. The TLS concurrency
check in `make check` keeps 2,048 established TLS 1.2 and 1.3 clients and 64
stalled handshakes connected on one scheduler P. Every established client
gets a second response after a forced collection. The check then disconnects
some clients, shuts down the server with over 2,000 still connected, and
verifies that its sockets and connection routines have been released before
the process exits.

## `xoshiro256**` mixer (P230)

`b10rot` generates 100 million values from the initial state (1, 2, 3, 4)
and prints the sum and the final first state word. Paslang at `ed257cc`,
Go 1.27.4-X:nodwarf5 and Rust 1.99.1 all printed
`-5234804589180920489 -5109605213444730132`. Each timing series used
40 alternating pairs on logical CPU 10 of a Ryzen 7 4800H. The table gives
the median and upper quartile of the paired Paslang/reference time ratios.
Peak RSS is the median of separate traced runs.

| Reference | Profile | Median time ratio | Time Q3 | RSS pairs | Paslang KiB | Reference KiB |
|---|---|---:|---:|---:|---:|---:|
| Go | native | 0.9374 | 0.9425 | 5 | 396 | 1912 |
| Go | base | 0.9389 | 0.9423 | 5 | 396 | 1916 |
| Rust GNU | native | 0.9742 | 0.9759 | 5 | 396 | 2356 |
| Rust musl | native | 0.9862 | 0.9868 | 41 | 396 | 380 |
| Rust musl | base | 0.9854 | 0.9865 | 41 | 396 | 380 |

The 2026-11-30 Go and Rust GNU runs passed both budgets. The 2026-12-01
Rust musl repeat passed the time checks on both profiles and exceeded the
0.99 memory budget on both. The middle half of Rust musl peaks spanned
372–432 KiB in each profile. The earlier five-pair musl sample had given
a pass in base and a failure in native. In a separate 20-pair native
sample taken during computation, resident main-stack and anonymous pages
accounted for medians of 88 and 100 KiB in Paslang and 8 and 8 KiB in
Rust musl. Resident executable mappings were 204 and 288 KiB, respectively.

Commit `9e064c4` kept the shifted temporary in a register across the XORs.
A control that varied only its storage took 142.23 ms with a store and
reload and 92.57 ms with the register, over 40 alternating pairs.
Paslang emits two constant left rotations per step. Rust's native code uses
BMI2 right rotations by 57 and 19 bits for the same result. Its base code
uses left rotations and processes two generator steps per loop branch.
The mixer and the register regression produced the expected output on
amd64 (native and base) and arm64 under QEMU (max and base).

P230's historical comparison remains open. On the same Ryzen 7, rebuilt
Paslang 1.1.1 and 1.1.106 emitted the same inner loop and both took about
1.40 times Go's time. The September result of 1.006 for Paslang 1.0.147
was measured on a Ryzen 9 5950X. Measuring that revision on the Ryzen 7
is still needed to attribute the difference.

## Pointer walks and checked builds (P231, P708)

When `b8ptr` is selected, `make bench` and `make bench-rounds` also compare
Paslang's `-checkptr` build with its plain build once per CPU profile. The
outputs must match in every round and the median checked/plain time ratio
must stay within 10. The JSON records these rounds in `checkptr`.

On 2026-12-01, Paslang 1.3.108, Go 1.27.4-X:nodwarf5 and Rust 1.99.1
(musl) ran on logical CPU 10 of a Ryzen 7 4800H. Each time ratio is the
median of 40 alternating pairs. Each peak RSS is the median of five
separate traced runs per reference comparison.

| CPU | Checked/plain time | Plain/Go time | Plain/Rust time | Plain / Go / Rust peak RSS (KiB) |
|---|---:|---:|---:|---:|
| native | 1.5403 | 4.1692 | 3.3515 | 37,800 / 51,400 / 66,612 |
| base | 1.5010 | 3.6632 | 3.3623 | 37,800 / 51,364 / 66,576 |

Every executable printed `72067594031150720`. Both pointer-check overhead
measurements passed. The plain build exceeded the time budget in all four
comparisons.

On the same Ryzen 7 4800H on 2026-12-01, the P231 compiler kept private
pointer variables in typed slots of the main routine's stack frame.
A checked build still checks each dereference. The plain build can batch
contiguous byte stores and widen adjacent unsigned words before summing
them. The benchmark sources and budgets stayed fixed.

| CPU | Paslang / Go (median, Q3) | Paslang / Rust (median, Q3) | Checked / plain | Peak RSS in KiB (Paslang / Go / Rust) |
|---|---:|---:|---:|---:|
| native | 0.8550, 0.8704 | 0.5810, 0.5917 | 5.1845 | 37,804 / 51,400 / 66,616 |
| base | 0.7168, 0.7346 | 0.5807, 0.5893 | 5.3847 | 37,804 / 51,376 / 66,576 |

These are 40 alternating pairs per time comparison on logical CPU 10,
plus five independent pairs per memory comparison, using the staged
1.3.109 compiler, Go 1.27.4-X:nodwarf5 (v3 and v1) and Rust 1.99.1
(x86_64-unknown-linux-musl). The checked runs took 0.586 seconds native
and 0.598 seconds base. Every run matched the expected sum.

### When the pointer walks slowed down

On 2026-12-01, two consecutive revisions compiled the identical
`b8ptr.paslang` source. The parent of P698 was `7567962` and the commit
that introduced the generational collector was `7a2de78`. On logical CPU
10 of the same Ryzen 7 4800H, both builds printed `72067594031150720`
in all 40 alternating pairs per profile. Times are medians in milliseconds.
The last column is the median of the individual after/before ratios.

| CPU | Before P698 (ms) | With P698 (ms) | Paired time ratio |
|---|---:|---:|---:|
| native | 143.87 | 649.73 | 4.495 |
| base | 153.22 | 646.88 | 4.244 |

The emitted code shows two changes in the hot loops. The byte and word
walks update their global cursors in memory. Each step through the linked
list calls the collector's global pointer assignment routine. This
comparison isolates the November regression on one machine. A second run of
40 pairs per profile gave ratios of 4.626 on native and 4.599 on base.

The September run recorded Paslang 1.0.147 on a Ryzen 9 5950X at 0.886
of Go's time. The October P231 record gives 1.084 on the Ryzen 7 4800H
with Paslang 1.1.106. Both measurements predate P698. The first published
source commit, `9ec7c34`, declares 1.1.1. Its changelog describes
1.0.147. The P116 publication record dates the initialization of Git to
that first release. [Initial compiler source](https://github.com/garacil/paslang/blob/9ec7c34cc4199096c5e38a4adb2c909a348abed7/src/compiler/pashelp.paslang#L1169)

The original October driver printed every field that it serialized for
each pair. Its surviving standard output recovers all 22 rows of the
40-round report. Reformatting the rows reproduces the printed table and
the archived JSON length of 4,339 bytes. These are the two `b8ptr` rows
that prompted P231. Both programs printed the same result.

| October 13 run | CPU | Paslang (ms) | Go (ms) | Median ratio | Q1–Q3 |
|---|---|---:|---:|---:|---:|
| Original | native | 102.1 | 94.2 | 1.084 | 1.070–1.095 |
| Original | base | 101.7 | 94.6 | 1.084 | 1.055–1.099 |
| Later that morning | native | 101.3 | 94.7 | 1.070 | 1.056–1.087 |
| Later that morning | base | 101.6 | 93.9 | 1.084 | 1.076–1.091 |

Both September and October used Go 1.27.1-X:nodwarf5. On December 2,
the signed Arch Linux package rebuilt the Go twin for the Ryzen 7 4800H.
The October driver ran the same Go binary with its normal CPU detection
for native and with `GODEBUG=cpu.all=off` for base. Each cell below is the
median Paslang/Go ratio from 40 alternating pairs. All outputs matched.
[October driver](https://github.com/garacil/paslang/blob/341870203e00a7b9f6dd04098447e49355e658a0/scripts/bench/rounds.py)

| Paslang compiler | Native, CPUs 0–15 | Base, CPUs 0–15 | Native, CPU 10 | Base, CPU 10 |
|---|---:|---:|---:|---:|
| 1.1.1 release archive | 1.029 | 1.047 | 1.056 | 1.044 |
| 1.1.106 | 1.049 | 1.014 | 1.069 | 1.002 |
| 1.3.109 | 1.096 | 0.939 | 1.029 | 0.973 |

The current benchmark also ran twice on December 2 with the same executables,
source hashes, Go 1.27.4 and Rust 1.99.1 on CPU 10. Each entry gives the
median and Q3 of 40 alternating pairs. Native Go exceeded the Q3 limit in
the first run. A separate native-only repeat also missed (median 1.165,
Q3 1.393). The last full run passed every time, memory and pointer-check
budget. The checked/plain ratios in that run were 5.070 native and 5.210
base. Every timed program printed `72067594031150720`.

| Full run | Native / Go | Base / Go | Native / Rust | Base / Rust |
|---|---:|---:|---:|---:|
| First | 0.960, 1.108 | 0.758, 0.820 | 0.644, 0.700 | 0.601, 0.645 |
| Last | 0.833, 0.869 | 0.710, 0.726 | 0.591, 0.602 | 0.614, 0.631 |

A separate 40-pair comparison on the same logical CPU tested the first
published compiler and the October compiler (`f8c1441`). Both produced
the expected sum in every run.

| CPU | 1.1.1 (ms) | 1.1.106 (ms) | Paired time ratio |
|---|---:|---:|---:|
| native | 128.52 | 128.57 | 0.9998 |
| base | 127.68 | 127.61 | 1.0000 |

Both compilers emit the same 238 amd64 instructions from the entry of
`pas_main` through the completed walks, allowing for the label of the
identical node type descriptor. The output routines differ after the
walk. The GNU/Linux amd64 compiler from the original release archive also emits the
same instructions through the walks on both profiles.
[Original v1.1.1 release](https://github.com/garacil/paslang/releases/tag/v1.1.1)

P231 closed on 2026-12-02 with the comparison of 1.1.1 and 1.1.106
on the Ryzen 7 4800H as its historical control. The paired timings and
assembly showed no measurable slowdown between those releases. Paslang
1.0.147 was measured only on the Ryzen 9 5950X, so the September and
October runs leave the separate effects of the machine and compiler unknown.

## Recorded integer-append comparison

The [frozen 1.2.405 measurements](https://github.com/garacil/paslang/wiki/Benchmark-Results-P525-405)
recorded on 2026-11-13 meet P254's original Go acceptance. Each side appends
twenty million integers individually and reads every element for the sum;
each timed sample covers the complete program process, including setup,
allocation and any collection during execution.
Ratios below are paslang / Go on the recorded Ryzen 7 4800H host.

| CPU | Median paired time ratio | Time Q3 | Peak-RSS ratio | Time / memory budgets |
|---|---:|---:|---:|---|
| native | 0.712877 | 0.750116 | 0.574234 | 0.99 / 0.99 |
| base | 0.681668 | 0.703000 | 0.574465 | 0.99 / 0.99 |

Both profiles retain forty alternating rounds and five traced memory samples
per side, with exact output and clean statuses and diagnostics. P287's
existing class/frontier allocation fix is present in both the measured and
current runtime; the 1.2.406 baseline correctness, self-reproduction, SDK and
installation checks pass with that implementation unchanged. This records
existing performance evidence, not a new 1.2.406 timing run. The budgets are
unchanged. Rust integer-append losses remain open under P608.

## Recorded UInt32 hash comparison

The P548 measurements compare paslangc 1.2.407 with 1.2.406 and the reviewed
Go toolchain on a Ryzen 7 4800H. Each comparison has forty alternating
full-process pairs and five separate traced memory samples per side.
Native uses the host instructions and Go v3; base uses the existing
verified Go v1 capability policy. Sources, compilers, actual linked SDK
variants, executables and complete outputs remained unchanged.

Ratios below are candidate / previous release, or candidate / Go.
Q3 is the exclusive upper quartile of the forty paired time ratios.
The Go gate requires time and RSS ratios at most 0.99 and time Q3 below 1;
its seven failures remain failures under P232 and P248.

| CPU | Workload | New/old time | Q3 | New/old RSS | New/Go time | Q3 | New/Go RSS | Go gate |
|---|---|---:|---:|---:|---:|---:|---:|---|
| native | b9hash | 0.999627 | 1.005602 | 1.000000 | 1.003698 | 1.011885 | 0.371591 | FAIL |
| native | b20hash:md5 | 0.947292 | 0.951054 | 1.000000 | 1.024166 | 1.028459 | 0.389450 | FAIL |
| native | b20hash:sha1 | 1.000453 | 1.003005 | 1.000000 | 0.993448 | 0.996649 | 0.390572 | FAIL |
| native | b20hash:crc32 | 1.000366 | 1.004663 | 1.000000 | 1.001705 | 1.006118 | 0.385475 | FAIL |
| native | b20hash:adler32 | 1.000216 | 1.003817 | 1.000000 | 0.716076 | 0.722898 | 0.392817 | PASS |
| base | b9hash | 0.917264 | 0.919200 | 1.002994 | 1.208625 | 1.211196 | 0.373884 | FAIL |
| base | b20hash:md5 | 0.948561 | 0.950913 | 0.997183 | 1.025452 | 1.029601 | 0.395531 | FAIL |
| base | b20hash:sha1 | 0.837102 | 0.839450 | 0.997191 | 0.753035 | 0.754810 | 0.390110 | PASS |
| base | b20hash:crc32 | 1.003396 | 1.006669 | 0.997167 | 1.386537 | 1.388617 | 0.383442 | FAIL |
| base | b20hash:adler32 | 0.998655 | 1.003920 | 0.997207 | 0.717701 | 0.723832 | 0.392308 | PASS |

The base SHA-1 workload takes about 16% less time than the previous release;
the combined b9hash workload takes about 8% less, and MD5 about 5% less
on both CPU profiles. b9hash includes 64 SHA-256 and 256 CRC-32C passes
over 1 MiB; its improvement cannot be attributed to SHA-256 alone.
The IEEE CRC workload shows no runtime improvement here despite fewer
loop instructions. Base b9hash retains about 0.3% more peak RSS; the
other base workloads retain slightly less and native RSS is unchanged.
The unchanged Adler-32 control and native hardware paths remain visible.
These results do not establish an overall advantage over Go or Rust;
there is no audited Rust twin for these hash programs.

[Full results and protocol](https://github.com/garacil/paslang/wiki/Benchmark-Results-P548-407)
include every round, output, memory sample and strict verdict.
The [raw record](https://raw.githubusercontent.com/wiki/garacil/paslang/benchmark-results-p548-407.json)
has SHA-256 `c178141c3dea28251fb0fed57e574ecbca12c828334db25f6668a8927a4d36d5`.

## Recorded FMA comparison

The historical P602 measurements use an unpublished paslangc 1.2.408 candidate, Go 1.27.3-X:nodwarf5 and Rust
1.99.1 on the Ryzen 7 4800H. Every row evaluates sixteen fused Horner steps
at thirty million points and accumulates the results in order. Every complete
output is `4737506260561199801` followed by a newline. Forty alternating
process pairs and five separate traced RSS samples per side give 400 timed
executions and 50 memory executions across these five comparisons.

Ratios are paslang / reference; Q3 is the exclusive upper quartile of the
forty paired time ratios. The gates remain time and RSS at most 0.99, with
Q3 below 1. Both Go rows pass. All three Rust rows fail time and Q3 while
passing memory; those gaps remain open under P613.

| Reference/provider | CPU | Time ratio | Q3 | Peak-RSS ratio | Gate |
|---|---|---:|---:|---:|---|
| Go | native | 0.987872 | 0.997571 | 0.121377 | PASS |
| Go | base | 0.914949 | 0.919747 | 0.107584 | PASS |
| Rust musl | native | 2.693034 | 2.716505 | 0.720430 | FAIL |
| Rust musl | base | 1.378774 | 1.384112 | 0.559633 | FAIL |
| Rust GNU | native | 2.667997 | 2.685876 | 0.112605 | FAIL |

Native uses the host's FMA instructions and Go v3. Base pairs the compiled
Paslang software path with the reviewed Go v1 software path or the proved
static musl software provider. GNU keeps its ordinary native provider;
GNU base FMA remains outside the reviewed baseline evidence. These are
focused FMA results, with the other benchmark workloads retaining their
own measurements and pending targets.

The original comparison coordinator stopped after its two valid Go rows
because its post-run validator used the wrong section budget key. The
separate retained-data proof preserves that failed record and certifies the
Go rows against unchanged measured inputs, binaries and every Go selection.
A fresh corrected coordinator measured all three Rust rows. The complete
records preserve both intervals, all raw outputs and strict verdicts.

[Full results and protocol](https://github.com/garacil/paslang/wiki/Benchmark-Results-P602-408)
include every paired round and memory sample. The
[raw record](https://raw.githubusercontent.com/wiki/garacil/paslang/benchmark-results-p602-408.json)
has SHA-256 `ff712e6ba0915b270020ca28fdd0b6a3c406a7da46d692db439f258d482e8b92`.

These are retained prototype measurements, not a new run of the current
release. They do not establish an overall runtime advantage.

## Go

Review the host and operating-system CPU capabilities, then set the highest
supported GOAMD64 level explicitly. For a reviewed v3 host:

~~~sh
make bench BENCH_GO_NATIVE_LEVEL=v3
make bench-rounds BENCH_GO_NATIVE_LEVEL=v3
~~~

Both use the full Go suite. Select programs with BENCH_PAIRS and references
with BENCH_REFERENCE=go,rust. Set BENCH_CPU=native or base for one profile;
the default covers both. Compiler measurements use a fresh generated nonce
every round and record executable sizes alongside build time.

Compiler processes keep their ordinary host CPU capabilities. Target flags
select the generated program's CPU profile; the Go base runtime mask applies
only when that program executes. Build and execution environments are recorded
separately, so targeting a baseline CPU does not throttle the Go compiler.

The reviewed Go reference is the exact Linux/amd64
`go1.27.4-X:nodwarf5` toolchain identified in reference_policy.py. Other
builds, including plain go1.27.4, require a new source and identity review.
The full Go source, assembly headers and compiler tools enter the reuse
fingerprint. GOENV is disabled, inherited CPU overrides are removed and
GOEXPERIMENT is cleared while retaining the reviewed embedded defaults.

Each invocation builds a fresh metadata probe before measurement. It reads
all 36 internal CPU booleans and raw CPUID, and initializes net/http so both
Go CPU parsers run. Native keeps ordinary detection. Base uses GOAMD64=v1
and cpu.all=off, restoring ERMS only when independently detected. Hosts
with FSRM or uncontrolled optional ISA fields cannot currently receive a
baseline comparison. The effective state and silent startup are checked;
unsupported baseline configurations fail before timing. Only CPUID's
logical-CPU APIC identifier is excluded from stable capability identity;
raw observations remain available.

Each actual Go executable also receives an ELF/provider check. Base
currently requires a static executable without PT_INTERP, DT_NEEDED or
PT_DYNAMIC. External loaders and C libraries require separate reviewed
startup/IFUNC evidence. Native keeps ordinary linkage, and CGO defaults
stay unchanged. Refused comparisons retain artifact metadata and their
reason in JSON; they are missing evidence, never speed wins. There is no
assertion file that overrides this gate. The twelve audited Go peers used
for the Rust comparison are static; this does not certify every program
in the full Go suite.

To prepare and inspect the same capability discovery directly:

~~~sh
python3 -I -c 'import json,shutil,sys; sys.path.insert(0,"scripts/bench"); from reference_policy import prepare_go_capabilities; print(json.dumps(prepare_go_capabilities(shutil.which("go"),"build/bench/go-capabilities"),indent=1))'
~~~

The discovery directory retains raw command, environment, binary, source
and process-cleanup evidence. Its supervisor has a deadline and owns only
that command's descendants. A failed or forced cleanup invalidates the
discovery. No probe runs inside a workload or compiler timing sample.

## Rust

Use a compiler and matching standard-library components. Put that compiler
on PATH before invoking Make. An explicit sysroot does not make a different
distribution's compiler metadata compatible.

BENCH_RUST_TARGET selects the target triple, BENCH_RUST_SYSROOT selects its
matching standard library, and BENCH_RUST_PROVIDER identifies gnu or musl.
Those inputs and their content fingerprints are retained in JSON and
artifact reuse records.

An ordinary GNU native comparison is:

~~~sh
make bench-rust BENCH_CPU=native \
  BENCH_RUST_TARGET=x86_64-unknown-linux-gnu \
  BENCH_RUST_SYSROOT=/path/to/matching/sysroot \
  BENCH_RUST_PROVIDER=gnu
~~~

Use make bench-rust-rounds with the same configuration for 40 alternating
rounds. GNU-native remains an ordinary, unmasked reference. A musl
native/base series is separate from GNU; their results are never merged
into one native/base series.

Baseline performance requires retained linked-program ISA/provider evidence,
selected with BENCH_RUST_CAPABILITY_PROOF. Merely using target-cpu=x86-64,
a musl target, a successful run on a newer CPU, or
RUST_STD_DETECT_UNSTABLE does not certify precompiled std, compiler-builtins,
libm, libc or their dispatch paths. Missing evidence fails before timing.

Prepare portable candidate evidence from retained files with:

~~~sh
python3 scripts/bench/reference_caps.py \
  --rustc /path/to/matching/sysroot/bin/rustc \
  --rust-sysroot /path/to/matching/sysroot \
  --binary /path/to/compiled-musl-base-program \
  --evidence correctness=/path/to/correctness.json \
  --evidence isa=/path/to/reviewed-disassembly.txt \
  --evidence provider=/path/to/provider-provenance.txt \
  --prepare-proof /path/to/base-proof.json
~~~

This inspects linkage and text against the fixed reviewed policy; it leaves
all review checks false. Review the retained correctness, ISA and provider
evidence before marking those checks true. Unknown optional instructions
and unreviewed REP-BSF contexts are refused. A supplied JSON assertion
cannot widen the fixed CPU-discovery or instruction-context exceptions.
The benchmark scans and binds each actual linked executable, including
fresh generated compiler-probe nonces, before any baseline timing.

Rust uses opt-level=3, default randomized HashMap hashing and ordinary
destruction. String-map keys borrow stable prebuilt strings; inserts do not
clone String values. Pointer workloads use safe ownership and iterative
list destruction, whose work remains timed.

## Fused multiply-add capabilities

The b44fma pair evaluates the same sixteen-term Horner polynomial at thirty
million points and accumulates the results in order. Paslang uses `Fma`, Go
uses `math.FMA`, and Rust uses `f64::mul_add`; the complete output must match.
A multiply followed by an add is insufficient because it rounds twice.

Every b44 executable receives a linked-code check before timing. Paslang
base must contain no optional FMA instruction; native must select the path
supported by the observed host. The Go base CPU mask must select its pure
software fallback, while a native FMA host must reach hardware FMA. Rust
musl base requires both the fixed linked-program ISA proof and proved calls
to its static software FMA provider. Native Rust must reach hardware FMA
on an FMA host. A GNU base executable with an optional dispatch path is
refused before measurement. Provider identity and retained disassembly
remain bound to the actual executable.

A Rust-only b44 native run also requires the reviewed Go toolchain for an
untimed CPU probe. This supplies an independent host capability observation;
it does not run Go as a timed reference. A Rust-only base run does not need
that probe. The usual Go native-level option is required when Go itself is
a selected native reference. Probe setup and code inspection stay outside
all workload timing samples.

The compiled-target FMA policy applies even on a host with FMA. It was first
validated in the held 1.2.408 candidate; earlier implementations could dispatch
to hardware. Comparing those binaries directly does not compare equal CPU
capabilities. This suite checks the actual selected path rather than accepting
a target flag as evidence.

## Evidence and tests

run.py and rounds.py retain every requested round, full stdout including trailing
newlines and non-UTF8 bytes, stderr, statuses, timeouts and memory failures.
Every sample must finish successfully with empty stderr. CPU warnings with
status zero invalidate the sample. Time and memory samples alternate execution order. A failed early round
cannot disappear behind a later successful round. Forty-round comparisons
also require the upper quartile below 1; all existing time/memory budgets
remain strictly below 1.

The server comparisons retain every timed run and separate traced sample.
Both must produce the full expected self-test counts with empty stderr.
The timed supervisor cleans up descendants and reports timeouts with partial
output. Missing samples, failed cleanup and failed exit statuses invalidate
the pair. The report recomputes verdicts from the individual samples.
Server timing uses the supervisor's monotonic elapsed time.

Peak memory is the process's VmHWM at its traced exit, with transparent
huge pages disabled. A separate sampler consumes SIGCHLD through signalfd
and promptly forwards delivery signals, including Go's preemption signals.
The caller's signal handlers, mask, timers and wakeup descriptor stay intact.
Setup, exec and execution share a deadline; cleanup is bounded separately.
Timeouts, observer failures and leftover descendants invalidate the sample.
The helper requires a single-threaded caller and a reviewed GNU libc ABI.
Timed runs remain separate from traced memory samples.

JSON identifies compiler versions/bytes, CPU configuration, flags, source
and linked-library contents, provider and executable identity. Reusing a
stale artifact fails. Report generation keeps Go and Rust columns separate
and preserves legacy records without inventing missing Rust observations.

Normal make check runs deterministic compiler-free harness, tracer, Go
policy/process-scope, Rust capability and compiler-report checks. Their stubs use synthetic timing values only to
test verdicts and failure accounting; they are never performance evidence.
Real correctness comparisons run all 29 sections on amd64 native/base and
arm64 under QEMU. QEMU results establish correctness, not native ARM speed.

Equal output does not prove equal memory-safety or HashDoS guarantees.
Rust ownership checks, runtime bounds checks and programmer obligations
are distinct contracts. Preserve those distinctions when explaining wins
or planning an optimization. Losses and ties remain visible work items.
