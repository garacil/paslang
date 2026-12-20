# Calls inside a with statement

The paslang program calls an outer procedure and an outer function
without parentheses. The record supplies the iteration count. All
three programs start at 17, apply the same three shifts and XORs
16,000,000 times and print the low 31 bits followed by elapsed
nanoseconds. The checksum is 1742373843. With an argument they run
1,000 iterations and print 427877911.

Build in this directory on Linux amd64 with x86-64-v3 support.

```sh
paslangc -cpu v3 -o /tmp/calls-paslang calls.paslang
GOAMD64=v3 go build -p "$(nproc)" -trimpath -o /tmp/calls-go calls.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o /tmp/calls-rust calls.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for lang in paslang rust go
do
    taskset -c 10 /tmp/calls-"$lang"
done
```

Choose an available core with its sibling idle. Warm up each program
twice. Run four sets of the six permutations in shuffled order and
repeat independently. For a syntax control, change `Reset;` to
`Reset();` and `x := Seed;` to `x := Seed();`. A second control
removes `with run do` and qualifies `Count` as `run.Count`.

On 17 December 2026 a Ryzen 9 5950X on CPU 10 gave these medians in
milliseconds with Go 1.27.5 and Rust 1.100.1.

| Program | First series | Second series |
| --- | ---: | ---: |
| paslang | 28.563 | 28.565 |
| Rust | 28.459 | 28.458 |
| Go | 28.781 | 28.779 |

Two further series used all 120 permutations of the five programs.
The updated paslang program took 28.563 and 28.564 ms. The previous
compiler with parentheses took 28.563 and 28.568 ms. With the record
qualified explicitly it took 28.562 and 28.564 ms. The three paslang
interquartile ranges overlap. The executable text with and without
parentheses is identical on each target. Rust unrolled the recurrence
four times on amd64 and its median was about 0.4% lower in each series
with disjoint quartiles. The parser change leaves this difference intact.
Emulated arm64 checks verify the answers only.

## After deferring the system monitor (P851)

On 20 December 2026 the same CPU and protocol gave these medians in
milliseconds. The driver shuffled four copies of the six permutations
with Python's `random.Random` and seeds 8511 and 8512.

| Program | First series | Second series |
| --- | ---: | ---: |
| Paslang before | 28.552 | 28.560 |
| Paslang after | 28.448 | 28.439 |
| Go | 28.779 | 28.775 |
| Rust | 28.450 | 28.441 |

Paslang's median was 2.4 µs lower than Rust's in the first series and
2.2 µs lower in the second. The quartiles overlap in both series.
An extra thread used to wake up and check the only running routine.
A separate trace of the original executable recorded 13 sleeps and
one preemption signal. The new one needed neither. Unrolling the
amd64 loop by two, four or eight in isolation left the dependent
shifts on the critical path. On arm64, each shift and XOR now shares
a single `eor` instruction, as in the Go and Rust builds. Both input
sizes gave the same answers under QEMU. The [embedded text
test](../includetext/README.md) also reports complete process times.
