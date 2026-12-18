# Classifying compiler arguments

From the repository root with the compiler and native units installed, run

```sh
src=$PWD/scripts/bench/driver
mkdir -p build/bench-driver
cd build/bench-driver
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 4 python3 -IB "$src/measure.py" > samples.csv
```

Choose an idle CPU. The three programs scan the same arguments after
recognized options and their operands have been removed. The benchmark
uses an empty argument to separate commands. Each pass counts one point
for each unknown option and two for each source after the first in a
command. The driver checks the score of 9,000,000 over a million passes,
rotates the order for 15 rounds after warm-up and prints quartiles on
standard error. The timed interval covers only the scan. Reading the
argument list, formatting diagnostics and compiling files are outside it.

With cross tools and ARM64 units installed, use
`make -j$(nproc) -f "$src/bench.mk" arm`. Set `RUST_ARM` to a compiler
with the aarch64-unknown-linux-gnu standard library. Check the first
two fields under emulation and measure only on native hardware.
