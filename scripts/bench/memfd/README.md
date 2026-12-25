# Anonymous shared memory on Linux amd64

This measures the lifetime of a new memfd with two independent
read/write views in one process. It isolates the work of creating,
using and releasing a buffer. For the two-process correctness test
see [check_memfd.py](../../check_memfd.py). The [separate interprocess
benchmark](../shm/README.md) measures handoffs on established mappings.

From a configured tree on an idle Linux amd64 host with a v3 CPU,
compile the three workers. Use a single logical CPU for the run.
Choose an allowed CPU in place of 8 if necessary. Finish all builds
and tests before starting the timed command.

```sh
make -j$(nproc) ARM64=yes all
src=scripts/bench/memfd
out=$(mktemp -d)
bin/paslangc -Fu ./build -cpu native -tune native -o "$out/paslang-native" "$src/memfd.paslang"
GOAMD64=v3 go build -o "$out/go-native" "$src/memfd.go"
rustc -C opt-level=3 -C target-cpu=native -o "$out/rust-native" "$src/memfd.rs"
taskset -c 8 python3 -IB "$src/measure.py" "$out" --rounds 36 > "$out/series.csv"
python3 -IB "$src/measure.py" --report "$out/series.csv"
```

One cycle includes these steps in all three languages.

1. Create a close-on-exec memfd with executable file mode disabled.
   Set the length and seal it against growth, shrinkage and further seals.
2. Check type and exact length before each of two shared mappings.
   Request MAP_POPULATE for the first view only. Close the descriptor.
3. Fill the first view with the 64-bit cycle number, starting at one.
   Sum every word through the second view. Fill that view with the
   cycle number plus one and sum through the first.
4. Unmap the second view and then the first.

Paslang writes 128-byte blocks from the end towards the start so the
forward read begins at the most recently filled blocks. It uses four
vector accumulators. Rust uses slice fill and sum, which LLVM vectorizes.
Go uses slice loops. Only one view is accessed at a time. No data are
shared with a concurrent writer.

Each row covers 4096 cycles at 4 KiB, 1024 at 64 KiB or 64 at 1 MiB.
The timer covers the entire loop. Program startup, printing and checking
the output are outside the interval. The driver requires the sum over
both directions to equal `(bytes / 8) * cycles * (cycles + 2)`. It runs
one worker at a time with one scheduler processor and rotates through
all six language orders. The report gives median nanoseconds per cycle.
The CSV retains the total time, checksum and count for every run.
