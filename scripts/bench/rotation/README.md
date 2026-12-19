# Concurrent rotations on one CPU

Two workers share one input of repeated byte 0x61. Each allocates its
own output and rotates the entire little-endian bit string left by
three. The low bits of the first word come from the last word. After
both workers finish, the programs compare the two outputs and check
every byte against 0x0b. They report the length of one input in bytes
and the elapsed nanoseconds for the pair, including launch, allocation
and join. Input preparation and verification fall outside the interval.

Use an installed SDK, Go and Rust on an idle AMD64 host with x86-64-v3.
Pick one allowed logical CPU and use the same one throughout.

```sh
src=$PWD/scripts/bench/rotation
mkdir -p build/bench-rotation
cd build/bench-rotation
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 10 python3 -IB "$src/measure.py" > forward.csv
taskset -c 10 python3 -IB "$src/measure.py" --reverse > reverse.csv
```

The driver rotates the order of the three programs. It saves the warm-up
as round zero, then reports quartiles over twelve rounds per size. Each
program runs in a fresh process. Paslang and Go use one scheduler P.
Rust uses two scoped OS threads under the same CPU affinity. For ARM64
correctness checks, use the `arm` target with the AArch64 GNU linker,
Go cross compiler and a Rust compiler with the AArch64 Linux target
installed. Set `RUST_ARM` to its path if needed.

## Results on 19 December 2026

Ryzen 9 5950X, Linux 7.3.7, CPU 10, x86-64-v3. The two numbers in
each cell are the forward and reverse medians in milliseconds per
pair. The compiler builds are paslangc 1.3.189 and 1.3.190, Rust
1.100.1 with `-O` and Go 1.27.5. Both series ran before the suites.

| MiB per worker | Previous Paslang | Paslang | Rust | Go |
|---:|---:|---:|---:|---:|
| 64 | 23.553 / 23.482 | 15.838 / 15.593 | 16.290 / 16.314 | 22.002 / 21.987 |
| 192 | 69.151 / 69.186 | 43.148 / 43.466 | 49.373 / 49.129 | 65.287 / 65.295 |

The old loop used one SHRD per word. Rust used four AVX2 vectors,
blended and permuted to put the preceding word in each lane. Go used
a scalar pair of shifts and an OR. Paslang now loads two overlapping
windows, shifts lanes in parallel and streams aligned output lines.
At 192 MiB the median peak resident size of the whole Paslang process
was unchanged at 790,048 KiB in three separate runs. Rust used 788,896
KiB and Go 793,384 KiB. These peaks include verification buffers.

On ARM64, Rust used EXT, SHL and USRA, Go used EXTR and Paslang used
NEON USHL with two signed counts. We checked the answers on QEMU
with cortex-a53 and max. The timing table covers native AMD64 only.

## Progress during a call

The separate [kernslice test](../../../testdata/kernslice.paslang)
keeps the scheduler check independent of throughput. It adds a third
routine that sleeps for a millisecond between allocations. With one P
the timer may expire while a worker is still running. The monitor asks
for preemption at intervals of about 10 ms and the operating system
can delay that request. PasRotMem checks for a request between runs
of at most 8,192 words.

Under QEMU on a Ryzen 9 5950X, allowing the host to coalesce timers by
5 ms reproduced the failure with the original 64 MiB input. In one
trace the two workers overlapped for 44 ms. The ticker ran twice,
about 15 ms apart. ARM64 now uses 192 MiB per call. With the faster AMD64
loop, four of sixteen instrumented 64 MiB runs had fewer than three
wakes even with competing processes. AMD64 now uses the full 256 MiB
input in one call per worker. Both require three wakes between
the later start and the earlier finish of the two calls.

To check sensitivity in a private build, remove the 8,192-word cap
in PasRotMem. The rotation line should report equal answers and failed
progress. Change the same output byte in both rotations instead and
the independent byte check must fail even when the workers agree.
