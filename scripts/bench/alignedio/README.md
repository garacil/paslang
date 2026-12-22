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

## Short system calls on the Ryzen 9 5950X (P830)

On 22 December 2026 the read loops above and the
[UDP loop](../udpqueue/README.md) ran on Linux 7.3.8, ext4 on NVMe,
with boost disabled. Each language used one scheduler processor where
applicable. CPU 4 ran all four cases. The last case also allowed its
SMT sibling, CPU 20. Go 1.27.5 used GOAMD64=v3. Rust 1.100.1 and
Paslang targeted the host for reads and x86-64-v3 for UDP.

Use an empty directory on a filesystem that supports direct I/O.
Set `root` to the source checkout and adjust the CPU numbers.

```sh
set -eu
src=$root/scripts/bench
sdk=$(dirname "$(dirname "$(command -v paslangc)")")
mkdir io udp v3
cp "$sdk/lib/paslang/"*.pi "$sdk/lib/paslang/v3/"*.o v3/
make -j$(nproc) -C io -f "$src/alignedio/bench.mk" go-amd64 rust-amd64
paslangc -cpu native -tune native -Fu v3 -o io/paslang-amd64 "$src/alignedio/access.paslang"
paslangc -cpu v3+aes+pclmul -Fu v3 -o udp/paslang-amd64 "$src/udpqueue/udpqueue.paslang"
GOAMD64=v3 go build -trimpath -o udp/go-amd64 "$src/udpqueue/udpqueue.go"
rustc -C target-cpu=x86-64-v3 -O -o udp/rust-amd64 "$src/udpqueue/udpqueue.rs"
python3 -IB "$src/alignedio/compare.py" 4 20 > samples.csv
```

[All 3,456 samples](p830.csv) include resource measurements
from wait4 for each successful check. The driver discards one warm-up
per client and enumerates every client order equally often. The second
series reverses that order. Each series has 96 rounds for cached reads
and each UDP mask, and 192 for direct reads. The table gives the two
medians in order. The main grid uses the first series throughout.
For reads, divide `ns` by `count`. UDP uses the entire process time
including startup, socket setup and exit. `wall_ns` includes the
launcher for all cases.

| Workload | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Cache, ns/read | 762.246 / 764.792 | 895.755 / 900.718 | 767.108 / 770.432 |
| Direct, µs/read | 15.345 / 15.341 | 16.000 / 15.980 | 15.371 / 15.344 |
| UDP, 1 CPU, ms | 34.005 / 34.098 | 42.979 / 43.043 | 34.635 / 34.711 |
| UDP, 2 CPUs, ms | 32.431 / 34.026 | 39.940 / 42.154 | 33.166 / 34.640 |

Paslang had the lowest median in both series for all four workloads.
Direct reads were effectively tied with Rust. The differences between
the two medians were 25.9 and 2.7 ns per read. For each round we also
computed 100 × (Paslang time / Rust time − 1). The 95% bootstrap
intervals for the median paired difference were −0.18% to +0.02% and
−0.12% to +0.08% (10,000 resamples of rounds, seed 830). Both include
zero. These runs give no evidence of a repeatable direct I/O lead.

The Paslang Syscall control took 762.739 / 763.376 ns from cache
and 15.342 / 15.333 µs with direct I/O. It uses the same scheduler.

The next table gives the middle 50% of samples in the same units.

| Workload | Series | Paslang | Go | Rust |
| --- | --- | ---: | ---: | ---: |
| Cache, ns/read | forward | 761.191–763.662 | 892.211–899.672 | 765.077–768.605 |
| Cache, ns/read | reverse | 763.200–781.716 | 895.380–909.717 | 765.507–772.300 |
| Direct, µs/read | forward | 15.297–15.412 | 15.916–16.081 | 15.330–15.421 |
| Direct, µs/read | reverse | 15.281–15.395 | 15.889–16.079 | 15.277–15.408 |
| UDP, 1 CPU, ms | forward | 33.935–34.147 | 42.743–43.309 | 34.555–34.805 |
| UDP, 1 CPU, ms | reverse | 34.047–34.156 | 42.797–43.413 | 34.657–34.796 |
| UDP, 2 CPUs, ms | forward | 32.334–32.592 | 39.814–40.503 | 33.106–33.263 |
| UDP, 2 CPUs, ms | reverse | 32.304–34.188 | 39.685–42.308 | 33.033–34.814 |

The original clients and checksums are unchanged. During development
the first candidate gave 764.222 /
777.250 ns from cache and 15.255 / 15.348 µs with direct I/O. Rust
took 767.559 / 783.752 ns and 15.240 / 15.376 µs. Masking the span bit directly and
using a 4 KiB heap slot for an aligned 4 KiB byte buffer, down from
8 KiB, gave 765.598 / 784.491 ns from cache and 15.37154 / 15.35319 µs
with direct I/O. Rust took 767.923 / 788.806 ns and 15.37096 / 15.35357 µs.
Allocation precedes timing. The final build also passes simple syscall
arguments in registers and tests the two sign bits together.
Device latency, CPU placement and filesystem choice affect these results.
