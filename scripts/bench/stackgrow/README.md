# Growing a stack (P869)

[`b28stack`](../b28stack.paslang) recurses through one function that
adds two bits of its argument to what the call below returns. `deep`
goes a million calls down, twenty times, in one routine and prints
30000000. `many` starts 2000 routines that each go 20,000 calls down
and prints 60000000. The [Go twin](../b28stack.go) does the same with
goroutines. The [Rust twin](b28stack.rs) uses threads: `deep` asks for
a 256 MiB stack and `many` for 2 MiB each, and `black_box` keeps the
call a call.

A paslang or Go stack starts small and moves to one twice as large each
time it fills. A Rust thread reserves its whole stack when it starts
and the stack never moves.

## Reproduce on GNU/Linux amd64

From the repository root with an installed SDK, an x86-64-v3 processor,
Go, Rust, a C compiler and Python 3, while no suite is running.

```sh
src=scripts/bench
out=build/stackgrow
mkdir -p "$out"
paslangc -cpu v3 -o "$out/paslang" "$src/b28stack.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/b28stack.go"
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/stackgrow/b28stack.rs"
cc -std=c17 -O2 -Wall -Wextra -Werror -o "$out/launch" "$src/stackgrow/launch.c"
python3 "$src/stackgrow/measure.py" "$out" "$out/one1" --cpus 10
python3 "$src/stackgrow/measure.py" "$out" "$out/one2" --cpus 10 --reverse
```

The driver holds every process to the processors it is given and sets
`PASLANG_MAXPROCS` and `GOMAXPROCS` to their number. It checks each
sum, runs four warm-up rounds and then 48, each in one of the launch
orders of the programs, shuffled from a fixed seed; `--reverse` runs
the same orders backwards. `--previous` adds an earlier paslang build
to every round. The launcher times the process from `posix_spawn`
through `wait4`, which also gives the page faults and the peak
resident memory.

## Results on 21 December 2026

Ryzen 9 5950X with frequency boost off, Linux 7.3.8, transparent huge
pages set to `always`. paslangc 1.3.203 and 1.3.204 with `-cpu v3`,
Go 1.27.5 with `GOAMD64=v3`, Rust 1.100.1 (LLVM 23.1.7) with
`target-cpu=x86-64-v3`. Median milliseconds of the two series, the
second in reverse order.

On logical CPU 10, 48 processes a program in each series:

| Case | paslang 1.3.203 | paslang 1.3.204 | Go | Rust |
|---|---:|---:|---:|---:|
| `deep` | 198.389 / 197.784 | 198.314 / 197.577 | 183.869 / 185.730 | 183.128 / 182.919 |
| `many` | 832.845 / 831.203 | 832.131 / 831.292 | 1780.108 / 1780.717 | 811.384 / 796.903 |

On all 32 logical CPUs, 24 processes a program in each series:

| Case | paslang 1.3.203 | paslang 1.3.204 | Go | Rust |
|---|---:|---:|---:|---:|
| `deep` | 199.473 / 200.646 | 197.586 / 199.036 | 173.109 / 179.125 | 190.233 / 190.432 |
| `many` | 113.231 / 110.139 | 113.252 / 112.478 | 120.936 / 121.820 | 152.784 / 152.290 |

Median peak resident memory in KiB and minor page faults of the first
series of each table:

| Case | paslang 1.3.204 | Go | Rust |
|---|---:|---:|---:|
| `deep`, one CPU | 81,008 and 2,904 | 60,976 and 159 | 33,716 and 7,898 |
| `many`, one CPU | 54,400 and 13,797 | 9,764 and 130 | 51,792 and 316,396 |
| `many`, 32 CPUs | 139,008 and 35,958 | 38,604 and 278 | 56,602 and 316,369 |

1.3.204 changes which words a moving stack takes with it (see
[GC.md](../../../docs/GC.md), 2.6). The two paslang builds are within
each other's middle halves in every case: the change costs one
subtraction a move.

`deep` is 6% to 8% behind Go and 8% behind Rust on one processor, and
11% to 14% behind Go and 4% behind Rust on 32. `many` is the fastest
of the three on 32 processors and takes less than half of Go's time on
one, where Rust is 2.6% and 4.3% ahead. Go uses the least memory in
`many`, Rust in `deep`.

The kernel had huge pages to give in these series. In an earlier
series the same evening it often had none: `deep` on one processor
then took 230 ms and 13,125 faults in paslang, 192 ms and 7,031 in Go
and 184 ms and 7,898 in Rust, whose faults are the same either way.

## What the binaries show

One call of `down`, read with `objdump` and with Ghidra's decompiler:

| | paslang | Go | Rust |
|---|---:|---:|---:|
| Instructions a call | 22 | 16 | 15 |
| Bytes of stack a call | 48 | 24 | 32 |

paslang stores the argument and the result in its frame and reads both
back: the result goes to its slot and returns from there to `rax`. Its
frame reserves two more words that nothing uses, and its stack check
computes an address with `lea` before the compare, where Go compares
`rsp`. Go
keeps the argument in the one word it spills before the call and the
sum in `rax`. Rust keeps the argument in `rbx`.

Where the user time of `deep` goes on one processor (`perf record`, one
process each): in paslang 87.5% in `Down`, 10.0% moving the pointers of
a stack that grew (`PasStackAdjust` and `AdjFrame`) and 2.5% copying
it. In Go 72.2% in `main.down`, about 26% finding and applying the
frame maps (`getStackMap`, `pcvalue`, `findfunc`, the unwinder and
`adjustframe`) and 1.1% in `memmove`. In Rust all of it is `down`.
A run of `deep` executes 634 million instructions in paslang, 1,165
million in Go and 300 million in Rust, and misses the first-level data
cache 33.1, 16.1 and 20.0 million times.

paslang moves a stack with fewer instructions than Go: it keeps the
descriptor of the last two return addresses, and a deep recursion is
one return address over and over. What it loses in `deep` is in the
frame of `Down` itself: twice Go's bytes and six more instructions a
call. That is the compiler's work, not the move of a stack, and is
registered as P870. The time to reach a depth against Rust is P752 and
the memory of `many` against Go is P545.
