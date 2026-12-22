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

## Short system calls on the Ryzen 9 5950X (P830)

The [balanced comparison](../alignedio/README.md#short-system-calls-on-the-ryzen-9-5950x-p830)
on December 22, 2026 used one scheduler processor. The second CPU was
the SMT sibling of the first. Each pair of medians below comes
from the same programs with opposite orders. Each series has 96 rounds per
UDP case. Lower elapsed times are better.

| Workload | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| UDP, 1 CPU, ms | 34.005 / 34.098 | 42.979 / 43.043 | 34.635 / 34.711 |
| UDP, 2 CPUs, ms | 32.431 / 34.026 | 39.940 / 42.154 | 33.166 / 34.640 |

At the first-series medians Paslang processed 240,908 packets/s on
one CPU and 252,595 with its SMT sibling available. Both variants
used one scheduler processor. The two-CPU elapsed times varied
between series in all three languages.

The older Ryzen 7 numbers above remain specific to that machine.
On the Ryzen 9 the runtime already delayed starting the monitor until
the first spawn. The ordinary UDP client never started it. In separate
instrumented runs, changing the wake policy had no effect on the
number of wakes in this case. After a second routine had exited,
arming at the first observation instead of checking the generation
again produced 2,693 to 7,944 wakes on two logical CPUs in three
instrumented runs. With the generation check the count was zero
in each run. The runtime keeps that check.

We assembled two versions of each of the previous and intermediate
Paslang binaries, keeping all other symbol addresses fixed. Moving
the receive buffer forward by 64 bytes onto a 128-byte boundary cut
the median from 44.641 to 34.454 ms in the previous build and from
44.483 to 34.297 ms in the intermediate one (40 runs each).
Moving the sending buffer alone did not give this reduction. The measurement isolates the placement effect on
this host. Its hardware cause is unknown. A standalone fixed global array
of at least 4096 bytes now starts on a 128-byte boundary. This can add
up to 112 bytes of padding per array relative to 16-byte alignment.
Record fields retain their layout.

### Scheduler controls

The [control samples](p830-controls.csv) compare the December 22
builds before and after P830. Each UDP variant has 40 timed processes
per CPU mask, balanced over all four rotations and their reversals.
The [parked variant](controls/parked.paslang) keeps a second routine
on a channel during the same packet loop. The other control checks
100,000 calls to getpid against an initial call in
[Paslang](controls/pid.paslang), [Go](controls/pid.go) and
[Rust](controls/pid.rs), with 30 processes per mask and language.
User and kernel times and switch counts come from wait4. Columns
show medians except for the 95th percentile of wall time.

| Control | CPUs | Wall ms | p95 ms | User ms | Kernel ms | Voluntary | Involuntary |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| UDP before | 1 | 42.663 | 47.248 | 3.379 | 33.110 | 0 | 3 |
| UDP after | 1 | 32.323 | 35.525 | 3.918 | 22.215 | 0 | 3 |
| Parked before | 1 | 43.499 | 48.412 | 3.393 | 33.354 | 62 | 65 |
| Parked after | 1 | 33.275 | 36.383 | 3.583 | 23.087 | 61 | 64 |
| UDP before | 2 | 42.669 | 45.803 | 3.776 | 32.186 | 1 | 1 |
| UDP after | 2 | 32.377 | 35.447 | 3.173 | 22.941 | 1 | 1 |
| Parked before | 2 | 43.330 | 43.769 | 5.084 | 31.526 | 63 | 1 |
| Parked after | 2 | 33.248 | 36.615 | 3.198 | 23.737 | 62 | 0.5 |
| Paslang PID | 1 | 34.975 | 35.177 | 22.784 | 11.879 | 0 | 3 |
| Go PID | 1 | 35.427 | 35.727 | 22.866 | 11.960 | 65 | 65 |
| Rust PID | 1 | 35.293 | 35.458 | 22.467 | 12.408 | 0 | 3 |
| Paslang PID | 2 | 34.983 | 35.161 | 24.173 | 10.553 | 1 | 1 |
| Go PID | 2 | 35.389 | 35.582 | 22.604 | 12.607 | 66 | 2 |
| Rust PID | 2 | 35.201 | 35.373 | 21.483 | 13.480 | 1 | 1 |

On one CPU the separate 100,000-call getpid control took 34.975 ms
in Paslang, 35.427 ms in Go and 35.292 ms in Rust. A second routine
parked on a channel increased Paslang's UDP median from 32.323 to
33.275 ms in the control run. This comparison used a separate set
of processes from the three-language table.

In a [blocked pipe read](controls/pipe.paslang), Linux reported
zero extra CPU time for the process over a 250 ms sleeping interval
in all six runs per build and CPU mask. Each run checked the blocked
thread in /proc and then sent one byte, X. Separate allocation probes
reported no additional heap bytes or collection cycles in either UDP
loop or the two read loops. Traces counted exactly 8,192 sends and
8,192 receives in each language. The timings exclude probes and traces.
