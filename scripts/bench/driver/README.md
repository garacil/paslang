# Classifying compiler arguments

From the repository root with the compiler and native units installed, run

```sh
src=$PWD/scripts/bench/driver
mkdir -p build/bench-driver
cd build/bench-driver
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 4 python3 -IB "$src/measure.py" > samples.csv
```

Choose an idle CPU. Each program scans the same arguments after recognized
options and their operands have been removed. An empty argument separates
commands. Each pass counts one point for each unknown option and two for
each source after the first in a command. The original 21 arguments produce
9,000,000 points over a million passes. Two more inputs group runs of like
arguments and exercise an odd tail. The timed interval covers only the
scan. Collecting arguments, formatting diagnostics and compilation are
outside it.

The two Paslang versions use an indexed local string and a typed cursor.
Rust iterates over byte slices and Go ranges over strings. The driver
computes the expected count independently, checks each run and rotates
the four executables over 20 rounds after one warm-up per input. The CSV
contains every measured sample. Standard error shows the inclusive
quartiles in milliseconds. Set `ROUNDS` to a multiple of four of at least
16 to keep the order balanced.

With cross tools and ARM64 units installed, use
`make -j$(nproc) -f "$src/bench.mk" arm`. Set `RUST_ARM` to a compiler
with the aarch64-unknown-linux-gnu standard library. Check the first
two fields under emulation and measure only on native hardware.

## Native results

On 18 December 2026, a Ryzen 9 5950X running Linux 7.3.7 on CPU 4 gave
these median times in milliseconds for a million passes. Each row uses
20 measured runs per executable. Paslang used native CPU and tuning,
Rust 1.100.1 used `-O -C target-cpu=native` and Go 1.27.5 used
`GOAMD64=v3`.

| Input | Paslang indexed | Paslang cursor | Rust | Go |
| --- | ---: | ---: | ---: | ---: |
| Mixed, 21 strings | 11.538 | 11.713 | 13.571 | 22.372 |
| Grouped, 24 strings | 15.879 | 15.571 | 17.937 | 25.594 |
| Odd tail, 17 strings | 10.816 | 10.183 | 13.901 | 20.081 |

Before the change, commit `af664d3e` took 41.284 ms with indices
and 23.251 ms with the cursor on the mixed input over 16 rotating
rounds. The [generated loop](../../../docs/KERNELS.md#guarded-first-byte-tests-in-string-arrays)
now visits eight consecutive descriptors per group. These numbers measure
this classification loop on hot data. They do not measure compiler startup
or end-to-end build time.
