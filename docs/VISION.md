# Vision

paslang is a self-hosted Pascal compiler for concurrent services on
GNU/Linux amd64 and arm64. A Pascal unit can start a procedure with
`pas`, wait on a typed channel and handle an exception in the same
routine, even if a different worker thread resumes it.

## paslang, GNU Pascal, Free Pascal and Go

Consider a server that sends a record from a request handler to a
writer. The handler may wait for the writer to take the record. While
it waits, its worker can serve other requests. The compiler knows the
record layout and which fields contain pointers. The runtime keeps the
waiting routine and its data alive.

| Project | Source and types | Execution model |
|---|---|---|
| [GNU Pascal](https://www.gnu-pascal.de/gpc/Highlights.html) | Extended Pascal modules and [Borland-style units](https://www.gnu-pascal.de/gpc/Units.html). [Integer sizes](https://www.gnu-pascal.de/gpc/Summary-of-Integer-Types.html) depend on the target. | Uses the GCC back end. Its manual covers Pascal dialects, portability and interoperability. |
| [Free Pascal](https://www.freepascal.org/) | Object Pascal units and classes. [`Integer`](https://www.freepascal.org/docs-html/current/ref/refsu4.html) aliases `LongInt` in ObjFPC mode. [String representation](https://www.freepascal.org/docs-html/current/ref/refsu9.html) depends on the declaration and compiler settings. | Generates native code for many platforms. On Unix, [`cthreads`](https://www.freepascal.org/docs-html/current/rtl/cthreads/index.html) supplies a POSIX thread manager. |
| [Go](https://go.dev/ref/spec) | Packages, byte strings, slices and typed channels. | The [Go compiler](https://go.dev/src/cmd/compile/README) lowers channel operations to runtime calls. The [runtime](https://go.dev/src/runtime/HACKING) schedules goroutines on worker threads. |
| paslang | Separately compiled Pascal units, nested procedures, signed 64-bit `Integer`, UTF-8 strings, slices and `chan of T`. | Its own compiler emits assembly for GNU `as` and links with GNU `ld`. The runtime schedules pasroutines, grows their stacks and parks them on channel waits. |

A library could provide queues and locks. Growing the stack of a
nested Pascal procedure also requires the compiler to identify the
link to its enclosing procedure's frame. When the stack moves, that
link must still reach the right variables. The [emitter](../src/compiler/pasemit.paslang)
and [collector](GC.md) agree on the stack layout and the pointer maps
at calls. This contract extends across unit boundaries. Pascal source
examples and tests for scope, records and unit visibility can be shared
across compilers. Compiled unit files and runtime layouts are specific
to each implementation.

Go provided design ideas and some adapted code. Examples include the
hash and string kernels in [pashash](../src/lib/pashash.paslang) and
[passtr](../src/lib/passtr.paslang), and conversion of floating-point
numbers in [SysUtils](../src/rtl/sysutils.paslang). See [LICENSE-GO](../LICENSE-GO).
The Free Pascal reference guides the language syntax. The compiler and
runtime build without a Free Pascal or Go installation.

### Try two examples

From the repository root with an installed SDK, run the following
commands. Restricting the scheduler to one logical processor lets the
examples exercise progress while other routines wait.

```sh
set -eu
mkdir -p build/concurrency
for source in examples/pasroutines/cond testdata/chanany; do
    program=build/concurrency/${source##*/}
    paslangc -o "$program" "$source.paslang"
    PASLANG_MAXPROCS=1 "$program" > "$program.out"
    cmp "$source.out" "$program.out"
done
```

- [cond](../examples/pasroutines/cond.paslang) waits for both workers to
  arrive under a mutex. One broadcast lets them add 1 and 2. The wait
  group completes before the program prints `3`. The
  [same example in Go and Rust](../scripts/bench/cond/README.md)
  compares the cost of running the complete program.
- [chanany](../testdata/chanany.paslang) sends a record twice. Editing
  the sender's string gives `7 seven ab` and then `8 Seven`. The
  [expected output](../testdata/chanany.out) also checks a fixed array,
  a slice, `select` and zero values after closing the channels. Passing
  a slice copies its descriptor. Its elements can still be shared.

## Essence (do not lose it)

paslang must still **feel like Pascal**. Its runtime follows Go's
scheduler design.

Keep:

- Readability: `begin` / `end`, explicit structure, keywords you can
  teach.
- Strong static types; the compiler is strict.
- Units and separate compilation (`uses` is not `#include`).
- `WriteLn`, ordinal types, records, nested procedures, the program as
  a readable essay.
- Types that still *read* as Pascal (`string`, `Integer`, `array of T`)
  but use a **modern ABI** (see [TYPES.md](TYPES.md)): unbounded
  strings, 64-bit `Integer`, slices — not ShortString(255).
- The programmer says what they mean; the runtime does not invent a
  second dialect (`PasWriteLn`, `fmt.Println`, `go func()`).

Do not:

- Turn Pascal into Go with `begin` glued on (`:=` for assignment is
  Pascal; we do not switch to Go’s `:=` for declare-and-assign as the
  main style unless Pascal already has it).
- Hide types, drop units, or merge files like C.
- Make concurrency look like Go source (`go f()`, `make(chan int)` as
  the spellings). The spellings stay Pascal: `pas f`, `chan of Integer`,
  `WriteLn`.

If a change would make a Pascal programmer not recognize the program as
Pascal, it is rejected — even if it would make the runtime easier.

The compiler is delivered in slices (hello, then `pas`, then units, then
classes…). The **language goal** is full Pascal (ObjFPC-shaped: units,
nested procedures, objects/classes, generics, `try`/`except`, sets; I/O
through the parking library, not `file of`). Features ship when
they honour G/M/P — they are not deleted from the language.

## Two inspirations (read both, always)

| Source | What we take | What we do not take |
|---|---|---|
| **Pascal** | The **language** in full: syntax, units, separate compilation, nested procs, objects, generics | Someone else’s compiler or RTL |
| **Go** | The **technology**: G/M/P, `morestack`, park not block, errors as values, a small stdlib that parks | Go’s syntax, `fmt.Println`, cgo |

When building: read a mature Pascal compiler only as a **guide** to
compatibility. Read Go's `src/runtime` and `cmd/compile` for how a
modern concurrent language is engineered. We **write** parser, types,
codegen, and stdlib ourselves — better and tighter, Go-minded.

## Living Pascal (compatibility north star)

paslang follows the Object Pascal tradition. It does not aim for
conformance with ISO 7185 or ISO 10206.

The living language is **Object Pascal** as programmers write it now
(units, classes, generics, `try`/`except`, `WriteLn`). The readable
spec for *which constructs exist* is the Free Pascal **Language
reference** ([online](https://www.freepascal.org/docs-html/current/ref/ref.html)).
FPC’s compiler and RTL are a source of **ideas** (how a construct is
parsed, what a unit interface is), never a source of code, ABI, or
defaults.

Take from that reference: spellings, units, nested procedures, records,
classes, generics, sets, structured statements. Leave behind: modes
soup (`tp`, `macpas`), 16/32-bit `Integer`, default ShortString(255)
and `string[n]` (a syntax error in paslang), `file of` as the I/O model,
platform-dependent memory tricks, far pointers, real-48, COM, `threadvar`, and
anything that assumes a 4 MiB OS thread stack. `published` was taken
when it was needed (P21): a class's properties outside a `private` or
`protected` section whose accessor is a field get an RTTI table that
`GetPropInt`, `SetPropStr`, `CallProp` and their kin read by name.
Typed `absolute` aliases and explicit byte views retain useful low-level
control with documented bounds; they do not revive unbounded foreign-string
scans. SysUtils' API inventory records what is retained, replaced or omitted
and why. Checked exact Currency is a decimal type, not an emulation of
historical floating-point or overflow defects.

Our defaults stay the modern ABI in [TYPES.md](TYPES.md): unbounded
UTF-8 `string`, 64-bit `Integer`, slices. Compatible *as Pascal*, not
as Turbo Pascal 7.

## Separate compilation (Pascal, not C)

A unit is a **compilation unit**. `uses Foo` imports Foo’s **already
compiled interface**, it does **not** paste `foo.pas` into the current
file like `#include`.

- Each `.paslang` → interface artifact + object.
- Changing a unit’s **implementation** does not force recompilation of
  clients, as long as the interface checksum is unchanged.
- There is no preprocessor that concatenates sources into one translation
  unit. Macros that rewrite the program are not part of the language.
- Cycles: interface `uses` must be acyclic; implementation `uses` may
  refer back (Pascal rule). That is the compilation philosophy we keep.

Go packages are also separate compilation; C headers are not. We follow
Pascal here, not cpp.

The compiler and stdlib are **ours** (`paslib`, `paslinux`, parser, emit).

## Names are Pascal; mechanics are Go

```pascal
WriteLn('hello from ', id);
Write(x, y);
ReadLn(s);
pas worker(1);
```

- **`WriteLn` / `Write` / `ReadLn`** are builtins. They desugar to
  runtime calls that take the current **G**, hold their stream's lock
  so concurrent lines do not tear (like Go `fmt`), and **park** (or
  `entersyscall`) if the fd would block the M. They never assume a
  4 MiB pthread stack.
- There is **no** `PasWriteLn`, no unit `Pasio`, no second API.
- **`pas`** is a keyword (spawn), not `Pas(@f)`.
- **`chan of T`** and **`select`** are the language, not a library
  bolted onto `TThread`.

If a builtin cannot honour G/M/P, it does not ship.

## Execution model

| Object | Role |
|---|---|
| **G** | pasroutine with a contiguous stack that grows via `morestack` |
| **M** | OS worker thread. Owns `g0` (scheduler stack) |
| **P** | logical processor: `runq[256]`, work steal |

- `g` lives in a register: amd64 **r14**, arm64 **x28**.
- Every function prologue compares SP to `g.stackguard` and may call
  `morestack`.
- Parking saves the routine state and returns control to the scheduler
  on `g0`. The runtime creates additional workers with Linux `clone`.
- Wait = event: channel, timer, epoll. Stdlib `read`/`connect` go
  through netpoll so an M in a real syscall **drops its P**.

This is a universal library contract, not an opt-in SysUtils feature:
every language construct and unit must work from a pasroutine. Pollable
I/O parks G; a necessarily blocking kernel call must release scheduler
capacity so another M can execute work for its P. Marking a syscall as
safe for GC alone does not meet this contract, and `O_NONBLOCK` does not
make disk or metadata calls asynchronous. The runtime owns this mechanism;
units do not create competing schedulers.

Errors and exceptions belong to G or explicit return values. Shared
initialization and caches require synchronization; mutable buffers,
builders and file positions require documented ownership. Linux's cwd
and environment are process-wide, so modern APIs take explicit base
paths, environments and options. Verification must saturate available
workers and still demonstrate progress, GC safety and cleanup on both
architectures, not merely pass a two-routine test on a many-core host.

Panic / `try`/`except` state lives **on the G**, not in a pthread threadvar:
the try records (G+224) and the object a raise carries (G+272, 1.1.3).
`threadvar` is not a word of paslang (a syntax error): a routine may run
on any M and move between them, so data per OS thread would mean
nothing to it. Goroutine-local data is a different primitive if we add
it; `Carry` (G+256, P108) is per routine, as the try records are.

Nested procedures keep a static link. **`morestack` must relocate that
link** when a stack moves. Classes and
`of object` are heap `Self` + code pointer; the compiler emits that ABI
on the growable G stack (P12, P26).

## Ultra efficient, and dynamic (2026-09-29)

paslang is dynamic in the Go sense, thousands of routines that park
instead of blocking, and it is **ultra efficient**: every word of the
language runs the best code the machine has, decided once, not at each
call. The rules that follow from that (`docs/KERNELS.md`):

- A hot routine the processor does with an instruction (SHA, CRC,
  PCLMUL, popcnt, the vectors) is a **kernel written once per machine**,
  after the manual and after Go, validated against an oracle, and
  reused; the code that uses it adapts only its input and output.
- **The processor is chosen when the program is compiled** (`-cpu`, as
  Go's `GOAMD64` and gcc's `-march`): the compiler calls the body on the
  processor's instructions or the Pascal body, and writes `popcnt`, the
  AVX2 vectors or the SSE2 ones, directly. The program tests nothing at
  run time; a jump is a jump, and the base processor is a separate
  compile (`-cpu base`), not a branch. The processor is known by name,
  the machine compiling by default, and what each instruction costs on
  it, read in its manufacturer's tables, chooses between forms that do
  the same (`-tune`); the code may say its own (`{$CPU}`, `{$TUNE}`).
- **Every kernel has its Pascal body beside it**, the reference, and the
  program always compiles and runs without the extension.
- **Rounds are written out**, not looped: SHA-256's 64 rounds and SHA-1's
  80 are unrolled in the kernels and in the Pascal bodies, as OpenSSL,
  Intel and Go write them, because unrolling removes the loop and lets
  the registers rotate without moves. The loop over the blocks stays:
  the length of a message is not known when the program is compiled,
  and a predicted taken branch per 64 bytes costs nothing measurable.
- Code that is **continuous everywhere** (no jumps, no calls) is not the
  goal: the processors' own manuals (the Intel
  optimization manual, AMD's guide for family 19h, Arm's for Neoverse
  N2) say what unrolling past the instruction cache and the loop stream
  costs. What is worth having, and what `-inline` does since 1.1.1, is
  `inline` by measure: a plain routine whose body counts at most
  `-inline N` statements and expression nodes (40 by default), or any
  routine declared `inline`, put in place where it is called, and a
  `for` of a constant count of four or fewer with a small body written
  out at that level; and beside it a size level, `-inline 0`, one copy
  of every routine, for when memory is what counts. At every level a
  program carries only the unit routines it reaches: what a unit offers
  and the program never reaches is not linked; the runtime is linked
  whole.

## What this is not

- Not a wrapper around another Pascal compiler.
- Not a library of green threads on someone else’s compiler.
- Not cgo. User programs do not `#include` C.
- Not “Go with `begin`/`end`”. Not a smaller language pretending to be
  Pascal. Full Pascal, Go engine, essence intact.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation; with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
