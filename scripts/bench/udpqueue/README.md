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

## Results on AMD Ryzen 7 4800H

On 16 December 2026, logical CPU 10, GNU/Linux amd64, the median and
middle half of 30 runs were as follows. The driver includes startup,
socket setup, the packet loop and exit. It excludes parsing and TLS.

| Program | Median ms | 25th–75th percentile ms |
| --- | ---: | ---: |
| paslang (P830) | 34.507 | 34.412–34.754 |
| Go 1.27.4 | 42.424 | 41.901–42.885 |
| Rust 1.100.1 | 33.278 | 33.119–33.483 |

On 15 December, preparing the destination once and avoiding a clock
read on immediate polls reduced the paslang median from 50.498 to
41.352 ms (P804). The remaining cost included repeatedly waking the
scheduler monitor as the only foreground routine returned from short
system calls. The monitor now samples the same call twice before
arming that wakeup. A blocked call can still put the monitor to sleep.

A separate comparison alternated both paslang builds with controls
that kept a second routine parked on a channel. With one runnable
routine and no parked routine, voluntary context switches fell from
771 to 14 per process at the median on CPU 10. With the extra parked
routine, both builds recorded 62. These counts come from wait4.
Separate system call traces verified 8,192 sends and 8,192 receives
per program. Tracing affects scheduling, so the timings above use
untraced runs.
