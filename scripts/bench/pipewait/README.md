# Waiting on 64 pipes

Each process runs two batches. Each batch creates 64 fresh pipes and
starts one reader per pipe. A buffered channel lets each reader announce
itself and go straight to its read. Once all 64 have announced themselves,
the main routine writes bytes 1 through 64 in order, one byte per pipe,
and closes the write ends. Each reader checks its byte and EOF. The clock
runs from setup through joining all readers and summing their bytes.
Both batches must sum to 2080. Output gives the checksum and both times
in nanoseconds.

The announcements indicate readiness to read. The separate
[SysUtils regression](../../../testdata/syspipes.paslang) checks actual
parking and thread handoff before and after a collection. It deliberately
runs the blocking reads first, leaving extra worker slots available when
the nonblocking reads begin. A slot can stay allocated after its thread
has returned from a syscall.

## Reproduce on GNU/Linux amd64

From the repository root with an installed SDK, an x86-64-v3 processor
and a free CPU (10 here), run the following commands while no suite is
running.

~~~sh
src=scripts/bench/pipewait
out=build/pipewait
mkdir -p "$out"
paslangc -cpu v3 -o "$out/pas" "$src/pipewait.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/pipewait.go"
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/pipewait.rs"
python3 "$src/compare.py" "$out" --cpu 10 --rounds 60 > "$out/samples.csv"
~~~

The driver pins each process to the same CPU, sets PASLANG_MAXPROCS
and GOMAXPROCS to one, discards a warmup and cycles through all six
orders. The [samples](samples.csv) contain one row per round.

## Results on 13 December 2026

Median milliseconds and middle 50% in parentheses across 60 processes
per language on a Ryzen 7 4800H, Linux 6.18.67. The toolchains were
paslangc 1.3.158, Go 1.27.4 and Rust 1.100.1 with LLVM 23.1.5.

| Batch | paslang | Go | Rust |
|---|---:|---:|---:|
| First | 62.771 (56.415–71.991) | 63.445 (53.679–70.587) | 69.491 (63.522–75.596) |
| Second | 1.493 (0.965–1.815) | 2.029 (1.223–2.616) | 6.634 (5.165–7.066) |

The first batch has substantial overlap. In separate system call traces,
two calls to `pipe2` in each first batch took tens of milliseconds as the
descriptor numbers reached 64 and 128. No such delay appeared in the
second batch. The table excludes traced runs.

The assembly and linked executables show paslang creating nonblocking
pipes with `pipe2` and dispatching readers through `rt_pas`. On `EAGAIN`,
`PasIoRead` waits through `PasIoRetry`. Go's `os.Pipe` sets nonblocking
mode and registers both ends with its poller. In the traced processes,
both languages saw 128 reads return `EAGAIN` across the two batches.
Paslang registered the read ends on demand. Rust used `std::io::pipe`
and one native thread per reader, with 128 thread creations in the trace.
The comparison covers these standard library choices on one CPU. It
measures the cost of the workload, including thread and descriptor setup.
