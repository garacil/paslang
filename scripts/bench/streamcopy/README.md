# Copying into cold and reused buffers

Each program copies 1 GiB on one logical processor. The cold test
cycles through separate 128 MiB source and destination buffers in
512 blocks of 2 MiB. The hot test copies the same 64 KiB between two
buffers 16,384 times. Both buffers are aligned to 4096 bytes. Cold
means a working set larger than the last-level cache. The test does
not flush cache lines between copies.

Before timing, fill the source with the low byte of
`31 * i + (i >> 12)`, fill the destination with 165 and copy one
block. In every timed iteration write the low byte of the iteration
number to the start of the source block, copy that block and add the
first destination byte to the checksum. After timing, compare every
destination byte with the source. Output is nanoseconds and checksum,
65280 for cold and 2088960 for hot. Setup, validation, disk I/O and
application work are outside the timer.

## Reproduce

Run from this directory on an idle x86-64-v3 machine. Set `cpu` to an
available logical processor. Rotate the order of the six commands
between rounds. Use one warmup round and 12 measured rounds.

```sh
paslangc -cpu v3 -o pas streamcopy.paslang
GOAMD64=v3 go build -trimpath -o gobench streamcopy.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o rustbench streamcopy.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
cpu=10
for size in cold hot; do
    taskset -c "$cpu" ./pas "$size"
    taskset -c "$cpu" ./rustbench "$size"
    taskset -c "$cpu" ./gobench "$size"
    taskset -c "$cpu" ./pas "$size" move
    taskset -c "$cpu" ./rustbench "$size" move
    taskset -c "$cpu" ./pas "$size" hand
done
```

## Results on 16 December 2026

AMD Ryzen 7 4800H, GNU/Linux amd64, logical processor 10. The
compilers were paslang P806, Go 1.27.4 and Rust 1.100.1. Times are
medians in milliseconds with the first and third quartiles in
parentheses, using Python's default `statistics.quantiles`.

| Implementation | Cold | Hot |
|---|---:|---:|
| paslang `MoveNT` | 172.525 (171.515–172.983) | 87.950 (87.879–88.223) |
| Rust AVX streaming intrinsics | 170.849 (170.455–171.883) | 87.821 (87.718–87.868) |
| Go `copy` | 176.629 (175.961–178.919) | 16.609 (16.570–16.742) |
| paslang `Move` | 271.091 (268.245–275.728) | 16.071 (16.034–16.089) |
| Rust `copy_from_slice` | 271.594 (269.363–274.080) | 15.888 (15.857–15.943) |
| paslang handwritten AVX control | 170.903 (170.028–176.081) | 87.995 (87.834–88.839) |

For the cold buffers, `MoveNT` took 36.4% less time than `Move`.
Rust's explicit streaming loop was fastest. For immediate reuse,
ordinary copies won in all three languages. Use `Move` for the hot
case. The streaming hint can cost more than it saves when the data
already fits in cache.

The P806 amd64 loop used four AVX stores per 128 bytes and
ordered them before scheduler checks and return. The handwritten
control reconstructs a loop with one unaligned load and one streaming
store per 32 bytes and a final fence. It requires disjoint, aligned
blocks of a positive multiple of 32 bytes. Rust's AVX loop checks
the slice lengths and destination alignment, then issues one
streaming store per 32 bytes and one fence per block. Go's
`runtime.memmove` includes a large forward path with two prefetch
hints and four streaming stores per 128 bytes. Go chooses its own
path at run time. These measurements concern copying alone and
cannot predict an inference rate.

## Results on 17 December 2026

AMD Ryzen 9 5950X, GNU/Linux amd64, logical processor 10 with its
SMT sibling idle. The same six programs ran in two series of 12
rotating rounds per workload, with one warmup round per series.
The second series started three positions later. The table shows
medians in milliseconds and the first and third quartiles, as above.
The compilers were paslang P842, Go 1.27.5 and Rust 1.100.1, with
glibc 2.44. The inputs and timing boundaries are unchanged.

| Workload and implementation | First series | Second series |
|---|---:|---:|
| Cold, paslang `MoveNT` | 53.764 (53.489–55.124) | 54.043 (53.303–55.521) |
| Cold, Rust AVX streaming | 57.483 (57.124–58.107) | 58.048 (57.657–59.582) |
| Cold, Go `copy` | 53.974 (53.482–55.377) | 54.071 (53.354–54.564) |
| Cold, paslang `Move` | 83.740 (83.398–84.198) | 84.206 (83.628–85.089) |
| Cold, Rust `copy_from_slice` | 87.474 (85.963–87.972) | 87.847 (86.846–89.774) |
| Cold, paslang handwritten AVX | 56.551 (55.916–57.019) | 56.369 (55.457–56.929) |
| Hot, paslang `MoveNT` | 48.230 (48.102–48.319) | 48.610 (48.221–49.491) |
| Hot, Rust AVX streaming | 47.983 (47.945–48.062) | 48.761 (47.915–50.243) |
| Hot, Go `copy` | 20.820 (20.815–20.826) | 20.808 (20.799–20.818) |
| Hot, paslang `Move` | 20.593 (20.547–20.626) | 20.563 (20.553–20.585) |
| Hot, Rust `copy_from_slice` | 20.558 (20.547–20.577) | 20.563 (20.558–20.570) |
| Hot, paslang handwritten AVX | 48.169 (48.076–48.301) | 48.782 (48.004–49.793) |

For an independent comparison, rotate just the matching paslang
routine before and after P842, Go and Rust. The cold medians fell
from 54.726 to 54.024 ms and from 55.442 to 54.441 ms. The hot
medians fell from 20.763 to 20.554 ms and from 20.772 to 20.556 ms.
The distributions overlap those of Go on cold buffers and Rust on
reused buffers. The order can change between runs.

The streaming loop prefetches 448 and 640 bytes ahead as in Go,
only while both addresses lie in the current piece. Each 2 MiB
block still has eight scheduler checks. The worker fences its
streaming stores before a yield and before the tail or return.
With no yield, the block needs one fence.

For reuse, tracing the linked Rust program through the resolved
`memcpy` showed a backward loop with four 32-byte AVX loads and
aligned stores per iteration. A backward pass alone left a gap.
For disjoint buffers with matching offsets in their pages, the
paslang AVX loop can alternate between two runs of cache lines.
It starts the second run five lines past the midpoint for better
cache set distribution on power-of-two lengths. The ordinary loop
copies the ten lines between runs. This applies to 32-byte aligned
ranges of at least 32 KiB in whole groups of 128 bytes.

Placement matters. A separate control with an extra page of
allocation per buffer took 1.274 microseconds per reused 64 KiB
copy against 1.257 for Rust and 1.294 for Go. Offsetting only the
destination by 64 bytes took 1.412, 1.263 and 1.296 microseconds
respectively. The main result applies to the layout above. ARM64
runs under QEMU checked the bytes and both checksums only.

## P848 ordinary copies across buffer placements

The [placement programs](places/) keep both buffers in one allocation.
They take six integers, in order, for the number of bytes, number of
passes, source offset, destination offset, signed page distance and
number of buffer pairs. Offsets are 0–4095. The distance separates
the two page-aligned bases in units of 4096 bytes. A negative value
places the destination first. The absolute distance must accommodate
the whole set plus offset space. Use a power of two for the number
of pairs. Consecutive pairs start one copy length rounded up to a
page apart on each side.

Each source byte at index `i` in pair `j` starts with the low byte of
`31 * i + (i >> 12) + j`. Each timed pass changes the first byte,
copies the next pair in round-robin order and sums the resulting
first destination byte. Each program verifies every pair after timing.
The reported cost includes the loop, addressing, byte change, copy
and checksum. At tiny sizes those other operations can dominate.

From this directory on an idle x86-64-v3 host, select a quiet CPU and
leave its sibling idle. For before-and-after comparisons include the
previous executable as a fourth argument to both commands.

```sh
cd places
paslangc -cpu v3 -o pas places.paslang
GOAMD64=v3 go build -p "$(nproc)" -trimpath -o gobench places.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o rustbench places.rs
cpu=10
taskset -c "$cpu" python3 compare.py pas rustbench gobench > first.csv
taskset -c "$cpu" python3 compare.py --reverse pas rustbench gobench > second.csv
```

The driver rotates the executables after each round, discards one
warmup round and measures two full rotations per layout. It reports
quartiles in nanoseconds per pass. Each case copies 512 MiB or makes
1,048,576 passes, whichever comes first. The second series reverses
both the cases and the initial executable order. Compare the same
layout between languages. The two-allocation control from P842
exercises a different loop and can give different tiny-copy results.

### Native results on 17 December 2026

AMD Ryzen 9 5950X, Linux AMD64, CPU 10, x86-64-v3. Compare P850 with
P848, Rust 1.100.1 and Go 1.27.5. Each result gives the medians of
two series in ns per pass. The page distance is signed. Both offsets
are in bytes. These rows include gains and remaining gaps.

| Bytes | Src / dst | Pages | Pairs | Before | P848 | Rust | Go |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 0 / 0 | 18 | 1 | 3.06 / 3.07 | 1.98 / 1.98 | 3.93 / 3.92 | 4.28 / 4.28 |
| 2 | 0 / 0 | 18 | 1 | 10.00 / 9.88 | 2.73 / 2.16 | 7.74 / 7.78 | 4.26 / 4.27 |
| 3 | 0 / 0 | 18 | 1 | 9.89 / 9.90 | 2.82 / 2.77 | 3.64 / 3.65 | 10.96 / 10.96 |
| 8 | 0 / 0 | 18 | 1 | 9.46 / 9.42 | 9.30 / 9.29 | 9.86 / 9.84 | 10.78 / 10.77 |
| 128 | 0 / 0 | 18 | 1 | 10.79 / 10.78 | 10.87 / 10.88 | 11.02 / 11.01 | 11.01 / 11.02 |
| 256 | 0 / 0 | 18 | 1 | 12.02 / 12.04 | 11.08 / 11.10 | 10.67 / 10.70 | 11.12 / 11.11 |
| 512 | 0 / 0 | 18 | 1 | 22.37 / 22.37 | 11.25 / 11.23 | 12.75 / 12.91 | 13.45 / 13.44 |
| 1024 | 0 / 0 | 18 | 1 | 41.51 / 41.47 | 12.97 / 12.95 | 18.21 / 18.21 | 18.56 / 18.58 |
| 32768 | 0 / 0 | 18 | 1 | 619.18 / 617.26 | 595.95 / 594.60 | 616.37 / 615.82 | 635.67 / 635.04 |
| 65536 | 0 / 0 | 18 | 1 | 1264.05 / 1262.90 | 1241.79 / 1241.38 | 1260.32 / 1259.52 | 1293.56 / 1293.66 |
| 131072 | 0 / 0 | 34 | 1 | 2581.19 / 2526.74 | 2484.84 / 2483.84 | 2518.95 / 2515.95 | 2586.63 / 2590.79 |
| 262144 | 0 / 0 | 66 | 1 | 5515.25 / 5534.10 | 5417.29 / 5372.02 | 5592.04 / 5592.67 | 5769.26 / 5794.63 |
| 65536 | 1 / 1 | 18 | 1 | 1273.88 / 1274.46 | 1243.79 / 1246.40 | 1264.48 / 1267.14 | 1297.33 / 1298.96 |
| 65536 | 32 / 32 | 18 | 1 | 1268.63 / 1267.84 | 1254.71 / 1254.54 | 1260.98 / 1261.07 | 1294.85 / 1296.09 |
| 65536 | 64 / 64 | 18 | 1 | 1262.53 / 1262.69 | 1240.16 / 1240.97 | 1259.67 / 1261.26 | 1291.41 / 1293.91 |
| 65536 | 2048 / 2048 | 18 | 1 | 1258.49 / 1259.92 | 1240.19 / 1241.05 | 1259.11 / 1260.61 | 1291.64 / 1293.19 |
| 65536 | 0 / 64 | 18 | 1 | 1342.54 / 1341.00 | 1241.29 / 1241.51 | 1266.67 / 1266.96 | 1315.89 / 1299.37 |
| 65536 | 64 / 0 | 18 | 1 | 1264.10 / 1264.34 | 1244.69 / 1244.55 | 1265.93 / 1264.14 | 1297.79 / 1299.79 |
| 65536 | 0 / 32 | 18 | 1 | 1327.70 / 1328.51 | 1254.03 / 1254.09 | 1262.49 / 1262.87 | 1316.76 / 1308.82 |
| 65536 | 32 / 0 | 18 | 1 | 1265.38 / 1264.45 | 1246.18 / 1245.92 | 1263.92 / 1263.39 | 1297.89 / 1297.52 |
| 65536 | 0 / 1 | 18 | 1 | 1282.12 / 1283.56 | 1251.38 / 1252.57 | 1252.93 / 1254.14 | 1292.27 / 1297.93 |
| 65536 | 1 / 0 | 18 | 1 | 1250.27 / 1251.69 | 1247.75 / 1248.70 | 1248.07 / 1247.79 | 1283.03 / 1283.06 |
| 65536 | 0 / 2048 | 18 | 1 | 1291.67 / 1291.12 | 1244.32 / 1244.50 | 1296.32 / 1294.06 | 1329.70 / 1330.50 |
| 65536 | 0 / 64 | -17 | 1 | 1383.25 / 1343.57 | 1240.95 / 1242.09 | 1264.58 / 1265.34 | 1317.19 / 1351.83 |
| 65536 | 0 / 64 | 32 | 1 | 1376.55 / 1342.23 | 1242.37 / 1240.95 | 1266.59 / 1265.05 | 1354.84 / 1338.36 |
| 65536 | 0 / 64 | 257 | 1 | 1300.91 / 1334.92 | 1241.92 / 1241.73 | 1264.97 / 1265.92 | 1296.85 / 1315.07 |
| 65536 | 0 / 64 | 257 | 4 | 1503.44 / 1504.90 | 1381.81 / 1368.89 | 1416.38 / 1408.99 | 1493.49 / 1485.47 |
| 65536 | 0 / 64 | 257 | 8 | 1706.36 / 1702.19 | 1520.47 / 1518.31 | 1608.70 / 1606.09 | 1680.99 / 1668.69 |
| 65536 | 0 / 64 | 257 | 16 | 1727.40 / 1714.44 | 1534.66 / 1532.73 | 1608.92 / 1441.53 | 1675.25 / 1666.25 |

P848 was faster than the previous compiler in 52 of 57 layouts in
the first series and 55 in the second. It led both references in 55
and 53 cases respectively. At 256 bytes the median improved by about
8% over P850 but remained 3.8% behind Rust. In the
two-allocation control with the extra page on each side, the median
for a 64 KiB copy with destination offset 64 fell from
1354.71 / 1388.07 to 1245.22 / 1245.10 ns.
Rust took 1265.19 / 1264.80 ns and Go took
1364.89 / 1363.63 ns. The one-byte loop took
3.920 / 3.913 ns against Rust at 3.917 / 3.909
and Go at 3.869 / 3.876 ns.

The AVX kernel uses aligned stores in 128-byte steps for disjoint
ranges from 160 bytes up to the scheduler's 256 KiB piece limit.
Subtract the destination address from the source modulo 4096.
A result from 1 through 256 selects forward copying. Otherwise the
loop runs backward. The direction keeps upcoming loads away from
stores with the same low address bits. The two loops prefetch
destination lines only when the addresses are inside the piece.
Overlapping copies still follow the direction required by the data.

The host was CPU-quiet for accepted measurements, with limited free
RAM during the final runs. Page backing varied. In a separate mapping
sample with 16 pairs, Go and Rust used huge pages in the source mapping
and paslang used none. Go led on large rotating sets in earlier runs
with more free memory. Rust led the second 16-pair run at destination
offset 64. With transparent huge pages disabled in the benchmark
processes, paslang led all ten cache controls in both runs. With 16 pairs at destination offset 64, times in ns were
1527.09 / 1540.11 for paslang, 1630.10 / 1623.09
for Rust and 1696.38 / 1724.76 for Go. Page backing affects
the comparison alongside the generated instructions.

The original 1 GiB reuse control took 20.257 / 20.253 ms
for `Move`, 20.599 / 20.586 ms for Rust and 20.834 / 20.836 ms
for Go. Cold `MoveNT` took 51.941 / 49.487 ms against
53.359 / 52.069 ms for Rust AVX and 51.849 / 49.827 ms for Go.
The first cold series ran under memory pressure. Its first and third
quartiles were 51.349 and 52.548 ms for paslang and 51.467 and
52.211 ms for Go. ARM64 results under QEMU cover correctness only.

### A separate run with more memory available

After the other process released its allocation, the machine had
58 GiB of available system memory at the start of one additional
series. The same binaries ran all 57 layouts again. P848 improved
54 medians over P850 and led both references in 46 layouts.
Each entry below gives ns per pass.

| Bytes | Src / dst | Pages | Pairs | Before | P848 | Rust | Go |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 0 / 0 | 18 | 1 | 3.073 | 1.980 | 3.916 | 4.287 |
| 8 | 0 / 0 | 18 | 1 | 9.409 | 9.288 | 9.815 | 10.776 |
| 128 | 0 / 0 | 18 | 1 | 10.778 | 10.879 | 11.008 | 11.036 |
| 256 | 0 / 0 | 18 | 1 | 12.031 | 11.090 | 10.800 | 11.118 |
| 1024 | 0 / 0 | 18 | 1 | 41.517 | 12.972 | 18.139 | 18.545 |
| 65536 | 0 / 64 | 18 | 1 | 1380.307 | 1240.947 | 1265.203 | 1297.958 |
| 65536 | 0 / 64 | 257 | 1 | 1402.812 | 1241.736 | 1265.132 | 1293.568 |
| 65536 | 0 / 64 | 257 | 16 | 1715.575 | 1529.511 | 1429.693 | 1393.178 |
| 262144 | 0 / 0 | 66 | 1 | 5494.570 | 5367.773 | 5539.642 | 5298.394 |

The shifted 64 KiB single-pair gain held. Go led the 16-pair test
and the 256 KiB test. Memory availability alone does not establish
which physical pages each process used.

A second run in reverse order reproduced the counts of 54 improvements
and 46 leads under changing memory load. These rows use the same
offsets and page distances as above. The 64 KiB copies shift only
the destination by 64 bytes.

| Bytes | Pairs | Before | P848 | Rust | Go |
|---:|---:|---:|---:|---:|---:|
| 256 | 1 | 12.048 | 11.101 | 10.811 | 11.137 |
| 1024 | 1 | 41.533 | 12.992 | 18.185 | 18.618 |
| 65536 | 1 | 1344.809 | 1240.745 | 1265.904 | 1298.497 |
| 65536 | 16 | 1745.418 | 1521.035 | 1430.367 | 1395.313 |

## P856 short copies on 18 December 2026

Use the same build commands and CPU settings as for P848 above. Add
`--short` to both invocations of `compare.py`. This selects 12 lengths
and eight source and destination offset pairs with one pair of buffers
18 pages apart. The four programs run 1,048,576 passes per sample, with
one warmup and eight measured rounds. Reverse the order in the second
series. Each cell below gives the two medians in ns per pass.

Ryzen 9 5950X, Linux 7.3.7 AMD64, CPU 10, x86-64-v3. The previous
compiler was P860. Rust used 1.100.1 and Go used 1.27.5.

| Bytes | Src / dst | Before | P856 | Rust | Go |
|---:|---:|---:|---:|---:|---:|
| 1 | 0 / 0 | 2.139 / 2.140 | 2.141 / 2.146 | 3.905 / 3.901 | 4.279 / 4.299 |
| 33 | 0 / 0 | 10.769 / 10.779 | 4.768 / 4.760 | 11.034 / 11.014 | 11.048 / 11.018 |
| 127 | 0 / 0 | 10.971 / 10.863 | 4.367 / 4.730 | 10.999 / 11.022 | 11.150 / 11.130 |
| 128 | 0 / 0 | 10.895 / 10.882 | 4.285 / 4.272 | 11.022 / 11.019 | 11.026 / 11.008 |
| 129 | 0 / 0 | 10.927 / 10.906 | 4.764 / 4.759 | 12.238 / 12.184 | 12.336 / 12.313 |
| 255 | 0 / 0 | 10.994 / 10.999 | 5.438 / 5.443 | 12.986 / 12.972 | 12.024 / 12.037 |
| 256 | 0 / 0 | 11.199 / 11.164 | 5.450 / 5.449 | 10.812 / 10.803 | 11.130 / 11.113 |
| 256 | 1 / 1 | 10.608 / 10.631 | 5.548 / 5.564 | 12.933 / 12.884 | 13.854 / 13.863 |
| 257 | 0 / 0 | 11.189 / 11.183 | 5.563 / 5.573 | 11.119 / 11.095 | 12.486 / 12.405 |

In both series the third quartile for P856 was below the first quartile
of both references for all 96 layouts. The first byte changes immediately
before the copy. Reading that byte separately lets the processor forward
the preceding store. The AVX path for 33–257 disjoint bytes copies the
ends with unaligned words and the interior with aligned stores. It saves
one full vector. The overlap checks still precede this path.

The one-byte row uses an index already in a register. In the separate
two-allocation control with a mode switch and the index in memory, the
compiler can copy one byte inline. With aligned buffers, 2,097,152 passes
and 12 measured rounds the medians went from 3.853 / 3.851 to
3.616 / 3.618 ns, against 3.881 / 3.875 for Rust and 3.729 / 3.719 for
Go. Quartiles overlapped in some of these controls. The measurements
cover these loops on this machine. ARM64 under QEMU checked the results.
