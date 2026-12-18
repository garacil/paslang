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
