# Positional reads and writable page population

Run on a quiet Linux amd64 host with an installed Paslang SDK, Rust and
Go. Use a fresh directory on the filesystem of interest. From the root
of the source tree run

```sh
src=$PWD/scripts/bench/alignedio
mkdir -p build/bench-alignedio
cd build/bench-alignedio
make -j$(nproc) -f "$src/bench.mk" programs
taskset -c 4 python3 -IB "$src/measure.py" 16 --direct > samples.csv
```

Choose an available CPU. Omit `--direct` if the disk cannot serve
4096-byte direct IO. The `arm` target also builds the three programs
for aarch64 Linux with an installed Rust target, a cross linker and
the ARM64 Paslang units. Run these on the guest kernel for correctness.
Some user-mode emulators reject writable population.

Each sample runs in a fresh process with one logical processor. A round
rotates the client order. One warm-up round per mode is discarded.
Every result is checked. The loop reads aligned 4 KiB blocks at 256
offsets in a 1 MiB file and accumulates one byte per read. There are
131072 reads from cache or 4096 with O_DIRECT. Paslang's raw controls
use the same buffers and offsets with Syscall. Go uses syscall.Pread
and Rust uses FileExt::read_at. Open, allocation and close are outside
the loop. Divide ns by count for nanoseconds per read.

For first touch each program maps 64 MiB with the kernel's default page
policy, writes one byte every 4096 bytes and checks the sum after timing.
The prefault mode first requests MADV_POPULATE_WRITE in four 16 MiB
ranges in each language. Report setup_ns
and ns separately, and compare their sum with the touch-only time.
The 4096-byte stride matches the native test host. Linux wait4 supplies
peak_kib for the process. This high-water mark includes runtime memory
and can include the launcher before exec. Use it for the large mapping
cases only. It cannot count the exact resident pages of a buffer.
