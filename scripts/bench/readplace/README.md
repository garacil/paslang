# Read a request into the variable retained by a closure

On December 22, P748 reduced the median for 32,768 short lines
retained by closures from 5.175 to **1.768 ms**. Go took 4.079 ms
and Rust 4.503 ms. With launch order reversed the times were
1.772, 4.082 and 4.523 ms, respectively. See the [P748 measurements,
binary comparison and commands](../gc/README.md#retained-closures-on-the-ryzen-9-5950x-p748)
and [raw samples](../gc/p748.csv). Earlier sections below report
the results for their own revisions.

Each program reads newline-terminated ASCII requests from standard input in
batches of 64. In the default mode every pass reads one line and saves a
closure over that line. Once the batch is complete, the program calls the
closures in input order. With the argument `fields`, it reads into a record
field on each row and visits the retained records in the same order. Both
modes score the length and first, middle and last bytes of every request,
fold the scores in order and print the line count and checksum.

Run from this directory on GNU/Linux amd64 with x86-64-v3 support. The commands
use CPU 10. Choose a CPU available on the test machine.

```sh
python3 input.py 1 > /tmp/requests-64
python3 input.py 512 > /tmp/requests-32768
paslangc -cpu v3 -o /tmp/readplace-pas readplace.paslang
GOAMD64=v3 go build -trimpath -o /tmp/readplace-go readplace.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o /tmp/readplace-rust readplace.rs
PASLANG_MAXPROCS=1 taskset -c 10 /tmp/readplace-pas < /tmp/requests-32768
GOMAXPROCS=1 taskset -c 10 /tmp/readplace-go < /tmp/requests-32768
taskset -c 10 /tmp/readplace-rust < /tmp/requests-32768
```

Append `fields` to an executable's arguments to run the field control.
Expected outputs are `64 973712610` and `32768 826288598`. The inputs contain
complete batches. The larger one replays 2,261,006 bytes in 512 batches.

## Measurements on 2026-12-10 CET

Whole-process median wall time in milliseconds on an AMD Ryzen 7 4800H,
Linux 6.18.67, with one logical CPU. Each sample starts a new process with a
regular file on standard input. Runs rotated between compilers after warmup.
The 64-line cases used 90 samples per compiler and mode. The larger replay
used 36. Go 1.27.4 and Rust 1.100.1 targeted x86-64-v3.

| Input and destination | Paslang candidate | Paslang previous | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64 lines, captured | 0.588 | incorrect output | 1.469 | 1.141 |
| 64 lines, fields | 0.519 | 0.551 | 1.543 | 1.150 |
| 32,768 lines, captured | 8.510 | incorrect output | 5.741 | 5.470 |
| 32,768 lines, fields | 6.672 | 6.681 | 4.901 | 4.378 |

The previous compiler produced a zero checksum in captured mode. Its field
control uses a temporary string followed by an assignment, the spelling that
compiler accepts. The candidate passes the checked field address directly
to the reader. Both field versions produced the reference checksums.

In the captured loop, the previous compiler passed a shared stack slot to
the reader. The candidate passes the address of the string in the current
pass's cell. The Go executable allocates a closure holding the returned string
descriptor. Rust keeps an owned string in each boxed callable. The candidate
also allocates the per-pass cell and closure environment and stores references
through the runtime barriers. Closure creation costs are tracked in P748.

In the larger replay, all three read the same bytes. Paslang's buffered reader
scans a byte at a time for LF. Go's linked `ReadSlice` calls `IndexByte`, whose
machine code compares multiple bytes at once. Rust's linked reader calls
`memchr_aligned`, which inspects machine words. In a separate trace, paslang
made 554 standard-input reads, Go 559, and Rust 278. Rust requested 8 KiB per
read, compared with up to 4 KiB in Go and paslang. The field control retains
the replay gap even without closure allocation.

## P778 buffered line input on 2026-12-10

The same GNU/Linux host and compiler targets ran the published and new readers in balanced order. Each table entry is a whole-process median in milliseconds from 50 runs after warmup. The receiver ran on CPU 10 with one processor. The pipe producer ran on CPU 12. Every process returned the independently calculated checksum.

| Input and destination | Previous | New | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64 requests, fields | 0.480 | 0.513 | 1.464 | 1.030 |
| 32,768 requests, fields | 6.606 | 4.565 | 4.965 | 4.199 |
| 32,768 requests, closures | 8.475 | 6.356 | 5.759 | 5.278 |
| 256 lines up to 65,539 bytes, fields | 14.720 | 4.125 | 5.490 | 3.255 |
| One 1,048,589-byte line and 63 short lines, fields | 47.258 | 2.476 | 3.025 | 2.295 |
| 32,768 requests over a pipe, fields | 7.888 | 5.936 | 5.709 | 4.992 |

Generate the two additional inputs from the benchmark directory.

```sh
python3 input.py 4 --long-lines > /tmp/requests-long
python3 input.py 1 --oversized > /tmp/requests-oversized
```

The expected outputs are `256 155037312` and `64 320856114`. For the pipe case, feed the regular 32,768-request input through a separate producer.

```sh
taskset -c 12 cat /tmp/requests-32768 | PASLANG_MAXPROCS=1 taskset -c 10 /tmp/readplace-pas fields
```

The reader searches newly arrived bytes using the existing byte-search kernel. Its window starts at 8 KiB and grows to 128 KiB. A longer line keeps full windows as fragments. A single complete fragment can become the result directly. Otherwise the reader joins the fragments in order into a string of the exact size. A later read keeps at most the ordinary window. Reading a 1,048,589-byte line with automatic collection disabled handed out 2,579,520 bytes on each architecture. The previous reader handed out 137,591,424 bytes.

The x86-64-v3 application links the base SDK reader and uses SSE2. An additional application compiled with `-cpu v3+aes+pclmul` links the v3 SDK reader and uses AVX2. Its medians were 4.604 ms for regular requests and 2.447 ms for the oversized case. The Go executable searches with `IndexByte` and joins fragments. Rust uses a word-parallel delimiter search and grows its byte vector.

Rust holds its standard-input lock across the primary benchmark. Paslang serializes each call. In a separate regular-file comparison using a per-line lock, the median for fields was 4.575 ms for paslang, 5.278 for Go and 4.525 for Rust. On the pipe the corresponding medians were 5.960, 6.139 and 5.164 ms.

The [owned-string copy control](copies/README.md) repeats the long workload entirely in memory. P779 follows the allocation and copy costs that remain there. P748 covers the cost of retained closures.

## Receiving into the selected record field

The programs in `select/` alternate 250,000 integer messages between two
capacity-one buffered channels, so exactly one arm can receive on each pass.
Both destination indices have a side effect. Each increments a shared count
and chooses a slot among 32 records. Paslang binds both destinations before
selection in source order. The Go and Rust twins explicitly evaluate the two
indices in that order. Each program checks the chosen row's value on every
pass and prints `500000 517800264`. The previous compiler's control binds
the indices, receives into a temporary and assigns the selected field.

```sh
cd select
paslangc -cpu v3 -o /tmp/selectplace-pas selectplace.paslang
GOAMD64=v3 go build -trimpath -o /tmp/selectplace-go selectplace.go
RUSTFLAGS="-C target-cpu=x86-64-v3" cargo build --locked --release
PASLANG_MAXPROCS=1 taskset -c 10 /tmp/selectplace-pas
GOMAXPROCS=1 taskset -c 10 /tmp/selectplace-go
taskset -c 10 target/release/selectplace
```

All five optimized executables ran in balanced order on the same logical
CPU with 60 samples per build. Rust used crossbeam-channel 0.5.15. Times
include launching and exiting the process.

| 250,000 receipts | Median ms | 25th–75th percentile ms |
| --- | ---: | ---: |
| Paslang final lowering | 8.456 | 8.252–8.700 |
| Paslang first structured lowering | 10.137 | 10.006–10.344 |
| Paslang previous compiler, explicit temporaries | 8.824 | 8.609–9.071 |
| Go | 22.922 | 22.578–23.318 |
| Rust | 11.440 | 11.322–11.569 |

The first structured lowering called the index routine twice, received into
two temporary words and branched to copy the chosen word into its field.
In the final executable the compiler inlines both index calls, checks and
binds both field addresses before selection, then supplies those addresses
to the selector. A ready buffered channel writes its integer directly to
the selected field. The routine continues after `rt_select` without testing
which arm ran. Go dispatches on the result of `runtime.selectgo`. Rust
uses crossbeam's source-order selection.

## P779 comparisons on 2026-12-10

The same six reader inputs ran with the P778 and P779 SDK applications, Go 1.27.4 and Rust 1.100.1 on the Ryzen 7 4800H. Values are median receiver milliseconds across 50 measured runs per executable. A native parent timed process launch through exit after opening the input. The receiver ran on CPU 10 and the pipe producer on CPU 12. Every result matched the reference checksum.

| Workload | Previous | P779 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64 requests, fields | 0.435 | 0.439 | 1.496 | 0.782 |
| 32,768 requests, fields | 4.438 | 4.379 | 5.049 | 3.805 |
| 32,768 requests, closures | 6.276 | 6.393 | 5.738 | 4.826 |
| 256 long lines, fields | 3.951 | 3.906 | 6.527 | 2.852 |
| One oversized line and 63 short lines, fields | 2.203 | 2.154 | 3.225 | 1.853 |
| 32,768 requests over a pipe, fields | 4.529 | 4.572 | 6.016 | 3.812 |

For ordinary requests the file and pipe distributions overlap the previous SDK. A longer replay exercises sustained string allocation. Generate it with `python3 input.py 64 --long-lines` and pass the resulting file to the same field readers, directly or through the pinned pipe producer. Its 54,641,664 bytes produce `4096 1559740608` on all builds.

| 4,096 long lines, median of 25 runs (ms) | Previous | P779 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Regular file | 38.998 | 32.861 | 45.893 | 19.346 |
| Pipe | 39.622 | 34.072 | 45.908 | 19.018 |

The P779 receiver peaked at a median 11,056 KiB on both sources, down from 14,636 KiB. Linking the v3 SDK reader with `-cpu v3+aes+pclmul` gave 30.643 ms for the file and 30.573 ms for the pipe. All measured processes returned the expected checksum with zero major faults.

The [owned-string lifetime benchmark](lifetime/README.md) compares retaining the last 64 copies with keeping all 4,096 results alive.

## Reading long lines on the Ryzen 9 5950X (P832)

The regular file contains 4,096 lines and 54,641,664 bytes. The field
reader retains 64 independent strings at a time. Every executable
printed `4096 1559740608` for both the file and the pipe.

Run the three build commands above. From this directory, generate the
file and run the receiver with each compiler's executable.

```sh
python3 input.py 64 --long-lines > /tmp/requests-long
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for exe in /tmp/readplace-pas /tmp/readplace-go /tmp/readplace-rust; do
    taskset -c 10 "$exe" fields < /tmp/requests-long
    taskset -c 12 cat /tmp/requests-long | taskset -c 10 "$exe" fields
done
```

On December 21, 2026, the receiver ran on CPU 10 under Linux 7.3.8
with boost off. Go 1.27.5, Rust 1.100.1 and both Paslang builds targeted
x86-64-v3. The native parent opened the input first, then timed process
launch through exit. For the pipe, the producer ran separately on CPU 12.
Each series used four warmups and 72 measured runs per build and input,
with all 24 launch orders equally represented. The second series reversed
the order. Each cell gives the two medians in milliseconds.

| Input | Paslang P832 | Paslang before | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 4,096 long lines from a file | 10.800 / 10.815 | 12.794 / 12.792 | 30.038 / 29.802 | 15.745 / 15.730 |
| Same input through a pipe | 11.695 / 11.640 | 13.757 / 13.695 | 31.658 / 31.416 | 16.604 / 16.557 |
| 64 short requests | 0.366 / 0.363 | 0.366 / 0.362 | 0.940 / 0.938 | 0.688 / 0.680 |
| 32,768 short requests | 3.547 / 3.579 | 3.760 / 3.781 | 3.531 / 3.551 | 3.200 / 3.193 |
| Same short requests, closures | 5.432 / 5.466 | 5.642 / 5.672 | 4.125 / 4.142 | 4.528 / 4.547 |
| One oversized line and 63 short lines | 1.784 / 1.798 | 1.829 / 1.844 | 1.596 / 1.612 | 1.450 / 1.475 |
| [In-memory copies](copies/README.md), `fresh 64 long` | 3.025 / 3.022 | 3.008 / 3.011 | 5.459 / 5.484 | 3.447 / 3.441 |

For the long file, the first series had middle halves of 10.781–10.825 ms
in Paslang, 15.712–15.794 in Rust and 29.624–30.342 in Go. The median
peak RSS was higher in Paslang at 12,256 KiB against 3,820 in Rust and
8,312 in Go. The two Paslang builds overlapped on the 64 short requests
and on the in-memory control. Rust led on sustained short requests and
the oversized line. Go led on captured short requests.

Both Paslang builds made 1,032 reads from the long file, including EOF.
Go made 15,361 and Rust 6,672. Go's `ReadString` collects fragments and
copies them into a builder. Rust's `read_line` extends a vector and checks
UTF-8. The inputs here are ASCII. Paslang accepts arbitrary bytes and
retains carriage returns.

The linked Rust `memchr_aligned` tests two machine words together before
locating a matching byte. Paslang now tests four vectors together in the
shared amd64 `IndexByte` kernel, then searches a matching group in order.
The base SDK skips 64 bytes per miss. The AVX2 SDK skips 128.
The primary command above links the base SDK reader. A separate 24-round
check with `-cpu v3+aes+pclmul` linked the AVX2 reader and took 10.336 ms
against 10.706 before on the long file.

The reader found 3,070 of the 4,096 lines entirely inside its current
buffer. Only the rest entered the refill routine. In separate instrumented
runs, time spent searching for line feeds fell from 3.427 to 1.387 ms.
Both builds grew the window four times and joined no fragments on this
input. The oversized case required a join. The [kernel tests](../../../testdata/strkern.paslang)
compare the first match with a scalar reference. The [reader tests](../../check_readchunks.py)
also exercise failed reads, a missing final newline and two parked readers.

## Reading short requests into record fields (P866)

On December 21, 2026, Paslang took **3.091 ms** to read 32,768 short
requests into record fields, down from 3.575 ms. That is 13.5% less time
than the previous build, 3.3% less than Rust and 13.4% less than Go.
All four programs printed `32768 826288598` for the same 2,261,006 bytes.

Build the three programs at the top of this page, then run the field
reader with the file open before launch.

```sh
python3 input.py 512 > /tmp/requests-32768
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for exe in /tmp/readplace-pas /tmp/readplace-go /tmp/readplace-rust; do
    taskset -c 10 "$exe" fields < /tmp/requests-32768
done
```

The Ryzen 9 5950X ran Linux 7.3.8 with boost off. Both Paslang builds,
Go 1.27.5 and Rust 1.100.1 targeted x86-64-v3. The P832 launch and
measurement procedure above includes startup and exit. Each series
used four warmups and 72 timed runs per executable per input. The
second reversed both the round order and the order within each round.
These are whole-process medians in milliseconds.

| Input | Paslang P866 | Paslang before | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 32,768 short requests, fields | 3.091 / 3.039 | 3.575 / 3.521 | 3.570 / 3.533 | 3.198 / 3.186 |
| 4,096 long lines from a file | 10.807 / 10.784 | 10.826 / 10.791 | 29.881 / 29.957 | 15.810 / 15.813 |
| Same long lines through a pipe | 11.635 / 11.608 | 11.639 / 11.623 | 31.580 / 31.634 | 16.602 / 16.632 |
| Short requests retained by closures | 5.258 / 5.287 | 5.424 / 5.438 | 4.115 / 4.139 | 4.522 / 4.521 |
| 64 short requests | 0.354 / 0.363 | 0.357 / 0.366 | 0.956 / 0.977 | 0.683 / 0.682 |
| One oversized line and 63 short lines | 1.808 / 1.799 | 1.806 / 1.796 | 1.627 / 1.590 | 1.484 / 1.476 |
| In-memory copies, `fresh 64 long` | 3.013 / 3.048 | 3.041 / 3.072 | 5.475 / 5.491 | 3.437 / 3.454 |

The middle halves of the short field timings were 3.077–3.114 and
3.004–3.079 ms in Paslang, 3.166–3.244 and 3.152–3.221 in Rust,
3.513–3.624 and 3.493–3.608 in Go. In the first series median peak
RSS was 2,836 KiB in both Paslang builds, 2,280 in Rust and 5,736 in
Go. Paslang incurred 678 minor faults against 87 in Rust and 135 in Go.
There were no major faults. The two Paslang builds overlapped on long
lines, tiny input, the oversized line and in-memory copies. Go still led
on closures and Rust on the oversized line.

The linked Rust program locks standard input once and unrolls the reads
into the 64 records. It reserves string space, copies the bytes and
checks UTF-8. Go stores the strings in its local array and uses
`ReadString` to collect the fragments. Paslang keeps its per-call mutex.
As in Go's stack write barrier analysis, the compiler now distinguishes
destinations it can prove are in the current frame. For these, it saves
the address before reading, tracks it through waits and stack moves, and
stores the returned pointer and length directly. Other destinations
keep the collector's store path. Every line still owns its bytes.

Both Paslang builds and Rust made 278 reads including EOF. Go made
559. In separate instrumented runs, 32,492 lines were already complete
in Paslang's window. The SSE2 search now locates the first match using
the four comparison masks it already computed. The median time inside
the search probes fell from 1.224 to 1.103 ms. Result construction took
2.292 and 2.289 ms. The probes add overhead to each call, so these
figures cannot be added to reproduce the uninstrumented totals.
The allocator charged 2,532,272 bytes after initial lookahead in both
builds. Neither triggered a collection in this run.

The primary build links the base SDK. In a separate 24-round check with
`-cpu v3+aes+pclmul` and the AVX2 SDK, short requests took 3.133 ms
against 3.550 before. ARM64 under QEMU was used for correctness only.
The [reader tests](../../check_readchunks.py) inspect the calls for local
and shared destinations, keep fields across collections and check two
readers parked on one processor.

## Reading a line larger than the input window (P867)

On December 21, 2026, the field reader took **1.362 ms** for one
1,048,589-byte line followed by 63 short lines. That was 24.2% less
time than the previous build, 7.1% less than Rust and 15.6% less than
Go. Reversing the launch order gave a 6.6% lead over Rust. All four
programs read 1,050,606 bytes and printed `64 320856114`. They kept
all 64 strings until scoring the records in order.

Build the three programs at the top of this page. From this directory,
generate the regular file and run the field case.

```sh
python3 input.py 1 --oversized > /tmp/requests-oversized
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for exe in /tmp/readplace-pas /tmp/readplace-go /tmp/readplace-rust; do
    taskset -c 10 "$exe" fields < /tmp/requests-oversized
done
```

The Ryzen 9 5950X ran Linux 7.3.8 with boost off. Paslang, Go 1.27.5
and Rust 1.100.1 targeted x86-64-v3. The previous Paslang build was
P866. The P832 procedure times launch through exit after opening the
input. Each series used four warmups and 72 measured runs per build
and case, with each of the 24 orders represented three times. The
second series reversed the rounds and the order within each round.
These are the medians in milliseconds.

| Input | Paslang | Previous | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| One oversized line and 63 short lines | 1.362 / 1.386 | 1.797 / 1.813 | 1.614 / 1.618 | 1.467 / 1.484 |
| 32,768 short lines in fields | 3.086 / 3.069 | 3.096 / 3.070 | 3.608 / 3.594 | 3.206 / 3.200 |
| 4,096 long lines from a file | 10.859 / 10.878 | 10.909 / 10.941 | 30.382 / 30.397 | 15.890 / 15.890 |
| Same long lines through a pipe | 11.697 / 11.686 | 11.793 / 11.742 | 32.106 / 31.948 | 16.714 / 16.719 |
| 32,768 short lines in closures | 5.356 / 5.348 | 5.304 / 5.305 | 4.146 / 4.147 | 4.549 / 4.539 |
| 64 short lines | 0.366 / 0.364 | 0.368 / 0.364 | 0.956 / 0.973 | 0.693 / 0.696 |
| In-memory copies of the long lines | 3.102 / 3.064 | 3.058 / 3.069 | 5.553 / 5.562 | 3.480 / 3.481 |

In the oversized case the middle half of Paslang's times fell below
the other three ranges in both series. These memory and fault counts
are medians from the first series. There were no major faults.

| Build | First p25–p75, ms | Second p25–p75, ms | Peak RSS, KiB | Minor faults |
| --- | ---: | ---: | ---: | ---: |
| Paslang | 1.354–1.375 | 1.373–1.424 | 1,692 | 367 |
| Previous | 1.787–1.822 | 1.805–1.831 | 2,580 | 616 |
| Go | 1.557–1.651 | 1.541–1.662 | 7,760 | 121 |
| Rust | 1.454–1.502 | 1.472–1.519 | 3,020 | 356 |

Go's `ReadString` collects fragments and copies them into a builder.
Rust's `default_read_until` grows the destination as it consumes the
input. Paslang now appends each full 128 KiB window to a private string
and immediately reuses the window. The linked reader calls `rt_strappend`
on both architectures. The result can grow in place when the adjacent
pages are available. The final partial window still uses `Copy` so
the reader keeps any bytes past the delimiter for the next call.

Separate probes counted four window growths and 21 reads including EOF
in both Paslang builds. Go made 258 reads and Rust 130. The old reader
kept eight full windows and joined them at the end. In the new build
the result stayed in place after its first allocation. The payload
copies actually rose by 13 bytes, from 1,050,542 to 1,050,555, because
the final 13 bytes pass through a temporary. Both builds copied another
122,880 bytes while growing the window. Reusing the same pages reduced
the bytes charged to the allocator from 2,587,712 to 1,605,120 including
lookahead. Neither build triggered a collection. Median time inside
the read calls fell from 776 to 436 µs. Building the oversized result
took 443 µs before and 432 µs after. These probes are outside the timed
series.

The primary build links the base SDK. The AVX2 SDK control with
`-cpu v3+aes+pclmul` took 1.369 ms against 1.798 before in 24 rounds.
Go still led on captured short lines, where Paslang took about 1%
longer than before. The [reader tests](../../check_readchunks.py)
keep binary lines across refills, mutations and collections and check
the allocation bound and parked readers. ARM64 under QEMU served
only for correctness.

## Reusing storage for private input records (P868)

On December 22, 2026, reading 32,768 short lines took **1.765 ms**,
42.7% less time than P870, 44.9% less than Rust and 51.0% less than Go.
For 4,096 long lines the median fell from 11.044 to **7.593 ms**.
The program still reads 64 independent fields before scoring them.
The three benchmark sources and the input generator are unchanged.

Use the build commands at the top of this page. In the following
commands the file reader runs alone on one logical processor. The
pipe producer has a separate processor.

```sh
python3 input.py 64 --long-lines > /tmp/requests-long
python3 input.py 32768 > /tmp/requests-continuous
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for exe in /tmp/readplace-pas /tmp/readplace-go /tmp/readplace-rust; do
    taskset -c 10 "$exe" fields < /tmp/requests-32768
    taskset -c 10 "$exe" fields < /tmp/requests-long
    taskset -c 12 cat /tmp/requests-long | taskset -c 10 "$exe" fields
    taskset -c 10 "$exe" fields < /tmp/requests-continuous
done
```

The expected counts and checksums are `32768 826288598`,
`4096 1559740608` for both long inputs and `2097152 1158636670`
for the continuous stream. For the closure control omit `fields`.
Use an empty regular file and `input.py 1` for the startup controls.

### Elapsed time

The Ryzen 9 5950X ran Linux 7.3.8 with boost off. Paslang, Go 1.27.5
and Rust 1.100.1 targeted x86-64-v3. The primary Paslang program
linked the base SDK. Each series used four warmups and 72 measured
runs of each build for each case. Each of the 24 orders occurred
three times. The second series reversed the rounds and the order
within each round. The native launcher used CLOCK_MONOTONIC from
before posix_spawn through wait4, after opening the input. All
outputs and exit statuses were checked. Each pair is the median
in milliseconds in the two series.

| Input | Paslang | P870 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 32,768 short lines | 1.765 / 1.767 | 3.079 / 3.080 | 3.603 / 3.535 | 3.204 / 3.182 |
| 4,096 long lines | 7.593 / 7.539 | 11.044 / 10.449 | 29.834 / 29.402 | 15.556 / 15.458 |
| Same long lines through a pipe | 8.437 / 8.376 | 11.891 / 11.601 | 31.848 / 31.395 | 16.502 / 16.352 |
| Short lines in closures | 5.168 / 5.269 | 5.172 / 5.285 | 4.058 / 4.109 | 4.504 / 4.512 |
| Oversized line and 63 short lines | 1.377 / 1.379 | 1.363 / 1.362 | 1.597 / 1.597 | 1.468 / 1.467 |
| Empty file | 0.341 / 0.340 | 0.331 / 0.332 | 0.963 / 0.945 | 0.662 / 0.659 |
| 64 short lines | 0.366 / 0.364 | 0.355 / 0.356 | 0.977 / 0.940 | 0.673 / 0.696 |
| In-memory copies of the long lines | 3.020 / 3.090 | 2.999 / 3.048 | 5.483 / 5.476 | 3.441 / 3.508 |

The middle half of Paslang's times for the short file, long file
and pipe lay below all three other ranges in both series. For the
short file it was 1.759–1.787 and 1.757–1.796 ms. For the long file
it was 7.564–7.619 and 7.508–7.579 ms. Go led the closure control.
For the oversized input Paslang took 1.377 / 1.379 ms, with
370 minor faults against 366 previously, 122 in Go and 354 in Rust
in the first series.

In 24 additional rounds the continuous stream took 91.686 ms against
119.634 before, 161.756 in Go and 151.226 in Rust. Another 24 rounds
with the AVX2 SDK (`-cpu v3+aes+pclmul`) gave 1.834 ms for the short
file and 6.887 ms for the long file.

[All 5,312 observations](p868.csv) include the warmups. Exclude the
negative rounds and group by series, input and variant. Divide `ns`
by one million for milliseconds. The two main series and the sustained
stream compare `base` (P870) and `candidate` (P868). In the secondary
series they are `prioravx` and `finalavx`. Use `input.py 1 --oversized`
for `huge` and [fresh 64 long](copies/README.md) for `copies`.

### Memory and reads

First-series medians from wait4 include startup. Each cell gives
peak RSS in KiB followed by minor faults. No major faults occurred.

| Input | Paslang | P870 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Empty file | 1,692 / 41 | 1,692 / 40 | 3,572 / 97 | 2,286 / 81 |
| 64 short lines | 1,692 / 48 | 1,692 / 47 | 3,572 / 97 | 2,292 / 84 |
| 32,768 short lines | 1,692 / 49 | 2,836 / 677 | 7,788 / 136 | 2,288 / 85 |
| 4,096 long lines | 1,692 / 321 | 12,260 / 1,110 | 8,308 / 373 | 3,826 / 487 |
| Same long lines through a pipe | 1,692 / 321 | 12,256 / 1,109 | 8,308 / 376.5 | 3,826 / 488 |

The 1,692 KiB floor also appears on empty input. Separate snapshots
of /proc/PID/smaps at exit showed 112, 140 and 1,228 KiB of anonymous
resident memory in Paslang on the empty, short and long files.
Page backing varied across runs. With strace, both Paslang
builds made 278 reads on the short file and 1,032 on the long file
including EOF. Go made 559 and 15,361, Rust 278 and 6,672.

The old reader allocated a string per line. With one header byte,
the short requests ask for 33–106 bytes. Rounding them to the five
allocator classes from 48 through 112 bytes gives 2,518,080 bytes.
In separate probes the charged total including startup and input
fell from 2,589,104 to 73,088 bytes. It still stood at 73,088 after
2,097,152 requests. On the long file the old reader ran 17 automatic
collections. The new reader ran none and its charge stayed at
1,449,344 bytes from the first batch through the last.

Reuse retains one idle buffer. After a forced collection, live bytes
increased from 9,472 to 17,688 for short lines and from 139,264 to
1,187,864 for long lines. The long run mapped 4 MiB against 12 MiB
before. It released no pages to the kernel, against 3,932,160 bytes
before. These diagnostics ran separately from the timed processes.

### How the three programs keep the strings

Go's linked ReadString calls collectFragments and grows a builder.
Rust grows each destination and drops the array at scope exit. Paslang
now uses the lifetime of the local array to reuse storage. The
compiler checks the consumer's body before passing it a view. An
unknown consumer or one that publishes the string keeps ordinary
allocation. Each record has its own marked range. The [collector
contract](../../../docs/GC.md#26-rules-the-code-must-keep) explains
how the cursor, old ranges and exceptional exits stay safe.

The generated loop takes a batch once, calls ReadInput directly for
each field and returns the batch after scoring. The linked AMD64
program selects the existing SSE2 kernel for disjoint moves of
17–128 bytes from a base unit. This avoids switching between AVX
copies and legacy SSE2 scans. In AVX units the compiler clears upper
lanes after a variable-length Move when no vector is live. ARM64
retains its NEON copy kernel. The [reader tests](../../check_readchunks.py)
exercise retained records across stack growth and collections,
concurrent readers, channel sends, mutations, exceptions, EOF and
errors. ARM64 ran under QEMU for correctness only.
