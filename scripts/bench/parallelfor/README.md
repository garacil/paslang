# Dispatch to 16 workers

One caller runs body zero and waits for 15 other bodies. A body records
its start, then spins for 20 or 100 microseconds. The caller also spins
during the pause between calls. Output and computing the latest entry
are outside the measured interval. Each program takes five integers
in order, the body length, pause and spin budget in microseconds, then
the warmup and measured round counts.

* Paslang uses a fixed partition with one iteration per slot.
* Manual uses the same source with a fresh `pas` per helper and a wait group.
* Condition uses the same Paslang body with persistent helpers, an atomic
  epoch, a mutex, a condition broadcast and a wait group, as in Go.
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

## Waking parked workers (P859)

Run both orders above, then run the controls separately with
`python3 -IB "$d/measure.py" controls --programs manual condition c`.
Compare both body lengths and both intervals. A lower last entry can
coexist with a slower join. The C program keeps the cores busy throughout
the pause. Exclude it when comparing teams that release their processors.

For the repeated 100 µs body and 200 µs pause, run the following in the
output directory. It schedules every ordering twice per series. It gives
24,000 measured calls per program per series. Keep the samples together
when computing tail percentiles. Averaging the p99 of each process gives
a different statistic.

```sh
python3 -IB - "$d" <<'PYTHON'
import itertools
from pathlib import Path
import random
import sys
sys.path.insert(0, sys.argv[1])
from measure import collect, summary

rng = random.Random(859)
names = ('paslang', 'go', 'rust')
runs = []
for _ in range(2):
    block = list(itertools.permutations(names))
    rng.shuffle(block)
    runs.extend(block)
for series in ('first', 'second'):
    for i, order in enumerate(runs):
        folder = Path(series, str(i))
        folder.mkdir(parents=True)
        for program in order:
            collect(folder, program, 100, 200, 1500, 50, 2000)
    for program in names:
        pairs = [tuple(map(int, line.split()))
                 for path in Path(series).glob('*/' + program + '-100-200.txt')
                 for line in path.read_text().splitlines()]
        last, total = zip(*pairs)
        print(series, program, summary(last), summary(t - 100000 for t in total))
    runs = [order[::-1] for order in reversed(runs)]
PYTHON
```

For the additional 30 ms check, use one block in the order produced
by `itertools.permutations(('paslang', 'go', 'rust'))`. For each of
the six orders make a separate directory and run
`collect(folder, program, 100, 30000, 1500, 50, 300)` for each program.
Pool the 1,800 raw pairs per program separately from the two main runs.

For separate diagnostics, collect process CPU time and thread migrations
during one run with the same warmup and sample counts. Read
`se.nr_migrations` from each thread's `/proc/PID/task/TID/sched` file
every 25 ms and sum the last values seen for each thread. This is a
lower bound because a thread can migrate between its last sample and
exit. Trace a shorter run for syscall counts, including startup, ten
warmup calls, 100 measured calls and shutdown. For example, run
`strace -f -qq -e trace=futex,futex_waitv,tgkill -o trace ./paslang 100 8000 1500 10 100`.
Count calls on entry, including calls that wake zero threads. Keep these
runs out of the latency series.

The runtime pairs parked helpers with idle scheduler threads under
the scheduler lock. One wake reaches the group. Each thread also
watches its private wake word for ordinary work and collector requests.
On Linux without `futex_waitv`, the scheduler uses the private wait
and readies helpers through its usual queues. The spin budget and
the single-CPU rule stay the same.
