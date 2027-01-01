# paslang

A **new Pascal** on a Go-shaped engine. Lightweight pasroutines share OS
threads, grow their stacks on demand and park while waiting for pollable
I/O. Blocking kernel calls release scheduler capacity so other pasroutines
can run. The self-hosted compiler emits native GNU/Linux executables for amd64
and arm64, with a garbage collector and direct system calls.

Programs link statically by default. To call a shared C library, write a
Pascal declaration such as
`function Len(p: PChar): SizeInt; cdecl; external 'libc.so.6' name 'strlen';`.
The compiler selects dynamic linking for that program. See
[Calling C libraries](docs/MANUAL.md#calling-c-libraries) for the ABI,
ownership rules and [a SQLite query](scripts/bench/external/query.paslang).

To [generate a binding](docs/MANUAL.md#generating-a-binding-with-pasbind)
from a C header, run `pasbind -unit myapi -lib libexample.so example.h`,
compile `myapi.paslang` with `paslangc -c` and write `uses myapi;` in the
client. The installer places `pasbind` beside `paslangc`. Put `clang` on
`PATH` when translating headers. Use `pasbind -h` for options.

[Download the latest release](https://github.com/garacil/paslang/releases/latest) ·
[Installation](https://github.com/garacil/paslang/wiki/Installation) ·
[Pascal dialects and Go](docs/VISION.md#paslang-gnu-pascal-free-pascal-and-go) ·
[Programmer's manual](docs/MANUAL.md) ·
[Plain text](doc/paslang.txt) ·
[Support and contributions](#support-and-contributions)

```paslang
program hello;

begin
  WriteLn('hello world');
end.
```

Source files use the `.paslang` extension.

Run `paslangc` or `paslangc -h` to see the compiler release, concise
usage summary and build example. Use `paslangc --help <topic>` for a
focused reference and `paslangc -v` for version, target and processor
metadata. Help is plain text. Errors go to standard error with a failing
exit status. For an invalid assignment such as `F(1) := 2`, the compiler
explains why the destination cannot be written and points to its line
and column.
[Compiler help](docs/HELP.md)

## What the language has

- **Routines and channels.** `pas f(x)` starts a routine; channels,
  `select`, `mutex`, `rwmutex`, `waitgroup`, `cond` and `once` are part
  of the language, with `lock ... do` and `once ... do`. A `future of T`
  holds a function result for `Await`. `TaskGroup.Wait` joins procedures
  and reports their first failure. A `select` may include `timeout(ms)`.
- **Collections.** Maps (`map[K] of V`), ordered trees (`tree[K] of V`,
  `tree of K`, with rank and ranges), heaps (`heap of T`) and `store`, a
  key-value store on disk.
- **Hash words.** `Sha256`, `Sha1`, `Sha512`, `Sha3_256`, `Md5`, the
  HMACs, `Crc32`, `Crc32c`, `XxHash3` and more, each on the processor's
  own instructions where it has them. [Hash a byte range](docs/MANUAL.md#hashing-a-byte-range)
  with `Crc32c(p, n)`, `XxHash3(p, n)` or `XxHash64(p, n)` directly in
  a read-only mapping or an I/O buffer.
- **[Streaming copies](docs/MANUAL.md#streaming-copies-and-vector-stores).**
  Use `MoveNT` for large, cold destinations and `Move` for buffers you
  reuse immediately. `VStoreNT` writes a 128-bit or 256-bit vector.
  `PrefetchNTA` hints that a read will have little reuse.
- **JSON.** `json` is a type of the language: a value inside a
  document that never changes, read strict as Go's `encoding/json/v2`
  by scans on the processor's vectors; records, classes and any value
  go to JSON and back through code the compiler writes for their type;
  documents are built and transformed (RFC 6902, RFC 7396); streams,
  NDJSON and RFC 7464 sequences, are read and written on parked
  routines; and a constant's text is checked when the program compiles.
- **Networking and mail.** TCP and UDP over IPv4 and IPv6, Unix-domain
  sockets and DNS. The libraries include an HTTP server with graceful
  shutdown, an HTTP client with a cookie jar, an HTTP/2 client that
  keeps one connection for the requests of many routines, TLS 1.2 and
  1.3 clients, SMTP submission, IMAP and MIME message handling.
  [`UdpRecvInto`](docs/MANUAL.md#sockets-with-pasnet) reads into a
  reusable buffer and reports the original datagram size, so a receiver
  can discard oversized packets before parsing them.
- **PostgreSQL.** [`paspostgres`](docs/MANUAL.md#postgresql-with-paspostgres)
  connects over TCP or a Unix socket without libpq. It supports verified
  TLS, SCRAM-SHA-256, parameterized queries, deadlines and cancellation.
  Each routine owns its connection. Unnamed statements and portals work
  with PgBouncer transaction pooling.
- **Shared memory.** [`passhm`](docs/MANUAL.md#shared-memory-with-passhm)
  creates anonymous buffers with a sealed size and maps named files
  under `/dev/shm`. Each process may close its descriptor and keep using
  its own view until it calls `SharedUnmap`. Use byte offsets
  and length-prefixed strings for existing binary formats. The unit
  also provides atomic operations on aligned 32-bit and 64-bit words.
  `ShmWords64` checks a range once before repeated access.
  A routine can wait for another process without keeping a thread.
  The [shared memory benchmark](scripts/bench/shm/README.md) checks
  snapshots, counters and round trips between independent processes.
- **Public-key cryptography.** `pasnist` supports P-256/P-384 ECDH,
  ECDSA verification and deterministic RFC 6979 signing. Fixed-width
  raw signature components support ES256/ES384, and private scalars
  can be generated from the kernel CSPRNG. Verified generator tables
  are compiled constants, so the first operation does not build them.
  `pasrsa` verifies and makes RSA signatures, PKCS #1 v1.5 and PSS,
  with keys read from PKCS #8 and PKCS #1.
- **SQLite and document formats.** `uses sqlite` opens SQLite databases
  from paslang, including rollback journals and WAL, with a `TSqlite`
  class and a low-level API under the `sqlite3_*` names. Libraries also
  cover XML, HTML tokenization, ZIP, XLSX and PDF.
  [SQLite guide](docs/SQLITE_GUIDE.md)
- **The processor chosen at compile time.** `-cpu` picks the
  instructions; a word with a kernel (SHA-1, SHA-256, SHA-512, the CRCs,
  XXH3, `Fma`, `PopCount`, the vectors) has a body for the processor's
  extensions and a plain one, and nothing is tested at run time. The
  compiler knows the machine it runs on and processors by name (`zen2`,
  `icelake`, `neoverse-v2`...), and `-tune` chooses between equal forms
  by the manufacturer's latency tables; `{$CPU}` and `{$TUNE}` in the
  code prevail over the command line.
- **Integer widths in the generated code.** `UInt32` arithmetic uses
  32-bit add, subtract, multiply and bitwise instructions on amd64 and
  arm64. The requested result type
  still decides whether an expression wraps or works in 64 bits;
  pointer reads keep the width of the value they point to.
- **Classes and exceptions with objects.** Every class descends from
  `TObject`. Implicit class values widen to ancestors; unrelated classes,
  implicit narrowing and object/scalar mismatches are compile errors.
  `raise` carries an object of any class, and an `except`
  part picks it by class with `on E: T do` handlers. The object belongs
  to the routine that raised it, and the collector takes it back.
  Runtime failures report the operation's source line, including inside
  an inlined expression; changing the inlining level preserves that line.
  Class methods and class references, `array of const`, default
  parameters on methods, sets of `Char` and of `Byte`, subranges of
  `Char` and of an enumeration, and helpers (`type helper for string`)
  are Object Pascal's.
- **Inline assembly** per machine, `Quad` (IEEE binary128), vectors, and
  a collector that reads compiled frames through the compiler's stack
  maps.
- **SysUtils.** Pascal-style exceptions, string utilities, conversions,
  correctly rounded real formatting, exact checked decimal `Currency`,
  date/time routines, bounded files,
  explicit-base directories, exact metadata and lexical paths, immutable
  environments, owned child processes/deadlines, secure temporary resources
  and XDG configuration paths, owned builders, strict UTF-8/UTF-16/ASCII
  encoding, checked byte helpers and secure random/time-prefixed UUIDs.
  The manual describes ownership, error handling and compatibility for each
  family. [SysUtils](docs/MANUAL.md#18-sysutils)
- **[Regular expressions](docs/MANUAL.md#regular-expressions).** Compile
  a UTF-8 pattern once in `RegExpr` and share it across pasroutines.
  Find numbered or named captures, replace matches with `$1` templates
  and split text. Search time is linear in input length for a fixed pattern.
- **A debugger inside the executable.** A program compiled with `-debug`
  carries its own debugger: `./prog --debug-mode` runs it into a console
  on its terminal, stopped before its first statement, with gdb's short
  commands (break, step, next, continue, print, backtrace, list), and
  Ctrl-C stops it; `./prog --debug-listen <socket>` waits for a console
  that `./prog --debug-attach <socket>` or `pasdbg` opens from another
  terminal. The [attached console](docs/MANUAL.md#the-console) reports
  the end of the program even if it exits before acknowledging a
  `continue`, `step` or `next` command. The Unix socket protocol exposes
  routines, frames, variables, breakpoints and stepping. Run
  `pasdbg --help` for usage or `pasdbg --version` for the release and
  license. Both work without a running program.
  Keep debug builds out of production. The protocol has no login and
  even the terminal console uses an abstract socket. On a shared host,
  use a [private socket directory](docs/MANUAL.md#the-debugger-inside-the-executable).

`examples/` has HTTP, DNS, FTP, NTP, WebSocket, chat, terminal and proxy
servers, each with a self-test of thousands of clients in one process.

## Benchmarks

### Ryzen 9 5950X results

On **23 December 2026**, Paslang had the lowest median in **96 of 96
comparisons** in each of two series on an AMD Ryzen 9 5950X.
We ran Paslang, Go 1.27.5 and Rust 1.100.1 on Linux 7.3.8.

The tables cover 92 timings and four peak memory readings. The original
118 rows covered 94 distinct measurements. We also included two cases
from the text, forwarding a global address and the vector loop at
depth 576. Each series used all six execution orders equally often.
The second reversed the sequence. **Bold** marks the lowest median
after pooling the measured rounds from both series. Lower is better.

In 7 comparisons the lowest two medians differed by at most 1% in
at least one series. In 6, Paslang's interquartile range overlapped
that of Go or Rust. Treat the two 4 KiB reads as practical ties with
Rust. In that run Rust had lower mean and p99 dispatch overhead, and Go
incurred fewer minor page faults in the stack tests. See the
[separate series, dispatch tails and page faults](https://github.com/garacil/paslang/wiki/Ryzen-9-reproduction#both-series),
the [new dispatch results](https://github.com/garacil/paslang/wiki/Parallel-dispatch) and the [previous 82 of 96 results](https://github.com/garacil/paslang/blob/64a3fa657b8f0bb066667dd985b0cb5b9f7aa5e1/README.md#benchmarks).

[Terminal session timings and peak memory](https://github.com/garacil/paslang/wiki/Terminal-sessions)

[N-body, Mandelbrot, spectral norm and FASTA with C, Rust and Go](#numeric-benchmarks-on-the-ryzen-9-5950x)

[Shared memory timings and round-trip latency](#shared-memory-on-the-ryzen-9-5950x)

[Plain HTTP timings and peak memory](https://github.com/garacil/paslang/wiki/Plain-HTTP)

[JSON API timings and peak memory](https://github.com/garacil/paslang/wiki/Json-API)

[Concurrent recursion timings](https://github.com/garacil/paslang/wiki/Concurrent-recursion)

[Cache replacement timings and peak memory](https://github.com/garacil/paslang/wiki/Cache-replacement)

[New stack timings, minor faults and peak memory](https://github.com/garacil/paslang/wiki/Stack-growth)

[Medians and quartiles](https://raw.githubusercontent.com/wiki/garacil/paslang/ryzen9.csv) · [Individual rounds](https://raw.githubusercontent.com/wiki/garacil/paslang/ryzen9-samples.csv) · [Method and source code](https://github.com/garacil/paslang/wiki/Ryzen-9-reproduction) · [Earlier tables](https://github.com/garacil/paslang/blob/5baaddd5501bc72dbcf49a1c85acbb682a953abc/README.md#benchmarks)

#### Services, concurrency and stacks

The 16-worker test uses 100 µs bodies, a 200 µs pause and a 1,500 µs
spin budget. The launch test starts a new Rust OS thread per task.
The million-task test uses Tokio on one thread. The channel test uses
two unbuffered channels and one Rust worker thread.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| 128,000 socket echoes, 4 CPUs, ms | **252.373** | 292.772 | 368.489 |
| 400,128 requests to 16 parked handlers, 4 CPUs, ms | **366.238** | 371.054 | 3,078.987 |
| 250,000 channel receives into record fields, ms | **7.699** | 19.191 | 10.519 |
| b4chan, one million round trips, ms | **83.215** | 303.128 | 14,132.120 |
| b3spawn, one million tasks, ms | **42.643** | 529.074 | 317.814 |
| Launch, compute and join, fresh Rust thread, ns/task | **302.235** | 419.604 | 38,463.667 |
| Last of 16 workers to start, µs | **0.4900** | 0.6150 | 1.100 |
| Dispatch through return minus one body, µs | **0.8925** | 61.199 | 1.252 |
| Four page readers, 1 CPU, scheduler limit 4, ms | **49.132** | 54.514 | 82.528 |
| Four page readers, 1 CPU, scheduler limit 1, ms | **41.620** | 48.084 | 82.519 |
| Four page readers, 4 CPUs, scheduler limit 4, ms | **24.459** | 37.337 | 26.610 |
| 20 descents to a million calls, 1 CPU, ms | **81.649** | 181.325 | 192.331 |
| 2,000 tasks × 20,000 calls, 1 CPU, ms | **164.085** | 1,737.003 | 816.094 |
| 20 descents to a million calls, 32 CPUs, ms | **84.030** | 180.540 | 192.883 |
| 2,000 tasks × 20,000 calls, 32 CPUs, ms | **27.896** | 119.199 | 150.448 |
| 8 million closures in 64 slots, ms | **33.628** | 199.250 | 97.176 |
| 32,768 short requests retained by closures, ms | **1.904** | 4.110 | 4.598 |

#### Service bursts on loopback

With at least 32 routines waiting for I/O, Paslang now makes one
extra search for work before the final checks for sleep. This limits
repeated calls to `epoll_wait` with a zero timeout.

Paslang led Go and Rust in **12 of 12** cases for each of elapsed
time, peak RSS and minor faults. These 1,152 processes are separate
from the 96 comparisons above. Each run counts all clients launched.
The number active at once depends on scheduling. The TCP comparisons
cover two Paslang builds, Go and Rust. The Unix socket test below
also includes C.

In a [separate test with every connection held open](https://github.com/garacil/paslang/wiki/Open-connections),
Paslang led both peers in resident memory and minor faults across
all six combinations of service and client count.

#### Terminal sessions on loopback

Each client checks a greeting, a name change, an echo, an unknown
command and a farewell. A separate writer handles each session.
Its channel can hold 64 lines. The server counts the quit before sending `bye`.

The Ryzen 9 5950X ran all 24 orders of the four builds on 26 December
2026. Each burst cell shows the median of 24 runs. Time and peak resident
memory include the clients and server in the same process.

| Profile | Sessions | Measure | Previous Paslang | Paslang | Go | Rust |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| native | 2,000 | Time (ms) | 34.02 | **33.50** | 114.28 | 102.33 |
| native | 2,000 | Peak (MiB) | **4.58** | 4.59 | 51.12 | 4.96 |
| native | 2,000 | Minor faults | **707.0** | 708.0 | 1,403.5 | 1,211.5 |
| native | 10,000 | Time (ms) | 163.81 | **163.37** | 4,162.21 | 4,161.11 |
| native | 10,000 | Peak (MiB) | **7.18** | 7.20 | 142.53 | 13.14 |
| native | 10,000 | Minor faults | **1,049.0** | 1,050.5 | 3,635.5 | 3,898.0 |
| base | 2,000 | Time (ms) | 33.75 | **33.10** | 116.72 | 99.67 |
| base | 2,000 | Peak (MiB) | **4.57** | 4.59 | 51.31 | 4.96 |
| base | 2,000 | Minor faults | **698.5** | 717.0 | 1,389.5 | 1,221.5 |
| base | 10,000 | Time (ms) | 164.27 | **161.64** | 3,178.21 | 4,146.38 |
| base | 10,000 | Peak (MiB) | **7.18** | 7.19 | 148.65 | 13.35 |
| base | 10,000 | Minor faults | **1,040.0** | 1,044.0 | 3,286.0 | 3,880.5 |

With native tuning and 10,000 sessions, the median peak was
7.20 MiB in Paslang and 13.14 MiB in Rust. The new build had a lower
median time than the previous build in all four cases.
The wiki lists differences for each load and profile.

The 10,000-client burst can fill the TCP accept queue. Elapsed times
include retries. The [open-connection diagnostic](https://github.com/garacil/paslang/wiki/Open-connections)
holds all sockets open after the first response.

[Reproduce the comparison](scripts/bench/servers/termd-rust/README.md) · [Raw samples and Go budget](https://github.com/garacil/paslang/wiki/Terminal-sessions)

**Terminal sessions held open after the greeting**

| Sessions | Measure | Previous Paslang | Paslang | Go | Rust |
| ---: | --- | ---: | ---: | ---: | ---: |
| 2,000 | RSS (MiB) | **10.01** | 11.86 | 66.13 | 12.97 |
| 2,000 | Minor faults | **743.0** | 748.0 | 1,742.0 | 2,543.0 |
| 10,000 | RSS (MiB) | 43.21 | **43.20** | 229.65 | 48.11 |
| 10,000 | Minor faults | 2,602.5 | **2,464.5** | 28,027.5 | 11,658.5 |

These are medians of four native runs with both endpoints still open.
We checked 4,001 or 20,001 sockets before reading resident memory and
minor faults. At 10,000 sessions, Paslang used less memory than Rust in 4 of 4 rounds.
Paslang used 42.13 to 44.34 MiB
and Rust used 47.75 to 48.15 MiB.
[All three services and raw data](https://github.com/garacil/paslang/wiki/Open-connections).

#### Plain HTTP on loopback

Each client checks three HTTP/1.1 greetings on one connection.
A final connection checks the JSON counts for requests, connections
and errors.

The Ryzen 9 5950X ran all 24 orders of the four builds on 26 December
2026. Each burst cell shows the median of 24 runs. Time and peak resident
memory include the clients and server in the same process.

| Profile | Clients | Measure | Previous Paslang | Paslang | Go | Rust |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| native | 2,000 | Time (ms) | **28.07** | 28.40 | 128.66 | 107.79 |
| native | 2,000 | Peak (MiB) | 4.61 | 4.61 | 58.53 | 7.54 |
| native | 2,000 | Minor faults | 859.5 | **859.0** | 1,643.5 | 2,307.0 |
| native | 10,000 | Time (ms) | **138.84** | 143.33 | 1,380.37 | 2,137.31 |
| native | 10,000 | Peak (MiB) | 7.14 | **7.09** | 162.00 | 24.11 |
| native | 10,000 | Minor faults | **1,052.5** | 1,054.5 | 3,538.5 | 6,676.0 |
| base | 2,000 | Time (ms) | **28.42** | 28.54 | 126.84 | 104.29 |
| base | 2,000 | Peak (MiB) | 4.67 | **4.65** | 57.27 | 7.63 |
| base | 2,000 | Minor faults | 861.0 | **860.0** | 1,599.5 | 2,337.0 |
| base | 10,000 | Time (ms) | 141.84 | **141.36** | 1,398.75 | 1,386.38 |
| base | 10,000 | Peak (MiB) | 7.17 | **7.12** | 164.02 | 24.22 |
| base | 10,000 | Minor faults | **1,053.0** | 1,053.5 | 3,475.5 | 6,705.0 |

With native tuning and 10,000 clients, the median peak was
7.09 MiB in Paslang and 24.11 MiB in Rust. The new build had a lower
median time than the previous build in one of the four cases.
The wiki lists differences for each load and profile.

The 10,000-client burst can fill the TCP accept queue. Elapsed times
include retries. The [open-connection diagnostic](https://github.com/garacil/paslang/wiki/Open-connections)
holds all sockets open after the first response.

[Reproduce the comparison](scripts/bench/servers/httpd-rust/README.md) · [Raw samples and Go budget](https://github.com/garacil/paslang/wiki/Plain-HTTP)

#### JSON API on loopback

Each client checks a greeting, fetches an item by ID and posts
a JSON item on one connection. It checks all three HTTP/1.1 status
lines and bodies, including the incremented ID.

The Ryzen 9 5950X ran all 24 orders of the four builds on 26 December
2026. Each burst cell shows the median of 24 runs. Time and peak resident
memory include the clients and server in the same process.

| Profile | Clients | Measure | Previous Paslang | Paslang | Go | Rust |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| native | 2,000 | Time (ms) | 38.58 | **38.28** | 131.82 | 108.55 |
| native | 2,000 | Peak (MiB) | **7.36** | 7.39 | 58.92 | 8.51 |
| native | 2,000 | Minor faults | **1,095.0** | 1,101.0 | 1,646.0 | 2,482.5 |
| native | 10,000 | Time (ms) | 185.67 | **184.16** | 1,388.87 | 2,150.62 |
| native | 10,000 | Peak (MiB) | 7.55 | **7.46** | 162.75 | 26.97 |
| native | 10,000 | Minor faults | 1,501.5 | **1,438.0** | 3,654.0 | 7,265.0 |
| base | 2,000 | Time (ms) | **38.24** | 38.28 | 136.02 | 109.69 |
| base | 2,000 | Peak (MiB) | **7.38** | 7.44 | 58.77 | 8.72 |
| base | 2,000 | Minor faults | **1,060.5** | 1,121.5 | 1,680.5 | 2,544.5 |
| base | 10,000 | Time (ms) | 187.08 | **186.51** | 1,369.17 | 1,387.03 |
| base | 10,000 | Peak (MiB) | **7.47** | 7.52 | 168.56 | 27.47 |
| base | 10,000 | Minor faults | **1,433.0** | 1,463.0 | 3,556.0 | 7,566.5 |

With native tuning and 10,000 clients, the median peak was
7.46 MiB in Paslang and 26.97 MiB in Rust. The new build had a lower
median time than the previous build in three of the four cases.
The wiki lists differences for each load and profile.

The 10,000-client burst can fill the TCP accept queue. Elapsed times
include retries. The [open-connection diagnostic](https://github.com/garacil/paslang/wiki/Open-connections)
holds all sockets open after the first response.

[Reproduce the comparison](scripts/bench/servers/apisrv-rust/README.md) · [Raw samples and Go budget](https://github.com/garacil/paslang/wiki/Json-API)

[A second comparison](https://github.com/garacil/paslang/wiki/Performance-grid#paired-native-runs) alternated the two Paslang builds
for 120 pairs per load. The first series and this repeat are reported separately.

#### Unix socket echo

On 27 December 2026 the Ryzen 9 5950X ran 64 client/server pairs.
Each client sent 2,000 messages of 64 bytes and waited for each reply.
In the second workload each process also kept a 5 MiB cache live.
All 768 processes returned the expected sum, 16,437,760 without
the cache and 16,600,960 with it.

Paslang took the least elapsed time and CPU time, used the least
peak memory and incurred the fewest minor faults in all 192 rounds.
All four programs had zero major faults. Each cell below gives the
median of 24 runs, one per launch order. The repeat reversed the entire
sequence for each workload.

| Series | Cores | Measure | Paslang | C (GCC) | Rust | Go |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| First | 1 | Elapsed (ms) | **1,018.77** | 1,547.18 | 1,535.48 | 1,078.45 |
| First | 1 | Peak RSS (MiB) | **1.65** | 3.14 | 3.49 | 10.44 |
| First | 1 | Minor faults | **328.50** | 382.00 | 422.00 | 451.00 |
| First | 4 | Elapsed (ms) | **247.19** | 372.55 | 370.19 | 290.29 |
| First | 4 | Peak RSS (MiB) | **1.65** | 2.64 | 3.24 | 12.19 |
| First | 4 | Minor faults | **343.50** | 398.00 | 425.50 | 520.50 |
| Reverse | 1 | Elapsed (ms) | **1,009.44** | 1,533.69 | 1,517.52 | 1,066.99 |
| Reverse | 1 | Peak RSS (MiB) | **1.65** | 2.90 | 3.58 | 10.43 |
| Reverse | 1 | Minor faults | **309.50** | 377.50 | 423.00 | 451.50 |
| Reverse | 4 | Elapsed (ms) | **247.35** | 371.18 | 368.19 | 290.77 |
| Reverse | 4 | Peak RSS (MiB) | **1.65** | 2.59 | 3.22 | 12.19 |
| Reverse | 4 | Minor faults | **343.50** | 398.00 | 425.00 | 548.50 |

#### Unix socket echo with a retained cache

| Series | Cores | Measure | Paslang | C (GCC) | Rust | Go |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| First | 1 | Elapsed (ms) | **1,023.18** | 1,554.08 | 1,535.82 | 1,070.98 |
| First | 1 | Peak RSS (MiB) | **7.17** | 8.24 | 8.65 | 18.46 |
| First | 1 | Minor faults | **333.00** | 657.00 | 686.00 | 486.50 |
| First | 4 | Elapsed (ms) | **251.42** | 372.26 | 370.12 | 290.70 |
| First | 4 | Peak RSS (MiB) | **6.68** | 7.69 | 8.31 | 18.30 |
| First | 4 | Minor faults | **339.00** | 657.00 | 683.00 | 523.00 |
| Reverse | 1 | Elapsed (ms) | **1,013.35** | 1,552.87 | 1,533.48 | 1,072.12 |
| Reverse | 1 | Peak RSS (MiB) | **7.17** | 8.25 | 8.62 | 16.48 |
| Reverse | 1 | Minor faults | **338.50** | 657.00 | 685.00 | 488.00 |
| Reverse | 4 | Elapsed (ms) | **253.37** | 373.48 | 369.77 | 289.31 |
| Reverse | 4 | Peak RSS (MiB) | **6.67** | 7.70 | 8.31 | 18.33 |
| Reverse | 4 | Minor faults | **338.00** | 656.00 | 684.50 | 524.00 |

On four cores, Paslang took 247–253 ms and Go took 289–291 ms.
In a separate four-core comparison with the previous release, median
peak RSS fell from 6.33 to 1.65 MiB without a cache and from 12.46
to 6.67 MiB with the cache. Minor faults fell from 2,273 to 346.5
and from 3,567 to 338.5. The paired 95% intervals for the change
in elapsed time included zero in both cases.
[Programs and commands](https://github.com/garacil/paslang/tree/main/scripts/bench/gc#unix-socket-echo-on-one-and-four-physical-cores-p892) ·
[CPU, paired differences and samples](https://github.com/garacil/paslang/wiki/Socket-pairs).

#### Mailbox with one writer

On 28 December 2026 a Ryzen 9 5950X ran 960 processes. Each served
4,800 logical sessions over 64 socket pairs, verified 268,288 replies
and checked 2,048 journal entries. CPUs 7–9 span two L3 caches
(192 rounds). CPUs 11–13 share one (48 rounds). The table shows
medians across processes. Pooled percentiles use every deposit.

| CPU IDs | Measure | Paslang | C (GCC) | Rust | Go |
| --- | --- | ---: | ---: | ---: | ---: |
| 7–9 | Elapsed (ms) | **771.79** | 1,111.27 | 1,100.76 | 982.27 |
| 7–9 | CPU per reply (µs) | **8.505** | 12.336 | 12.203 | 9.457 |
| 7–9 | Peak RSS (MiB) | **6.86** | 7.65 | 8.44 | 18.47 |
| 7–9 | Minor faults | **267.50** | 1,640.00 | 1,711.00 | 554.00 |
| 7–9 | Median deposit p99 (ms) | **0.408** | 3.974 | 3.901 | 0.597 |
| 7–9 | Median deposit p99.9 (ms) | **0.480** | 6.139 | 6.005 | 3.061 |
| 7–9 | Pooled deposit p99 (ms) | **0.413** | 4.035 | 3.964 | 1.296 |
| 7–9 | Pooled deposit p99.9 (ms) | **0.566** | 7.109 | 7.169 | 6.046 |
| 11–13 | Elapsed (ms) | **681.04** | 1,086.01 | 1,072.98 | 823.07 |
| 11–13 | CPU per reply (µs) | **7.487** | 12.071 | 11.923 | 8.496 |
| 11–13 | Peak RSS (MiB) | **6.80** | 7.65 | 8.47 | 18.39 |
| 11–13 | Minor faults | **267.00** | 1,639.00 | 1,713.00 | 554.00 |
| 11–13 | Median deposit p99 (ms) | **0.343** | 4.154 | 4.093 | 0.445 |
| 11–13 | Median deposit p99.9 (ms) | **0.400** | 6.092 | 6.156 | 1.851 |
| 11–13 | Pooled deposit p99 (ms) | **0.366** | 4.194 | 4.173 | 0.448 |
| 11–13 | Pooled deposit p99.9 (ms) | **0.498** | 7.118 | 7.506 | 2.400 |

Paslang finished first in 190 of 192 rounds across caches and all
48 rounds within one cache. The paired 95% intervals favoured
Paslang in all 48 comparisons above. No major page faults occurred.
No Paslang, C or Rust process exceeded 1.5 seconds in this test.
Go exceeded it 23 times.

In a separate test of 1,152 pairs across caches, 15 launches of P903
and 1 of P900 exceeded 1.5 seconds. Median minor faults fell
from 338 to 266. Median CPU time per process rose by 0.49%
at saturation. The slowest P900 launch took 2.205 seconds.

In a separate Paslang service with 4,800 connections, 640 signals
and 400 reads per second, P900 reduced mean minor faults per window
against P903 from 19,398 to 9,015 at 8 deposits/s and from 13,282
to 5,642 at 128 deposits/s. CPU per reply fell from 210.58 to
208.71 µs and from 243.32 to 240.98 µs respectively. All 4,631,040
replies passed across the three builds.

[Programs and commands](https://github.com/garacil/paslang/tree/main/scripts/bench/mailbox) ·
[Resource use, outliers and samples](https://github.com/garacil/paslang/wiki/Mailbox).

#### Regular expressions on log lines

On 28 December 2026 we ran four precompiled searches on the Ryzen 9
5950X. The table gives **median nanoseconds per line** over 24 rounds
on CPU 14. Each process searched 2,048 synthetic ASCII lines 1,024 times.
Each program printed its answers before timing. The driver checked
each answer and the total from the timed loop. Lower is better.

| Search | Paslang | C (PCRE2 JIT) | Rust | Go | Time saved vs fastest peer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Literal | **12.75** | 28.29 | 18.53 | 91.20 | 31.2% |
| Classes | **16.58** | 32.83 | 58.82 | 129.65 | 49.5% |
| Alternation | **23.67** | 65.31 | 28.65 | 2,247.17 | 17.4% |
| Month, day and time captures | **18.43** | 35.01 | 85.06 | 215.12 | 47.3% |

Median **minor page faults per process**, including startup, reading
the lines, compiling the pattern and checking the answers.

| Search | Paslang before P901 | Paslang | C (PCRE2 JIT) | Rust | Go |
| --- | ---: | ---: | ---: | ---: | ---: |
| Literal | 127 | **110** | 162 | 196 | 116 |
| Classes | 127 | **110** | 162 | 204.5 | 116 |
| Alternation | 123 | **109** | 163 | 204 | 117 |
| Captures | 127 | **112** | 164 | 372 | 936.5 |

The first numeric column comes from a separate run of the previous
Paslang release. The other four columns come from the same 384 runs
as the timings. All runs had zero major faults. Paslang also had the
lowest median whole-process time, CPU time and peak RSS in each case.
These are fixed-width patterns. Other expressions and inputs can
exercise different search algorithms.

[Programs and commands](https://github.com/garacil/paslang/tree/main/scripts/bench/regexpr) ·
[Patterns, resource use and samples](https://github.com/garacil/paslang/wiki/RegExpr).

#### Collector pauses

Each value is in **microseconds** on the same Ryzen 9. We summed the
global stops in each completed collection, then took each process's
mean and maximum. The table shows the median of each statistic over
24 fresh processes per program on 23 December 2026.

| CPUs | Workload | Paslang mean | Go mean | Paslang max | Go max |
| ---: | --- | ---: | ---: | ---: | ---: |
| 4 | Depth-18 trees | **7.71** | 19.18 | **28.47** | 69.79 |
| 4 | 256 MiB turnover | **15.62** | 24.48 | **25.36** | 36.56 |
| 32 | Depth-18 trees | **9.33** | 44.63 | **45.17** | 345.77 |
| 32 | 256 MiB turnover | **22.80** | 80.13 | **38.13** | 289.51 |

Paslang had shorter mean and maximum cycle pauses on both workloads.
Go completed the 256 MiB turnover sooner. Rust frees its trees through
ownership, so its comparison is in the elapsed-time and memory tables.
This series is separate from the 96 comparisons above.

[Workloads and budget](scripts/bench/gc/README.md#cycle-pauses) · [Timings, memory and raw samples](https://github.com/garacil/paslang/wiki/Collector-pauses)

#### Inlined reference selection

Each run selected winners from 4,194,304 records on four Ryzen 9 5950X
cores. P904 lets a worker keep its private table and winning records in
its own frame. With a dynamic array the median fell from 25.95 to 6.36 ms.
The compiler keeps the original heap stores and write barriers when it
cannot prove that the records stay private.

Medians from 29 December 2026 include startup and all four workers.
Only the Paslang source changes between dynamic and fixed slots.

| Slots | Metric | Paslang | C | Rust | Go |
| --- | --- | ---: | ---: | ---: | ---: |
| Dynamic | Elapsed (ms) | **6.36** | 18.29 | 23.37 | 34.37 |
| Dynamic | CPU (ms) | **18.34** | 52.39 | 68.82 | 87.13 |
| Dynamic | Peak RSS (KiB) | **520** | 1,676 | 2,224 | 10,158 |
| Dynamic | Minor faults | **113** | 159 | 182 | 3,321.5 |
| Fixed | Elapsed (ms) | **5.70** | 18.33 | 23.38 | 34.26 |
| Fixed | CPU (ms) | **18.43** | 52.43 | 68.54 | 86.67 |
| Fixed | Peak RSS (KiB) | **520** | 1,688 | 2,224 | 10,176 |
| Fixed | Minor faults | **112** | 159 | 181 | 3,418 |

A second pair of series used statically linked C. Dynamic selection
took 5.87 ms against 16.07 for C, 23.38 for Rust and 34.38 for Go.
Minor faults were 111, 117, 182 and 3,309 respectively. All 768 outputs
matched across the four series of 48 balanced rounds. Paslang had lower
medians for all four metrics in every series. The 520 KiB peak matches
the median for a minimal child under the same launcher, which limits
the precision of the memory comparison.

[Reproduce the comparison](scripts/bench/gc/inline) · [All series, samples and GC checks](https://github.com/garacil/paslang/wiki/Inline-stores)

#### Reference tables sized at run time

With P906, the compiler can process a private table one slot at a
time when updates are independent and an immediate reverse scan
reads every winner. If the last reference is used after the scan,
the compiler copies its record to the heap before publication.
An alias that exposes the table keeps the ordinary heap path.

Each case ran 48 balanced rounds on the same four cores. The second
case keeps a reference from each of the 512 tasks until all tasks
have joined. The pointer table alone would occupy 96 KiB per task.

| Slots | Metric | Paslang | C | Rust | Go |
| --- | --- | ---: | ---: | ---: | ---: |
| 1,024 | Elapsed (ms) | **6.47** | 18.31 | 23.20 | 37.83 |
| 1,024 | Peak RSS (KiB) | **520** | 1,944 | 2,292 | 10,208 |
| 1,024 | Minor faults | **86** | 159 | 174 | 3,128.5 |
| 12,288 | Elapsed (ms) | **55.15** | 134.84 | 161.37 | 647.73 |
| 12,288 | Peak RSS (KiB) | **520** | 3,992 | 4,596 | 22,838 |
| 12,288 | Minor faults | **104** | 784 | 799 | 93,750 |

[Programs and method](scripts/bench/gc/inline#tables-sized-at-run-time) · [Raw samples and paired intervals](https://github.com/garacil/paslang/wiki/Runtime-slots)

#### Concurrent allocation bursts

On 26 December 2026 each process allocated and read 4,194,304 records
in 128 waves of four tasks on four Ryzen 9 5950X cores. All programs
returned the same checksum. Each row summarizes 8,400 launches,
including process and task startup. P888 through P890 are earlier
Paslang builds.

| Program | Elapsed (ms) | CPU (ms) | Million records/s | GC p95 (µs) | GC p99 (µs) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Paslang P891 | 13.98 | **37.93** | 300.02 | **48.41** | **59.71** |
| P890 | **13.97** | 38.24 | **300.33** | 50.15 | 62.17 |
| P889 | 14.96 | 41.83 | 280.37 | 50.31 | 61.80 |
| P888 | 15.50 | 41.11 | 270.63 | 51.47 | 64.15 |
| C (GCC) | 32.58 | 107.32 | 128.72 | — | — |
| Go | 33.96 | 85.49 | 123.52 | 76.84 | 112.19 |
| Rust | 37.66 | 124.31 | 111.36 | — | — |

P891 finished ahead of C, Go and Rust in all 8,400 rounds. It used
9.32% less CPU time than P889 and finished 6.55% sooner. Compared with
P890 it used 0.83% less CPU. The 0.014 ms difference in elapsed time
was inconclusive. A worker now confirms its return before the collector
counts it as running. A second stop can reuse its saved stack if it
has yet to wake.

GC columns show the medians of the per-process percentiles. Each
collector sums the global stops per cycle. Every process recorded
fewer than 100 cycles, so its p99 equaled the longest cycle. C and
Rust have no tracing GC here.

The 99th percentile across process maxima was 272.98 µs for P891,
285.32 µs for P890 and 339.31 µs for Go. Six P891 processes exceeded
1 ms against two for Go. The worst pauses were 2.86 ms and 1.45 ms
respectively. This run balanced launch positions and immediate
predecessors, including all transitions between rounds. The wiki
also reports the first run with uneven transitions between rounds.
These runs are separate from the 96 comparisons.

[Run the programs](scripts/bench/gc/README.md#concurrent-allocation-bursts) · [Uncertainty, CPU time and controls](https://github.com/garacil/paslang/wiki/Allocation-bursts) · [All 58,800 samples](https://raw.githubusercontent.com/wiki/garacil/paslang/p891-bursts.csv)

#### Sixteen routines in deep recursion

On 23 December 2026 we measured how long all sixteen routines took
to reach the bottom of their stacks on the same Ryzen 9. Each time
is a median in milliseconds over 40 processes. Narrow and alternating
use 30,000 calls through one and two functions respectively. Wide uses
6,000 calls with 48 extra integers in every frame.

| CPUs | Recursion | Paslang | Go | Rust |
| ---: | --- | ---: | ---: | ---: |
| 1 | Narrow | **3.544** | 40.261 | 11.663 |
| 1 | Alternating | **3.332** | 39.885 | 11.453 |
| 1 | Wide | **8.823** | 15.263 | 20.204 |
| 16 | Narrow | **1.576** | 7.493 | 1.725 |
| 16 | Alternating | **1.516** | 7.207 | 1.870 |
| 16 | Wide | **2.495** | 8.954 | 2.674 |

Paslang had the lowest median time in all six descents. Rust used less
peak resident memory. On 16 CPUs Go finished the subsequent forced
collection sooner. These additional timings are separate from the
96 comparisons above.

[Programs and method](scripts/bench/gc/README.md#concurrent-recursion-on-ryzen-9-p752-23-december-2026) · [Both series, memory and controls](https://github.com/garacil/paslang/wiki/Concurrent-recursion)

#### Replacing a 48 MiB cache

On 23 December 2026 each program filled and dropped a cache twenty
times on four cores of the same Ryzen 9. Each row gives the median of
48 processes across two balanced series. Entries are written sparsely,
so peak resident memory can fall below the logical cache size.

| Other workers | Metric | Paslang | Go | Rust |
| ---: | --- | ---: | ---: | ---: |
| 0 | Time (ms) | **129.0** | 149.0 | 568.5 |
| 0 | Peak MiB | **45.7** | 97.6 | 50.2 |
| 4 | Time (ms) | **180.0** | 309.0 | 774.5 |
| 4 | Peak MiB | **45.5** | 99.2 | 50.4 |

Paslang had the lowest elapsed time and peak memory in both cases.
Go incurred fewer minor page faults. The three compilers could
optimize the temporary buffers freely. These additional measurements
are separate from the 96 comparisons above.

[Cache programs and method](scripts/bench/gc/README.md#replacing-a-cache-on-ryzen-9-p768-23-december-2026) · [Both series and collector checks](https://github.com/garacil/paslang/wiki/Cache-replacement)

#### Stack growth after the allocator change

On 23 December 2026 we repeated both recursive workloads on the same
Ryzen 9. Each number is the median of 48 processes across two balanced
series. The counts include startup and stack growth. Lower is better
in every row.

| Descents × depth | CPUs | Metric | Paslang | Go | Rust |
| --- | ---: | --- | ---: | ---: | ---: |
| 20 × 1,000,000 | 1 | ms | **73.621** | 181.730 | 185.193 |
| 20 × 1,000,000 | 1 | Minor faults | **70** | 159 | 7,898 |
| 20 × 1,000,000 | 1 | Peak KiB | **22,700** | 62,004 | 33,666 |
| 2,000 × 20,000 | 1 | ms | **94.550** | 1,734.681 | 810.438 |
| 2,000 × 20,000 | 1 | Minor faults | **78** | 130 | 316,392.5 |
| 2,000 × 20,000 | 1 | Peak KiB | **2,260** | 9,762 | 52,112 |
| 20 × 1,000,000 | 16 | ms | **75.908** | 175.636 | 197.186 |
| 20 × 1,000,000 | 16 | Minor faults | **78** | 174 | 7,898 |
| 20 × 1,000,000 | 16 | Peak KiB | **22,732** | 63,016 | 33,404 |
| 2,000 × 20,000 | 16 | ms | **19.818** | 124.529 | 168.282 |
| 2,000 × 20,000 | 16 | Minor faults | **136** | 215 | 316,363.5 |
| 2,000 × 20,000 | 16 | Peak KiB | **14,594** | 26,212 | 57,216 |
| 20 × 1,000,000 | 32 | ms | **77.002** | 177.933 | 194.752 |
| 20 × 1,000,000 | 32 | Minor faults | **87** | 185 | 7,898 |
| 20 × 1,000,000 | 32 | Peak KiB | **22,768** | 63,104 | 33,268 |
| 2,000 × 20,000 | 32 | ms | **20.304** | 120.287 | 151.123 |
| 2,000 × 20,000 | 32 | Minor faults | **180.5** | 276 | 316,373 |
| 2,000 × 20,000 | 32 | Peak KiB | **22,844** | 38,608 | 56,996 |

Peak memory for 2,000 descents rose from 1,792 to 2,260 KiB on one CPU.
It remained below Go and Rust at all three CPU counts.
See the [new stack measurements](https://github.com/garacil/paslang/wiki/Stack-growth) for the previous compiler,
the base build, both series and [individual samples](https://raw.githubusercontent.com/wiki/garacil/paslang/p545-stack.csv).
These runs are separate from the original 96 comparisons.

#### Parallel dispatch after the scheduler change

On 23 December 2026 we repeated the 16-worker test on the same Ryzen 9.
These measurements are separate from the original 96 comparisons.
Each body runs for 100 µs. The caller waits 200 µs between warm calls.
At 8 and 30 ms, helpers can park after 1,500 µs of active waiting.
All times are in µs. Lower is better.

| Pause | Interval | Statistic | Paslang | Go | Rust |
| ---: | --- | --- | ---: | ---: | ---: |
| 200 µs | Last start | p50 | **0.500** | 0.610 | 1.130 |
| 200 µs | Last start | mean | **0.592** | 2.281 | 1.203 |
| 200 µs | Last start | p99 | **1.021** | 1.940 | 1.890 |
| 200 µs | Return minus body | p50 | **0.913** | 61.143 | 1.272 |
| 200 µs | Return minus body | mean | **1.025** | 49.766 | 1.438 |
| 200 µs | Return minus body | p99 | **2.292** | 73.724 | 2.862 |
| 8 ms | Last start | p50 | **13.960** | 109.683 | 15.551 |
| 8 ms | Last start | mean | **14.984** | 113.577 | 17.330 |
| 8 ms | Last start | p99 | **27.521** | 148.843 | 40.681 |
| 8 ms | Return minus body | p50 | **14.292** | 178.916 | 15.773 |
| 8 ms | Return minus body | mean | **15.472** | 195.234 | 19.963 |
| 8 ms | Return minus body | p99 | **28.393** | 837.170 | 44.693 |
| 30 ms | Last start | p50 | **31.421** | 232.755 | 229.195 |
| 30 ms | Last start | mean | **90.832** | 264.158 | 148.117 |
| 30 ms | Last start | p99 | 717.966 | 578.383 | **388.178** |
| 30 ms | Return minus body | p50 | **31.983** | 313.159 | 236.118 |
| 30 ms | Return minus body | mean | **100.241** | 361.705 | 154.728 |
| 30 ms | Return minus body | p99 | 1530.966 | 1622.918 | **398.581** |
| 30 ms repeat | Last start | p99 | **371.138** | 569.790 | 392.466 |
| 30 ms repeat | Return minus body | p99 | **390.538** | 894.526 | 406.939 |

Each language ran 48,000 warm calls and 600 calls at each longer pause.
The slowest calls varied widely after 30 ms, so we repeated that case
with 1,800 more calls per language across all six program orders.
The last two rows show this separate check.

Across [all seven pauses and both body lengths](https://github.com/garacil/paslang/wiki/Parallel-dispatch),
Paslang had the lowest median and mean in all 28 comparisons and
the lowest p99 in 18. With a 20 µs body after 8 ms, the median return
overheads differed by just 0.040 µs between Paslang and Rust.
The winner changed with the order. Treat this as a practical tie.

#### Files, datagrams and calls to C

Each UDP test includes socket setup and exit. Both use a single
scheduler processor. The second allows the two logical CPUs on one
core. Positional reads time only the loop. Short and long file rows
measure time and peak resident memory (RSS) in separate runs.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Cached 4 KiB positional read, ns/read | **787.748** | 905.751 | 788.704 |
| Direct 4 KiB positional read, µs/read | **15.296** | 15.946 | 15.313 |
| 8,192 UDP datagrams of 4 KiB, 1 CPU, ms | **33.978** | 42.994 | 34.616 |
| 8,192 UDP datagrams of 4 KiB, 2 SMT siblings, ms | **33.967** | 42.172 | 34.673 |
| 256 in-memory SQLite queries, ms | **90.215** | 91.735 | 90.748 |
| Optional C call, compare 16 bytes, ns/call | **2.797** | 70.149 | 2.982 |
| 64 request lines read into record fields, ms | **0.4233** | 0.9770 | 0.7471 |
| One line over 1 MiB and 63 short lines, 64 record fields, ms | **1.403** | 1.570 | 1.517 |
| 32,768 short requests from a regular file, 64 fields per batch, ms | **1.908** | 3.582 | 3.230 |
| Short file, peak RSS, KiB | **1,692** | 5,732 | 2,284 |
| 4,096 long lines from a regular file, 64 fields per batch, ms | **7.340** | 30.276 | 15.950 |
| Long file, peak RSS, KiB | **1,692** | 8,308 | 3,816 |
| 4,096 long lines from a pipe, 64 fields per batch, ms | **8.950** | 34.141 | 18.660 |

#### JSON, HTTP and embedded text

The JSON writers rotate 12 values. Parsing builds a document and
counts its values. The HTTP programs parse the same six requests,
including fixed-length and chunked bodies. The two checksum rows
measure the loop and the complete process separately.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Write 200,000 flat JSON objects, ms | **54.973** | 265.048 | 86.456 |
| Write 200,000 nested JSON objects, ms | **73.601** | 279.311 | 85.050 |
| Write 200,000 flat JSON objects, KiB | **484** | 2,180 | 2,450 |
| Write 200,000 nested JSON objects, KiB | **484** | 2,188 | 2,440 |
| Parse seven JSON files and count values, 10 passes, ms | **247.718** | 504.798 | 325.743 |
| Parse 200,000 HTTP/1.1 requests with bodies, ms | **150.937** | 451.262 | 164.974 |
| Embedded text checksum, 125 KiB × 256, loop, ms | **13.389** | 39.206 | 38.831 |
| Embedded text checksum, 125 KiB × 256, whole process, ms | **13.766** | 40.118 | 39.518 |

#### Maps, trees and strings

The long-string tests make 4,096 copies unless they explicitly retain a
reference. A private ring keeps the last 64 copies for a second pass.
Other variants retain a character pointer or publish the array address.
THP means Linux transparent huge pages.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| b5map, integer keys, ms | **81.623** | 127.535 | 88.816 |
| b6smap, string keys, ms | **313.353** | 394.848 | 346.763 |
| b11tree, B+ tree with one million keys, ms | **238.802** | 319.580 | 306.364 |
| Append 20 million integers and sum them, ms | **31.472** | 163.364 | 35.594 |
| b8ptr, 32 MiB buffer and linked list, ms | **69.730** | 100.157 | 85.379 |
| b2str, string construction, ms | **57.335** | 102.805 | 124.661 |
| 4,096 fresh 69-byte strings, ms | **0.4539** | 1.053 | 0.7960 |
| 4,096 long strings retained by reference, ms | **0.5651** | 1.184 | 1.383 |
| 4,096 owned copies of long strings, 64 live, ms | **3.140** | 5.481 | 3.532 |
| 4,096 long copies into 64 reusable buffers, ms | **2.006** | 2.624 | 3.150 |
| 4,096 private string copies, last 64 retained, ms | **2.651** | 5.446 | 3.785 |
| 4,096 private string copies, all retained, host THP, ms | **7.045** | 9.740 | 30.492 |
| 4,096 private string copies, all retained, THP off, ms | **29.950** | 34.728 | 30.512 |
| 4,096 copies, last 64 and an older character pointer, ms | **2.635** | 5.578 | 3.872 |
| All 4,096 strings and one character pointer, ms | **7.062** | 9.806 | 30.854 |
| 4,096 string copies, published array pointer, last 64 retained, ms | **2.669** | 5.532 | 3.794 |
| 4,096 string copies, published array pointer, all retained, ms | **7.135** | 9.752 | 30.642 |

#### Retained strings across workers

Each test keeps 512 copies alive until every worker finishes.
The host allowed transparent huge pages. The off setting applies only
to the measured processes.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| 65,539 bytes, 4 workers, host THP, ms | **3.932** | 8.986 | 6.334 |
| 65,539 bytes, 4 workers, THP off, ms | **5.659** | 10.491 | 6.067 |
| 65,539 bytes, 1 worker, THP host, ms | **5.210** | 5.869 | 18.769 |
| 65,539 bytes, 1 worker, THP off, ms | **17.722** | 20.586 | 18.513 |
| 65,535 bytes, 4 workers, THP host, ms | **3.898** | 8.335 | 6.213 |
| 65,535 bytes, 4 workers, THP off, ms | **5.677** | 9.743 | 6.165 |
| 65,535 bytes, 1 worker, THP host, ms | **5.191** | 5.657 | 18.801 |
| 65,535 bytes, 1 worker, THP off, ms | **17.569** | 19.438 | 18.430 |

#### Memory copies and arrays

The streaming test uses 2 MiB blocks. The 64 KiB reuse test uses
ordinary copies. The integer tests process 65,536 arrays. Fill and
score time separate phases. The pointer tests include both and feed
each score into the next fill.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Copy 1 byte, ns/pass | **2.355** | 4.285 | 3.895 |
| Copy 128 bytes, ns/pass | **4.481** | 11.044 | 11.009 |
| Copy 256 bytes, ns/pass | **5.070** | 11.125 | 10.788 |
| 1,024 bytes, one buffer pair, ns/pass | **13.116** | 18.555 | 18.171 |
| 64 KiB, one buffer pair, ns/pass | **1,231.670** | 1,297.264 | 1,262.116 |
| 1 GiB through two reused 64 KiB buffers, ms | **20.163** | 20.879 | 20.589 |
| 1 GiB through two 128 MiB buffers, streaming, ms | **50.149** | 50.797 | 51.506 |
| Two 64 MiB rotations, ms | **14.761** | 22.077 | 16.373 |
| Two 192 MiB rotations, ms | **116.746** | 163.517 | 139.494 |
| Zeroed local array, ns/call | **305.435** | 342.879 | 314.601 |
| Pass a scratch array address, ns/call | **3.121** | 343.056 | 12.794 |
| Overwrite the entire local array, ns/call | **617.958** | 999.226 | 632.155 |
| Forward a global address, ns/call | **1.618** | 3.592 | 1.766 |
| Four integers per array, fill phase, ms | **0.1543** | 0.3170 | 0.1673 |
| 64 integers per array, fill phase, ms | **0.9385** | 5.642 | 2.398 |
| 64 integers per array, shift and XOR phase, ms | **0.6165** | 2.400 | 0.8973 |
| 64 integers per array, local pointer, ms | **2.164** | 9.566 | 3.951 |
| 64 integers per array, private global pointer, ms | **2.190** | 13.507 | 3.817 |

#### Startup, arguments and arithmetic

The argument tests scan an in-memory array one million times.
The vector loops perform the same number of fused multiply-adds.
The single-interval XOR measurements include the cost of the timer.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Process startup and one numeric pass, ms | **0.3805** | 0.9714 | 0.7226 |
| 33,554,432 integer conversions and additions, ms | **30.236** | 31.164 | 30.546 |
| Scan mixed arguments by index, ms | **11.153** | 22.380 | 13.552 |
| Scan grouped arguments by index, ms | **14.917** | 25.610 | 17.988 |
| Scan odd arguments by index, ms | **10.546** | 20.105 | 13.921 |
| b7narrow, narrow integers, ms | **200.528** | 358.290 | 240.336 |
| b1loop, arithmetic loop, ms | **887.413** | 889.848 | 887.838 |
| b10rot, 100 million xoshiro256 outputs, ms | **89.080** | 90.104 | 95.370 |
| b9hash, SHA-256 and CRC-32C over 1 MiB, ms | **51.437** | 53.833 | 51.791 |
| 4 × 16 FMA, depth 576, ms | **45.887** | 102.932 | 46.241 |
| 4 × 16 FMA, depth 2,304, ms | **45.258** | 101.716 | 45.983 |
| XOR through 2 billion, including timer, ms | **0.000640** | 592.872 | 74.133 |
| XOR through 2 billion, global counter, including timer, ms | **0.000630** | 1,185.305 | 74.150 |
| XOR over 20,000 varying intervals, ms | **0.0509** | 291.609 | 36.849 |
| 100,000 array sums, 205,551,227 integers, ms | **8.003** | 122.764 | 8.808 |

### Numeric benchmarks on the Ryzen 9 5950X

On 25 December 2026, Paslang had the lowest median in all four tests
in both series with **scalar source in every language**. The compiler
generated vector instructions for the original Paslang loops.
We used one calculation thread on CPU 14. The table gives elapsed
**milliseconds** over 24 runs per cell, including process startup and
output. We verified all four outputs byte for byte before timing.

| Workload and input | Paslang (scalar source) | Go | Rust | C (GCC) |
|---|---:|---:|---:|---:|
| N-body, 5,000,000 steps | **194.12** | 405.45 | 252.25 | 322.47 |
| Mandelbrot, 3,200 × 3,200 | **193.20** | 686.41 | 706.77 | 681.97 |
| Spectral norm, n = 2,200 | **172.55** | 263.16 | 258.93 | 258.78 |
| FASTA, n = 2,500,000 | **205.12** | 358.04 | 329.66 | 355.76 |

[Programs and runner](https://github.com/garacil/paslang/tree/main/scripts/bench/numeric) · [Both series and checks](https://github.com/garacil/paslang/wiki/Numeric-benchmarks) · [384 individual timings](https://raw.githubusercontent.com/wiki/garacil/paslang/numeric-final-ryzen9.csv)

**Earlier compiler with explicit SIMD**

The following comparison used the same inputs and a different Paslang
program on the [earlier compiler](https://github.com/garacil/paslang/commit/80561925bd8085c44c19cfe7c18e2571e9b86093).
It used hand-written AVX2 assembly for N-body and `V256` operations for
the other tests. The other three languages used scalar source.

| Workload and input | Paslang (explicit SIMD) | Go | Rust | C (GCC) |
|---|---:|---:|---:|---:|
| N-body, 5,000,000 steps | **168.44** | 406.98 | 253.70 | 328.08 |
| Mandelbrot, 3,200 × 3,200 | **256.16** | 692.70 | 717.98 | 689.21 |
| Spectral norm, n = 2,200 | **67.44** | 265.94 | 261.47 | 261.21 |
| FASTA, n = 2,500,000 | **132.60** | 359.64 | 331.42 | 359.39 |

[384 timings with explicit SIMD](https://raw.githubusercontent.com/wiki/garacil/paslang/numeric-ryzen9.csv) · [Earlier scalar control](https://github.com/garacil/paslang/wiki/Numeric-benchmarks#scalar-control)

Both comparisons are separate from the 96 results above.

### Shared memory on the Ryzen 9 5950X

On 24 December 2026 we ran 36 rounds in balanced language order on
a Ryzen 9 5950X with Linux 7.3.8, Go 1.27.5 and Rust 1.100.1.
Paslang had the lowest median time per operation in **44 of 44** cases.
Of the 15 round-trip latency percentiles, paslang won **11** outright
and tied for first in **4**.
These 4,752 measurements are separate from the earlier 96 comparisons.
Times are in nanoseconds. **Bold** marks the lowest unrounded median.

In a round trip, one process writes the record and the other sums it
and acknowledges it before the writer can reuse the space. The table
includes loop overhead and storing the timing sample. The individual
percentiles below exclude that overhead.

| Operation | Bytes | Processes | Paslang | Go | Rust |
|---|---:|---:|---:|---:|---:|
| Round trip | 8 | 2 | **129.06** | 222.87 | 142.97 |
| Round trip | 64 | 2 | **131.22** | 195.41 | 142.23 |
| Round trip | 256 | 2 | **167.21** | 236.88 | 182.72 |
| Round trip | 4096 | 2 | **344.00** | 1,063.12 | 372.80 |
| Round trip | 65536 | 2 | **3,196.79** | 9,139.18 | 3,271.81 |

<details>
<summary>All 44 median times per operation</summary>

For snapshots, W and R indicate the number of writers and readers.

| Operation | Bytes | Processes | Paslang | Go | Rust |
|---|---:|---:|---:|---:|---:|
| Sequential read | 8 | 1 | **0.310** | 2.110 | 2.287 |
| Sequential write | 8 | 1 | **0.388** | 2.187 | 2.507 |
| Random read | 8 | 1 | **2.024** | 3.866 | 3.244 |
| Random write | 8 | 1 | **1.583** | 2.515 | 2.562 |
| Round trip | 8 | 2 | **129.06** | 222.87 | 142.97 |
| Snapshot (1 W, 1 R) | 8 | 2 | **1.503** | 6.809 | 3.237 |
| Snapshot (1 W, 32 R) | 8 | 33 | **1.258** | 3.057 | 2.691 |
| Snapshot (8 W, 24 R) | 8 | 32 | **0.504** | 1.147 | 1.001 |
| Sequential read | 64 | 1 | **0.962** | 6.539 | 4.855 |
| Sequential write | 64 | 1 | **1.769** | 5.048 | 3.406 |
| Random read | 64 | 1 | **1.964** | 9.342 | 4.885 |
| Random write | 64 | 1 | **2.453** | 5.337 | 3.481 |
| Round trip | 64 | 2 | **131.22** | 195.41 | 142.23 |
| Snapshot (1 W, 1 R) | 64 | 2 | **2.952** | 45.029 | 6.135 |
| Snapshot (1 W, 32 R) | 64 | 33 | **0.582** | 24.830 | 6.164 |
| Snapshot (8 W, 24 R) | 64 | 32 | **0.384** | 4.330 | 2.166 |
| Sequential read | 256 | 1 | **3.801** | 22.650 | 6.107 |
| Sequential write | 256 | 1 | **5.633** | 15.474 | 6.920 |
| Random read | 256 | 1 | **6.183** | 29.196 | 7.202 |
| Random write | 256 | 1 | **6.890** | 15.533 | 8.233 |
| Round trip | 256 | 2 | **167.21** | 236.88 | 182.72 |
| Snapshot (1 W, 1 R) | 256 | 2 | **6.874** | 91.339 | 15.565 |
| Snapshot (1 W, 32 R) | 256 | 33 | **1.989** | 27.518 | 11.940 |
| Snapshot (8 W, 24 R) | 256 | 32 | **6.665** | 10.508 | 9.226 |
| Sequential read | 4096 | 1 | **61.12** | 330.13 | 63.21 |
| Sequential write | 4096 | 1 | **88.59** | 211.85 | 97.82 |
| Random read | 4096 | 1 | **66.36** | 335.16 | 75.41 |
| Random write | 4096 | 1 | **96.55** | 222.20 | 110.63 |
| Round trip | 4096 | 2 | **344.00** | 1,063.12 | 372.80 |
| Snapshot (1 W, 1 R) | 4096 | 2 | **126.09** | 1,194.69 | 131.27 |
| Snapshot (1 W, 32 R) | 4096 | 33 | **43.36** | 148.35 | 49.85 |
| Snapshot (8 W, 24 R) | 4096 | 32 | **99.14** | 116.88 | 104.75 |
| Sequential read | 65536 | 1 | **948.37** | 5,186.06 | 998.43 |
| Sequential write | 65536 | 1 | **1,419.30** | 3,272.47 | 1,582.61 |
| Random read | 65536 | 1 | **947.64** | 5,175.83 | 961.29 |
| Random write | 65536 | 1 | **1,410.48** | 3,283.02 | 1,604.53 |
| Round trip | 65536 | 2 | **3,196.79** | 9,139.18 | 3,271.81 |
| Snapshot (1 W, 1 R) | 65536 | 2 | **1,463.32** | 11,650.85 | 1,837.64 |
| Snapshot (1 W, 32 R) | 65536 | 33 | **583.94** | 1,590.84 | 626.43 |
| Snapshot (8 W, 24 R) | 65536 | 32 | **1,400.19** | 1,788.19 | 1,432.88 |
| Atomic addition | 8 | 1 | **2.241** | 2.333 | 2.261 |
| Atomic addition | 8 | 8 | **4.479** | 12.470 | 12.756 |
| Compare and swap | 8 | 1 | **2.681** | 2.740 | 2.719 |
| Compare and swap | 8 | 8 | **3.613** | 47.293 | 59.309 |

</details>

<details>
<summary>Round-trip latency at p50, p99 and p99.9</summary>

Each entry is the median of 36 within-run percentiles. The p99.9
for a 65,536-byte record uses 4,096 exchanges per run, so a few
interruptions can move it appreciably.

| Operation | Bytes | Processes | Paslang | Go | Rust |
|---|---:|---:|---:|---:|---:|
| p50 | 8 | 2 | **100.00** | 170.00 | **100.00** |
| p99 | 8 | 2 | **110.00** | 180.00 | 150.00 |
| p99.9 | 8 | 2 | **225.00** | 635.00 | 270.00 |
| p50 | 64 | 2 | **100.00** | 140.00 | **100.00** |
| p99 | 64 | 2 | **101.00** | 140.00 | 120.00 |
| p99.9 | 64 | 2 | **220.00** | 575.00 | 225.00 |
| p50 | 256 | 2 | **120.00** | 180.00 | 140.00 |
| p99 | 256 | 2 | **180.00** | **180.00** | 190.00 |
| p99.9 | 256 | 2 | **235.00** | 860.00 | **235.00** |
| p50 | 4096 | 2 | **310.00** | 980.00 | 330.00 |
| p99 | 4096 | 2 | **360.00** | 1,041.00 | 380.00 |
| p99.9 | 4096 | 2 | **390.00** | 7,305.50 | 510.00 |
| p50 | 65536 | 2 | **3,130.00** | 8,880.00 | 3,180.00 |
| p99 | 65536 | 2 | **3,320.00** | 14,875.00 | 3,515.00 |
| p99.9 | 65536 | 2 | **8,026.00** | 24,815.50 | 8,850.00 |

</details>

[All timings, latency percentiles and samples](https://github.com/garacil/paslang/wiki/Shared-memory) · [Reproduction](scripts/bench/shm/README.md)

#### Anonymous memory with two views

On 25 December 2026, the same Ryzen 9 ran 36 balanced rounds with Go
1.27.5 and Rust 1.100.1. Each cycle creates a fixed-size memfd, checks
and maps it twice, closes the descriptor, writes and sums the entire
buffer in each direction and unmaps both views. All three request
page population on the first view only. Both views belong to one
process. Times are **median microseconds per complete cycle**.

| Buffer | Paslang | Go | Rust |
|---|---:|---:|---:|
| 4 KiB | **24.41** | 26.17 | 26.61 |
| 64 KiB | **77.98** | 92.13 | 79.96 |
| 1 MiB | **919.19** | 1,079.65 | 922.82 |

Paslang led all three medians. At 1 MiB the margin over Rust was
0.39%, with a lower time in 30 of 36 rounds.

[Reproduce these cycles](scripts/bench/memfd/README.md) · [Round data](https://raw.githubusercontent.com/wiki/garacil/paslang/memfd-ryzen9.csv)

### Reproducing the benchmarks

The goal is to beat Go and Rust on equal workloads while preserving
correctness and safety. The benchmark harness checks complete output,
time and peak memory against strict budgets. The ordinary Go suite keeps
all 47 programs and 224 sections. Rust comparisons cover 12 programs and their 29 sections.
After reviewing the host's Go CPU level, run
`make -j$(nproc) bench BENCH_GO_NATIVE_LEVEL=v3` and
`make -j$(nproc) bench-rounds BENCH_GO_NATIVE_LEVEL=v3`, replacing `v3` with the
reviewed level for that host. Rust targets are `make -j$(nproc) bench-rust` and
`make -j$(nproc) bench-rust-rounds`; target, standard library and C provider are
recorded, and baseline timing requires linked-program ISA evidence.
Go baseline timing also requires the pinned toolchain, a fresh CPU probe
and a static linked program; other configurations fail before measurement.
See the [benchmark instructions](scripts/bench/README.md) for configuration
and the limits of each comparison. Normal `make check` tests the harness
without requiring Go or Rust.

The [reproduction guide for these tables](https://github.com/garacil/paslang/wiki/Ryzen-9-reproduction)
includes the launch order, CPU settings, source programs and the
mapping from previous rows. These native measurements are separate
from the harness checks for time, quartiles and memory across profiles.
[Earlier reports](https://github.com/garacil/paslang/wiki/Benchmarks) retain the original hardware,
versions and results.

## Support and contributions

Email Germán Luis Aracil Boned at [garacilb@gmail.com](mailto:garacilb@gmail.com)
for help, bug reports, manual corrections and patches. You can download
the sources and contribute by email without a GitHub account or JavaScript.

- **Report a bug.** Include `paslangc -v`, the host and target, a minimal
  program, the command you ran, the result you expected and the output
  you got. For a manual error, give the section and suggested wording.
- **Send a patch.** Start from the checkout below. After committing one
  focused change locally, run `git format-patch -1 --stdout > change.patch`.
  Review the file and attach it to a plain text email. Describe the change,
  include a regression test when applicable and list the checks you ran.
  Identify any borrowed material, its source and license. Preserve its
  notices and confirm that you have permission to contribute the change.
- **Report a sensitive issue.** Contact the maintainer directly with a
  brief summary to arrange a private exchange. Leave credentials, personal
  data and confidential files out of the initial message and public reports.

The [security guide](docs/MANUAL.md#security) covers installation
permissions, TLS defaults, cryptographic units, temporary files and
the lifetime of keys and diagnostics. Read it offline with
`info paslang -n Security`.

The maintainer reviews reports and patches, coordinates fixes with
contributors and other projects, and maintains tests, manuals and releases.
Send suspected license violations to the same address with the relevant
version and distribution details. The maintainer follows up with the
rights holders.

## Building

**Upgrade notice for P903.** Rebuild all units and relink applications
after upgrading. An earlier compiler could omit a write barrier when
inlining a function that returned a pointer. A young collection could
then reclaim a live object. The corrected compiler detects older object
files and selects full collections for mixed builds.
[Details and verification](https://github.com/garacil/paslang/wiki/Inline-stores)

Obtain the current development sources with Git and record the revision
when reporting a problem.

```sh
git clone --depth 1 https://github.com/garacil/paslang.git
cd paslang
git rev-parse HEAD
```

Alternatively, download the [source archive of main](https://codeload.github.com/garacil/paslang/tar.gz/refs/heads/main)
and unpack it in a fresh directory. Both routes follow development.
For versioned binary packages see [releases](https://github.com/garacil/paslang/releases).

```sh
curl -fL https://codeload.github.com/garacil/paslang/tar.gz/refs/heads/main -o paslang-main.tar.gz
tar -xzf paslang-main.tar.gz
cd paslang-main
```

To create a versioned source archive, run `make dist` in the source
or configured build directory. The archive unpacks into one directory,
`paslang-<version>`. See [INSTALL](INSTALL) for the prerequisites,
`make distcheck` and the procedure for updating the source manifest.
The source archive builds without Git. The existing binary packaging
targets have their own output directory under `build/pkg/`.

paslang runs on GNU/Linux, kernel 6.13 or newer, on amd64 or arm64.
Build with GNU Make, GNU binutils (`/usr/bin/as` and `/usr/bin/ld`)
and GNU gettext (`msgfmt` for the message catalogs, `msgcmp` for checks).
`make` starts with a compatible paslangc in the configured `bindir` or
`bin/`. The Makefile's `BOOT_MIN` currently requires 1.1.156 or later.
On a fresh machine, Python 3 unpacks the assembly seed for that
architecture from `bootstrap/`. GNU `as` and `ld` turn it into a
bootstrap compiler. That compiler builds the current sources, then the
result rebuilds itself.

### Offline installation test

From a fresh extraction, run `make check-offline` as an ordinary user.
To disconnect just this test on a host with unprivileged user namespaces,
use `unshare -cn make check-offline`. See [INSTALL](INSTALL) for the
tools and log instructions. The test builds the compiler from the host
seed, then uses that compiler to rebuild itself. It installs into a
temporary prefix, runs `make installcheck` and compares the installed
files byte for byte. It compiles [two waiting routines](examples/pasroutines/cond.paslang)
and [typed channels](testdata/chanany.paslang) with the installed compiler
and verifies the output on one scheduler processor. The test needs no
existing paslang, Git, Go, QEMU, TeX or network access.

### Building and installing locally

Run `make check-seeds` to verify both archives, their manifests and
link commands. With a full local Git history, `make reproduce-seeds`
regenerates both archives twice without an installed compiler. On amd64
`make check-bootstrap` also runs two compiler stages on amd64 and under
arm64 emulation. See [Reproducing the first paslang compiler](bootstrap/README.md)
for the source revisions, tool requirements and remaining trust assumptions.

`./configure` selects the host's units. On amd64,
`./configure --enable-arm64` adds the arm64 units for
`paslangc -target arm64`. Cross-compilation needs
`aarch64-linux-gnu-as` and `aarch64-linux-gnu-ld` in `/usr/bin`
(`binutils-aarch64-linux-gnu` on Debian, `aarch64-linux-gnu-binutils` on
Arch).

```sh
./configure
make all
sudo make -o all install
make installcheck
```

`make all` builds `bin/paslangc`, `bin/pasdbg`, `bin/pasbind`, the selected units and
the message catalogs. Try `LC_ALL=es LANGUAGE=es paslangc -h` after
installation, or `LC_ALL=C paslangc -h` for English. All three tools read
GNU gettext catalogs directly. See the [translator guide](po/README.md)
for locale selection, custom installations and `make check-po`.

`./configure --version` identifies the source release before you build.
The first line of `bin/paslangc --version`, `bin/pasdbg --version` and
`bin/pasbind --version`
ends with the same release number.
After that build, `-o all` lets the install step reuse its outputs.
The default prefix is `/usr/local`. Use `./configure --prefix=...`
to choose another prefix. A prefix you can write to needs no `sudo`.

To build from read-only sources, start at the source root and use a
separate, empty directory. This example installs under your home directory.

```sh
src=$PWD
mkdir ../paslang-obj
cd ../paslang-obj
"$src/configure" --prefix="$HOME/.local"
make all
make install
make installcheck
```

`configure` finds the sources beside the script or accepts `--srcdir=DIR`.
It links the inputs into the build directory. Each build has its own
`bin/`, `build/` and configuration. Run `./config.status` to repeat the
configuration. Use `make uninstall` to remove the installed files and
`make distclean` to remove build products, configuration and input links.
See [Getting started](docs/MANUAL.md#1-getting-started) for staging
and directory overrides.

### Full two-target checks

Run the full suite on amd64. It runs amd64 programs natively and arm64
programs under QEMU user-mode emulation. Add the cross binutils above,
Python 3.11 or later, Git, GNU Info (`info`), `gdb`, `cc`, `clang` and Go for the
test helpers and oracles. The suite uses `Xvfb` for X11 tests when available.
QEMU's build also uses `tar`, `xz`, `patch`, `meson`, `ninja` and GLib
development headers.

Independent SQL corpus tests run in parallel by default. Use
`make -j$(nproc) SQLAPI_JOBS=1 check` to run the corpus serially.
Groups that share a database always run in order.

The external-call tests also require glibc development files and
`libsqlite3.so.0` on amd64, plus `aarch64-linux-gnu-gcc` with target
glibc. The default arm64 sysroot is `/usr/aarch64-linux-gnu`. Set
`PASLANG_ARM64_SYSROOT` for QEMU if yours differs. Supply the arm64
library as `lib/libsqlite3.so.0` in that sysroot, or unpack the SQLite
3.54.1 amalgamation under `docs/ref/sqlite/amalg/sqlite-amalgamation-3540100/`.
The test builds its own temporary copy from that source when needed.

The [QEMU build script](scripts/build_qemu.py) downloads the pinned
source archive on first use. To supply it in advance, place
[QEMU 11.1.1](https://download.qemu.org/qemu-11.1.1.tar.xz) at
`docs/ref/qemu/qemu-11.1.1.tar.xz` in the source tree or
`build/qemu-11.1.1.tar.xz` in the build tree. The script checks SHA-256
`079ffbff8a7111bbc89022107cbabf3bbfd614d5fc9d7cc675991196aca12482`
and applies the [project patches](scripts/qemu/) before building the runner.
The full suite also uses local sockets and loopback networking.

The power-of-ten oracle needs Go's source Git checkout at `golang/`.
The hash-template check also reads three pinned Go ARM assembly sources.
Fetch and verify these test references before starting the full checks:

```sh
git init golang
git -C golang fetch --depth 1 https://go.googlesource.com/go f043823a99a4118989a34afec015d23b5d54d01e
git -C golang checkout --detach FETCH_HEAD
python3 scripts/pow10gen.py --check
for ref_hash in sha1 sha256 sha512; do
  mkdir -p "docs/ref/go1.23/crypto/$ref_hash"
  curl --fail --location \
    "https://raw.githubusercontent.com/golang/go/go1.23.0/src/crypto/$ref_hash/${ref_hash}block_arm64.s" \
    --output "docs/ref/go1.23/crypto/$ref_hash/${ref_hash}block_arm64.s"
done
sha256sum -c <<'SHA256'
4d91b79721d14d956c8a9b0fe0b343d8edde2ff955f00b38dd91d4df46d95010  docs/ref/go1.23/crypto/sha1/sha1block_arm64.s
93fbac4fdcd22cf318637337aca6b139da43b4037b10ae6c81d8f7946abb63b1  docs/ref/go1.23/crypto/sha256/sha256block_arm64.s
9d9198a1ca957bc8dea48655d0711d6f829e9c21cc0082c153d8b45a5842f6e3  docs/ref/go1.23/crypto/sha512/sha512block_arm64.s
SHA256
python3 -I scripts/hashgen.py --check
./configure --enable-arm64
make all
make check
```

An isolated maintainer checkout can link `golang/` and `docs/ref/` to
existing verified reference trees. Preserve any existing QEMU archive
before replacing a partial reference directory. These files are test
inputs; building and installing the compiler does not require them.

`make check` runs the golden programs, manual examples, server self-tests,
compiler self-reproduction and arm64 checks under QEMU. The check targets
preserve the prepared SDK's base objects and optimized CPU-level variants;
they verify their contents and variant freshness before returning.
The HTTP shutdown and socket activation tests remove their temporary
socket directories even when a server fails to start. A socket left by a
server that should have removed it still fails the test.
The [remembered-page test](testdata/gccardwork.paslang) checks that four
workers can share the scan even when they take turns on one CPU.

`make installcheck` checks for missing or empty optimized objects at
every installed CPU level. It also compiles a base-target client outside the source
tree and checks long environment-variable names through the installed SDK.
It clears inherited `PASLANG_LIB` overrides and verifies the linked unit
paths. Release checks apply the same test to every packaged SDK.
The environment check removes its temporary directory on success. On
failure it prints the directory containing the diagnostic files. To keep
the files from a successful run, pass `--json PATH` to
[`check_environment_names.py`](scripts/check_environment_names.py).
The named report includes the location of the retained files.

Compiled units use `PASLANGI36`. Rebuild application and library `.pi`/`.o`
files made with an earlier format; the compiler names the unit to rebuild.
Update direct inline-assembly references to generated linker names as well.
Scoped routine, class and helper names remain distinct even where their
underscores would otherwise join, with no additional runtime dependency.

Compiled interfaces distinguish interface imports from private implementation
dependencies. A unit cycle is permitted when it includes an implementation
edge; a cycle made entirely of interface imports is a compile error. Private
dependencies are linked and initialized without importing their names.
Each unit records its direct and implicit core dependency checksums;
transitive dependencies remain checked through their defining units.

When upgrading, `unknown identifier NowUnix` means the affected source needs
`pastime` in its own `uses` clause. Qualify shared names such as
`sysutils.FileExists` and `sysutils.IntToStr` to select their contracts
explicitly. `-warn-import-shadow` can reveal routine calls bound through an
indirect public import; default successful compilation stays quiet.
[Import migration and call ownership](docs/MANUAL.md#import-migration-and-call-ownership)

## Binary packages

The release page provides four distribution packages and a relocatable
archive for each architecture, with compilers and debuggers built for
`-cpu base`. Download `SHA256SUMS` alongside your package and run
`sha256sum -c SHA256SUMS --ignore-missing` in the download directory.
[Latest release](https://github.com/garacil/paslang/releases/latest) ·
[Previous versions and their packages](https://github.com/garacil/paslang/releases)

To fetch a relocatable archive without a browser, start in an empty
directory. Choose `amd64` or `arm64`. To retrieve an older package,
replace `latest/download` with `download/` followed by the release tag.

```sh
arch=amd64
base=https://github.com/garacil/paslang/releases/latest/download
curl -fL "$base/SHA256SUMS" -o SHA256SUMS
package=$(awk -v arch="$arch" '$2 ~ ("-linux-" arch "[.]tar[.]gz$") {print $2}' SHA256SUMS)
curl -fL "$base/$package" -o "$package"
sha256sum -c SHA256SUMS --ignore-missing
```

Check that the result names your archive and says `OK` before unpacking it.

Distribution packages install `paslangc`, `pasdbg` and `pasbind` in `/usr/bin`, the
units in `/usr/lib/paslang`, the manual in `/usr/share/doc/paslang` and
the examples in `/usr/share/paslang/examples`. The compiler uses GNU
binutils for `as` and `ld`. On Slackware and with the relocatable archive,
install binutils separately if needed.

| Distribution | amd64 | arm64 | Install |
|---|---|---|---|
| Debian, Ubuntu | `paslang_<v>-1_amd64.deb` | `paslang_<v>-1_arm64.deb` | `sudo apt install ./paslang_<v>-1_amd64.deb` |
| Fedora, RHEL, openSUSE | `paslang-<v>-1.x86_64.rpm` | `paslang-<v>-1.aarch64.rpm` | `sudo dnf install ./paslang-<v>-1.x86_64.rpm` (`sudo zypper install` on openSUSE) |
| Arch | `paslang-<v>-1-x86_64.pkg.tar.zst` | `paslang-<v>-1-aarch64.pkg.tar.zst` | `sudo pacman -U paslang-<v>-1-x86_64.pkg.tar.zst` |
| Slackware | `paslang-<v>-x86_64-1.tgz` | `paslang-<v>-aarch64-1.tgz` | `sudo installpkg paslang-<v>-x86_64-1.tgz` |
| Any, unpacked anywhere | `paslang-<v>-linux-amd64.tar.gz` | `paslang-<v>-linux-arm64.tar.gz` | `tar xzf paslang-<v>-linux-amd64.tar.gz` |

Once a package is installed the compiler is ready:

```
paslangc -o hello hello.paslang
./hello
```

An unpacked archive works the same from its own `bin`
(`paslang-<v>-linux-amd64/bin/paslangc`): the compiler finds its units in
`lib/paslang` beside its `bin`. On amd64, `paslangc -target arm64`
compiles for arm64 once the cross binutils are installed
(`binutils-aarch64-linux-gnu` on Debian, `aarch64-linux-gnu-binutils` on
Arch).

On an amd64 release build with `--enable-arm64`, run `make manual` and
`make check-release` after `make check` has built the patched QEMU.
`make check-release` builds all ten packages and archives plus `SHA256SUMS`
in `build/pkg/release`. It verifies their contents and SDK resolution,
checks base-target environment lookups in every package, recompiles and
runs examples with both relocated compilers, and exercises the packaged
debuggers, including Cortex-A53 emulation. The packaging and validation
tools include `dpkg-deb`, `rpmbuild`, `makepkg`, `fakeroot`, `bsdtar`
and `rpm2cpio`.

## Documentation

For the options supported by your installed compiler, run `paslangc -v`
to identify the build and `paslangc --help flags` to read its reference
offline. The [online text manual](https://raw.githubusercontent.com/garacil/paslang/main/doc/paslang.txt)
follows `main` and may describe features added after your release.

Open the manual in a source checkout with `info -f ./doc/paslang.info`.
Press `m` to choose a chapter, `i` to look up an option or routine such
as `-cpu` or `TcpListenAt`, and `q` to quit. You can jump to a topic
directly.

```sh
info -f ./doc/paslang.info -n Installation
info -f ./doc/paslang.info -n Types
info -f ./doc/paslang.info -n Channels
info -f ./doc/paslang.info -n Debugging
```

Binary packages built from these sources put `paslang.info`,
`paslang.txt`, `MANUAL.md` and `manual/index.html` under
`/usr/share/doc/paslang/`. Use `info -f /usr/share/doc/paslang/paslang.info`.
For a relocatable archive, look under `share/doc/paslang/` inside
the unpacked directory. The same directory contains the Texinfo source,
the generator, `COPYING.DOC` and the TeX macros. From a writable directory
you can run `python3 /usr/share/doc/paslang/manual_texi.py --output-dir book`
to regenerate the three editions without changing installed files.

If the manual and compiler disagree, [report the difference](#support-and-contributions)
with the manual section, its source and the compiler version.

The [wiki](https://github.com/garacil/paslang/wiki) covers installation,
examples and benchmarks. The following files are in the source tree.

| File | What |
|---|---|
| [docs/MANUAL.md](docs/MANUAL.md) | The programmer's manual; every program in it lives in `examples/` and runs under `make check` |
| [doc/paslang.txt](doc/paslang.txt) | Complete English manual in UTF-8 plain text, with contents and a subject index |
| [doc/paslang.texi](doc/paslang.texi) | Texinfo source generated from the programmer's manual and the GNU Free Documentation License |
| [doc/paslang.info](doc/paslang.info) | GNU Info edition. Open it with `info -f ./doc/paslang.info` |
| [docs/SQLITE_GUIDE.md](docs/SQLITE_GUIDE.md) | SQLite connections, transactions, WAL, callbacks and concurrent access |
| [docs/manual/index.html](docs/manual/index.html) | The manual, SQLite guide and design chapters as one page (`make manual`) |
| [docs/HELP.md](docs/HELP.md) | `paslangc --help`: the manual inside the compiler |
| [docs/TYPES.md](docs/TYPES.md) | The types: unbounded strings, slices, 64-bit integers, the modern ABI |
| [docs/GC.md](docs/GC.md) | The heap and the collector |
| [docs/QUAD.md](docs/QUAD.md) | `Quad`: IEEE binary128 in software |
| [docs/KERNELS.md](docs/KERNELS.md) | Kernels: one body per machine, chosen by `-cpu` |
| [docs/VISION.md](docs/VISION.md) | Pascal's essence on Go's engine |
| [docs/CONSTRAINTS.md](docs/CONSTRAINTS.md) | What does not change |

### Reading by keyboard or with speech

In the [HTML book](docs/manual/index.html), press Tab and Enter on
**Skip to the book** to bypass the contents. On a narrow screen, use
**Contents** to open or close the list with Enter or Space. Type two or
more characters in **Search the book**. The result count appears before
the links. Tab to a result and press Enter. Without JavaScript the
contents stay open and the browser's Find command works throughout the
book. The [text edition](doc/paslang.txt) repeats column labels in each
table row.

For a short transcript, redirect the two help screens with
`paslangc -h > compiler.txt` and `pasdbg -h > debugger.txt`. Compiler
errors go to standard error. Use `paslangc example.paslang 2> errors.txt`
to save them. In a source location such as `7:3`, the line comes first,
then the column. With `./prog --debug-mode`, type `help`, `where` or
`continue` at the `(pasdbg)` prompt and press Enter after each command.
Use `quit` to leave a stopped session.

The automated checks cover plain output, source locations, the debug
console and manual navigation. Speech synthesis and automated checks
cannot tell us how a particular screen reader voices punctuation or
handles long listings. Please [report barriers](#support-and-contributions)
with the edition, assistive software, language and keys used.

### Rebuilding and checking the manual

Edit [docs/MANUAL.md](docs/MANUAL.md) and run `make manual`. This
synchronizes the compiler defaults, updates the combined HTML book in
`docs/manual/` and rebuilds the Texinfo, Info and text files in `doc/`.
An out-of-tree build puts its copies in `build/docs/` and `build/doc/`.
The generator checks the listings and sample output in both terminal
editions. It treats diagnostics from `makeinfo` as failures.

The default installation copies the Info manual to `$(infodir)` and
runs GNU `install-info` when available. Run `info paslang` to open it.
Use `make install-info` to install just this edition. The four optional
targets `install-html`, `install-pdf`, `install-dvi` and `install-ps` each
build and install one file under `$(docdir)` by default. See [INSTALL](INSTALL)
for overrides and staged removal.

Run `make info html pdf dvi ps` for individual editions of the programmer's
manual in `build/doc/`. They use the same Texinfo source. The PDF and DVI
targets require TeX, including `texi2pdf` and `texi2dvi`. They use the
[GNU Texinfo macros](doc/texinfo.tex) distributed with the sources.
Install the CM-Super outline fonts with their TeX font maps to preserve
characters such as `ł` when copying text from the PDF.

Run `make check-manual` to compare the published files byte for byte,
open every node in GNU Info and check links, HTML tables, examples and
the PDF, DVI and PostScript page counts. PostScript requires `dvips`.
This also checks samples of PDF text using
`pdftotext` from Poppler. To compare only the published editions, run
`python3 scripts/manual_texi.py --check`. Use GNU Texinfo 7.3 for these
byte comparisons. `make check` reads the shipped editions with GNU Info
and runs the first program and the channel example on both targets.
Building the compiler needs neither Texinfo nor TeX.

## Author

paslang is written by Germán Luis Aracil Boned <garacilb@gmail.com>. See [AUTHORS](AUTHORS).

## License

paslang is free software. The table describes paslang's own material.
See [NOTICE](NOTICE) for adapted code, data, fonts and other upstream
inputs. Keep the notices in each file and the license texts that apply
to the parts you distribute. The [PDF sample notes](testdata/pdfreal/README)
explain how to reproduce the invoice with free fonts.

| Part | License |
|---|---|
| The compiler (`src/compiler`, `cmd/paslangc`), `pasdbg`, `pasbind`, the scripts, the tests and the examples | [GNU General Public License](COPYING), version 3 or any later version |
| Runtime library and emitted runtime | GPL version 3 or later. See the [paslang Runtime Library Exception](COPYING.RUNTIME) and the notices on the covered portions |
| The manual and the documentation in `docs/` | [GNU Free Documentation License](COPYING.DOC), version 1.3 or any later version, with no Invariant Sections, no Front-Cover Texts and no Back-Cover Texts |

When you compile independent modules with paslang, you may distribute
the combined target code under terms consistent with those modules'
licenses, subject to [the exception](COPYING.RUNTIME). It covers the
marked units in `src/lib` (including `pasinotify`), their compiled forms
and the runtime emitted by `src/compiler/pasemit.paslang`. The separate
[SysUtils notice](src/rtl/sysutils.paslang) extends the same permission
to `src/rtl/sysutils.paslang` and its compiled forms.

The compiler, library sources and standalone compiled units remain
under the GPL. The permission covers the author's contributions.
[Third-party terms](NOTICE) still apply, including those for the math
routines in `sqlite`.

`make install` and the binary packages include AUTHORS, NOTICE,
COPYING, COPYING.DOC, COPYING.RUNTIME, [COPYING.LESSER](COPYING.LESSER),
[LICENSE-GO](LICENSE-GO) and [LICENSE-UNICODE](LICENSE-UNICODE) in
`share/doc/paslang` under the installation prefix by default.

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.
