# Scratch arrays on the stack

Use an installed SDK, Rust and Go on an idle AMD64 machine with x86-64-v3.
Pick an available logical processor for both passes.

```sh
src=$PWD/scripts/bench/noinit
mkdir -p build/bench-noinit
cd build/bench-noinit
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 10 python3 -IB "$src/measure.py" > forward.csv
taskset -c 10 python3 -IB "$src/measure.py" --reverse > reverse.csv
```

Each process performs 200,000 calls after a warm-up copy. The measured
loop excludes process startup and output. Round zero is a warm-up for
each mode. The driver rotates the program order for 12 measured rounds,
checks the sums and prints quartiles in nanoseconds per call to stderr.
Use `--before /path/to/old-program` to include a fourth executable built
from the same source with an older Paslang compiler.

Each array has 8,192 single-precision elements. The wrapper and consumer
stay out of line in all three languages. Paslang uses `-inline 0`.

* `global` passes the address of a static array for a nil check.
* `local` does the same with a zero-initialized local array.
* `scratch` uses `{$noinit}` in Paslang and `MaybeUninit` in Rust. Go
  uses its ordinary local array. The consumer never reads the array.
* `copy` changes the first value of a prepared source, overwrites the
  whole local array and sums its first and last values. The expected
  result is 76,493,856. Rust uses `black_box` to keep the address and
  the full copy observable. Inspect the linked loops to verify the copy.

Build the ARM64 controls with `make -j$(nproc) -f "$src/bench.mk" arm`
and set `RUST_ARM` to a compiler with the AArch64 GNU/Linux standard
library. Check the first output field under QEMU. Use native hardware
for timings.
