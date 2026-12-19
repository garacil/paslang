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

## Forwarding a global address (P861)

Medians in ns per call on 19 December 2026, Ryzen 9 5950X, Linux
7.3.7, logical CPU 10. Each pair gives the two orders above, with
`--before` pointing to the program built at `dd0dd624`. Rust 1.100.1
and Go 1.27.5 used the same x86-64-v3 target as Paslang.

| Mode | Before | Paslang | Rust | Go |
|---|---:|---:|---:|---:|
| Global | 3.281 / 3.254 | 1.801 / 1.765 | 1.784 / 1.766 | 3.591 / 3.616 |
| Local | 312.489 / 312.045 | 306.666 / 306.727 | 314.107 / 313.781 | 342.491 / 342.642 |
| Scratch | 3.566 / 3.567 | 3.274 / 3.279 | 13.030 / 12.954 | 342.692 / 342.613 |
| Copy | 618.467 / 618.255 | 618.483 / 618.458 | 632.158 / 632.630 | 998.137 / 998.257 |

The global medians differ from Rust by less than 1% in both orders.
Inspect `GlobalAddress` and `Accept` in the linked binaries with
`objdump -dwC`. Rust passes the address with `lea` and jumps. Go
saves its frame pointer and calls. Paslang keeps the stack check,
passes the address with `lea` and jumps. The consumer tests the
argument register and returns to the original caller. On ARM64 the
corresponding transfer uses `adrp`, `add` and `b`, leaving the link
register intact. ARM64 runs under QEMU check correctness only.

This comparison isolates out-of-line calls. The default compiler can
already inline the same-file example. Separate compilation keeps the
call from the client to the forwarding unit. A wrapper that owns
local storage still needs its frame until the consumer returns.
