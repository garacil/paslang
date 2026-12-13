# Integer reductions in paslang, Go and Rust

P757 lets the compiler calculate some integer reductions from the loop bounds
and use vectors when the loop must read an array. The three comparisons use
ordinary source loops. A fourth program measures a formula written by hand.

## Results

Median milliseconds on GNU/Linux amd64, December 12, 2026. Each cell also shows
the first and third quartiles in brackets. Lower is faster.
[Check the numbers against the 20 rounds](#check-the-published-numbers).

| Timed work | paslang P756 | paslang P757 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| XOR from 0 through 2,000,000,000 | 480.354 [477.912–482.543] | 0.001467 [0.001466–0.001885] | 482.859 [480.853–486.664] | 68.468 [64.201–70.346] |
| XOR over 20,000 varying intervals | 236.897 [235.989–238.864] | 0.079584 [0.052939–0.159499] | 237.731 [237.050–239.653] | 38.101 [38.049–38.390] |
| Sum 205,551,227 array elements | 54.086 [53.727–56.739] | 8.239 [7.673–8.352] | 101.340 [99.096–101.592] | 10.225 [7.358–10.712] |

**Counter XOR.** The [single interval](../plainfor/) starts at 1 for the
accumulator and reads the limit at run time. The expected result is
2,000,000,001. In paslang the measurement includes the timer overhead and
is too short for a useful speed ratio. The [batch](batch.paslang) varies
both limits at run time and includes negative starts. The pseudorandom
generator, term count and outer loop are timed as well. The 983,102,371
terms leave 11,038 in the accumulator. Paslang's median time for that batch
was about 1/479 of Rust's with the ordinary loops.

**Manual control.** [formula.rs](formula.rs) replaces the inner Rust loop
with the same XOR identity that paslang infers. It took **0.034851 ms**
[0.034606–0.082709] for the batch, a lower median than the automatic
paslang result. The ordinary loop comparison measures which transformation
each compiler chooses. A programmer who already knows the identity can
avoid the traversal in any of the three languages.

**Array sum.** Each of 100,000 passes changes one value and sums the first
2,048 to 2,063 signed 64-bit elements. Initialization is outside the timer.
The total is 217,799,070,229,924,126. The median fell from 54.086 ms
to 8.239 ms, a 6.56× speedup over P756. The middle halves of the paslang
and Rust samples overlap. Treat their array results as comparable on this
machine.

## Check the published numbers

[Download the 20 measured rounds](samples.csv). Each row contains the
elapsed nanoseconds for all 13 executables in one round. The runner
rotates their execution order. The CSV keeps the columns in a fixed order
and omits the warm-up. Each workload has two paslang columns for
[P756](https://github.com/garacil/paslang/commit/de3dc38c3eec1b680d97e51664ac4b074d4c76f8)
and [P757](https://github.com/garacil/paslang/commit/257f964d8a6bcdd8879a6e58fad033ca56d1d9d8).

| Column prefix | paslang | Go | Rust |
| --- | --- | --- | --- |
| `xor_` | [Single interval](../plainfor/xor.paslang) | [Go loop](../plainfor/xor.go) | [Rust loop](../plainfor/xor.rs) |
| `batch_` | [Varying intervals](batch.paslang) | [Go loop](batch.go) | [Rust loop](batch.rs) |
| `sums_` | [Changing array](sums.paslang) | [Go loop](sums.go) | [Rust loop](sums.rs) |

The extra column `formula_rust` times the [manual formula](formula.rs)
on the same inputs as `batch_`. In the batch, paslang took less time than
the ordinary Rust loop in all 20 rounds. The manual Rust formula took
less time than paslang in 16. For array sums, paslang had the lowest
time in 13 rounds and Rust in seven.

To recalculate the first quartile, median and third quartile in milliseconds,
run this from the repository root with Python 3.8 or later. It reads the
recorded samples and requires no compiler.

```sh
python3 - <<'PYTHON'
import csv
from decimal import Decimal
from statistics import quantiles

with open("scripts/bench/reductions/samples.csv", newline="") as stream:
    samples = list(csv.DictReader(stream))
for name in samples[0]:
    if name != "round":
        ms = [Decimal(row[name]) / 1_000_000 for row in samples]
        print(name, *quantiles(ms, method="inclusive"))
PYTHON
```

## What the compilers emitted

The paslang assembly, disassembly of the timed binaries with `objdump`
and REA analysis with Ghidra show how the programs differ.

- For counter XOR, Go and P756 iterate one value at a time. Rust uses
  `vpaddq` and `vpxor` to process 16 counters per main iteration. P757
  uses two conditional moves and bit operations on the endpoints. Only
  the outer loop remains in the batch. The manual Rust control also uses
  conditional moves and keeps the running count in a register. Paslang
  updates that count in memory.
- For array sums, Go and P756 add one element per iteration. P757 and
  Rust each accumulate four 256-bit vectors with `vpaddq`, merge the
  partial sums, process leftover elements and return a scalar. The
  programs use different storage for the input array. Rust addresses
  it relative to the stack pointer and paslang uses a global array.

## Reproduce

The machine was an AMD Ryzen 7 4800H with HPET as the Linux clock source.
Both paslang builds used `-cpu native`. Go 1.27.4-X:nodwarf5 used
`GOAMD64=v3` and rustc 1.100.1 (20ddd0171) used `--edition=2021 -O -C
target-cpu=native`. The runner records the compiler versions directly.
The performance figures apply to amd64. The arm64 checks use QEMU for correctness.

On an otherwise idle x86-64-v3 GNU/Linux machine with Go, Rust, Python 3 and
`taskset`, build paslang and run from the repository root. Choose an available
logical CPU and a fresh output directory.

```sh
make all
python3 -I scripts/bench/reductions/compare.py . build/reduction-bench --cpu 2 --rounds 20
```

The first argument can also be the installation prefix containing
`bin/paslangc` and `lib/paslang`. Add `--parent /path/to/previous/prefix`
to include a previous paslang compiler and its units in the same rounds.

Each program measures its own work in nanoseconds. The runner checks every
answer, discards one warm-up per binary, rotates the order within each
workload and reverses the workload order on alternate rounds. It saves the
commands, source and binary SHA-256 hashes, samples and inclusive quartiles in
`receipt.json`. The binaries and paslang assembly remain beside the receipt
for inspection.
