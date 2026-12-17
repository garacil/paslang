# Lifetime of owned string copies

The three programs build 104 templates, make 4,096 owned copies, and score every batch of 64 in order. With `ring` they retain the most recent 64 results. With `all` they retain all 4,096. A final traversal scores the retained strings a second time. Both workloads request 54,637,568 bytes of payload copies. Lengths range from 17 to 65,539 bytes.

From the repository root, build and run on GNU/Linux amd64 with x86-64-v3 support:

```sh
out=build/lifetime
src=scripts/bench/readplace/lifetime
mkdir -p "$out"
paslangc -target amd64 -cpu v3 -o "$out/paslang" "$src/lifetime.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/lifetime.go"
rustc -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/lifetime.rs"
for lang in paslang go rust; do
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" ring
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" all
done
```

The expected outputs are `4096 1389511872` for the ring and `4096 2069217152` with all results retained.

## Measurements on December 10, 2026

Whole-process medians in milliseconds on a Ryzen 7 4800H, one logical processor (CPU 10), x86-64-v3, Go 1.27.4 and Rust 1.100.1. The paslang applications used identical SDK libraries.

| Retained results | Previous paslang | P780 candidate | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64 | 26.203 | 5.226 | 19.136 | 5.462 |
| 4,096 | 43.846 | 43.991 | 38.558 | 37.206 |

For the ring, the candidate and Rust had overlapping middle halves. Paslang's median minor page faults fell from 4,804.5 to 923 and peak RSS from 16,462 to 3,504 KiB. Replacing a retained slot makes its old buffer available again after the producer's last reader. In a separate allocation-count run, the bounded workload charged 1,987,552 bytes and charged zero after the first two batches. Keeping every result alive charged 61,032,136 bytes on both compilers.

## Keeping a pointer into the first result

The three programs in `escape/` publish the address of the first row's middle byte after storing the row in the result array. They read that byte after all 4,096 replacements, check that it is still `A`, and include it in the checksum. For the 64-slot ring, Rust keeps the displaced first string alive until the read. The other displaced strings can be dropped normally. Go and paslang trace the interior pointer.

```sh
out=build/lifetime-escape
src=scripts/bench/readplace/lifetime/escape
mkdir -p "$out"
paslangc -target amd64 -cpu v3 -o "$out/paslang" "$src/escape.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/escape.go"
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/escape.rs"
for lang in paslang go rust; do
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" ring
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" all
done
```

The expected outputs are `4096 125195137` with the last 64 held and `4096 1868705985` with all held. Whole-process medians below are from 24 interleaved runs per cell, following two warm-ups, on the same Ryzen 7 4800H and compiler profiles described above. All runs used CPU 10. The two paslang programs used their respective runtime libraries.

| Published pointers | Results held | Previous paslang (ms) | P781 (ms) | Go (ms) | Rust (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| One | 64 | 26.535 | 5.432 | 22.263 | 5.328 |
| One | 4,096 | 44.366 | 44.309 | 45.893 | 37.780 |
| None | 64 | 5.624 | 5.269 | 22.506 | 5.267 |
| None | 4,096 | 44.461 | 44.516 | 45.053 | 37.706 |

With the pointer and the 64-slot ring, paslang's peak resident memory fell from 16,576 to 3,504 KiB and median minor page faults fell from 4,967 to 928. The middle half of paslang's times was 5.173–5.844 ms. Rust's was 4.903–6.107 ms. In separate instrumented runs, collections fell from 13 to zero. With a high collection goal, the heap charged 1,995,744 bytes, down from 61,032,136. For the private 64-slot ring the heap charged 1,987,552 bytes on both compilers.

When all results stay live, the 4,096 payloads contain 54,637,568 bytes. On paslang the corresponding heap slots occupy 60,936,192 bytes including their ownership headers and allocator rounding. The Rust allocator received 4,096 requests totalling 54,637,568 bytes. In a separate all-live control, reducing each of the 512 largest strings from 65,539 to 65,535 bytes let each fit in one fewer 8 KiB page in paslang. Peak resident memory fell from 61,360 to 59,184 KiB. This boundary cost remains even when no pointer escapes.

## Copies at one allocation boundary

The programs in `pages/` hold 512 independent copies of one requested length.
They split the copies equally among the requested workers. Each worker fills
its own results and waits until all workers have finished allocating. All 512
strings are therefore live together. Each worker then scores the length and
three bytes from each result. The ordinary `lifetime` and `escape` workloads
above retain their original mixture of lengths.

```sh
out=build/lifetime-pages
src=scripts/bench/readplace/lifetime/pages
mkdir -p "$out"
paslangc -target amd64 -cpu v3 -o "$out/paslang" "$src/pages.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/pages.go"
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/pages.rs"
for lang in paslang go rust; do
    for workers in 1 4; do
        for size in 65535 65539; do
            PASLANG_MAXPROCS=$workers GOMAXPROCS=$workers "$out/$lang" "$size" "$workers"
        done
    done
done
```

With a 65,539-byte payload the expected score is 33,655,808 with one worker
and 33,658,112 with four. Reducing the payload by four bytes reduces either
score by 2,048.

### Measurements on December 11, 2026

Whole-process medians in milliseconds on the Ryzen 7 4800H, Linux 6.18.67,
x86-64-v3, Go 1.27.4 and Rust 1.100.1. The original workloads ran on CPU 10
in 24 interleaved rounds per cell after two warm-ups. Each paslang executable
linked its own release's runtime. The host allowed transparent huge pages.

| Workload | P781 | P782 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Private, 4,096 live | 43.660 | 41.789 | 28.642 | 36.740 |
| One published pointer, 4,096 live | 43.512 | 41.507 | 28.513 | 36.938 |
| One published pointer, last 64 live | 5.347 | 5.207 | 19.445 | 5.211 |
| Private, last 64 live | 5.328 | 5.441 | 19.419 | 5.138 |

For the first row, the middle half moved from 43.008–44.340 to
40.733–42.224 ms. The two paslang releases and Rust had overlapping middle
halves in both 64-result workloads. The 4,096 private strings contained
54,637,568 useful bytes and 4,096 ownership bytes. Their slots fell from
60,936,192 to 54,968,320 bytes. With collection suppressed, the allocator
charged 61,032,136 and 54,989,000 bytes respectively, including cache
handouts. At the default goal each recorded four collections, with median
cumulative pauses of 1.118 and 1.050 ms in separate instrumented runs.
Median peak RSS fell from 61,360 to 58,160 KiB and minor faults from 15,546
to 14,736.

The fixed-length programs ran ten interleaved rounds per cell. They tested
payloads one byte below and three above 4, 8, 16, 32, 40, 64 and 72 KiB,
and the last matching and first fallback lengths in two packed ranges.
At 65,539 bytes, the slot fell from 73,728 to 65,784 bytes.
The 512 simultaneously live copies took 26.275→24.311 ms on one processor
and 15.082→14.820 ms on four separate cores. The four-core middle halves
overlapped. At 65,535 bytes the slot stayed at 65,536 bytes and the one-core
medians were 25.132 and 25.143 ms. Separate ordinary `GetMem` workloads
had overlapping paslang middle halves at all six tested length/worker pairs.

Kernel page policy affected the cross-language ranking. In a separate
24-round comparison of the original all-live workload, disabling transparent
huge pages for the child process moved Go from 26.519 to 45.724 ms.
P782 measured 41.399 and 41.566 ms and Rust 37.465 and 37.367 ms
respectively. The executable and input for each language were identical
across those two policies.

## P784 dense string copies on Linux

On December 11, 2026 (UTC), the programs above ran on a Ryzen 7 4800H,
Linux 6.18.67, x86-64-v3, with Go 1.27.4 and Rust 1.100.1. The host
allowed transparent huge pages (THP) with 2 MiB chunks. Each cell gives
the median whole-process time in milliseconds across 24 interleaved
rounds after two warm-ups. One worker ran on CPU 10. Four workers used
CPUs 8, 10, 12 and 14. Each executable ran unchanged with the host
policy and with THP disabled by its launcher for that process only
(`prctl(PR_SET_THP_DISABLE, 1, 0, 0, 0)`).

| Workload | THP | Before (P786) | P784 | Go | Rust |
| --- | --- | ---: | ---: | ---: | ---: |
| 4,096 live | Host | 41.198 | 27.577 | 24.909 | 37.249 |
| 4,096 live | Off | 42.379 | 42.046 | 46.300 | 38.530 |
| Last 64 live | Host | 5.095 | 5.096 | 19.684 | 5.380 |
| Last 64 live | Off | 5.331 | 5.462 | 22.467 | 5.240 |
| 512 × 65,539 bytes, one worker | Host | 24.733 | 12.384 | 13.155 | 23.103 |
| 512 × 65,539 bytes, one worker | Off | 24.620 | 24.387 | 27.449 | 23.678 |
| 512 × 65,539 bytes, four workers | Host | 14.440 | 14.213 | 32.853 | 10.111 |
| 512 × 65,539 bytes, four workers | Off | 14.116 | 13.987 | 16.382 | 9.949 |

For the 4,096 live copies, the table below shows the middle half of
the timings, median minor faults and median peak resident memory.
The final column gives the range of maximum anonymous huge-page
coverage observed in three separate samples of each process's
`/proc/PID/smaps`. Linux can decline a huge-page request.

| Program | THP | Middle half (ms) | Minor faults | Peak KiB | Huge MiB observed |
| --- | --- | ---: | ---: | ---: | ---: |
| P786 | Host | 40.604–43.120 | 14,736 | 58,160 | 0 |
| P784 | Host | 26.662–29.272 | 3,253.5 | 59,248 | 40–46 |
| Go | Host | 24.165–26.411 | 474 | 66,018 | 60–62 |
| Rust | Host | 36.818–38.655 | 13,796 | 56,988 | 0 |
| P786 | Off | 41.242–45.111 | 14,736 | 58,160 | 0 |
| P784 | Off | 41.139–43.054 | 14,736.5 | 58,160 | 0 |
| Go | Off | 45.442–47.806 | 15,031 | 60,804 | 0 |
| Rust | Off | 36.819–38.944 | 13,796 | 56,988 | 0 |

For a stream of packed copies from one processor, paslang now requests
a huge page as the first span enters a fresh chunk after filling at
least half the previous one with packed spans. The 64-result ring
kept its 3,504 KiB peak. Switching processors resets the density
count. In the four-worker test, applying early advice across caches
took 27.292 ms in a separate trial. With the reset, the middle half
was 13.621–14.686 ms, overlapping the previous 13.606–14.798 ms.

## P841 concurrent packed copies on Linux

On December 16, 2026 the unchanged programs ran on Linux 7.3.7,
Ryzen 9 5950X, x86-64-v3, with Go 1.27.5 and Rust 1.100.1. The table
gives whole-process medians in milliseconds for two independent runs.
Each used two warm-ups and 24 measured rounds per input and policy.
The six possible language orders occurred four times each. One worker
used CPU 10. Four used CPUs 8, 10, 12 and 14 with four runtime processors.
Background browser work stayed on CPU 4 on the other CCD. Both the
unmodified and updated binaries used the host's 2 MiB transparent huge
pages (THP) policy and the same per-child disable control as P784.

| Bytes | Workers | THP | Previous paslang | Updated paslang | Rust | Go |
| ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 65,539 | 4 | Host | 9.411 / 9.680 | 5.301 / 5.230 | 6.349 / 6.144 | 9.381 / 9.210 |
| 65,539 | 4 | Off | 9.599 / 9.332 | 9.737 / 9.356 | 6.430 / 6.212 | 10.726 / 10.826 |
| 65,539 | 1 | Host | 6.702 / 6.619 | 6.605 / 6.619 | 19.671 / 19.518 | 6.212 / 6.221 |
| 65,539 | 1 | Off | 19.691 / 19.668 | 19.642 / 19.674 | 18.674 / 18.641 | 21.017 / 20.697 |
| 65,535 | 4 | Host | 9.468 / 9.450 | 9.529 / 9.537 | 6.363 / 6.144 | 8.806 / 8.690 |
| 65,535 | 4 | Off | 9.746 / 9.546 | 9.493 / 9.540 | 6.264 / 6.187 | 10.254 / 10.068 |
| 65,535 | 1 | Host | 19.701 / 19.663 | 19.821 / 19.547 | 18.667 / 18.765 | 6.010 / 5.991 |
| 65,535 | 1 | Off | 19.403 / 19.369 | 19.439 / 19.361 | 18.678 / 18.636 | 19.764 / 19.702 |

For the first row the middle halves were 5.230–5.517 and 5.149–5.298 ms
for paslang, 6.190–6.729 and 6.098–6.298 for Rust. On a busier host,
with the other CCD in use, the paslang medians of 6.137 and 6.183 ms
also beat Rust's 6.812 and 6.819, with a small quartile overlap in
each run. Rust still led with THP disabled and on the four-worker
65,535-byte control. Go led the single-worker host controls.

A full packed span large enough to cover at least an eighth of a
chunk can now count towards density across processor changes on PMDs
up to 2 MiB. When early advice succeeds, the allocating processor
touches the first byte of the new chunk under the heap lock before
another processor can race to fault it. That byte belongs to the new
span. Copies proceed concurrently with the same barrier, sizes and
independent buffers. Ordinary allocations, reused runs and sparse
chunks retain their existing policy.

Median minor faults fell from about 9,016 to 1,190. Separate live
samples showed 30–32 MiB in huge pages instead of zero. The trade-off
was a rise in peak RSS from 35,096 to 36,932–36,946 KiB and longer
refill waits. In the instrumented four-worker control the sum of wait
times across workers rose from 0.26 to 3.85 ms while elapsed time
between first and last copy fell from 6.81 to 4.82 ms. The two
architectures also ran the copy, independence, pointer, collection
and release checks. ARM64 under emulation contributed no timings.

## P844 private batches on Linux, December 17, 2026

The unchanged `pages` programs retain all 512 copies at the barrier.
These are whole-process median milliseconds from process creation to
`wait4` completion on a Ryzen 9 5950X, Linux 7.3.7, x86-64-v3, Go 1.27.5
and Rust 1.100.1 with LLVM 23.1.7. Each pair reports two independent
series. Each used two warm-ups and 24 balanced rounds per case, with
the six orders shuffled. Worker limits and CPU affinity match P841.
Only the child processes changed the transparent huge page policy.

| Bytes | Workers | THP | Previous paslang | Updated paslang | Rust | Go |
| ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 65,539 | 4 | Host | 5.225 / 5.234 | 4.062 / 4.139 | 6.264 / 6.180 | 9.462 / 9.526 |
| 65,539 | 4 | Off | 9.362 / 9.240 | 5.819 / 5.878 | 6.189 / 6.130 | 10.633 / 10.225 |
| 65,539 | 1 | Host | 6.549 / 6.584 | 5.208 / 5.259 | 19.431 / 19.576 | 6.079 / 6.137 |
| 65,539 | 1 | Off | 19.583 / 19.722 | 17.919 / 17.940 | 18.659 / 18.688 | 20.997 / 20.932 |
| 65,535 | 4 | Host | 9.423 / 9.478 | 4.018 / 4.065 | 6.225 / 6.294 | 8.710 / 8.416 |
| 65,535 | 4 | Off | 9.528 / 9.353 | 5.743 / 5.752 | 6.190 / 6.094 | 9.983 / 9.863 |
| 65,535 | 1 | Host | 19.397 / 19.652 | 5.194 / 5.240 | 19.330 / 19.501 | 5.820 / 5.748 |
| 65,535 | 1 | Off | 19.303 / 19.325 | 17.815 / 17.854 | 18.708 / 18.711 | 19.982 / 19.825 |

Two more series confirmed the lower median in all eight cases. The
middle half of the samples overlapped the fastest control in nine of
32 comparisons. With four workers, that happened in five series with
THP disabled and one host series at 65,535 bytes, all against Rust.
The remaining three overlaps were single-worker host runs against Go.
Emulated arm64 results verify the same checksums without timing claims.

The ownership byte takes the shorter payload to exactly 64 KiB, outside
the packed classes. That case previously faulted almost all the data on
base pages even with THP enabled. At 65,539 bytes the packed path reached
huge pages, but a single worker still spent about 1 ms in three collections.
The instrumented single-worker copy interval on the host fell from
16.73 to 4.30 ms for the shorter payload and from 5.18 to 3.89 ms for
the longer one. The private regions now incur no traced allocation debt.

Rust releases private arena pages in the workers. The paslang workers
now also return their private pages before sending their scores. With
four workers and THP disabled, the observed delay from output to process
completion dropped from about 2.3 to 0.1 ms. The longest worker interval
for scoring and release was about 0.86 ms. All figures in the table
include both release and exit. On the host the peak resident size for
four workers and 65,539 bytes fell from about 36 to 32 MiB.

See [the memory contract](../../../../docs/GC.md) and
`scripts/check_heap_hugepages.py`. A separate long-running test repeated
64 waves per size, worker count and target with explicit collections,
heap checks, verification and poisoning. Mapped bytes returned to 4 MiB
after each wave. Escaping strings keep independent, traced allocations.
