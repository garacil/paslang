# Dispatch to 16 workers

One caller runs body zero and waits for 15 other bodies. A body records
its start, then spins for 20 or 100 microseconds. The caller also spins
during the pause between calls. Output and computing the latest entry
are outside the measured interval. Each program takes five integers
in order, the body length, pause and spin budget in microseconds, then
the warmup and measured round counts.

* Paslang uses a fixed partition with one iteration per slot.
* Manual uses the same source with a fresh `pas` per helper and a wait group.
* Go keeps goroutines alive with a condition, an atomic epoch and a wait group.
* Rust keeps scoped threads alive with a condition, an atomic epoch and
  a counter. As in Paslang, the caller can spin for up to 32 µs at join.
* C keeps POSIX threads spinning indefinitely. It gives a latency reference
  at the cost of continuously busy CPUs. Only the persistent Paslang, Go
  and Rust teams use the spin budget.

## Reproduce

Run from the repository root on an idle Linux x86-64-v3 host with at
least 16 logical processors, a current installation of Paslang, Go,
Rust, a C compiler and Python 3. Use a fresh output directory to avoid
reusing binaries. Set `OLD_PC` on the make command line to compare the
manual control with a previous compiler. The default uses the same
compiler for both programs.

```sh
d=$PWD/scripts/bench/parallelfor
out=$(mktemp -d)
make -j$(nproc) -C "$out" -f "$d/bench.mk" programs
cd "$out"
unset PASLANG_MAXPROCS GOMAXPROCS
python3 -IB "$d/measure.py" full
python3 -IB "$d/measure.py" historical --historical
python3 -IB "$d/measure.py" short --spin 300 --programs paslang
```

Each output directory has raw pairs of nanoseconds (last entry, elapsed)
and a `stats.csv` in microseconds. `last` measures from dispatch to the
latest body start. `whole` measures from dispatch to return. `net` subtracts
one nominal body length from `whole`, including any scheduling delays in
the result. Percentiles use sorted observations at zero-based index
`floor(n * p / 100)`. The first 50 rounds are omitted, followed by 2,000
measured rounds per case, or 300 at pauses of 8 and 30 ms. The historical
control retains all 300 rounds, including startup. Run programs serially.
The runner rotates their order between pauses.

With a 1,500 µs budget, pauses through 700 µs test the awake case.
At 8 and 30 ms, waiting workers should have parked. A scheduler can
interrupt a spin or run another task at any time. Check both the tail
and the median. Measure idle CPU separately after the spin budget expires.

## Repeating the warm team comparison (P859a)

Use the same executables, bodies and spin budget in both orders. In
the output directory created above, with the same environment, run

```sh
python3 -IB "$d/measure.py" forward --programs paslang rust go
python3 -IB "$d/measure.py" reverse --programs go rust paslang
```

The Ryzen table uses the first series, 100 µs bodies and a 200 µs
pause. Compare both `last_p50` and `net_p50` with the reverse series.
Inspect `last_p99` and `net_p99` separately. The median gives little
information about a worker that lost its processor for part of a call.

The Paslang loop reuses the same bounds and a body without captures.
Its team can keep the partition and the code address between calls.
A closure with local state publishes its environment for each call and
releases it at the join. A dynamic loop resets its chunk cursor even
when the bounds repeat. The 8 and 30 ms pauses include waking workers
that exhausted their spin budget.

## Publishing to active workers (P859b)

The same two series above measure the time until every worker has
entered the body. The caller counts the live helpers, sets the join
count and publishes the generation to two words 64 bytes apart. Each
helper watches one word according to its slot. Workers that park use
one queue and recheck the generation after each wake. A helper can
finish a short body and park again before the caller wakes the queue.

On the Ryzen 9 5950X, compare one, two, four and eight generation
words with the same spin budget. Two gave the lowest median last
entry in the 100 µs body, 200 µs pause test. The layout matters too.
The count of live routines used to share a cache line with the number
of processors read by spinning helpers. The compiler now reserves
128 bytes for the live count in the runtime's zero-filled section.
The benchmark programs and sampling procedure are unchanged.
