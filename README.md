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
  maps files under `/dev/shm` for readers and writers. Use byte offsets
  and length-prefixed strings for existing binary formats. The unit
  also provides atomic operations on aligned 32-bit and 64-bit words.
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

Paslang recorded the lowest median in **59 of the 59 rows** below.
The two tables cover selected workloads and include four memory measurements.
Two rows time the same embedded text checksum. Paslang led both
the loop and the whole process in both series. The loop fell from
38.883 to **13.428 ms**. The [optional C call](scripts/bench/external/README.md#full-sqlite-queries-on-the-ryzen-9-5950x-p873)
took **2.836 ns** against 3.022 ns in Rust and 70.409 ns in Go.
The [256 SQLite queries](scripts/bench/external/README.md#full-sqlite-queries-on-the-ryzen-9-5950x-p873)
took **89.861 ms** in Paslang, 90.771 ms in Rust and 91.801 ms in Go.
Paslang led both series with overlapping quartiles against Rust.
In the [read and UDP tests](scripts/bench/alignedio/README.md#short-system-calls-on-the-ryzen-9-5950x-p830), Paslang had the lowest median
in both orders. It read 4 KiB from cache in **762.246 ns** and handled
8,192 UDP datagrams on one CPU in **34.005 ms**. Direct reads were
effectively tied with Rust at about **15.35 µs**.

Creating [eight million closures in 64 slots](scripts/bench/gc/README.md#retained-closures-on-the-ryzen-9-5950x-p748)
took **33.565 ms**, down from 567.200 ms. Paslang took **65.5% less
time than Rust** and **83.1% less than Go**. When the old closure
cannot be used after replacement, the compiler reuses the storage
in its slot. Keeping 32,768 input lines in closures took **1.768 ms**
against 4.079 ms in Go and 4.503 ms in Rust.

[Recursive calls](scripts/bench/stackgrow/README.md#recursive-frames-p870-21-december-2026)
used 16 bytes of stack per frame. Twenty descents to a million calls
took **78.787 ms** on one CPU. Running 2,000 tasks to a depth of
20,000 calls each took **33.085 ms** on 32 CPUs. Paslang had the
lowest time and peak resident memory in all four cases. Go incurred
the fewest minor page faults.

Reading [one line over 1 MiB and 63 short lines](scripts/bench/readplace/README.md#reading-a-line-larger-than-the-input-window-p867)
took **1.362 ms** in Paslang, down from 1.797 ms. That was **7.1% less
time than Rust** and **15.6% less than Go**. Paslang reused its input
buffer and cut peak resident memory from 2,580 to 1,692 KiB. In the
second series Paslang took 1.386 ms, Rust 1.484 ms and Go 1.618 ms.

Paslang read [32,768 short requests](scripts/bench/readplace/README.md#reusing-storage-for-private-input-records-p868)
into record fields in **1.765 ms**, down from 3.079 ms. That took
**44.9% less time than Rust** and **51.0% less than Go**. Reversing
the run order gave 1.767 ms for Paslang, 3.182 ms for Rust and
3.535 ms for Go.

Reading 4,096 long lines from a file took **7.593 ms**, down from
11.044 ms. The same input through a pipe took **8.437 ms**. Reusing
storage for private records cut peak RSS from 2,836 KiB for the
short file and 12,260 KiB for the long file to 1,692 KiB for each.
The same program with empty input peaked at 1,692 KiB. Minor page faults fell
from 677 to 49 and from 1,110 to 321, respectively.

Paslang made [4,096 owned copies of long strings](scripts/bench/readplace/copies/README.md)
in **3.042 ms**, down from 7.317 ms. It took **12.5% less time than
Rust** and **45% less than Go**. The compiler reused 64 private buffers
while copying all 54,637,568 bytes.

With [explicit buffer reuse](scripts/bench/readplace/copies/README.md),
the same 4,096 copies took **2.054 ms** in Paslang, 2.851 ms in Go
and 3.163 ms in Rust. Paslang used **28.0% less time than Go** and
**35.1% less than Rust**. Grouping the private strings in memory
cut median minor page faults from 724 to 90.

When the program [retained the last 64 copies](scripts/bench/aggregateidentity/README.md#retaining-one-batch-of-strings)
and checked the row array's address, Paslang took **2.612 ms**, down
from 3.608 ms. That was **29.3% less time than Rust** and **52.6% less
than Go**.

[Keeping all 4,096 strings](scripts/bench/aggregateidentity/README.md#retaining-all-string-copies)
took **7.325 ms** in Paslang, down from 13.545 ms. That was **25.5%
less time than Go** and **75.6% less than Rust** with the host's page
policy. With transparent huge pages disabled, Paslang and Rust were
within 0.5% of each other.

In the [16-worker loop](https://github.com/garacil/paslang/wiki/Benchmarks-Ryzen-5950X#parallel-work),
the last worker started after **0.600 µs**, compared with 0.660 µs in Go
and 1.180 µs in Rust. Median overhead through return fell from 1.102
to **0.972 µs**. Rust had lower mean and 99th-percentile overhead.

On the Ryzen 9 5950X, Paslang wrote 200,000 flat JSON objects in
**53.65 ms**, using **38% less time than Rust** and **80% less than Go**.
With two nested groups the reductions were 13% and 73%. The Paslang
process peaked at 504 KiB in both tests. The hand-written two-pass
Paslang encoder used 464 KiB and took 136.66 and 147.28 ms.

Paslang also recorded the lowest median in all **96 short-copy layouts**
in each of two runs. For an aligned 256-byte copy, the median fell from
11.199 to 5.450 ns per pass. The loop writes the first source byte and
reads the destination on every pass.

#### Workloads where Paslang recorded the lowest median

These December 18–19, 2026 measurements used Linux amd64, Go 1.27.5 and
Rust 1.100.1. Each row identifies the compiler milestone measured.
Times and peak resident memory come from separate runs. Where there were
two launch orders the table gives the first. **Bold** marks the lowest
median in each row. Small leads may fall within run-to-run variation.

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Flat JSON, native (P638), ms | **53.650** | 265.422 | 86.177 |
| Nested JSON, native (P638), ms | **74.239** | 278.911 | 84.986 |
| Flat JSON, native (P638), KiB | **504** | 2184 | 2452 |
| Nested JSON, native (P638), KiB | **504** | 2192 | 2436 |
| Mixed arguments, index (P860), ms | **11.538** | 22.372 | 13.571 |
| Grouped arguments, index (P860), ms | **15.879** | 25.594 | 17.937 |
| Odd arguments, index (P860), ms | **10.816** | 20.081 | 13.901 |
| 1 byte (P856), ns/pass | **2.141** | 4.279 | 3.905 |
| 128 bytes (P856), ns/pass | **4.285** | 11.026 | 11.022 |
| 256 bytes (P856), ns/pass | **5.450** | 11.130 | 10.812 |
| Zeroed local (P861), ns/call | **306.666** | 342.491 | 314.107 |
| Scratch address (P861), ns/call | **3.274** | 342.692 | 13.030 |
| Full overwrite (P861), ns/call | **618.483** | 998.137 | 632.158 |
| Two 64 MiB rotations (P862), ms | **15.838** | 22.002 | 16.290 |
| Two 192 MiB rotations (P862), ms | **43.148** | 65.287 | 49.373 |
| 4 × 16 FMA, depth 2,304 (P864), ms | **46.181** | 101.647 | 46.593 |

The [JSON writers](scripts/bench/jsonwriter/README.md) rotate twelve string values and reject
duplicate names, malformed UTF-8 and Unicode noncharacters. Each median
covers 40 rounds. The argument tests scan an in-memory array one million
times. The local arrays hold 32 KiB. Passing an address without reading
the array and overwriting the whole array measure different work.

The [4 × 16 vector loop](scripts/bench/convblock/README.md) performs 2,415,919,104 fused
multiply-adds per run. Its lead over Rust at depth 2,304 is under 1%.
At depth 576, Rust led with 46.230 ms against 47.641 for Paslang and
102.775 for Go. In a separate test, forwarding a global address took
1.801 ns in Paslang and 1.784 ns in Rust. The order reversed in the
second series.

#### Other workloads on the same processor

The array tests process 65,536 arrays. The eight P844 cases keep
512 copies alive until the workers finish. P831 replaces 64 strings
per batch and scores them before filling the next batch. P865 uses
the same input with 64 buffers that the program reuses. P835 moves
each batch into a ring and revisits the final 64 strings. P836
keeps all 4,096 copies and revisits each one. P812 uses
a Paslang future, a Go goroutine and a fresh Rust OS thread for
each task. A Rust thread pool would measure a different operation.

The following measurements span December 16–22. The UDP rows time
a complete process. Both use one scheduler processor. The second
also allows the sibling logical CPU on the same core. The read
rows time the loop alone. The older P807 read measurements remain
in the [Ryzen 9 results](https://github.com/garacil/paslang/wiki/Benchmarks-Ryzen-5950X#file-reads-and-memory).

| Workload and unit | Paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Four integers per array, fill phase (P843), ms | **0.161** | 0.325 | 0.168 |
| 64 integers per array, fill phase (P840), ms | **0.9504** | 5.6514 | 2.3936 |
| 64 integers per array, shift and XOR phase (P840), ms | **0.6217** | 2.3959 | 0.8967 |
| 64 integers per array, local pointer (P840), ms | **4.5939** | 10.7413 | 5.0883 |
| 64 integers per array, private global pointer (P840), ms | **3.4276** | 14.7103 | 4.9522 |
| 1 GiB through two 128 MiB buffers (P842), ms | **53.764** | 53.974 | 57.483 |
| 1,024 bytes, one buffer pair (P848), ns/pass | **12.972** | 18.545 | 18.139 |
| 64 KiB, one buffer pair (P848), ns/pass | **1241.736** | 1293.568 | 1265.132 |
| 512 retained strings of 65,539 bytes, 4 workers, host THP (P844), ms | **4.062** | 9.462 | 6.264 |
| Same strings, transparent huge pages disabled (P844), ms | **5.819** | 10.633 | 6.189 |
| 65,539 bytes, 1 worker, THP host (P844), ms | **5.208** | 6.079 | 19.431 |
| 65,539 bytes, 1 worker, THP off (P844), ms | **17.919** | 20.997 | 18.659 |
| 65,535 bytes, 4 workers, THP host (P844), ms | **4.018** | 8.710 | 6.225 |
| 65,535 bytes, 4 workers, THP off (P844), ms | **5.743** | 9.983 | 6.190 |
| 65,535 bytes, 1 worker, THP host (P844), ms | **5.194** | 5.820 | 19.330 |
| 65,535 bytes, 1 worker, THP off (P844), ms | **17.815** | 19.982 | 18.708 |
| 4,096 owned copies of long strings, 64 live (P831), ms | **3.042** | 5.535 | 3.476 |
| 4,096 long copies into 64 reusable buffers (P865), ms | **2.054** | 2.851 | 3.163 |
| 4,096 string copies, published array pointer, last 64 retained (P835), ms | **2.612** | 5.506 | 3.693 |
| 4,096 string copies, published array pointer, all retained (P836), ms | **7.325** | 9.838 | 29.959 |
| 8 million closures in 64 slots (P748), ms | **33.565** | 198.804 | 97.279 |
| 32,768 short requests retained by closures (P748), ms | **1.768** | 4.079 | 4.503 |
| Deep recursion, 1 CPU (P870), ms | **78.787** | 184.532 | 185.407 |
| Many recursive tasks, 1 CPU (P870), ms | **151.100** | 1790.053 | 809.703 |
| Deep recursion, 32 CPUs (P870), ms | **80.127** | 176.363 | 198.730 |
| Many recursive tasks, 32 CPUs (P870), ms | **33.085** | 120.397 | 151.171 |
| One line over 1 MiB and 63 short lines, 64 record fields (P867), ms | **1.362** | 1.614 | 1.467 |
| 32,768 short requests from a regular file, 64 fields per batch (P868), ms | **1.765** | 3.603 | 3.204 |
| 32,768 short requests from a regular file, 64 fields per batch (P868), KiB | **1,692** | 7,788 | 2,288 |
| 4,096 long lines from a regular file, 64 fields per batch (P868), ms | **7.593** | 29.834 | 15.556 |
| 4,096 long lines from a regular file, 64 fields per batch (P868), KiB | **1,692** | 8,308 | 3,826 |
| Same 4,096 long lines through a pipe, 64 fields per batch (P868), ms | **8.437** | 31.848 | 16.502 |
| Launch, compute and join, fresh Rust thread (P812), ns/task | **326.113** | 441.003 | 39,470.754 |
| 256 in-memory SQLite queries (P873), ms | **89.861** | 91.801 | 90.771 |
| Last of 16 workers to start (P859b), µs | **0.600** | 0.660 | 1.180 |
| Dispatch overhead through return (P859b), µs | **0.972** | 61.143 | 1.332 |
| Optional C call, compare 16 bytes (P873), ns/call | **2.836** | 70.409 | 3.022 |
| Cached 4 KiB positional read (P830), ns/read | **762.246** | 895.755 | 767.108 |
| Direct 4 KiB positional read (P830), µs/read | **15.345** | 16.000 | 15.371 |
| 8,192 UDP datagrams of 4 KiB, 1 CPU (P830), ms | **34.005** | 42.979 | 34.635 |
| 8,192 UDP datagrams of 4 KiB, 2 SMT siblings (P830), ms | **32.431** | 39.940 | 33.166 |
| Embedded text checksum, 125 KiB × 256, loop (P872), ms | **13.428** | 39.234 | 38.883 |
| Embedded text checksum, 125 KiB × 256, whole process (P872), ms | **15.058** | 41.628 | 40.990 |

Lower is better. Where a test ran in multiple series, the table shows
the first series of the named milestone. The array, closure, stack
and string tests include process startup and
exit. The dispatch used 100 µs bodies, a 200 µs pause and a 1,500 µs
spin budget. Dispatch overhead subtracts the duration of one body.
THP stands for transparent huge pages.

The [embedded text test](scripts/bench/includetext/README.md) processes
32,768,000 bytes. After the low byte of the accumulator repeats,
Paslang runs four passes together and combines their results in order.
The reverse series took **13.420 ms** for the loop against 39.224 ms in Go
and 38.872 ms in Rust.

The whole-process row includes the Python driver's cost of starting
the program, collecting its output and waiting for exit. In the reverse
series Paslang took **15.030 ms**, Go 41.571 ms and Rust 40.949 ms.

[More results, measurement methods, source revisions, quartiles and CSV data](https://github.com/garacil/paslang/wiki/Benchmarks-Ryzen-5950X)

### Ryzen 7 4800H results

Paslang recorded the lowest median for ready channel receives, sustained socket echoes, small request batches and short owned strings. For long strings the result depends on ownership. Copying 4,096 long strings into 64 reusable buffers fell from 8.787 to 3.303 ms in paslang. Rust took 3.336 ms, a difference of 1% with overlapping middle halves. In a separate test that retained the last 64 of 4,096 owned strings, paslang fell from 26.203 to 5.226 ms, close to Rust at 5.462 ms. When one pointer to an older string also stayed live, the bounded test improved from 26.535 to 5.432 ms. Rust measured 5.328 ms, with overlapping middle halves. On December 11, P782 and Rust again overlapped in the 64-slot ring. When all 4,096 copies stayed live, paslang's peak fell from 61,360 to 58,160 KiB. Go had the lowest elapsed time on that input. [Ownership benchmark and checksums](scripts/bench/readplace/lifetime/README.md)

| Workload (median ms, lower is faster) | paslang | Go | Rust |
| --- | ---: | ---: | ---: |
| Process startup and one numeric pass (P777) | **0.413** | 1.566 | 1.149 |
| 33,554,432 integer-to-Double conversions and additions (P777) | **24.628** | 26.301 | 25.101 |
| 250,000 selected integers written into record fields (P759) | **8.456** | 22.922 | 11.440 |
| 128,000 socket echoes, 4 processors (P777) | **278.924** | 320.792 | 376.623 |
| 1 GiB through two 128 MiB buffers, 2 MiB blocks, streaming (P806) | 172.525 | 176.629 | **170.849** |
| 1 GiB between reused 64 KiB buffers, ordinary copies (P806) | 16.071 | 16.609 | **15.888** |
| 8,192 UDP datagrams of 4,096 bytes and an atomic count, 1 CPU (P830) | 34.507 | 42.424 | **33.278** |
| About 400,000 requests to 16 parked handlers, 4 processors (P765) | **330.6** | 729.7 | 5,565.3 |
| Four page readers, 1 CPU, limit 4 (P787) | **109.780** | 126.782 | 117.126 |
| Four page readers, 1 CPU, limit 1 (P787) | **85.321** | 95.017 | 114.085 |
| Four page readers, 4 CPUs, limit 4 (P787) | **74.522** | 85.311 | 77.298 |
| 64 request lines read into record fields (P779) | **0.439** | 1.496 | 0.782 |
| 4,096 fresh 69-byte strings (P779) | **0.698** | 1.879 | 0.931 |
| 4,096 long strings copied into reusable buffers (P779) | **3.303** | 3.517 | 3.336 |
| 4,096 long strings retained by reference (P779) | **1.351** | 2.085 | 1.628 |
| 4,096 long lines read from a regular file (P779) | 32.861 | 45.893 | **19.346** |
| 4,096 fresh long strings (P779) | 28.090 | 15.400 | **3.773** |
| 4,096 long copies, last 64 held (P780) | **5.226** | 19.136 | 5.462 |
| 4,096 long copies, all held (P780) | 43.991 | 38.558 | **37.206** |
| 4,096 long copies, last 64 and one older character pointer held (P781) | 5.432 | 22.263 | **5.328** |
| 4,096 long copies, all copies and one character pointer held (P781) | 44.309 | 45.893 | **37.780** |
| 4,096 long copies, all held (P782) | 41.789 | **28.642** | 36.740 |
| 4,096 long copies, last 64 and one older character pointer held (P782) | **5.207** | 19.445 | 5.211 |
| 65,536 arrays of 64 integers, pointer held locally (P783) | 9.880 | 10.057 | **3.631** |
| 65,536 arrays of 64 integers, pointer held globally (P783) | 23.714 | 17.562 | **3.621** |
| 4,096 string copies, pointer to local rows, last 64 copies held (P783) | 27.454 | 19.667 | **4.991** |
| 4,096 string copies, pointer to local rows, all copies held (P783) | 43.072 | **25.882** | 38.304 |
| 4,096 string copies, pointer to local rows, last 64 copies held (P785) | 7.410 | 28.399 | **5.650** |
| 4,096 string copies, pointer to local rows, all copies held (P785) | 49.357 | 53.966 | **44.915** |
| 65,536 arrays of 64 integers, fill phase (P786) | 3.085 | 6.452 | **2.830** |
| 65,536 arrays of 64 integers, score phase (P786) | 2.778 | 2.771 | **1.460** |
| 65,536 arrays of 64 integers, pointer held locally (P786) | 6.019 | 9.960 | **3.640** |
| 65,536 arrays of 64 integers, pointer held globally (P786) | 19.846 | 17.659 | **3.662** |
| 4,096 private string copies, all held, host THP policy (P784) | 27.577 | **24.909** | 37.249 |
| 4,096 private string copies, all held, THP disabled (P784) | 42.046 | 46.300 | **38.530** |
| 4,096 private string copies, last 64 held (P784) | **5.096** | 19.684 | 5.380 |
| 512 copies of 65,539 bytes, one worker (P784) | **12.384** | 13.155 | 23.103 |
| 512 copies of 65,539 bytes, four workers (P784) | 14.213 | 32.853 | **10.111** |
| XOR of 0 through 2,000,000,000 (P757, includes timer overhead) | **0.001467** | 482.859 | 68.468 |
| XOR of 0 through 2,000,000,000 with a global counter (P760, includes timer overhead) | **0.001466** | 3777.537 | 70.170 |
| XOR over 20,000 varying intervals (P757) | **0.079584** | 237.731 | 38.101 |
| 100,000 array sums, 205,551,227 integers (P757) | **8.239** | 101.340 | 10.225 |

These December 7–16, 2026 measurements used GNU/Linux amd64 on a Ryzen 7 4800H, Go 1.27.4 and Rust 1.100.1. Each row names the paslang milestone measured. Bold marks the lowest median for the stated workload. The socket and handler tests use pasroutines in paslang, goroutines in Go and native threads in the Rust examples. [Full performance grid, sources and reproduction instructions](https://github.com/garacil/paslang/wiki/Performance-grid)

In the [buffer copy test](scripts/bench/streamcopy/README.md), `MoveNT` copied 1 GiB through two 128 MiB buffers in 172.525 ms, down from 271.091 ms with `Move`. Rust used explicit AVX streaming stores and Go used `copy`. When each buffer held just 64 KiB and the program reused it immediately, ordinary `Move` took 16.071 ms against 87.950 ms for `MoveNT`. The two rows show the appropriate copy for each access pattern.

In the [UDP loopback test](scripts/bench/udpqueue/README.md), the scheduler now waits for a second observation of the same system call before asking the sole active routine to wake the monitor on return. The median fell from 41.352 to 34.507 ms (16.6%). Paslang took 18.7% less time than Go and 3.7% more than Rust. The 30 runs per language include process startup, socket setup and exit. They exclude parsing and encryption.

With four readers sharing one CPU and a scheduler limit of four, paslang cut the median time from 167.308 to 109.780 ms. A limit of one was faster still at 85.321 ms. The limit applies to paslang and Go. Rust used four native threads throughout. This test times an application queue with a barrier in each round. [Page queue benchmark and samples](scripts/bench/gc/README.md#four-readers-on-one-cpu-p787)

With a counter from a separately compiled unit, paslang reduced the XOR median from 3773.828 ms to 0.001466 ms. The program's own counter took 0.001397 ms. Both use the same endpoint formula and both times are close to the cost of reading the clock. [Global counter programs and 18 rounds](scripts/bench/tally/README.md)

For the 20,000 XOR intervals, paslang calculated the result from the endpoints in **0.080 ms**. Rust processed 16 counters per iteration and Go processed one. A separate Rust program with the formula written by hand took **0.035 ms**.

For array sums, both paslang and Rust used four AVX2 accumulators. Paslang recorded the lowest time in 13 of the 20 rounds and Rust in seven. Their middle halves overlapped at 7.673–8.352 ms for paslang and 7.358–10.712 ms for Rust. [All 20 rounds (CSV)](scripts/bench/reductions/samples.csv) · [Source code and quartile calculation](scripts/bench/reductions/README.md#check-the-published-numbers)

The P783 programs check that a pointer to a local array keeps its identity while that array is in use. The numeric rows compare keeping that pointer in a local record with publishing it in a global record. [Source, checksums and allocation counts](scripts/bench/aggregateidentity/README.md)

When a program publishes a string array’s address solely to compare it later, paslang reused displaced buffers and reduced the 64-slot ring from 33.493 to 7.410 ms. Rust took 5.650 ms. [P785 measurements and allocation counts](scripts/bench/aggregateidentity/README.md#p785-string-buffer-reuse)

P786 times the integer fill and score in separate 128-array batches. The local and published rows time the full process, where each score seeds the next fill. [Programs, checksums and timing intervals](scripts/bench/aggregateidentity/README.md#p786-integer-array-fill)

P784 measures Linux transparent huge pages (THP) on the same input with the host policy and with THP disabled for the process. The host allowed huge pages. The 4,096 live copies took 33% less time than before, with a 1,088 KiB increase in peak memory. [Page faults, memory and timing intervals](scripts/bench/readplace/lifetime/README.md#p784-dense-string-copies-on-linux)

### Data structures, hashing and parsing

Each entry is paslang time divided by the reference time in the recorded native-CPU run. For example, 0.79 means 21% less time. An em dash means this comparison has no corresponding Rust result.

| Workload | paslang / Go | paslang / Rust | Measurement |
| --- | ---: | ---: | --- |
| String-key map, insert and look up | 0.787 | 0.725 (GNU) | November 13, 40 alternating pairs |
| 20 million integer appends and a full sum | 0.713 | — | November 13, peak memory was 57% of Go’s |
| 100 million xoshiro256 outputs | 0.937 | 0.974 (GNU) | November 30, 40 alternating pairs |
| Write and sum 32 MiB through pointers | 0.855 | 0.581 (musl) | December 1, plain build, 40 alternating pairs |
| Parse the JSON corpus | 0.560 (Go v2) | — | P203, seven alternating rounds |
| Parse 200,000 HTTP/1.1 requests | 0.69 | — | P479, nine alternating rounds |

The [frozen profile results](https://github.com/garacil/paslang/wiki/Benchmark-Results-P525-405), [pointer and mixer measurements](scripts/bench/README.md) and [JSON and HTTP benchmark records](scripts/bench/run.py) give the programs, profiles and corresponding inputs.

### Earlier Go comparisons

These September 2026 measurements compare paslangc 1.0.147 and Go 1.27.1
on a Ryzen 9 5950X. Each pair does the same work. The table gives the
median ratio of paslang time to Go time over forty alternating rounds.
These results describe that toolchain and machine.

| Benchmark | What it does | paslang over Go |
|---|---|---|
| b4chan | channels between routines | 0.31 |
| b5map | a hash map | 0.79 |
| b7narrow | narrow integer types | 0.80 |
| b8ptr | pointer structures | 0.89 |
| b3spawn | starting routines | 0.90 |
| b6smap | a map of strings | 0.92 |
| b2str | building strings | 0.94 |
| b11tree | an ordered tree of a million keys | 0.95 |
| b1loop | an arithmetic loop | 1.00 |
| b10rot | bit rotations, xoshiro256** | 1.01 |
| b9hash | SHA-256 and CRC-32C over 1 MiB | 1.01 |

In the same historical suite, the HTTP and terminal servers with 10,000
in-process clients took 0.57 and 0.55 of their Go counterparts' time.
The wiki records timings, memory and workloads.
[Benchmark results](https://github.com/garacil/paslang/wiki/Benchmarks)

### Reproducing the benchmarks

The goal is to beat Go and Rust on equal workloads while preserving
correctness and safety. The benchmark harness checks complete output,
time and peak memory against strict budgets. The ordinary Go suite keeps
all 47 programs and 224 sections. Rust comparisons cover 12 programs and their 29 sections.
After reviewing the host's Go CPU level, run
`make bench BENCH_GO_NATIVE_LEVEL=v3` and
`make bench-rounds BENCH_GO_NATIVE_LEVEL=v3`, replacing `v3` with the
reviewed level for that host. Rust targets are `make bench-rust` and
`make bench-rust-rounds`; target, standard library and C provider are
recorded, and baseline timing requires linked-program ISA evidence.
Go baseline timing also requires the pinned toolchain, a fresh CPU probe
and a static linked program; other configurations fail before measurement.
See the [benchmark instructions](scripts/bench/README.md) for configuration
and the limits of each comparison. Normal `make check` tests the harness
without requiring Go or Rust.

The [recorded integer-append results](https://github.com/garacil/paslang/wiki/Benchmark-Results-P525-405)
include twenty million integer appends in about 29% less elapsed time with
`-cpu native` and 32% less with `-cpu base`, using about 43% less peak memory
than Go. These frozen 1.2.405 measurements meet P254's original Go targets;
the separate Rust integer-append target remains open.

The [UInt32 hash comparison](scripts/bench/README.md#recorded-uint32-hash-comparison)
records about 16% less time for base SHA-1, 8% less for the combined
SHA-256/CRC-32C workload and 5% less for MD5 than the previous release.
Seven of ten Go comparisons still fail their strict budgets; those gaps
remain open. The full table retains CPU profiles, quartiles and memory.

The [historical FMA comparison](scripts/bench/README.md#recorded-fma-comparison)
uses an unpublished 1.2.408 candidate. Its two Go profiles pass and its three
Rust time/quartile comparisons fail; those losses remain open under P613.
These are retained measurements of that candidate, not a timing run of the
current release.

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
