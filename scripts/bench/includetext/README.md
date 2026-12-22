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

## Repeated byte loops on the Ryzen 9 5950X (P872)

On December 22, 2026, the original 125 KiB loop took **13.428 ms** in
Paslang, **38.883 ms** in Rust and **39.234 ms** in Go. The reverse order
gave 13.420, 38.872 and 39.224 ms respectively. The checksum remained
`17574021580920511269` in every run. Paslang also finished first
when the timer included process launch, output collection and exit.

The compiler recognizes repeated passes over an immutable byte range
when the counters and accumulator are private and the multiplier is
odd. XOR with a byte changes two words with the same low byte by the
same amount. After a pass over *n* bytes, their difference is multiplied
by the factor raised to *n*, with 64-bit wraparound. The low byte
repeats within 256 passes. The program learns that cycle as it runs.
It can then process four passes together and apply the high parts
of their starting values in order. All four use each byte and perform
each XOR and multiplication. Short runs can finish before a cycle
repeats. The original loop handles unproved bounds.

The Ryzen 9 5950X ran Linux 7.3.8 with boost off. All programs ran on
logical CPU 4. Paslang and Rust 1.100.1 targeted the host CPU and
Go 1.27.5 used x86-64-v3. Each series used two warm-up rounds and all
24 launch orders of the four builds once. The second series reversed
the order of rounds and the order within each round. Each entry gives
the median and the inclusive 25th and 75th percentiles in brackets.

| Input and interval, ms | Previous Paslang | Paslang | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 125 KiB, loop, forward | 38.883 [38.852–38.920] | 13.428 [13.416–13.442] | 39.234 [39.217–39.253] | 38.883 [38.863–38.916] |
| 125 KiB, process, forward | 40.525 [40.481–40.617] | 15.058 [15.019–15.091] | 41.628 [41.510–41.662] | 40.990 [40.949–41.097] |
| 125 KiB, loop, reverse | 38.880 [38.849–38.905] | 13.420 [13.404–13.429] | 39.224 [39.208–39.303] | 38.872 [38.864–38.901] |
| 125 KiB, process, reverse | 40.529 [40.492–40.602] | 15.030 [15.006–15.082] | 41.571 [41.515–41.644] | 40.949 [40.917–41.007] |
| 4,093 B, loop, forward | 2.571 [2.565–2.596] | 0.657 [0.651–0.658] | 2.073 [2.063–2.099] | 1.944 [1.937–1.949] |
| 4,093 B, process, forward | 4.118 [4.103–4.163] | 2.204 [2.193–2.232] | 4.224 [4.187–4.711] | 3.831 [3.784–3.914] |
| 4,093 B, loop, reverse | 2.576 [2.570–2.588] | 0.656 [0.649–0.658] | 2.087 [2.071–2.109] | 1.948 [1.944–1.963] |
| 4,093 B, process, reverse | 4.098 [4.092–4.119] | 2.194 [2.188–2.203] | 4.215 [4.188–4.325] | 3.815 [3.804–3.829] |
| 65,537 B, loop, forward | 39.822 [39.784–39.868] | 10.946 [10.924–10.955] | 40.164 [40.146–40.195] | 39.810 [39.786–39.832] |
| 65,537 B, process, forward | 41.496 [41.407–41.585] | 12.580 [12.548–12.631] | 42.479 [42.393–42.586] | 41.899 [41.790–42.025] |
| 65,537 B, loop, reverse | 39.795 [39.777–39.811] | 10.949 [10.923–10.971] | 40.154 [40.141–40.199] | 39.804 [39.781–39.847] |
| 65,537 B, process, reverse | 41.385 [41.315–41.461] | 12.538 [12.454–12.622] | 42.468 [42.293–42.619] | 41.818 [41.667–41.992] |

The two extra inputs start at offsets 3 and 15. The first uses 521
passes and multiplier 257. The second uses 512 passes and multiplier
16,777,619. Their files include the skipped prefix. Only the original
input contributes to the grid. The loop and process times come from
the same runs.

Use two installed SDKs. Set `PREVIOUS` to the absolute path of the
compiler from [the previous revision](https://github.com/garacil/paslang/tree/72c1e88a27de9ec6c9b0cfd5080e7e4054f4984d).
Start in the source root with the new compiler on PATH and an empty
build directory for this experiment.

```sh
set -eu
src=$PWD/scripts/bench/includetext
mkdir -p build/compare-text/original
cd build/compare-text
python3 -IB "$src/compare.py" --prepare
for input in original short long
do
    (
        cd "$input"
        make -j$(nproc) -f "$src/bench.mk" PC="$PREVIOUS" programs
        mv paslang-amd64 previous-amd64
        make -j$(nproc) -f "$src/bench.mk" paslang-amd64
    )
done
taskset -c 4 python3 -IB "$src/compare.py" > samples.csv
```

Group the [raw samples](p872.csv) by `case`, `series` and `client`.
Exclude negative rounds. Divide `ns` and `process_ns` by one million
to obtain milliseconds for the loop and the full process respectively.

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
