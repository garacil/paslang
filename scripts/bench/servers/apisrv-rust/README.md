# JSON API on loopback

Each process runs both ends. All clients connect to one TCP listener.
Each client sends three HTTP/1.1 requests in sequence on its own socket.
It checks the status and body for a text greeting, a JSON item fetched
by numeric ID and a JSON object posted with a name and ID. The server
increments the posted ID. At shutdown the driver checks the exact counts
of clients, requests, responses and failures. The 10,000-client burst
can fill the accept queue. The elapsed time includes any TCP retries.

The servers use Paslang's httpserver and json, Go's net/http with ServeMux
and encoding/json, and Rust's Axum with Hyper, Tokio and Serde. Go's client
uses http.ReadResponse. The Paslang and Rust clients parse just the status
line, headers and fixed-length body needed by this test.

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
src=$b/servers/apisrv-rust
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
        -o "$d/paslang-$profile" examples/apisrv.paslang
    (cd "$OLD" && bin/paslangc -Fu ./build -cpu "$profile" "${opts[@]}" \
        -o "$d/previous-$profile" examples/apisrv.paslang)
    GOAMD64=$golevel go build -o "$d/go-$profile" "$b/servers/apisrv.go"
    CARGO_TARGET_DIR="$d/cargo-$profile" RUSTFLAGS="-C target-cpu=$rustcpu" \
        cargo build --release --locked --manifest-path "$src/Cargo.toml"
    cp "$d/cargo-$profile/release/apisrv" "$d/rust-$profile"
done
ulimit -Sn 524288
export PASLANG_MAXPROCS=32 GOMAXPROCS=32 TOKIO_WORKER_THREADS=32
python3 -IB "$src/compare.py" "$d" "$d/series.csv"
```

The driver runs all 24 permutations of the four programs once per profile
and client count. Each program occupies each position six times. The
launcher records elapsed nanoseconds, peak resident KiB and page faults
for a fresh process. The last three columns are changes to Linux TCP
counters across the host. Other traffic can affect them. Use the medians
of each column independently. Keep the CSV, including slow runs.

## Separate server budget

Run `GOAMD64=v3 make -j$(nproc) bench-servers` separately. It checks all four
servers and writes `build/bench/servers.json`. Inspect the four `apisrv` rows.
This check alternates Go and Paslang, uses a separate traced process for
peak memory and uses the same Go executable with `GODEBUG=cpu.all=off`
for the base comparison. The time ratio is the median of paired ratios.
The memory ratio divides the two medians. Both limits are 0.99.
