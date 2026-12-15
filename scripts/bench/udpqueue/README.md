# UDP loopback with an atomic receive count

Each process opens two IPv4 UDP sockets, prepares a fixed destination
and sends 8192 packets of 4096 bytes. Each send is followed by a read
into reusable storage. A 32-bit atomic increment returns the previous
count for the checksum. Expect `68169728 8192` and exit status zero.

On a quiet x86-64-v3 Linux machine with a paslang SDK at `$sdk`, run
the following from the source directory. Choose a logical CPU available
to the process.

```sh
set -eu
out="$PWD/build/udpqueue"
mkdir -p "$out/v3"
cp "$sdk/lib/paslang/"*.pi "$sdk/lib/paslang/v3/"*.o "$out/v3/"
src=scripts/bench/udpqueue/udpqueue
"$sdk/bin/paslangc" -Fu "$out/v3" -cpu v3+aes+pclmul -o "$out/pas" "$src.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src.go"
rustc -C target-cpu=x86-64-v3 -O -o "$out/rust" "$src.rs"
python3 -IB scripts/bench/udpqueue/measure.py "$out" 10 > "$out/samples.csv"
```

The driver rotates through all six orders with one scheduler processor
for Go and paslang. It checks every result and measures elapsed time
including startup, socket setup and exit. It makes six warmups followed
by 30 timed runs per language.

On 15 December 2026 on an AMD Ryzen 7 4800H, CPU 10, the medians were
41.35 ms for paslang, 42.75 ms for Go and 33.29 ms for Rust. Preparing
the address once and avoiding a clock read for immediate polling reduced
the paslang median from 50.50 ms. This comparison covers loopback and
the atomic count. An application that parses packets, queues messages
or encrypts replies incurs additional costs.
