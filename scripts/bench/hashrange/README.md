# CRC-32C over 4 KiB blocks

Each process fills a 128 MiB array, checksums the first block once to
warm up, then computes 870,000 independent checksums in order, wrapping
at 32,768 blocks. Each input byte at offset j is the low byte of
`(31*j + (j >> 12)) | 1`. The output is elapsed nanoseconds for the
loop and the sum including warmup, `1819202573320131`. The timed loop
reads 3,563,520,000 bytes. It excludes filling the array, model
computation, disk I/O and startup.

From this directory on an x86-64-v3 machine, build and run on an idle
core. Set `cpu` to an available logical processor.

```sh
paslangc -cpu v3+aes+pclmul -o pas hashrange.paslang
GOAMD64=v3 go build -trimpath -o gobench hashrange.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o rustbench hashrange.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
cpu=10
taskset -c "$cpu" ./pas
taskset -c "$cpu" ./pas reuse
taskset -c "$cpu" ./pas fresh
taskset -c "$cpu" ./gobench
taskset -c "$cpu" ./rustbench
```

With no argument paslang hashes each block in place. The two controls
copy the bytes into one reusable string or a fresh string for each
block. Go uses `hash/crc32` with the Castagnoli table. The Rust program
specializes the same three-chain algorithm to 4 KiB with SSE4.2
intrinsics. All three calculate three partial checksums over 1344 bytes
each, combine them using shift tables and process the final 64 bytes.

## Results on 16 December 2026

AMD Ryzen 7 4800H, Linux amd64, logical processor 10. The table shows
medians and quartiles in milliseconds over 12 rounds after one warmup
round. Each process runs one timed loop. The six cases rotated through
the starting position and ran in reverse order for six rounds. All 78
sums including warmups agreed. No test suite ran beside the benchmark.

| Build and input | Median | Q1–Q3 |
|---|---:|---:|
| paslang, pointer | **543.172** | 539.096–550.087 |
| Previous paslang, reusable string | 589.395 | 585.973–593.960 |
| paslang, reusable string | 594.355 | 589.356–605.136 |
| Rust 1.100.1, direct | 772.169 | 738.648–783.170 |
| Go 1.27.4, direct | 820.664 | 816.538–838.066 |
| Previous paslang, fresh string | 1571.707 | 1529.303–1606.127 |

The previous compiler was built from `fbed1a061b9a`. To reproduce the
two old controls, remove the `Direct` procedure and replace the two
lines that select it with `WithCopy(ParamStr(1) = 'fresh');`. Run the
result with `reuse` and `fresh`.

The direct path reduced median time by 7.8% against the previous
reusable string, 65.4% against the previous fresh string, 29.7% against
this Rust program and 33.8% against this Go program. Rust inlines the
three chains and unrolls the remainder. The paslang kernel also unrolls
that remainder and the raw buffer path requests cache lines in the order
the three chains consume them. The hints cost time on already hot data.
The string entry skips them. Results apply to this streaming CRC loop
and give no estimate of xxHash performance or tokens per second.
