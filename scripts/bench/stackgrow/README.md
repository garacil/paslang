# Growing a stack (P545, P869 and P870)

[`b28stack`](../b28stack.paslang) recurses through one function that
adds two bits of its argument to what the call below returns. `deep`
goes a million calls down, twenty times, in one routine and prints
30000000. `many` starts 2000 routines that each go 20,000 calls down
and prints 60000000. The [Go twin](../b28stack.go) does the same with
goroutines. The [Rust twin](b28stack.rs) uses threads: `deep` asks for
a 256 MiB stack and `many` for 2 MiB each, and `black_box` keeps the
call a call.

A Paslang or Go stack starts small and moves as it fills. A Rust
thread reserves its whole stack at startup and the stack never moves.

## Stack growth on Ryzen 9 (P545, 23 December 2026)

The programs and recursive work are unchanged. The machine was a
Ryzen 9 5950X with boost off, Linux 7.3.8 and transparent huge pages
set to `always`. Paslang used `-cpu native -tune native`, Go 1.27.5 used
`GOAMD64=v3`, and Rust 1.100.1 used `-O -C target-cpu=native`.
The previous compiler was built from
[c82e96ce](https://github.com/garacil/paslang/commit/c82e96ce8c57b8bf5104dcbc569a37aee4ef775f).
The additional 16-CPU series compares the base and native Paslang
builds against the same optimized Go and Rust programs. CPUs 0 to 15
were used for that series, CPU 10 for one CPU and 0 to 31 for all CPUs.

Each series covers all 24 launch orders after four warmups. The second
series reverses the rounds and the order in each round. Each process
must return the exact expected sum. The launcher includes startup,
first touch and exit in the measurements. The table gives medians over
both series. Page faults and peak resident memory cover the whole process.
Linux can fall back to smaller pages on a busy machine, so page counts
depend on the host's available memory.

The first numeric column after the metric shows the previous compiler
for 1 and 32 CPUs, and the current base build for 16 CPUs. The Paslang
column always shows the current native build.

| Descents × depth | CPUs | Metric | Previous or base | Paslang | Go | Rust |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| 20 × 1,000,000 | 1 | ms | 82.013 | **73.621** | 181.730 | 185.193 |
| 20 × 1,000,000 | 1 | Minor faults | 2,166 | **70** | 159 | 7,898 |
| 20 × 1,000,000 | 1 | Peak KiB | 31,088 | **22,700** | 62,004 | 33,666 |
| 2,000 × 20,000 | 1 | ms | 144.448 | **94.550** | 1,734.681 | 810.438 |
| 2,000 × 20,000 | 1 | Minor faults | 477 | **78** | 130 | 316,392.5 |
| 2,000 × 20,000 | 1 | Peak KiB | **1,792** | 2,260 | 9,762 | 52,112 |
| 20 × 1,000,000 | 16 | ms | 77.059 | **75.908** | 175.636 | 197.186 |
| 20 × 1,000,000 | 16 | Minor faults | **78** | **78** | 174 | 7,898 |
| 20 × 1,000,000 | 16 | Peak KiB | **22,732** | **22,732** | 63,016 | 33,404 |
| 2,000 × 20,000 | 16 | ms | **19.563** | 19.818 | 124.529 | 168.282 |
| 2,000 × 20,000 | 16 | Minor faults | **135** | 136 | 215 | 316,363.5 |
| 2,000 × 20,000 | 16 | Peak KiB | **14,588** | 14,594 | 26,212 | 57,216 |
| 20 × 1,000,000 | 32 | ms | 83.715 | **77.002** | 177.933 | 194.752 |
| 20 × 1,000,000 | 32 | Minor faults | 2,183 | **87** | 185 | 7,898 |
| 20 × 1,000,000 | 32 | Peak KiB | 31,156 | **22,768** | 63,104 | 33,268 |
| 2,000 × 20,000 | 32 | ms | 30.105 | **20.304** | 120.287 | 151.123 |
| 2,000 × 20,000 | 32 | Minor faults | 5,638.5 | **180.5** | 276 | 316,373 |
| 2,000 × 20,000 | 32 | Peak KiB | **18,176** | 22,844 | 38,608 | 56,996 |

For 2,000 concurrent descents, peak memory rose relative to the previous
compiler. Paslang still used less memory than Go and Rust at every CPU
count tested.

The main stack starts at 64 KiB. From 32 KiB through 4 MiB a growing
stack takes two doubling steps at once. This skips a copy and a walk
of the frame chain. The recursive call is still present. On amd64 its
compact entry is aligned to 64 bytes so the guard and call can fit
in one fetch region.

A fresh 2 MiB mapping can supply several independently guarded stacks.
Writing a usable word before installing the first guard lets Linux
allocate a transparent huge page. Each guard is installed before the
stack receives a live frame. Adjacent routine records also use nearby
slots in the collector's table of recently dispatched routines. Every
lookup checks the full address.

To repeat P545, run these commands from the repository root with the new
SDK on the path. Set `PREVIOUS` to the preceding SDK's compiler first.
Use a fresh output directory.

```sh
src=scripts/bench
out=build/stackgrow
mkdir -p "$out"
"$PREVIOUS" -cpu native -tune native -o "$out/previous" "$src/b28stack.paslang"
paslangc -cpu native -tune native -o "$out/paslang" "$src/b28stack.paslang"
paslangc -cpu base -o "$out/base" "$src/b28stack.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/b28stack.go"
rustc --edition 2021 -O -C target-cpu=native -o "$out/rust" "$src/stackgrow/b28stack.rs"
cc -std=c17 -O2 -Wall -Wextra -Werror -o "$out/launch" "$src/stackgrow/launch.c"
for series in one1 all1 all2 one2 sixteen1 sixteen2; do
    cpus=10
    other=previous
    case "$series" in
        all*) cpus=$(seq -s, 0 31) ;;
        sixteen*) cpus=$(seq -s, 0 15); other=base ;;
    esac
    flag=
    case "$series" in *2) flag=--reverse ;; esac
    python3 "$src/stackgrow/measure.py" "$out" "$out/$series" \
        --cpus "$cpus" --rounds 24 --previous "$out/$other" $flag
done
```

The driver labels the fourth build `previous`. For the two 16-CPU
series the published CSV uses `base` for that column. The CSV omits warmups.

[Individual measurements](https://raw.githubusercontent.com/wiki/garacil/paslang/p545-stack.csv) · [Separate series](https://github.com/garacil/paslang/wiki/Stack-growth)

## Reproduce the earlier comparisons on GNU/Linux amd64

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
orders of the programs, shuffled from a fixed seed. `--reverse` runs
the same orders backwards. `--previous` adds an earlier paslang build
to every round. The launcher times the process from `posix_spawn`
through `wait4`, which also gives the page faults and the peak
resident memory.

## Recursive frames (P870, 21 December 2026)

The benchmark programs are unchanged from P869. The machine was a
Ryzen 9 5950X with boost off, Linux 7.3.8 and transparent huge pages
set to `always`. The builds used x86-64-v3, with Go 1.27.5 and Rust
1.100.1 (LLVM 23.1.7). Previous is the compiler after P869. The new
compiler keeps the recursive call, as verified in both targets' assembly.
The timings are native amd64 only. Rust's `black_box` forces the recursive
result through memory in this build. The figures apply to real recursive calls.
A compiler that replaces the calls with a loop measures a different workload.

For each case, the two series ran all 24 launch orders once each after
four warmups. The second reversed both the rounds and the order within
each round. Copy the executable from the preceding compiler to
`$out/previous` before rebuilding. To reproduce the four series after
building the programs above, use fresh output directories.

```sh
for series in one1 all1 all2 one2; do
    cpus=10
    case "$series" in all*) cpus=$(seq -s, 0 31) ;; esac
    flag=
    case "$series" in *2) flag=--reverse ;; esac
    python3 "$src/stackgrow/measure.py" "$out" "$out/p870-$series" \
        --cpus "$cpus" --rounds 24 --previous "$out/previous" $flag
done
```

Median elapsed time in milliseconds, forward / reverse

| Case | Previous | paslang | Go | Rust |
|---|---:|---:|---:|---:|
| `deep`, one CPU | 200.440 / 198.119 | 78.787 / 79.621 | 184.532 / 184.946 | 185.407 / 184.227 |
| `many`, one CPU | 833.657 / 835.336 | 151.100 / 151.728 | 1790.053 / 1749.996 | 809.703 / 816.893 |
| `deep`, 32 CPUs | 201.243 / 201.564 | 80.127 / 83.600 | 176.363 / 177.794 | 198.730 / 199.169 |
| `many`, 32 CPUs | 110.322 / 110.740 | 33.085 / 30.625 | 120.397 / 121.414 | 151.171 / 152.330 |

Median peak resident memory in KiB, forward / reverse

| Case | Previous | paslang | Go | Rust |
|---|---:|---:|---:|---:|
| `deep`, one CPU | 81008 / 81008 | 31092 / 31092 | 60972 / 61996 | 33716 / 33524 |
| `many`, one CPU | 54912 / 57600 | 7296 / 6912 | 9770 / 9764 | 52144 / 52158 |
| `deep`, 32 CPUs | 81076 / 81076 | 31160 / 31160 | 63930 / 63100 | 33364 / 33280 |
| `many`, 32 CPUs | 136192 / 136192 | 23680 / 23168 | 38486 / 38608 | 55994 / 57046 |

Median minor page faults, forward / reverse

| Case | Previous | paslang | Go | Rust |
|---|---:|---:|---:|---:|
| `deep`, one CPU | 2904 / 2904 | 2167 / 2167 | 159 / 160 | 7897.5 / 7899.5 |
| `many`, one CPU | 13892.5 / 14575 | 1994.5 / 1915 | 130.5 / 131 | 316391 / 316398.5 |
| `deep`, 32 CPUs | 2921 / 2921 | 2184 / 2184 | 184.5 / 183.5 | 7898 / 7899 |
| `many`, 32 CPUs | 35147.5 / 35196.5 | 7199 / 6959 | 277.5 / 276 | 316372 / 316375 |

The compiler proves that a direct recursive call changes its single
integer argument by a fixed step. On return it can undo that step.
The base case supplies the original argument in a second register.
Each caller recovers its own argument and combines its contribution
with the result already in the return register. This works for either
direction and a range of arithmetic and bitwise expressions. Calls with
other live state, instrumentation or a step such as division keep the
ordinary frame.

In the linked amd64 binary, `Down` takes 15 instructions on the recursive
path and 16 bytes including the saved frame pointer and return PC.
Go takes 16 instructions and 24 bytes. Rust takes 15 and 32. The paslang
arm64 frame also fell from 48 to 16 bytes. The stack check, retry, frame
chain and collector maps remain. The result and input occupy
`rax` and `rdx` on amd64 and `x0` and `x1` on arm64. Only the direct self call
uses the second value.

Reducing the frame alone made `many` slower. More frames fit in a stack
at each growth. The first implementation spent about 82% of sampled
user cycles adjusting the moved stack in `many` on one CPU. With the
empty map and the same return PC, the runtime can check and update a
run of adjacent frame links directly. A single store to the link also
avoids spilling two temporaries in the loop. See [the stack walk](../../../docs/GC.md).
Go still incurred fewer minor faults in both workloads.

## Earlier measurements (P869, 21 December 2026)

The forward series below included four warmups at the start of the
shuffled orders. It covered a different mix of orders from the reverse
series. P870 separates the warmups from the measured permutations.
The original observations follow for comparison.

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

## Earlier binaries (P869)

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
