# The cost of copying 64 retained strings

Each program constructs 104 immutable template strings in memory. It fills 64 result slots, then visits every slot to score the length and its first, middle and last byte. The score folds into an ordered checksum. The next batch overwrites the same 64 slots. There are three ways to fill them.

| Mode | Work performed |
| --- | --- |
| `fresh` | Make an owned string and copy its bytes for each result. Paslang uses `Copy`, Go uses `strings.Clone`, and Rust clones a `String`. |
| `reuse` | Copy every byte into storage owned by the destination slot. After the first batch its capacity suffices for all subsequent results. |
| `alias` | Retain a reference to the immutable template and score it directly. |

In `long` mode, lengths repeat every eight strings in the order 4,095, 4,096, 8,191, 8,192, 16,387, 65,539, 17 and 197 bytes. The byte value cycles through A–Z. Four batches reproduce the 256 lines of the P778 long-line replay. In `short` mode every template is 69 bytes. The workload takes no input and prints the row count and checksum once.

## Reproduction on Linux amd64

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
