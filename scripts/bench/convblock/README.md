# Four rows of sixteen Single outputs

For each depth step, load sixteen input values and four weights.
Broadcast each weight once and reuse it across both input vectors.
The eight independent accumulators hold 64 outputs until the final
stores. All three programs perform the same 2,415,919,104 fused
multiply-adds per measured run, in order within each lane.

Use an idle x86-64-v3 processor. Leave its sibling idle. The Go build
requires the experimental simd/archsimd package. From the project root
run the following commands, adjusting the CPU number locally.

```sh
src=$PWD/scripts/bench/convblock
mkdir -p build/bench-convblock
cd build/bench-convblock
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 10 python3 -IB "$src/measure.py" >forward.csv
taskset -c 10 python3 -IB "$src/measure.py" --reverse >reverse.csv
```

The arguments to each executable are depth and number of tiles. The
window rotates through sixteen starting positions. Timing includes
the output stores. Initialization and the checksum over the result bits
are outside the interval. Each series rotates the order of the three
programs and records twelve rounds after a warm-up. The driver requires
identical checksums and reports quartiles in milliseconds.

## Ryzen 9 5950X on 19 December 2026

Medians on logical CPU 10. Each pair gives forward and reverse order.
Paslang used `-cpu v3`, Rust used `-O -C target-cpu=x86-64-v3` and Go
used `GOAMD64=v3`. Each runtime used one processor.

| Depth | Tiles | Paslang | Rust 1.100.1 | Go 1.27.5 | Checksum |
|---:|---:|---:|---:|---:|---:|
| 576 | 65,536 | 47.641 / 47.624 | 46.230 / 46.224 | 102.775 / 102.791 | 1796947968 |
| 2,304 | 16,384 | 46.181 / 46.185 | 46.593 / 46.551 | 101.647 / 101.587 | 2805760 |

The parent compiler took 160.508 / 160.566 and 159.576 / 159.600 ms.
The old loop reloaded and stored eight accumulators on every step,
moving 512 bytes through the stack. The new loop keeps all eight
in registers and stores them directly through the output pointer.
Rust unrolls two steps and also uses VFMADD231PS. It leads by about
3% at depth 576. Paslang leads by about 0.8% at depth 2,304. Go emits
VFMADD213PS with additional register moves. These results describe
this tile on this machine. The ARM64 comparisons under QEMU check
results only.

For a second layout, see `testdata/convwide.paslang`. Each step
broadcasts three inputs and loads four vectors of eight weights, giving
96 outputs in twelve accumulators. The four remaining YMM registers
hold the inputs and one weight vector. `scripts/check_vfma.py` checks
both layouts, including the fallback when the target lacks FMA.

To inspect the loops, compare `build/paslang-amd64.s` with
`objdump -drwC` on each executable. Look for `p_f.0_6_kernel`,
`tile::kernel` and `main.kernel`, respectively. Check the memory
operands between the loop label and the back edge separately from
the loads and stores at function boundaries.
