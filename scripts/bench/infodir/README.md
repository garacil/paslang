# Extract the Info directory entry

Each process reads the complete distributed Info manual as bytes, locates
the two directory markers and writes the intervening bytes to a pipe.
The entry identifies the manual to GNU install-info. The measurement
covers launch through exit. It excludes the separate index update.

Run on an idle GNU/Linux amd64 machine with x86-64-v3 support. Set
`sdk` to an installed SDK prefix and choose a CPU allowed by your system.
The local unit directory pairs the SDK interfaces with the v3 objects.

```sh
set -eu
out="$PWD/build/infodir"
mkdir -p "$out/v3"
cp "$sdk/lib/paslang/"*.pi "$sdk/lib/paslang/v3/"*.o "$out/v3/"
(
    cd scripts/bench/infodir
    "$sdk/bin/paslangc" -Fu "$out/v3" -cpu v3 -o "$out/pas" entry.paslang
    GOAMD64=v3 go build -trimpath -o "$out/go" entry.go
    rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" entry.rs
)
python3 -IB scripts/bench/helptext/compare.py "$out" --cpu 10 \
    --info doc/paslang.info > "$out/samples.csv"
```

On 14 December 2026, the 974,549-byte manual yielded one 86-byte write
per invocation on an AMD Ryzen 7 4800H. With a warm filesystem, six
warmups and 300 timed launches per language in balanced order, the
medians were 1,507 µs in paslang, 2,205 µs in Rust and 2,443 µs in Go.
The driver checks stdout, stderr and exit status on every run. These
figures apply to this short command on this machine.
