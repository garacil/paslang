# The cost of copying 64 retained strings

Each program constructs 104 immutable template strings in memory. It fills 64 result slots, then visits every slot to score the length and its first, middle and last byte. The score folds into an ordered checksum. The next batch overwrites the same 64 slots. There are three ways to fill them.

| Mode | Work performed |
| --- | --- |
| `fresh` | Make an owned string and copy its bytes for each result. Paslang uses `Copy`, Go uses `strings.Clone`, and Rust clones a `String`. |
| `reuse` | Copy every byte into storage owned by the destination slot. After the first batch its capacity suffices for all subsequent results. |
| `alias` | Retain a reference to the immutable template and score it directly. |

In `long` mode, lengths repeat every eight strings in the order 4,095, 4,096, 8,191, 8,192, 16,387, 65,539, 17 and 197 bytes. The byte value cycles through A–Z. Four batches reproduce the 256 lines of the P778 long-line replay. In `short` mode every template is 69 bytes. The workload takes no input and prints the row count and checksum once.

## Reproduction on GNU/Linux amd64

Build from this directory on a machine that supports x86-64-v3. The commands require paslangc and its installed SDK, Go, Rust, a C compiler and Python 3. Use a fresh output directory for each measurement.

```sh
out=$(mktemp -d)
paslangc -target amd64 -cpu v3 -o "$out/paslang" copies.paslang
GOAMD64=v3 go build -trimpath -o "$out/go" copies.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" copies.rs
cc -std=c17 -O2 -Wall -Wextra -Werror -o "$out/launch" launch.c

"$out/paslang" fresh 4 long
"$out/go" reuse 4 long
"$out/rust" alias 4 long
python3 measure.py "$out" --cpu 10
```

All three arguments are required for individual runs. The choices are `fresh|reuse|alias`, `4|64` batches and `short|long`. Every mode and language gives the same output for a given input shape and count.

| Shape | Four batches | 64 batches |
| --- | --- | --- |
| short | `256 925575104` | `4096 1963939008` |
| long | `256 155037312` | `4096 1559740608` |

Choose an available CPU in place of 10. The driver pins all processes to that CPU, sets `PASLANG_MAXPROCS=1` and `GOMAXPROCS=1`, and checks every output against an independent oracle. It runs two warmup rounds and 27 measured rounds for each shape and count. Each round visits all nine language and mode combinations. The starting position rotates and the order reverses every nine rounds. The native launcher measures elapsed time with `CLOCK_MONOTONIC` around process creation and exit. It obtains child page faults and peak resident memory with Linux `wait4`. Its small address space keeps the Python driver's resident image out of those peaks. The raw samples and summaries are written to `$out/samples.csv` and `$out/medians.csv`.

## Measurements on 2026-12-10

The host was an AMD Ryzen 7 4800H running Linux 6.18.67. The P778 compiler and SDK, Go 1.27.4 and Rust 1.100.1 targeted x86-64-v3. Each cell below is the whole-process median in milliseconds across 27 samples. Process launch, template construction, scoring and teardown are included.

| Shape and rows | Mode | Paslang | Go | Rust |
| --- | --- | ---: | ---: | ---: |
| Short, 256 | fresh | 0.456 | 1.574 | 0.807 |
| | reuse | 0.448 | 1.465 | 0.780 |
| | alias | 0.441 | 1.479 | 0.778 |
| Short, 4,096 | fresh | 0.668 | 1.879 | 0.890 |
| | reuse | 0.446 | 1.664 | 0.743 |
| | alias | 0.434 | 1.529 | 0.752 |
| Long, 256 | fresh | 6.767 | 3.551 | 2.458 |
| | reuse | 2.320 | 2.584 | 2.239 |
| | alias | 1.345 | 2.080 | 1.626 |
| Long, 4,096 | fresh | 35.641 | 15.310 | 3.801 |
| | reuse | 8.625 | 3.304 | 3.356 |
| | alias | 1.360 | 2.040 | 1.677 |

Median minor faults and peak RSS in KiB for 256 long strings follow. All 972 measured runs reported zero major faults.

| Mode | Paslang faults / KiB | Go faults / KiB | Rust faults / KiB |
| --- | ---: | ---: | ---: |
| fresh | 2,296 / 9,008 | 219 / 7,956 | 666 / 4,632 |
| reuse | 726 / 2,608 | 119 / 7,820 | 628 / 4,504 |
| alias | 465 / 1,712 | 116 / 5,752 | 418 / 3,608 |

A repeat with the final installed SDK and the commands above gave 6.760, 3.382, 2.516 ms for 256 fresh long copies in paslang, Go and Rust. Reusing the buffers gave 2.301, 2.329, 2.237 ms. All 972 measured outputs matched the same oracle.

In the linked binaries the paslang fresh path calls `rt_stralloc` and `rt_memcpy` through `rt_strcopy`. Go's fresh path requests `runtime.mallocgc(size, nil, false)` and calls `runtime.memmove`. The false argument permits the allocator to skip clearing storage the caller will overwrite. Rust calls `__rust_alloc` and the provider's `memcpy`.

P779 covers the cost of obtaining and copying new string storage. The long workload takes substantially longer for fresh paslang copies even with all templates already in memory. The 4,096-row reuse result also shows a residual cost when the destination slots already own their storage. The experiment measures allocation, copying, faults and reclamation together. Attributing time to clearing reused spans, collector work or the copy kernel requires separate controls.

## P779 comparisons on 2026-12-10

The same Ryzen 7 4800H ran the P778 and P779 SDK applications, Go 1.27.4 and Rust 1.100.1, built for x86-64-v3. The values are median whole-process milliseconds across 30 measured runs per cell. Each block gave every executable and mode each position once. CPU 10 ran the workload with one logical processor allocated to each runtime. Every output matched the independent checksum.

| Workload | Previous | P779 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Short, 256, fresh | 0.452 | 0.458 | 1.568 | 0.828 |
| Short, 256, reuse | 0.438 | 0.445 | 1.616 | 0.79 |
| Short, 256, alias | 0.441 | 0.449 | 1.62 | 0.792 |
| Short, 4,096, fresh | 0.664 | 0.698 | 1.879 | 0.931 |
| Short, 4,096, reuse | 0.496 | 0.479 | 1.63 | 0.8 |
| Short, 4,096, alias | 0.457 | 0.468 | 1.652 | 0.828 |
| Long, 256, fresh | 7.005 | 4.498 | 3.702 | 2.48 |
| Long, 256, reuse | 2.36 | 2.092 | 2.633 | 2.264 |
| Long, 256, alias | 1.337 | 1.436 | 2.174 | 1.632 |
| Long, 4,096, fresh | 35.994 | 28.09 | 15.4 | 3.773 |
| Long, 4,096, reuse | 8.787 | 3.303 | 3.517 | 3.336 |
| Long, 4,096, alias | 1.387 | 1.351 | 2.085 | 1.628 |

Median minor faults and peak resident memory in KiB for fresh long copies follow.

| Rows | Previous | P779 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 256 | 2,296 / 9,008 | 1,534 / 5,424 | 222 / 7,890 | 666 / 4,636 |
| 4,096 | 6,236 / 19,548 | 5,472 / 15,976 | 329 / 10,302 | 667 / 4,664 |

For disjoint copies of at least 2 KiB the amd64 runtime now aligns the destination and moves 128 bytes per iteration. Its AVX path uses 32-byte loads and stores, and the base path uses 16-byte instructions. Overlap and copies crossing a scheduler safepoint use the same public Move semantics. The Go and Rust executables on this processor also use 128-byte cached vector loops for these sizes. The Rust executable frees each displaced owned string. Its 4,096 clones in a separate run used 322 distinct destination addresses.

For 4,096 fresh long strings, the program copied 54,637,568 payload bytes with both SDKs. Allocator counters recorded 43,753,144 bytes cleared in recycled slots and spans before P779 and 4,469,833 bytes afterward. The remaining clears protect the padding accessible through checked pointers. Ordinary allocations continue to receive zeroed storage. In a separate control, 262,144 ordinary 69-byte allocations took 18.992 ms before and 19.056 ms afterward, with overlapping middle halves.

The collector now clears only the occupied stack-page index entries when it records up to 256 slots. Above that limit it clears the full index. In the 256-row fresh control, time stopped for the single collection fell from 2.737 to 0.781 ms. At 4,096 rows each version collected 13 times. Total stopped time fell from 7.892 to 4.495 ms and the measured loop from 32.114 to 24.593 ms. The reused-buffer loop took 1.614 ms and completed without a collection.

A separate lifetime control made 4,096 independent copies, saved them in a ring of 64 or kept them all alive, and checked the retained strings again. With the ring, P779 took 26.792 ms and peaked at 16,264 KiB, Go took 21.106 ms and Rust took 5.328 ms. Keeping every result alive brought the medians to 43.297, 43.007 and 37.375 ms respectively. Rust releases an individual displaced owner. Paslang's collector reclaims unreachable storage during collection. Reusing an old buffer on assignment requires proof that no alias or pointer can still observe its contents.

## P831 · Replacing private strings in a fixed array

A service can copy a batch of strings into a local array, read the
lengths and bytes, and then fill the same slots again. Previously each
`Copy` allocated storage. The compiler now reuses a slot if no reference
to the earlier string can survive, its length matches the requested
count, the source has enough bytes and the count exceeds one. A changing
case selector, a saved character address or a retained string prevents
this optimization. The first fill and length changes still use `Copy`.

These are whole-process medians in milliseconds on a Ryzen 9 5950X,
Linux amd64, December 20, 2026. All four builds targeted x86-64-v3.
The two values in each cell use opposite initial launch orders. Go
was 1.27.5 and Rust was 1.100.1.

| Owned copies | Previous Paslang | P831 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 256 short | 0.420 / 0.422 | 0.412 / 0.411 | 1.015 / 1.017 | 0.728 / 0.728 |
| 4,096 short | 0.642 / 0.641 | 0.452 / 0.455 | 1.139 / 1.114 | 0.790 / 0.798 |
| 256 long | 3.283 / 3.305 | 1.716 / 1.739 | 1.784 / 1.791 | 1.969 / 1.975 |
| 4,096 long | 7.317 / 7.374 | 3.042 / 3.051 | 5.535 / 5.523 | 3.476 / 3.490 |

For 4,096 long copies the middle halves were 3.024–3.124 and
3.025–3.090 ms for Paslang, against 3.456–3.513 and 3.454–3.529 ms
for Rust. Paslang's median peak fell from 16,186 to 2,580 KiB in the
first series. In the separate `reuse` control with explicit buffers,
Go led at 2.874 / 2.877 ms against 3.137 / 3.170 ms for Paslang.

A debugger run counted all 54,637,568 bytes copied in both Paslang
executables. The new one allocated 64 destination buffers and reused
them 4,032 times. The old one requested 4,096 allocations. Go calls
`mallocgc` and `memmove`. Rust allocates, copies and drops the displaced
owner. On both amd64 and arm64 the optimized Paslang code checks the
lengths and uses the existing move path, including the copy-on-write
check. Run `make -j$(nproc) check-exclusivecopy` at the repository root
to check allocation after the first batch and preservation of old bytes.

For the comparison above, build the previous `paslang` executable
from revision `a71347c4` with its matching SDK. With the new programs
in a fresh directory as above, set `previous` to the earlier executable.
Each command runs two warm-ups and 48 measured rounds per combination.
Each of the twelve combinations occupies each launch position four times.

```sh
repeat=$(mktemp -d)
cp "$out"/{launch,paslang,go,rust} "$repeat/"
python3 measure.py "$out" --cpu 10 --previous "$previous"
python3 measure.py "$repeat" --cpu 10 --previous "$previous" --reverse
```

## P865 · Explicit buffer reuse

The same program also resizes each output string only when its
length changes. It then copies all the bytes with `Move`. An early
implementation already produced a fast copy loop. The cost of the
first writes to hundreds of different pages dominated the first batch.

On December 20, 2026, the Ryzen 9 5950X ran Linux 7.3.8 with boost
disabled and transparent huge pages enabled. The x86-64-v3 programs
ran on CPU 10. Go was 1.27.5 and Rust was 1.100.1. Use the two commands
above with `previous` built from `c25ffcc7`. The two entries in each
cell are whole-process medians in milliseconds for opposite initial
orders, with 48 measured samples each.

| Explicit buffers | Previous Paslang | P865 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 256 short | 0.410 / 0.411 | 0.413 / 0.417 | 0.959 / 0.972 | 0.727 / 0.727 |
| 4,096 short | 0.454 / 0.456 | 0.454 / 0.458 | 0.988 / 0.984 | 0.745 / 0.755 |
| 256 long | 1.758 / 1.747 | 0.744 / 0.743 | 1.400 / 1.403 | 1.862 / 1.879 |
| 4,096 long | 3.086 / 3.054 | 2.054 / 2.009 | 2.851 / 2.813 | 3.163 / 3.150 |

For 4,096 long copies the middle halves were 1.968–2.193 and
1.970–2.166 ms in Paslang, 2.661–2.973 and 2.707–2.925 in Go, and
3.119–3.294 and 3.116–3.339 in Rust. Median peak RSS fell from
2,580 to 2,444 KiB and median minor faults from 724 to 90.
The separate `fresh` control took 3.045 / 3.040 ms against
3.045 / 3.059 before, with a 4 KiB increase in peak RSS.
With transparent huge pages disabled for the child processes, a
separate 24-round run of `reuse 64 long` took 2.858 ms in Paslang,
3.928 in Go and 3.137 in Rust.

Each executable used 104 source addresses and 64 destinations,
reused the same destination 4,032 times and copied 54,637,568 bytes.
Go called `runtime.makeslice` and `runtime.memmove`. Rust kept each
owned buffer and called `memcpy` after checking its capacity. In a
debugger run, Linux backed Go's data with two 2 MiB pages. Paslang
put all the inputs and 60 destinations in one such page, leaving
four buffers on the ordinary heap. The kernel can decline this
request. The [allocation rules](../../../../docs/GC.md) describe
the fallback and lifetime. The compiler retains the original
`Move`, including its overlap handling and preemption points.
