# Copying into cold and reused buffers

Each program copies 1 GiB on one logical processor. The cold test
cycles through separate 128 MiB source and destination buffers in
512 blocks of 2 MiB. The hot test copies the same 64 KiB between two
buffers 16,384 times. Both buffers are aligned to 4096 bytes. Cold
means a working set larger than the last-level cache. The test does
not flush cache lines between copies.

Before timing, fill the source with the low byte of
`31 * i + (i >> 12)`, fill the destination with 165 and copy one
block. In every timed iteration write the low byte of the iteration
number to the start of the source block, copy that block and add the
first destination byte to the checksum. After timing, compare every
destination byte with the source. Output is nanoseconds and checksum,
65280 for cold and 2088960 for hot. Setup, validation, disk I/O and
application work are outside the timer.

## Reproduce

Run from this directory on an idle x86-64-v3 machine. Set `cpu` to an
available logical processor. Rotate the order of the six commands
between rounds. Use one warmup round and 12 measured rounds.

```sh
paslangc -cpu v3 -o pas streamcopy.paslang
GOAMD64=v3 go build -trimpath -o gobench streamcopy.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o rustbench streamcopy.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
cpu=10
for size in cold hot; do
    taskset -c "$cpu" ./pas "$size"
    taskset -c "$cpu" ./rustbench "$size"
    taskset -c "$cpu" ./gobench "$size"
    taskset -c "$cpu" ./pas "$size" move
    taskset -c "$cpu" ./rustbench "$size" move
    taskset -c "$cpu" ./pas "$size" hand
done
```

## Results on 16 December 2026

AMD Ryzen 7 4800H, GNU/Linux amd64, logical processor 10. The
compilers were paslang P806, Go 1.27.4 and Rust 1.100.1. Times are
medians in milliseconds with the first and third quartiles in
parentheses, using Python's default `statistics.quantiles`.

| Implementation | Cold | Hot |
|---|---:|---:|
| paslang `MoveNT` | 172.525 (171.515–172.983) | 87.950 (87.879–88.223) |
| Rust AVX streaming intrinsics | 170.849 (170.455–171.883) | 87.821 (87.718–87.868) |
| Go `copy` | 176.629 (175.961–178.919) | 16.609 (16.570–16.742) |
| paslang `Move` | 271.091 (268.245–275.728) | 16.071 (16.034–16.089) |
| Rust `copy_from_slice` | 271.594 (269.363–274.080) | 15.888 (15.857–15.943) |
| paslang handwritten AVX control | 170.903 (170.028–176.081) | 87.995 (87.834–88.839) |

For the cold buffers, `MoveNT` took 36.4% less time than `Move`.
Rust's explicit streaming loop was fastest. For immediate reuse,
ordinary copies won in all three languages. Use `Move` for the hot
case. The streaming hint can cost more than it saves when the data
already fits in cache.

The P806 amd64 loop used four AVX stores per 128 bytes and
ordered them before scheduler checks and return. The handwritten
control reconstructs a loop with one unaligned load and one streaming
store per 32 bytes and a final fence. It requires disjoint, aligned
blocks of a positive multiple of 32 bytes. Rust's AVX loop checks
the slice lengths and destination alignment, then issues one
streaming store per 32 bytes and one fence per block. Go's
`runtime.memmove` includes a large forward path with two prefetch
hints and four streaming stores per 128 bytes. Go chooses its own
path at run time. These measurements concern copying alone and
cannot predict an inference rate.

## Results on 17 December 2026

AMD Ryzen 9 5950X, GNU/Linux amd64, logical processor 10 with its
SMT sibling idle. The same six programs ran in two series of 12
rotating rounds per workload, with one warmup round per series.
The second series started three positions later. The table shows
medians in milliseconds and the first and third quartiles, as above.
The compilers were paslang P842, Go 1.27.5 and Rust 1.100.1, with
glibc 2.44. The inputs and timing boundaries are unchanged.

| Workload and implementation | First series | Second series |
|---|---:|---:|
| Cold, paslang `MoveNT` | 53.764 (53.489–55.124) | 54.043 (53.303–55.521) |
| Cold, Rust AVX streaming | 57.483 (57.124–58.107) | 58.048 (57.657–59.582) |
| Cold, Go `copy` | 53.974 (53.482–55.377) | 54.071 (53.354–54.564) |
| Cold, paslang `Move` | 83.740 (83.398–84.198) | 84.206 (83.628–85.089) |
| Cold, Rust `copy_from_slice` | 87.474 (85.963–87.972) | 87.847 (86.846–89.774) |
| Cold, paslang handwritten AVX | 56.551 (55.916–57.019) | 56.369 (55.457–56.929) |
| Hot, paslang `MoveNT` | 48.230 (48.102–48.319) | 48.610 (48.221–49.491) |
| Hot, Rust AVX streaming | 47.983 (47.945–48.062) | 48.761 (47.915–50.243) |
| Hot, Go `copy` | 20.820 (20.815–20.826) | 20.808 (20.799–20.818) |
| Hot, paslang `Move` | 20.593 (20.547–20.626) | 20.563 (20.553–20.585) |
| Hot, Rust `copy_from_slice` | 20.558 (20.547–20.577) | 20.563 (20.558–20.570) |
| Hot, paslang handwritten AVX | 48.169 (48.076–48.301) | 48.782 (48.004–49.793) |

For an independent comparison, rotate just the matching paslang
routine before and after P842, Go and Rust. The cold medians fell
from 54.726 to 54.024 ms and from 55.442 to 54.441 ms. The hot
medians fell from 20.763 to 20.554 ms and from 20.772 to 20.556 ms.
The distributions overlap those of Go on cold buffers and Rust on
reused buffers. The order can change between runs.

The streaming loop prefetches 448 and 640 bytes ahead as in Go,
only while both addresses lie in the current piece. Each 2 MiB
block still has eight scheduler checks. The worker fences its
streaming stores before a yield and before the tail or return.
With no yield, the block needs one fence.

For reuse, tracing the linked Rust program through the resolved
`memcpy` showed a backward loop with four 32-byte AVX loads and
aligned stores per iteration. A backward pass alone left a gap.
For disjoint buffers with matching offsets in their pages, the
paslang AVX loop can alternate between two runs of cache lines.
It starts the second run five lines past the midpoint for better
cache set distribution on power-of-two lengths. The ordinary loop
copies the ten lines between runs. This applies to 32-byte aligned
ranges of at least 32 KiB in whole groups of 128 bytes.

Placement matters. A separate control with an extra page of
allocation per buffer took 1.274 microseconds per reused 64 KiB
copy against 1.257 for Rust and 1.294 for Go. Offsetting only the
destination by 64 bytes took 1.412, 1.263 and 1.296 microseconds
respectively. The main result applies to the layout above. ARM64
runs under QEMU checked the bytes and both checksums only.
