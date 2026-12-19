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
about 15 ms apart. ARM64 now uses 192 MiB per call. AMD64 keeps the
64 MiB input with competing processes. Both require three wakes between
the later start and the earlier finish of the two calls.

To check sensitivity in a private build, remove the 8,192-word cap
in PasRotMem. The rotation line should report equal answers and failed
progress. Change the same output byte in both rotations instead and
the independent byte check must fail even when the workers agree.
