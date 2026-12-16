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

The amd64 paslang loop uses four AVX stores per 128 bytes and
orders them before scheduler checks and return. The handwritten
control reconstructs a loop with one unaligned load and one streaming
store per 32 bytes and a final fence. It requires disjoint, aligned
blocks of a positive multiple of 32 bytes. Rust's AVX loop checks
the slice lengths and destination alignment, then issues one
streaming store per 32 bytes and one fence per block. Go's
`runtime.memmove` includes a large forward path with two prefetch
hints and four streaming stores per 128 bytes. Go chooses its own
path at run time. These measurements concern copying alone and
cannot predict an inference rate.
