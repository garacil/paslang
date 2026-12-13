# A counted loop with a global counter

The programs XOR every integer from 0 through 2,000,000,000 inclusive.
They compute the limit at run time from the argument count. Run without
arguments. Both the last counter value and the XOR must be 2,000,000,000.

## Results

Median milliseconds and the middle half of 18 rounds on December 13, 2026.
The [samples](samples.csv) give nanoseconds in execution rounds, with a
fixed column order. Each executable ran once before recording began.

| Source | Median ms | Q1–Q3 ms |
| --- | ---: | ---: |
| paslang before P760, unit | 3773.828 | 3768.777–3830.354 |
| paslang before P760, program | 0.001432 | 0.001397–0.001729 |
| paslang P760, unit | 0.001466 | 0.001397–0.001467 |
| paslang P760, program | 0.001397 | 0.001397–0.001467 |
| [Go](tally.go), package | 3777.537 | 3760.156–3826.803 |
| [Rust](tally.rs), static | 70.170 | 67.412–71.288 |

The two optimized paslang measurements include the cost of the timer
and overlap. A speed ratio based on this short interval would be misleading.
The [varying interval benchmark](../reductions/) measures many reductions
between clock reads and includes a hand-written Rust formula.

## What changed

The [unit](tallyu.paslang) and the [main program](tally.paslang) compile
separately. Before P760, paslang reloaded the unit variable twice and
stored it once per iteration on amd64. The saved limit was already in a
register. The [program's own counter](tally_local.paslang) qualified for
the endpoint formula introduced in P757.

The generated assembly and the disassembly of the timed executables show
the same endpoint calculation in both paslang programs with P760. Two
conditional moves select the contributions of the endpoints. The unit
counter receives the limit once after the nonempty check. This removes
the loop entirely. A call in the body or a possible alias between the
two variables would prevent this transformation.

Go reads and writes its package variable on each pass. Rust uses four
256-bit vector accumulators and processes 16 values per main iteration
with `vpaddq` and `vpxor`. Rust and Go increment their counters past the
limit and report the last included value. Paslang stops at the limit.
The timing comparison applies to these loops on amd64. The arm64 checks
under QEMU cover correctness and the emitted instructions.

## Reproduce

Run from the repository root on GNU/Linux amd64 with an x86-64-v3 CPU.
Choose a logical CPU available to the process and a fresh output directory.

```sh
make all
python3 -IB scripts/bench/tally/compare.py . build/tally-bench --cpu 2 --rounds 18
```

The first argument can also be the installation prefix. Add
`--parent /path/to/previous/prefix` to measure a previous build alongside
the new one. The [previous compiler](https://github.com/garacil/paslang/commit/8b8dc21168f5ac7abcfe24c379d94c0676655853)
and the candidate used `-cpu native`. Go 1.27.4-X:nodwarf5 used
`GOAMD64=v3` and rustc 1.100.1 used `--edition=2021 -O -C target-cpu=native`.
The host was an AMD Ryzen 7 4800H with HPET as the clock source.

The [runner](compare.py) pins each executable to CPU 2 in this example,
rotates which one starts each round, checks both answers and writes
`samples.csv` and `receipt.json`. The receipt includes inclusive quartiles,
compiler versions, commands, hashes and the discarded warm-up. The
executables and paslang assembly stay in the output directory.
