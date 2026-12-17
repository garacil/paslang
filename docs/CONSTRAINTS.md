# Constraints — non-negotiable

Code that violates this file is wrong. Do not add “just one exception”.

1. **New language, new compiler.** The language follows Object Pascal. The runtime follows Go's scheduler design.
2. **Targets:** GNU/Linux amd64 and arm64 only. Nothing 32-bit. No 8086, no i386, no JVM, no ObjC.
3. **GNU/Linux, kernel ≥ 6.13.** `MADV_GUARD_INSTALL` is required. `EINVAL` is a hard error. No `mprotect(PROT_NONE)` dual path. No `#ifdef` for 5.x / 6.1 / 6.12.
4. **Static by default.** The compiler, bootstrap and standard units require no C runtime. Only explicit `cdecl; external` declarations select GNU/Linux shared libraries. The compiler reads Pascal declarations and emits the ABI bridge itself. No C headers, cgo, libclang or C helper enter a product build. The optional header translation step in `pasbind` runs Clang separately and produces an ordinary Pascal unit. The runtime owns its syscalls.
5. **A pasroutine runs on a worker thread.** Static programs use Linux `clone`. Programs that declare external functions use pthreads for independent libc thread state. Each worker can run many pasroutines.
6. **Every compiled function talks to the scheduler.** Prologue: stackguard / `morestack`, except a wrapper whose body is only `Result := Syscall(...)`, which must not grow or be preempted in the middle of the call (TYPES.md). `g` in r14 (amd64) / x28 (arm64).
7. **IO must preserve scheduler capacity.** Pollable waits park G; a necessarily blocking kernel call releases its P centrally so other Ms can run it. A raw blocking `write` that pins the P does not ship. This applies to every unit and API, not a SysUtils adapter. Ownership and synchronization of shared mutable resources remain explicit.
8. **Golden rule: the compiler must be compilable by itself.** Compiler sources are **`.paslang`**, written in the same Pascal we implement (Go-shaped engine underneath). A feature the compiler uses, paslangc must eventually compile. No dialect the product cannot parse. `bin/paslangc` is built by an earlier `paslangc` of `BOOT_MIN` or later (the installed one, else `bin/`), then again by itself (Makefile `stage`), as Go builds itself with an earlier Go; on a machine with none, from the seed in `bootstrap/`, the assembly paslangc writes for itself, which GNU `as` and `ld` build (`scripts/bootstrap_seed.py`, P262). Free Pascal supplies a language reference. Some development tests compile Go programs to check the results of paslang programs.
9. **Pascal names, Go mechanics.** `WriteLn` is `WriteLn`. `pas` is a keyword. Internals: print lock + park/`entersyscall`. If it cannot honour G/M/P, it does not exist.
10. **Our library.** Compiler support code is `paslib` / `paslinux` / compiler units. We rewrite what we need. No foreign RTL in the product.
11. **Units compile independently.** `uses U` is a link to U’s compiled interface, never a textual include. No `#include`. Interface changes rebuild importers; implementation-only changes do not. Pascal compilation, not cpp.
12. **Do not lose Pascal’s essence.** Preserve Pascal's useful richness, with Go's good engineering underneath; do not reproduce unsafe legacy contracts, obsolete platform assumptions or reference-compiler defects. If a program no longer looks or thinks like Pascal (units, strong types, `begin`/`end`, `WriteLn`, nested procedures), the change is wrong even when it copies Go. Intentional improvements have written contracts and tests. Go is the engine reference; Pascal is the language.
13. **Modern type ABI.** Default `string` is unbounded UTF-8 (pointer + length), like Go — **not** ShortString 255. Default `Integer` is 64-bit, and `Cardinal` is that same signed `Integer`. Default `array of T` is a slice (ptr, len, cap). There is no ShortString: `string[n]` is a syntax error. Details: [TYPES.md](TYPES.md).

## Kernel floor (why not 6.3)

| Kernel | Guard pages for 10⁵ stacks |
|---|---|
| ≤ 6.12 | `mprotect` → extra VMA per stack; `vm.max_map_count` kills density |
| **6.13+** | `MADV_GUARD_INSTALL` → guard PTEs inside **one** anonymous VMA |

6.3 is too old for this model. No fallback.

A routine's first stack has no guard page since P342 (1.1.194), as a
goroutine's has none: its record and first stack are one chunk of 1360
bytes on amd64 (2048 on arm64), and every check asks for the frame, the
words pushed under it and a red zone that `scripts/check_stack.py`
proves enough for every program, as Go's linker proves its nosplit
chains. A stack that grew keeps its guard pages.

## Language vs delivery

**Language goal:** living Object Pascal (units, nested procedures,
objects/classes, generics, sets, `try`/`except`, `WriteLn`), wired to
G/M/P. FPC’s language reference is the construct list; ISO 7185 is
not the spec. We do **not** invent a smaller language and call it Pascal.

**Delivery order** (compiler slices, not a smaller language):

1. `program` + `WriteLn` literals (done: hello, P1).
2. Procedures, integers, `pas` spawn (done: P3, P7).
3. Units + independent compilation (done: P5).
4. Nested procs with static link + moving stacks (done: P11).
5. Records, pointers, arrays, strings (done: P4).
6. Classes / `of object` (done: P12, P26).
7. Generics, `try`/`except` on the G (done: P13, P10).

All seven are done.

**Still outside the product** are Windows, macOS, 32-bit. The collector (P95, `GC.md`, decided
2026-09-26) exists: it scanned stacks conservatively first (1.0.58) and
reads compiled frames by the stack maps the compiler writes at every
call since 1.0.60 (P95c), the runtime's own frames word by word. The
heap never moves, so a conservative word can only keep a block alive.

`threadvar` is not in the language (a syntax error): a routine is not
tied to an M. `try`/`except` = per **G**.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation; with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
