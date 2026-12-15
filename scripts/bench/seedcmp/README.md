# Compare two copies of a bootstrap seed

Run on a quiet GNU/Linux amd64 host with x86-64-v3. Set `sdk` to a
paslang SDK prefix. Choose a CPU available to your process. The two
files are the shipped archive and the same bytes from the generator
commit. With a source distribution, use a second copy of the archive
in place of the Git command.

```sh
set -eu
out="$PWD/build/seedcmp"
mkdir -p "$out/v3"
cp "$sdk/lib/paslang/"*.pi "$sdk/lib/paslang/v3/"*.o "$out/v3/"
git show 84b2858026660602e371e6a66cf747ec037c8f4a:bootstrap/seed-amd64.tar.xz > "$out/other.tar.xz"
(
    cd scripts/bench/seedcmp
    "$sdk/bin/paslangc" -Fu "$out/v3" -cpu v3 -o "$out/pas" seedcmp.paslang
    GOAMD64=v3 go build -trimpath -o "$out/go" seedcmp.go
    rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" seedcmp.rs
)
python3 -IB scripts/bench/helptext/compare.py "$out" --cpu 10 \
    --seeds bootstrap/seed-amd64.tar.xz "$out/other.tar.xz" > "$out/samples.csv"
```

Each process reads two 1,724,992-byte files in 64 KiB blocks, handling
short reads. It compares each pair and prints `equal` on success.
Exit 1 indicates different contents and exit 2 covers argument and
input errors. The driver checks the bytes, status and stderr, with
six warmups and 300 timed launches per language in balanced order.

On 15 December 2026 on an AMD Ryzen 7 4800H, warm filesystem, the
median times from launch to exit were 1,373 µs for paslang, 1,875 µs
for Rust and 2,451 µs for Go. This measures a byte comparison. The
historical builds, decompression and SHA-256 checks run separately.
