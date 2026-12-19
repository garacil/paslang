# Six rows of eight Single outputs

Each step loads eight activations and updates six independent vector
accumulators with six scalar weights. Each row uses one fused multiply-add
per lane. After the last step, add the high four lanes to the low four,
add adjacent pairs and add the two results. Sum the six row totals from
left to right. All arithmetic rounds to binary32.

Run on one idle CPU with x86-64-v3 support. The Go build uses the
experimental `simd/archsimd` package. Set the affinity to an allowed
logical CPU and leave its sibling idle.

```sh
src=$PWD/scripts/bench/vfma
mkdir -p build/bench-vfma
cd build/bench-vfma
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 10 python3 -IB "$src/measure.py" > forward.csv
taskset -c 10 python3 -IB "$src/measure.py" --reverse > reverse.csv
```

The program arguments are the depth and the number of tiles. The input
window advances through 16 starting positions. Each run times the tile
loop, including the final sums and the output store. Initialization and
a checksum over the result bits are outside the interval. The driver
rotates the three programs, checks every checksum, and reports quartiles
over twelve rounds after a warm-up. Go and Paslang each use one scheduler
processor. The Rust kernel uses one thread.

## Ryzen 9 5950X on 19 December 2026

Medians in milliseconds on logical CPU 10 for 1,811,939,328 lane
multiply-adds per run. Each pair shows the forward and reverse series.
Rust used x86-64-v3 with optimization and Go used GOAMD64=v3.

| Depth | Tiles | Paslang | Rust 1.100.1 | Go 1.27.5 | Checksum |
|---:|---:|---:|---:|---:|---:|
| 576 | 65,536 | 46.564 / 46.516 | 45.549 / 45.518 | 96.497 / 96.448 | 1730764800 |
| 2,304 | 16,384 | 45.320 / 45.297 | 44.991 / 44.998 | 91.481 / 91.460 | 127125504 |

Rust took 0.3 to 1.1 ms less. Its loop unrolls two steps and uses
VFMADD213PS. Paslang broadcasts the weights directly from memory and
uses VFMADD231PS on six resident YMM accumulators. It keeps the scalar
sums in VEX instructions while the vectors are live. Go loads weights
into XMM registers before broadcasting, moves the accumulators between
registers and retains a bounds check. These numbers measure the tile
alone. They do not predict end-to-end inference time or latency under
concurrent requests.

Build the `arm` target with the AArch64 GNU linker and an ARM64 Rust
standard library. Set `RUST_ARM` to the cross-capable compiler if needed.
For example, compare the first output field of all three programs with
arguments `576 32`. ARM64 was checked for matching answers under QEMU
on Cortex-A53 and max. Only native AMD64 was timed.
