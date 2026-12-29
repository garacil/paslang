# Inlined reference selection

Each program runs 128 waves of four tasks. Each task allocates eight
candidates for each of 1,024 slots and retains the one with the largest
tag, preferring the later candidate on ties. It reads all four fields
of each winner in reverse slot order. All 4,194,304 candidates contribute
to the selection. The Python driver computes the expected result
independently and checks the exact output of every process.

Build in a fresh directory, then run on four idle physical cores.
The comparison used CPUs 11–14 on a Ryzen 9 5950X.

```sh
cd scripts/bench/gc/inline
out=$(mktemp -d)
gcc -std=c17 -Wall -Wextra -Werror -O2 -DPRIVATE_RSS -o "$out/launch" ../../stackgrow/launch.c
gcc -std=c17 -Wall -Wextra -Werror -O3 -march=native -pthread -o "$out/c-native" select.c
rustc -O -C target-cpu=native --edition 2021 -o "$out/rust-native" select.rs
GOAMD64=v3 go build -trimpath -o "$out/go-native" select.go
paslangc -cpu native -tune native -o "$out/paslang-native" "$PWD/select.paslang"
taskset -c 11-14 python3 -IB run.py "$out"
```

The timing includes process startup and joining every worker. Each
program occupies every position equally over all 24 orders and their
reverse. CPU includes the launcher. Peak RSS and page faults come from
the child's `wait4` record. The raw samples are in `$out/samples.csv`.

On Linux, glibc's `posix_spawn` shares the launcher's address space
until exec. The kernel retains the old high water mark in the child's
resource usage. In the first P904 experiment even an empty static C
program reported a median near 1.65 MiB. `-DPRIVATE_RSS` uses `fork`
and `execv` for all four programs. This creates a separate address
space before exec. Include the launch cost and report its page faults
as measured. To reproduce the earlier series, omit `-DPRIVATE_RSS`.
For the additional static C comparison, add `-static` to the command
that builds `select.c` and use the same launcher for all four binaries.

The first experiment used a dynamic array for the Paslang slots. To
repeat it, use a second output directory and replace the Paslang build
line with the following commands. Keep the three other programs unchanged.

```sh
sed -e 's/Slots: array\[0\.\.Batch - 1\] of PItem/Slots: array of PItem/' \
    -e '/^  for B :=/i\  SetLength(Slots, Batch);' select.paslang > "$out/dynamic.paslang"
paslangc -cpu native -tune native -o "$out/paslang-native" "$out/dynamic.paslang"
```

The Paslang sources use the same inlined selection. With P904 the
compiler proves that each slot and its selected record can stay in
the worker's frame in both builds. Every candidate still goes through
the selection. Only a winning record is copied into its slot. C and
Rust release discarded objects individually. Go allocates the pointer
table in the worker's frame and the records on the heap.

To check the fallback, build with `-inline 0` or run
`make -j$(nproc) ARM64=yes check-gc-stores` from the build directory.
The tests also cover an array shared through an alias, a retained
candidate, a partly initialized record and a reference sent through
a channel. The generated code for these heap arrays must keep the
write barrier even when the selector was inlined.

The P904 comparison uses the median of each program's 48 samples.
For each rival and metric, subtract its measurement from Paslang's
in the same round. Resample the 48 paired differences with replacement
10,000 times (NumPy default_rng with seed 903) and report the 2.5th
and 97.5th percentiles of the median. Lower is better for time, CPU,
peak RSS and minor faults. Report major faults separately.

## Tables sized at run time

P906 uses the four sources under `runtime/`. Each program takes a slot
count and a flag deciding whether to retain a winner. In the first case
the count is 1,024 and the flag is zero. In the second the count is
12,288 (96 KiB of pointers) and each task publishes the winner of
slot zero. After all 128 waves, the parent reads all four fields of
each of the 512 retained records and adds them to the total.

Run from this directory. Use the same binaries for both cases and
separate output directories for their raw samples.

```sh
out=$(mktemp -d)
gcc -std=c17 -Wall -Wextra -Werror -O2 -DPRIVATE_RSS -o "$out/launch" ../../stackgrow/launch.c
gcc -std=c17 -Wall -Wextra -Werror -O3 -march=native -pthread -o "$out/c-native" runtime/select.c
rustc -O -C target-cpu=native --edition 2021 -o "$out/rust-native" runtime/select.rs
GOAMD64=v3 go build -trimpath -o "$out/go-native" runtime/select.go
paslangc -cpu native -tune native -o "$out/paslang-native" "$PWD/runtime/select.paslang"
mkdir "$out/kept"
cp "$out/launch" "$out/"*-native "$out/kept/"
taskset -c 11-14 python3 -IB run.py "$out" 1024 0
taskset -c 11-14 python3 -IB run.py "$out/kept" 12288 1
```

The driver checks every result against an independent calculation
using the period of the tag. Expected totals are 1108298170368 and
158630601172224. Keep the 48 balanced rounds and paired intervals
described above for each case. Compare elapsed time, peak RSS and
minor faults separately and report CPU and major faults. Repeat the
fixed and constant-resize controls, including statically linked C.
