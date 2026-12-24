# Plain HTTP over loopback

The server and its clients run in one process. Each client connects
once, sends three successive HTTP/1.1 GET requests for `/hello` and
checks the status, length and body of each reply. A final connection
reads `/stats.json` and checks the connection, request and error
counts. The driver requires both output lines to match exactly.
Elapsed time covers startup, both endpoints and exit, including
TCP retries if the accept queue fills.

The Paslang example uses pasnet and a simple HTTP parser. Go uses
net/http. Rust runs the two measured routes on Axum, Hyper and Tokio.
The Rust and Paslang clients read fixed-length responses. Go uses
http.ReadResponse. This measures the complete loopback workload,
including the different HTTP stacks and client code.

All clients are launched without a concurrency limit. The number of
simultaneously open connections can differ across runtimes. This is
a burst test. It does not measure the cost of holding every socket
open behind a barrier.

## Reproduce the four-program series

Use Linux on a quiet machine. Build the previous revision
[c1f9735b8c9e](https://github.com/garacil/paslang/commit/c1f9735b8c9e99ea3c04570dc4955b7da3b76f51)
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
src=$b/servers/httpd-rust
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
        -o "$d/paslang-$profile" examples/httpd.paslang
    (cd "$OLD" && bin/paslangc -Fu ./build -cpu "$profile" "${opts[@]}" \
        -o "$d/previous-$profile" examples/httpd.paslang)
    GOAMD64=$golevel go build -o "$d/go-$profile" "$b/servers/httpd.go"
    CARGO_TARGET_DIR="$d/cargo-$profile" RUSTFLAGS="-C target-cpu=$rustcpu" \
        cargo build --release --locked --manifest-path "$src/Cargo.toml"
    cp "$d/cargo-$profile/release/httpd" "$d/rust-$profile"
done
ulimit -Sn 524288
export PASLANG_MAXPROCS=32 GOMAXPROCS=32 TOKIO_WORKER_THREADS=32
python3 -IB "$b/servers/apisrv-rust/compare.py" --server httpd "$d" "$d/series.csv"
```

The driver runs all 24 permutations of the four programs once per profile
and client count. Each program occupies each position six times. The
launcher records elapsed nanoseconds, peak resident KiB and page faults
for a fresh process. The last three columns are changes to Linux TCP
counters across the host. Other traffic can affect them. Use the medians
of each column independently. Keep the CSV, including slow runs.

## Separate server budget

Run `GOAMD64=v3 make -j$(nproc) bench-servers` separately. It checks all four
servers and writes `build/bench/servers.json`. Inspect the four `httpd` rows.
This check alternates Go and Paslang, uses a separate traced process for
peak memory and uses the same Go executable with `GODEBUG=cpu.all=off`
for the base comparison. The time ratio is the median of paired ratios.
The memory ratio divides the two medians. Both limits are 0.99.
