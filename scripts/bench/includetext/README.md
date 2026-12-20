# Reading embedded text

From the repository root with the compiler and native units installed, run

```sh
src=$PWD/scripts/bench/includetext
mkdir -p build/bench-includetext
cd build/bench-includetext
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 4 python3 -IB "$src/measure.py" > samples.csv
```

Choose an available CPU and keep the machine idle. Each program embeds
the same generated 125 KiB text and computes a single 64-bit FNV-1a
over 256 consecutive copies, carrying the result from pass to pass.
The timed interval covers the loop only. All clients must report
128000 bytes and 17574021580920511269. The driver drops one warm-up
per language, rotates the order for 15 rounds and reports quartiles
on standard error. This measures a consumer of static data. It does
not measure compilation or disk access.

With the cross tools and ARM64 units installed, use
`make -j$(nproc) -f "$src/bench.mk" arm` for the ARM64 binaries.
Set `RUST_ARM` to a compiler with the aarch64-unknown-linux-gnu
standard library. Compare the first two fields under emulation.
Measure only on native hardware.

## Ordered byte loops on the Ryzen 9 5950X (P851)

On 20 December 2026 the same driver ran twice on CPU 4. Each column
below gives the median of 15 samples in milliseconds. Paslang and
Rust targeted the host CPU. Go targeted x86-64-v3.

| Series | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Loop, first | 38.868 | 39.222 | 38.863 |
| Loop, repeat | 38.848 | 39.202 | 38.849 |

The previous Paslang compiler took 38.992 and 38.974 ms in the same
test. The new medians are within 0.02% of Rust. Their interquartile
ranges overlap. A few microseconds here are within run-to-run variation.

The compiler now loads the multiplier once per run and emits 32 byte
steps per back edge on amd64 and eight on arm64. Every step still reads
one byte and uses the previous product. The checked loop handles the
tail and any range the compiler cannot prove safe. A program running
only its main routine now skips the system monitor thread. The first
additional routine starts it, including a background task.

To include startup and exit, run two more series with
`taskset -c 4 python3 -IB "$src/measure.py" --process > process.csv`,
choosing a separate file for each. The extra `process_ns` column times
the driver's call to launch the program, collect its output and wait
for exit. It includes the cost of the Python subprocess call. The
original `ns` column still covers only the checksum.

| Series | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Loop, first with external timer | 38.846 | 39.208 | 38.858 |
| Loop, repeat with external timer | 38.857 | 39.202 | 38.845 |
| Whole process, first | 40.360 | 41.327 | 40.697 |
| Whole process, repeat | 40.372 | 41.295 | 40.668 |

The whole process took 0.30 to 0.34 ms less than Rust across the two
series. This comparison includes differences in linking and startup.
The [shift and XOR control](../withcalls/README.md) exercises the same
scheduler change without an input buffer or a multiplier.
