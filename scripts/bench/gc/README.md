# Object replacement and collector pauses

The replacement workload holds 100,000 two-word objects. One routine replaces
objects in 1,000 slots, for 256 batches of 8,192 replacements. It reads both
fields before replacing an object and reads every remaining object at the end.
The timed batches exclude setup, the final checksum and process teardown.
Paslang and Go set the heap growth target to 50%. Rust owns each object in a
`Box` and releases the old object when the slot is overwritten.

The parked workload starts 100,000 routines waiting on a channel, then forces
one warm-up collection and seven measured full collections. Each sample
contains the total time the runtime reports the world stopped during that
cycle and the elapsed time of the collection call. Each program checks the
cycle counter and joins every routine before exit.

## Running on Linux amd64 with x86-64-v3 support

Run from the repository root with the Paslang SDK, Go, Rust and Python 3
installed. Choose one logical CPU from each of four different physical cores
using the socket and core columns of `lscpu -e=CPU,SOCKET,CORE`. The example
uses logical CPUs 0, 2, 4 and 6.

```sh
out=$(mktemp -d)
src=scripts/bench/gc
for name in nodes parked; do
    paslangc -cpu v3 -o "$out/$name-paslang" "$src/$name.paslang"
    GOAMD64=v3 go build -o "$out/$name-go" "$src/$name.go"
done
rustc -C opt-level=3 -C target-cpu=x86-64-v3 -o "$out/nodes-rust" "$src/nodes.rs"
taskset -c 0,2,4,6 python3 "$src/compare.py" "$out"
```

The runner checks affinity, all 256 batch timings, the checksum and the
collection samples. It reports medians from eight interleaved replacement
runs per binary after warm-up and 21 full cycles per collector across three
fresh processes.

## P698 measurements

On the shared amd64 host, the same workloads produced the following medians
on four physical cores. The experiment used the P698 generational collector
with three young cycles between full cycles for replacements, and a
concurrent full collection on every measured parked cycle.

| Implementation | 2,097,152 object replacements (ms) | Global pause per full cycle (ms) |
|---|---:|---:|
| Paslang at `caa1438` | 26.97 | 12.261 |
| P698 prototype | 61.18 | 0.245 |
| Go 1.27.4 | 52.99 | 0.058 |
| Rust 1.100 | 21.93 | N/A |

A separate P698 node run with 40,000 TLS sessions completed 43,200 deposits,
page requests and acknowledgements each. Deposit p99 reached 324.9 ms. The
27 collections accumulated 15.76 ms of global pauses. A focused test with
100,000 parked routines measured a median of 41.07 ms for a batch of 256
allocations that triggered a full collection, including 0.25 ms of global
pauses. Attributing node request latency to that delay requires a trace of
the node's writer. P698's acceptance target is a request p99 below 10 ms
with 100,000 TLS sessions.
