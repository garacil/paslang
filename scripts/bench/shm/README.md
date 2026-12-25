# Linux shared memory between processes (P883)

Run on a quiet amd64 Linux machine with a v3 CPU, a writable
`/dev/shm` with at least 34 MiB free, Python 3.9 or later, pidfds and
`taskset`. From a configured source tree, build the compiler and workers
first. Keep tests and builds separate from the timed run.

```sh
make -j$(nproc) ARM64=yes all
src=scripts/bench/shm
out=$(mktemp -d)
bin/paslangc -Fu ./build -cpu native -tune native -o "$out/paslang-native" "$src/shm.paslang"
GOAMD64=v3 go build -o "$out/go-native" "$src/shm.go"
rustc -C opt-level=3 -C target-cpu=native -o "$out/rust-native" "$src/shm.rs"
python3 "$src/measure.py" "$out" --small --rounds 1 > "$out/check.csv"
order=8,9,10,11,12,13,14,15,0,1,2,3,4,5,6,7,24,25,26,27,28,29,30,31,16,17,18,19,20,21,22,23
python3 "$src/measure.py" "$out" --cpu-order "$order" --rounds 36 > "$out/series.csv"
python3 "$src/measure.py" --report "$out/series.csv" > "$out/medians.csv"
```

The timed command uses the CPU order of the Ryzen 9 5950X run.
Up to eight processes use physical cores sharing the second L3 cache.
The same order applies to every language and case. On another host
omit `--cpu-order "$order"` or supply the local CPU list. The small
run checks correctness only.

For functional checks only, compile with `-target arm64 -cpu base
-Fu ./build/a64`, name the worker `paslang-arm64-base` and use
`--small --only paslang --suffix arm64-base --runner build/qemu-aarch64
--rounds 1`. Repeat with `max`. The harness assumes little endian words.

## What one operation means

All workers map the same temporary file independently. No pointers
cross a process boundary. A parent outside the timing interval creates
the file, initializes the read pattern, checks results, waits for all
children and removes the file. The overall deadline is 60 seconds per
case and language. The five record sizes are 8, 64, 256, 4096 and 65536
bytes. One full round has 44 cases per language.

* One worker reads or writes a record in a 4 MiB mapping, excluding
  the control page. Each of 32 passes visits every record in order or
  in the same full-period permutation. The parent checks the read sum
  or every word of the final write pass. Payloads have a single owner.
  For writes of records of at least 256 bytes, paslang calls
  `MemPrefault` on the payload once after starting the timer. This
  asks Linux to populate writable page tables in one request. Go
  and Rust fault pages on demand. All three perform every store.
  The timed amd64 worker requires the request to succeed. The arm64
  functional worker uses demand paging if Linux user emulation
  rejects the advice with EINVAL or ENOSYS.
* Two workers exchange one record in place. The sender writes each
  word and releases a turn number. The receiver acquires the turn,
  sums the record and releases the acknowledgement on another cache
  line. The sender acquires the acknowledgement before reuse. The
  parent checks the sum. One operation is a complete round trip.
* Each snapshot writer owns 64 records. Each reader follows one
  writer. The configurations have one writer and one or 32 readers,
  or eight writers and 24 readers. A writer publishes an odd version,
  all payload words, then an even version. All words are atomic.
  Readers require the same nonzero even version on both sides of
  the sum, check the sum against that version and count retries.
  A read may see the same version twice. The parent checks every
  final record. Records need no read-modify-write to begin publishing
  because each has a single writer. A reader acquiring any word of
  a new payload also acquires the preceding odd version or a later
  version when it rechecks the sequence. One operation is one publication or accepted read.
* One or eight workers increment a shared word 4194304 times in total,
  by atomic addition or by a compare-and-swap loop. The parent checks
  both the final word and the sum of all previous values.

Paslang uses vector operations on exclusively owned data. Go and
Rust use their native slice loops and fills. Go uses sequentially
consistent atomics. Paslang and Rust acquire and release individual
payload words. Spin hints and retry delays are implementation choices.
Paslang checks contention in groups of four additions and backs off
after interference or failed compare-and-swap. The addition loop
staggers retries by process number. When a sequence counter shares a
line with a single payload word, the snapshot retry delay increases
with the number of readers per writer. Paslang still performs one
read-modify-write per successful increment. Snapshot retry delays can
change the number of repeated versions. This test measures consistent
reads, not delivery of every publication. The exchange requires every
publication to be acknowledged.

## Reading the CSV

Each worker is pinned to one logical CPU. The default order is
ascending. `--cpu-order` must list every allowed CPU exactly once.
On 32 CPUs the last two readers in the 33-process case share a CPU.
The workers rendezvous after mapping, then record monotonic times.
The elapsed interval spans the earliest start and the latest finish.
The CSV reports start skew separately. Each cycle of six rounds uses all six language orders. The full
run repeats this cycle six times for 4,752 measurements. Compare medians of unrounded nanoseconds per
operation within each configuration. GB/s counts useful payload
bytes once per operation, excluding protocol words and retries.

The exchange quantiles use nearest ranks on individual round trips
within each run. They exclude saving the sample. The elapsed interval
also includes loop overhead and storing samples. CPU seconds and page
faults cover the worker processes through exit. Memory sums the
individual Linux VmHWM readings after the work, so shared pages may
count multiple times. The numbers describe resident mappings and
runtime overhead together. They cannot establish unique physical
memory use. Busy polling here measures active peers. It does not
provide idle parking, peer recovery or a service timeout protocol.

## Inspecting the measured code

Use the linked executables from the same directory as the CSV.
On the Ryzen 9, Rust inlines the stream and exchange into its main
function. With this invocation of rustc, requesting a separate
assembly output can change code generation units and local ThinLTO.
Check the executable bytes before using a second build to explain a
timing difference.

```sh
for lang in paslang go rust; do
  objdump -drwC --no-show-raw-insn "$out/$lang-native" > "$out/$lang.asm"
done
mkdir -p "$out/rust-ir"
rustc -C opt-level=3 -C target-cpu=native -C save-temps --out-dir "$out/rust-ir" "$src/shm.rs"
cmp "$out/rust-native" "$out/rust-ir/shm"
```

Compare the compiler's `paslang-native.s` with the disassembly of
`Stream`, `Scatter`, `ReceiveLine`, `Receive`, `Exchange` and `AddLoop`.
For sequential writes of at least 256 bytes, `LinearWrite` fills
two cache lines per iteration with AVX2 and carries the pointer
across records. `LinearRead` requests lines one KiB ahead until
it reaches the last KiB and reduces its four accumulators after
all passes. Random reads of large records request one line per
128 bytes, 512 bytes ahead, stopping before the last 512 bytes.
For random writes of 256 bytes `Scatter` uses a fixed
stride. For larger random writes `ScatterLarge` computes the next
address once and requests its first two lines after the current
record. The exchange writer uses a direct atomic store for one
word, two vector stores for one cache line and a loop advancing
one cache line at a time for payloads up to 32 KiB. For larger
payloads the writer requests two cache lines 512 bytes ahead
and writes two per iteration. It finishes the last 512 bytes
without further hints. The receiver uses two independent
accumulators for a single line and four for larger records. It
finishes all loads before acknowledgement and reduces the lanes
after the last message. For payloads of at most one line a full
fence follows the acknowledgement before polling the next turn.
The sender issues three spin hints for a one-line record or four
for a four-line record before checking the acknowledgement. The
receiver pauses twice after acknowledging a single word and once
after a full line. For one word it requests the acknowledgement
line after acquiring the turn. For one line it requests the next
turn after the fence. Neither the hints nor the delays replace the
acquire.

For payloads larger than 256 bytes the receiver requests the next
four lines within the acquired record. For 256 bytes it hints that
it will write the acknowledgement line. The hint carries no ordering
guarantee. The release follows all payload loads.

For addition, XADD supplies the previous value. The single-worker
loop uses eight operations per iteration and two independent sums. The expression
`AtomicAdd(Data, 1) - 1` uses that value directly on amd64.
Atomic snapshots use individual word operations at every size.
