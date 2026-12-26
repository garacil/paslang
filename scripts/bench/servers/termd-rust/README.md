# Terminal sessions over loopback

Both endpoints run in one process. Each session registers a guest
name under a mutex and uses a separate writer with a channel for 64
lines. Paslang hands the first line directly to the writer and allocates
the channel when another line arrives while the writer is busy. The
writer exits when its queue empties. A new line starts it again.
Go and Rust keep a writer waiting on each session's channel.
Each client reads the welcome line, sets a name, echoes its
ID, checks the response to an unknown command and quits. It verifies
all four replies. The server counts the quit before sending `bye`.
A greeting gets three seconds per connection, up to five attempts.
Elapsed time includes TCP retries and reconnects. All three programs
use the same commands, expected replies and counters. The Rust twin
uses Tokio and a mutex around a HashMap. No session broadcasts during
this test.

All clients are launched without a concurrency limit. The number of
simultaneously open connections can differ across runtimes. This is
a burst test. It does not measure the cost of holding every socket
open behind a barrier.

## Reproduce the four-program series

Use Linux on a quiet machine. Build the previous revision
[c7e63bc3cec5](https://github.com/garacil/paslang/commit/c7e63bc3cec5f053dd9c3a143878e11d3ac8737c)
in a separate tree first. Set `OLD` to that tree's absolute path. Build
this revision from its root. The following settings match a Ryzen 9 5950X
with 32 logical CPUs. Use an open-file limit permitted by the host and
large enough for both endpoints of all connections.

```bash
set -eu
: "${OLD:?set OLD to the previous source and build tree}"
make -j$(nproc) ARM64=yes all
d=$(mktemp -d)
b=$PWD/scripts/bench
src=$b/servers/termd-rust
cc -std=c17 -O2 -o "$d/launch" "$b/stackgrow/launch.c"
for profile in native base; do
    opts=()
    golevel=v1
    rustcpu=x86-64
    if [ "$profile" = native ]; then
        opts=(-tune native)
        golevel=v3
        rustcpu=native
    fi
    bin/paslangc -Fu ./build -cpu "$profile" "${opts[@]}" \
        -o "$d/paslang-$profile" examples/termd.paslang
    (cd "$OLD" && bin/paslangc -Fu ./build -cpu "$profile" "${opts[@]}" \
        -o "$d/previous-$profile" examples/termd.paslang)
    GOAMD64=$golevel go build -o "$d/go-$profile" "$b/servers/termd.go"
    CARGO_TARGET_DIR="$d/cargo-$profile" RUSTFLAGS="-C target-cpu=$rustcpu" \
        cargo build --release --locked --manifest-path "$src/Cargo.toml"
    cp "$d/cargo-$profile/release/termd" "$d/rust-$profile"
done
ulimit -Sn 524288
export PASLANG_MAXPROCS=32 GOMAXPROCS=32 TOKIO_WORKER_THREADS=32
python3 -IB "$b/servers/apisrv-rust/compare.py" --server termd "$d" "$d/series.csv"
```

The driver runs all 24 permutations of the four programs once per profile
and client count. Each program occupies each position six times. The
launcher records elapsed nanoseconds, peak resident KiB and page faults
for a fresh process. The last three columns are changes to Linux TCP
counters across the host. Other traffic can affect them. Use the medians
of each column independently. Keep the CSV, including slow runs.

## Separate server budget

Run `GOAMD64=v3 make -j$(nproc) bench-servers` separately. It checks all four
servers and writes `build/bench/servers.json`. Inspect the four `termd` rows.
This check alternates Go and Paslang, uses a separate traced process for
peak memory and uses the same Go executable with `GODEBUG=cpu.all=off`
for the base comparison. The time ratio is the median of paired ratios.
The memory ratio divides the two medians. Both limits are 0.99.

## Forty alternating rounds

With the same open-file limit and 32 CPUs, run the following command
after all builds finish. The driver uses the two standard loads for
each profile. It starts Go first in odd rounds and Paslang first in
even rounds. Each timed process has a separate memory run using
`peak.py`. The selection record contains four rows. Only the full
`bench-servers` target checks all sixteen.

```bash
PATH="$PWD/bin:$PATH" GOAMD64=v3 python3 -IB scripts/bench/rounds.py \
    --server termd -n 40 --json "$d/forty.json"
```
