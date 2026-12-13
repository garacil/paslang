# First socket wait

Each program times two successive Unix socketpair exchanges. For each
exchange, the clock starts before creating the socketpair and stops when the
client receives and verifies bytes 1 through 64. Both peers finish before the
second exchange starts. The programs print two durations in nanoseconds and
a checksum of 130. The timings include socket creation, dispatch and copying
the reply. Rust uses two native threads per exchange. Go uses goroutines and
converts each endpoint to a net.Conn. Paslang uses pasroutines.

On GNU/Linux amd64 with x86-64-v3 support, build with an installed SDK and run
the binaries separately on the same allowed CPU. Replace CPU 10 with an
available CPU on the machine.

```sh
paslangc -cpu v3 -o /tmp/first-pas first.paslang
GOAMD64=v3 go build -trimpath -o /tmp/first-go first.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o /tmp/first-rust first.rs
PASLANG_MAXPROCS=1 taskset -c 10 /tmp/first-pas
GOMAXPROCS=1 taskset -c 10 /tmp/first-go
taskset -c 10 /tmp/first-rust
```

The computation control uses the ordered integer-to-Double sweep with one
pass. A separate service run uses 64 socketpairs, each exchanging 2,000
messages. [Ordered sweep](../inttodouble/README.md) · [Service benchmarks](../gc/README.md)

## GNU/Linux measurements on 2026-12-09

The table gives medians on a Ryzen 7 4800H running Linux 6.18.67, with
x86-64-v3 code from paslangc 1.3.140 and 1.3.139, Go 1.27.4 and Rust
1.100.1 (LLVM 23.1.5). Each executable ran alone. After warmup, the driver
rotated and reversed their order across 120 processes for the short computation,
48 for the full computation, 80 per processor count for the two replies and
eight per processor count for the sustained echo service. Each reply time is
measured within the process. Computation and sustained echo times include
process entry and exit.

| Workload | Paslang after | Paslang before | Go | Rust |
|---|---:|---:|---:|---:|
| One-pass computation, process ms | 0.413 | 0.485 | 1.566 | 1.149 |
| Full computation, process ms | 24.628 | 24.658 | 26.301 | 25.101 |
| First reply, 1 processor, µs | 104.971 | 94.880 | 121.314 | 222.689 |
| Second reply, 1 processor, µs | 16.692 | 16.971 | 27.517 | 79.933 |
| First reply, 4 processors, µs | 136.993 | 132.209 | 122.502 | 172.787 |
| Second reply, 4 processors, µs | 35.550 | 45.886 | 50.704 | 87.826 |
| 128,000 echoes, 1 processor, ms | 874.201 | 850.734 | 944.544 | 1251.306 |
| 128,000 echoes, 4 processors, ms | 278.924 | 278.786 | 320.792 | 376.623 |

The short and full computations made zero epoll or eventfd calls in the
candidate, Go and Rust. The previous paslang runtime created two epolls and
one eventfd, registered the eventfd and secondary epoll, and checked the empty
poller. In the new socket workload, initialization followed the first socketpair
and occurred once across both exchanges. Go opened one epoll and one eventfd.
Rust used a blocking socket on each peer thread.

The linked assembly and disassembly show the paslang readiness check on the
first wait and publication after the second successful registration. The Go
netpoll initializer also rechecks readiness under a lock. Its single epoll set
serves persistent per-descriptor wait slots (P668). The first reply now includes
the initialization cost previously paid during process entry. At four processors
Go had the lower first-reply median and the middle halves overlapped.
