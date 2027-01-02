# The heap, and the collector for P95

Part 1 is measured (2026-09-26, paslangc 1.0.52 against Go 1.27.1 on the
development machine, a Ryzen 9 5950X with 32 threads). Part 2 is the
design, decided on 2026-09-26: conservative stacks first and precise
maps as the second step (D1 B), typed pointer bitmaps with `GetMem`
conservative (D2), stop the world (D3), `PASLANG_GC=100` (D4), and the
steps P95a to P95d (D5). The goal is to be better than Go in
everything, memory included, not only equal. Part 3 is what 1.3.107
added (P698, 2026-11-29): generations, and a full mark that runs with
the program.

## 1. Why a paslang program held more memory than Go's (1.0.52)

A syscall P handoff counts the replacement M as spinning before publishing
the old M's detached state. That pending capacity remains counted until the
replacement starts scheduling. The deadlock detector must not mistake the
interval before its wake for a program with no runnable capacity. This is
the same race guarded by `incidlelocked(-1)` in current Go's `retake`.
`inject_syscall_handoff.py` forces the last-sleeper check during a reused-M
handoff, checks both pending capacity and genuine deadlock, restores all
state and lets the ordinary concurrency/GC fixture complete.

The arm64 G transitions in `ready`, ordinary park, park-unlock and IO park
use acquire/release CAS, the `LDAXRW`/`STLXRW` base design in current Go's
`internal/runtime/atomic/atomic_arm64.s`. A wake publishes transferred
values; successful parking publishes the saved SP/PC/BP, and a losing park
acquires an early wake. Relaxed exclusive instructions provide atomicity
without those publication edges. The debugger gate verifies the five
actual instruction pairs through the cross-disassembler: x86-hosted QEMU
alone cannot demonstrate ARM weak-memory correctness.
When `-cpu` includes LSE the same shared emitter kernel writes `CASAL`,
chosen at compile time without a runtime feature branch.

The central syscall entry also owns the signal lifecycle of real fork.
M+24 saves the original Linux kernel signal mask; M+40 holds the complete
mask and identifies a private child awaiting exec. The original M restores
its mask before GC waits or a detached syscall continuation can migrate G;
the parent clears M+40. The child retains a raw-only interval, restores its
real stack guard rather than a copied GC/preemption request, and keeps
signals blocked until the raw exec prelude resets caught handlers and
restores the saved mask. Ignored handlers remain ignored. No copied runtime
handler, allocator, stack mover or finalizer may run in that interval.
The exec prelude returns explicit setup errors through the ordinary raw
syscall result. This is shared by all units, not a SysUtils adapter.

A selected arm starts after its temporary selection table has been removed.
The selected index is dead before the arm body: retaining it on the arm64
stack made `Break` and `Continue` skip a pop and invalidated the next call's
stack map. `selectflow` covers boxed receives, default and nested arms,
`finally`, stack growth and GC; the internal debugger also runs under GC
verification and stress. Descriptor/frame mismatches remain fatal in
verification mode rather than being hidden by a conservative fallback.

The internal debugger keeps a frame and a `next` target as distances from
the G's stack high, just as `copystack` preserves used stack distances in
current Go. It never puts an absolute stack address in a heap state record:
the precise stack mover does not relocate integer fields of heap objects.
Before resolving a stopped frame it acquires the runtime's waiting state;
the debugger guard prevents resume while variables or caller frames are
read. A deterministic GDB test forces growth after a hook saves its frame
and before it parks, and checks the relocated frame and decimal variables.

### The allocator before P95 (1.0.52)

`rt_alloc` rounded a request up to 8 bytes. A block of up to 4 KB came
from a 64 KB bump region of the running P (P+2120 next, P+2128 end,
P94); a larger one, and every refill of a region, came from the shared
heap, which grew in mappings of at least 16 MiB (`rt_maptot` counts
them). A block had no header and no type: the runtime could not tell the
bytes of a string from the pointers of a record. **Nothing was ever
given back.** `FreeMem` compiles to nothing (it still does), a
destructor freed nothing, and at 256 MiB mapped `rt_dieoom` stopped the
program. Routine records and stacks were recycled (P92, P98); the heap
was not. Section 2 and "Where it stands" tell what replaced it.

So the resident memory of a paslang program was everything it ever
allocated, while Go's is what is still reachable plus the headroom its
collector allows before the next cycle (the heap may grow to twice the
live heap, with a 4 MB minimum; `GOGC=100`).

### b2str: every temporary string is kept

Three million iterations of `s := 'item-' + IntToStr(i)`.

| | paslang | Go |
|---|---|---|
| blocks allocated | 6 000 000 (`IntToStr` 8 B, the concatenation 8 or 16 B) | 3 000 239 |
| bytes allocated | ≈ 69 MiB | 23.2 MiB |
| collections | none | 7 |
| heap at the end | ≈ 69 MiB (4 mappings of 16 MiB full, 3.9 MiB of the fifth) | 1.1 MiB live, 4 MB goal |
| peak resident | 73 MB | 12–14 MB |

Everything paslang allocates stays. Go allocates half as much, because
its compiler sees that the concatenation does not escape (`-gcflags=-m`:
`"item-" + ~r0 does not escape`) and builds it in a 32-byte buffer on the
stack (`tmpStringBufSize` in `runtime/string.go`); what it does allocate
dies at once and seven cycles take it back.

### b5map: every outgrown table is kept

A million integer keys inserted, then read. `pasmap` (1.0.52) doubled
its table when it filled to 7/8 and moved the entries into the new one;
the old table was "left in place for loops that started on it", and
nobody freed it (1.0.59 replaced this with Go's table split, below).

| | paslang | Go |
|---|---|---|
| tables allocated | 8 of 272 KiB … 34 MiB, doubling (67.7 MiB) | the same work, 72.7 MiB in total |
| collections | none | 8 |
| live at the end | 34 MiB (the last table: 2 097 152 slots, 1 000 000 used; the entries themselves are 15.3 MiB) | 34 MB |
| peak resident | 73–75 MB | 52–54 MB |

Both allocate about the same. The difference is the 33.7 MiB of the seven
outgrown tables, which Go's collector frees. Go also grows differently:
its map is a directory of tables of at most 1024 slots
(`maxTableCapacity`, `internal/runtime/maps/table.go`) that split one at a
time, so a growth step is at most about 17 KB, while ours holds the old
17 MiB table and the new 34 MiB one at the same moment.

### p1alloccap: the program dies

The same loop as b2str, twenty million times: `paslang: out of memory:
256 MiB mapped` after 0.29 s, at 259 MB resident. Go runs it to the end
in 12 MB.

### The three causes, in order

1. **No reclamation.** All of b2str's excess (69 MiB kept against a 4 MB
   heap goal), and in b5map the 33.7 MiB of outgrown tables (the
   resident gap is 21 MB, because Go's peak carries its own headroom
   until the next cycle). This is P95.
2. **Temporaries go to the heap.** A string that does not outlive its
   statement is still allocated. Go's escape analysis halves b2str's
   allocations. With a collector this costs time, not memory; it is a
   later milestone, not P95.
3. **The map grows by whole doubling.** Even with a collector, the last
   rehash holds 17 + 34 MiB at once, about Go's whole peak. Go's table
   split was P96, built in 1.0.59 (below).

## 2. The design of the collector (P95)

### 2.1 Go's collector, the reference

`runtime/mgc.go` (header comment): concurrent, precise, non-generational
and non-compacting mark and sweep with a write barrier. A cycle stops
the world to reach a safe point, marks from the roots (stacks, globals,
off-heap runtime data) through a grey work queue, stops the world again
to finish, and sweeps span by span, lazily as allocation needs a span
and in the background. The next cycle starts when the heap reaches the
live heap times `1 + GOGC/100` (4 MB minimum).

`runtime/malloc.go`: 8 KiB pages; 68 size classes up to 32 KiB
(`internal/runtime/gc/sizeclasses.go`); an `mspan` is a run of pages
holding objects of one class; each P has an `mcache` with one span per
class, so a small allocation takes no lock; `mcentral` keeps the spans
of a class, `mheap` the pages. Objects without pointers go to `noscan`
spans and are never scanned. Objects under 16 bytes without pointers
share 16-byte blocks (the tiny allocator). A slot that is reused is
zeroed when it is handed out (`needzero`).

`runtime/mbitmap.go`: one bit per word says pointer or not. For objects
up to 512 bytes the bits live at the end of the span; a bigger object
has a type word in front of it.

`runtime/mgcmark.go`: a stack is scanned with the compiler's stack maps
(which slots hold pointers at each call site), except a frame stopped by
asynchronous preemption, which has no map: Go scans that one
conservatively, word by word, and does not move what it finds that way.

### 2.2 What in paslang shapes the choice

- The heap does not move and need not: Go's does not either. A
  conservative word can only keep a block alive, never break it.
- Stacks do move: `rt_newstack` copies a growing stack and adds the
  offset to every word whose value falls inside the old stack. That is
  already conservative.
- The code generator kept temporaries on the machine stack (1.0.52): 86 `push`
  sites on amd64, 77 on arm64, 31 places that take a `Scratch` slot, and
  156 places that emit a call. A precise map needs, at every call, the
  type of every pushed temporary and every live scratch slot.
- The runtime is hand-written assembly on both machines and keeps
  pointers in callee-saved registers across calls (`rt_concat` holds
  both source strings across `rt_alloc`). It has no maps.
- Safe points exist: the prologue's preemption check (sysmon), every
  park, every system call, and since P293 (1.1.147) any instruction of
  code paslangc compiled without `asm`, outside the runtime's units and
  past a prologue's stack check, where `SIGURG` stops a routine that
  runs and holds no runtime lock (G+184): `rt_asyncpreempt` keeps every general register and the flags on
  the routine's stack and the vector registers in a block of their own
  (since P342, 1.1.194, as Go keeps them in `p.xRegs` and
  `gp.xRegs`, runtime/preempt_xreg.go: a stop writes 144 bytes under
  the stack pointer it stops, 368 on arm64, which
  `scripts/check_stack.py` proves every routine of the table has above
  its guard wherever it runs), and parks it; the collector reads that
  stack word by word up to the frame pointer at G+56, the interrupted
  frame included, which has no map at such a pc, and the block too, as
  Go's `xRegScan`; the frames above go by their maps. The
  `pasasync` table, one entry a routine from the end of its prologue's
  stack check to its end, says where a signal may stop one: stopped
  between its load of the guard word and its call of `rt_morestack`, a
  routine would come back with the request cleared and still call it,
  and `rt_morestack` would double the stack for nothing (Go marks the
  same instructions an unsafe point, issue 35470).
  `scripts/check_pasasync.py` checks no entry spans the runtime or
  holds a call of `rt_morestack`. `PASLANG_ASYNCPREEMPTOFF=1` turns the
  signal off, as Go's `GODEBUG=asyncpreemptoff=1` (sysmon, the stop of
  the world and `rt_sigurg` read pasheap's HAsyncOff, H0+544).
- G+152 is 0 in a routine that runs, 1 in one that `WaitPush` or
  `WaitFront` marked to park, 2 in one that is parked, 3 in one that is
  ready and 4 in a dead one. A wake changes 1 or 2 to 3 and queues only
  the routine that was parked. Since P925 (1.3.262) a routine stops at
  any safe point with its mark: `rt_execute` changes a 3 to 0 and keeps
  a 1, and a system call that comes back without a P keeps it too. Until
  then `rt_execute` always stored 0, and a marked routine that had given
  its turn away came back from `ParkMarked` with nobody's wake. The
  signal and `Nanotime` refused such a routine for that reason, which
  left a cycle waiting for it. `scripts/check_park_marked.py` stops one
  in eight ways on both machines.
- The guard word (G+16) carries two requests, a stop (`Poisoned`) and
  a stack move at the same size (`MoveAsked`, which a cycle writes
  under `PASLANG_GCVERIFY`). sysmon, the stop of the world and the
  re-arm of `rt_unlock` store the stop without reading the word, so
  a stop written between a move request and the routine's next check
  replaced it, and the stop's path put the real guard back: the move
  was lost. Since P817 (1.3.249) byte G+189 says a move is pending.
  `AskMoves` sets it before it writes the guard, and every place that
  serves a stop (`.ms_preempt`, `rt_yieldpoint`, `rt_asyncpreempt`)
  puts `MoveAsked` back in the guard while the byte is set. The move
  clears it. Go keeps its pending stack request in the g for the same
  reason (`gp.preemptShrink`, served by `newstack` at a preemption).
  `rt_execute` puts the guard back too, as Go's `execute` clears
  `gp.preempt` and restores `stackguard0`: a stop request that was
  still in the guard when a routine parked or yielded by itself made
  it stop again at its first check after it came back. `HeapStat(23)`
  counts the stops routines serve at their own checks.
  `scripts/check_movestop.py` writes a stop over a move request under
  gdb on both machines: the routine stops, then moves.
  `rt_morestack` reads the guard after the check that sent the routine
  to it. Since P723 (1.3.250) a guard that asks for nothing by then no
  longer means a growth: `rt_morestack` compares the value the check
  compared (r11 or x9; a promoted loop's poll enters by
  `rt_morestackpoll`, which takes it from the stack pointer) with the
  guard it read, and with room enough the routine goes back to its
  check. No path withdraws a request in between, since only the routine
  restores its guard and the `pasasync` table keeps a signal from
  stopping it there; before, such a withdrawal would have doubled the
  stack. `scripts/check_nogrow.py` withdraws a request under gdb on
  both machines: nothing grows, and a stack that is short still does.
  Since P913 (1.3.251) `rt_execute` reads the sign of the guard word
  and writes nothing when it asks for nothing: the two requests are
  the only negative values the word takes, and the restore of P817
  runs out of line (`.xe_stale`). On amd64 `rt_lock` and `rt_unlock`
  write the global lock's diagnostic ring in line; a hand-over through
  the global queue made four calls of the routine that wrote it. Since
  P914 (1.3.252) only a `-debug` build writes that ring. Every other
  build records the holder in `rt_glocksite` and no more, as arm64
  does; Go's `lock2` records nothing (runtime/lock_spinbit.go).
  `scripts/bench/resume` measures the hand-over alone in Paslang, C,
  Rust and Go, and `scripts/check_resumestop.py` leaves a stop in the
  guard of a routine that yields on both machines: it is gone when the
  routine comes back, and a pending move comes back in its place.
  Loops test nothing. Promoted variables live in registers only inside
  regions whose calls sit on slow paths (P301): `s := s + c`'s call of
  `rt_strappendc` has them stored home before it and loaded after it;
  `rt_strunique`, `rt_fillbig` and arm64's `rt_fill` keep every
  register a region holds, and the collector reads the runtime's frames
  and the frame that called them word by word; a stopped region's
  registers are on the stack, its vector ones in the stop's block. Since P271 (1.1.121) a long copy, clear, comparison
  or hash of the runtime stops too, between two pieces of 256 KiB, in
  rt_yieldpoint: every general register goes on the routine's stack, as
  Go's asyncPreempt saves them, and the vector ones in a block of their
  own (P342), and the collector reads that stack word by word up to the
  caller's frame, and the block. A large block whose pages held
  something is cleared there a piece at a time, with its type 0 until it
  is clear (PasHeapLargeTyped), as Go's mallocgcLarge leaves largeType
  nil: no cycle reads what the pages held.
- The allocation sites are few and known: `GetMem`, `New`, constructors,
  `MakeChan`, a function returning a record (a heap copy per return,
  P80), and the string and dynamic-array routines (`rt_concat`,
  `rt_setlength`, `rt_strcopy`, `rt_chstr`, `rt_readln`, `rt_tcpread`):
  24 call sites in the emitter, plus `pasmap`'s groups through `GetMem`.

### 2.3 The design

1. **Heap.** Arenas of 64 MiB mapped as needed, 8 KiB pages, a page-to-
   span table per arena (so any address answers "which span, which
   object"), Go's 68 size classes, span class = size class × 2 + noscan,
   an allocation bitmap and a mark bitmap per span. Most objects over
   32 KiB occupy a span of their own. Fresh strings whose producer writes
   the whole payload can share a span when the requested size, including
   the ownership byte, falls in the first 128 bytes above a 4 KiB
   boundary from 4 through 96 KiB. Each slot has its own mark bit.
   The first allocation uses a short span. As more copies stay live,
   the allocator packs several slots per span. Fully released spans
   reduce the capacity used to size subsequent allocations. The 256 MiB cap goes; the limit is the machine's
   (as built, the heap grows in place up to 64 GiB, `HeapReserve`).

   The compiler can also prove a single lifetime for a complete pass of
   independent string copies into a fresh local dynamic array. Only
   lengths and loaded bytes may escape. The array, its rows and their
   addresses stay private. A changing copy count, capture, publication
   or later mutation disqualifies this transformation. Debug and
   checked-pointer builds retain the original loop.

   In `pasopt`, `ScopeCopies` places the reads inside a `try..finally`.
   `pasheap.ScopedCopies` reserves a private anonymous mapping for the
   descriptors and disjoint, cache-line-rounded rows, including one
   ownership byte per row. The region contains no pointers into the
   managed heap. The ordinary source string stays rooted during the
   copies, which use the usual interruptible `Move` implementation.
   The compiler preserves the counter value on completion. Normal
   return, early exit and unwinding all run `ReleaseCopies` after the
   last possible observation.

   At least two rows of at least 4 KiB each must fit in a mapping of
   1 through 64 MiB. The runtime checks the size before multiplication.
   It reserves the charge under the heap lock, releases the lock before
   mapping or copying, and includes the mapping in `HeapStat(3)` until
   unmapping. The bytes are outside the traced allocation count.
   A failed reservation or mapping takes the original allocation path.
   Huge-page advice applies only to this densely written region. Each
   worker can return its pages with `MADV_DONTNEED` before `munmap`.
   The [whole-process measurements](../scripts/bench/readplace/lifetime/README.md)
   include that cost.

   **Private string arrays (P865, P874).** A complete ascending pass
   can build a private, zero-based array of strings with `StringOfChar`.
   A later pass may assign these strings to slots of a second private
   array by reference or pair a conditional `SetLength` with `Move`.
   The compiler checks both arrays across the procedure. Only lengths
   and character values can leave the pair of loops. A published
   address, capture, early loop continuation or mutable case selector
   prevents the rewrite. An invariant case selects the same arm at
   construction and during every fill. For an arm that retains
   references, the assignment still shares each string and checks both
   indices. The mapping holds the templates until the last use of both
   arrays. Unproven arms keep their usual allocation policy.

   `ScopeBuffers` records the character and signed count for each
   input in order, then materializes every input before the first
   read. It limits the plan to 512 entries. `BatchBytes` counts
   ownership bytes and rounds each stride to 64 bytes. It considers
   a single PMD-sized region of at most 4 MiB when the inputs alone
   occupy half to all of it and the estimated first fill reaches its
   end. The estimate uses the first input lengths up to the number
   of destination slots. Every allocation still checks the actual
   request against the remaining capacity.

   The mapping uses the same charge and release as `ScopedCopies`.
   Empty slots can claim disjoint, zeroed bytes. A resize of a
   nonempty slot, an oversized request or a declined mapping uses
   ordinary `SetLength`. The original `Move` still checks and copies
   the bytes. A generated `finally` releases the mapping on return
   or unwinding. The ordinary heap keeps its sparse-page policy.
   Debug and checked-pointer builds keep their original allocations.
   See the [reproduction and comparison](../scripts/bench/readplace/copies/README.md)
   and run `make -j$(nproc) check-exclusivecopy` to test both targets.

   **Retaining a batch of copies (P835).** In two adjacent passes, a
   producer can fill a row array with `Copy` and a consumer can move
   the strings to a local array of retained results. The old contents
   of a retained slot can return to the producer after the last row
   read. A program-private pointer may identify the array, provided
   every use of its holder only stores, clears or compares the address.
   The array itself keeps its original address and heap placement.
   Reading through the array pointer or publishing a character before
   transfer disqualifies the private mapping. After transfer, assigning
   a writable address of a character in the current row to a pointer
   variable first detaches that row onto the ordinary heap. Further
   addresses in the same row refer to that copy. The retained string
   keeps its original bytes. The pointer can survive collection, stack
   growth and release of the mapping.

   **Retaining several batches (P836).** At the end of template
   construction, `ScopeBuffers` passes the length of the retained
   array to `BatchFill`. A single batch uses the same one-chunk
   estimate as P865. For a larger array, `BatchBytes` counts the
   templates themselves, complete passes over them and the prefix
   for the remaining slots. It rounds the estimate up to a whole
   PMD. The template density check still applies. The estimate must
   fit the same 64 MiB limit as `ScopedCopies` and the heap must
   accept the charge. The mapping counts towards `HeapStat(3)`.

   The estimate only chooses a reservation size. Every fresh copy
   gets disjoint bytes and its own ownership byte, even if the program
   visits templates out of order or changes the retained length.
   `BatchCopy` uses ordinary `Copy` for clipped, empty or single-byte
   results, when the reservation fails or when it runs out of space.
   The original descriptor barriers and same-length reuse check stay
   in place. A generated `finally` releases the mapping on return or
   exception. See the [ring](../scripts/bench/aggregateidentity/README.md#retaining-one-batch-of-strings)
   and [full retention](../scripts/bench/aggregateidentity/README.md#retaining-all-string-copies) measurements.

2. **Allocation.** `rt_alloc(size, type)`. The fast path stays in
   assembly and takes no lock: the P's `mcache` span for the class, the
   next free slot from a 64-bit window of the alloc bits (count trailing
   zeros, Go's `nextFreeFast`); a span never used before is bumped, as
   today. Tiny allocator for pointer-free blocks under 16 bytes (b2str's
   blocks). The slow path takes a span from the class's `mcentral`
   (sweeping it first), else pages from `mheap`, else a new arena. A
   fresh run is already zero. When an ordinary allocation requests a
   dirty run, the allocator clears it in bulk. When a producer that
   overwrites every character requests a dirty run, a one-byte flag for
   that size class in the P's cache records that it still needs clearing.
   An ordinary allocation from that run clears its slot. A fully
   overwritten string clears only the rounding after its payload,
   including on a recycled large span. Its producer sets
   the copy-on-write header and writes every character once. Tiny
   allocations still share zeroed slots. Growing a string with
   `SetLength` exposes zero bytes in the newly added range.
   For a pointer-free `New` of 16 bytes through 32 KiB the compiler
   selects the size class from the same table used by the allocator.
   The class entry can advance its P's cursor only for a clean slot
   within the current run. It runs outside the asynchronous stop
   ranges. On a miss it jumps to `rt_alloc` with the original size
   and return address. A collection on refill sees the caller's stack
   map. A span with no survivors at the last sweep has one free run
   from its current cursor to the end. Clearing and pacing still
   apply to that run. See [the boundary and reuse test](../scripts/check_gc_new.py).

   With eight or more Ps and a heap goal up to 16 MiB, several
   caches can take disjoint runs from an empty span of objects up
   to 512 bytes. Under the heap lock, a refill reserves about 512
   bytes for pointer-free objects. With pointers it takes the
   smallest whole number of objects spanning a multiple of 512
   bytes. Each 64-bit pointer map word then has a single writer.
   The allocation path within a run still needs no lock.

   At a stop, the first cache to return a run sets allocation bits
   for the entire reserved prefix. Each cache clears its unused tail.
   The marker, sweep and allocation audit can then distinguish live
   slots from holes even when several caches return part of a span.
   A span with all runs consumed keeps its dense prefix. The test
   in `testdata/gcgrants.paslang` holds the marker while routines
   build linked lists, then audits the new slots and traces again.
3. **What a block holds.** Three kinds, decided by the compiler at the
   allocation site: *noscan* (strings, arrays of scalars, sets);
   *typed*, with a pointer bitmap the compiler writes in `.rodata`
   (records, classes, dynamic arrays and channel buffers of pointerful
   elements, map groups from the map descriptor); and
   *conservative*, every word checked (`GetMem`, whose type nobody
   knows). Typed blocks up to 512 bytes keep their bits in the span,
   bigger ones a type word, as Go.

   On startup the collector touches a small set of fields, including
   its stack map bounds, generation settings and the first span index
   entry. These sit together before the large work arrays. The test
   in [check_heap_hugepages.py](../scripts/check_heap_hugepages.py)
   checks their linked addresses in both processor profiles on each
   architecture.

   Before publishing a new span with an inline pointer bitmap,
   `NewSpan` writes zero to the first bitmap word. Otherwise the
   first masked update in `rt_alloc` can fault twice on Linux, first
   to read the shared zero page and again to obtain a writable page.
   Each allocation still replaces exactly the bits for its own slot.
   The initial store runs only on span creation. It never clears bits
   when a cache takes a run from a span with live objects.
4. **Roots.** Globals: the compiler writes, for the program and each
   unit, a table of (address, size, pointer bitmap) of its variables in
   a section `pasgcroots`, which the linker gathers
   (`__start_pasgcroots`, `__stop_pasgcroots`). A global of the program
   that only the main block names and whose address nobody takes, a
   string, a dynamic array, a map, an object or a pointer, is set to nil
   after the last statement of the main block that names it (P345), as
   Go's liveness gives a local of main dead after its last use
   (cmd/compile/internal/liveness/plive.go): its root keeps nothing from
   then on. Every routine record: its
   argument and saved-register words, through a list of all records
   (Go's `allgs`). Every stack: see D1. The runtime's one heap pointer
   of its own is in the routine record, which is read whole: the object
   a raise carries, at G+272 (1.1.3). Channel buffers are heap objects,
   and waiting entries live on the waiting routine's stack; a runtime
   word that ever holds one outside a routine record goes on a short
   list of roots.
5. **Stopping the world.** A word of the heap state, `HGcWaiting`;
   every running routine's guard poisoned as sysmon does; an M stops in
   `rt_gcstopm`, from `rt_mloop` (where a yield and a preemption at
   `.ms_preempt` land) or on losing the race to start the cycle; an idle
   M counts as stopped, and so does one inside a system call (MState 2
   with its P, 8 after that P was retaken),
   which waits on the way out for the cycle that counted it; a routine
   holding a runtime lock runs until it lets go. The cycle runs on the
   g0 of the M that started it. M creation/P handoff and the beginning
   of the stop share a table lock: the collector freezes the allocated
   M count, not the P count. It scans every blocked G's saved syscall
   frame before its return can rejoin the scheduler. Retaken Ms may
   outnumber Ps; they do not enlarge the parallel-mark budget. Worker
   records are reserved by the M limit, but threads and system stacks
   are allocated only on demand. A returning no-P M waits for reuse;
   all of these transitions preserve GC roots and stack maps.

   The order matters across consecutive stops. The collector publishes
   the number of other Ms in `HStopWait` before setting `HGcWaiting`.
   It counts each idle or blocked M whose state it can claim. A new
   worker starts idle. Only a running M can stop itself, so after it
   acquires the request the stop must remain open until that M stores
   `MsStopped` and decrements the count. It samples `HGcGen` between
   those two events, after the request and before the decrement.
   A marking wake or an interrupted wait keeps the M in the same stop.

   A spinning worker checks for a stop before each new search, as in
   Go's `runtime/proc.go` function `findRunnable`. Before acknowledging
   the request the worker samples the mark epoch. With two to four Ps, a
   worker that stops itself or returns from a captured system call
   with its P offers its turn to Linux with `sched_yield`. This lets
   the collector run while the worker remains runnable. It reduces
   the chance that workers wake together on one CPU. The runtime
   leaves the user's CPU mask unchanged. In a larger pool only the
   self-stopping worker polls, using a processor hint.

   The small pool allows up to 1,024 scheduler yields per stop when
   all workers are busy and 256 when any worker is idle. A
   short stop can outlast 256 yields, forcing workers to sleep just
   before release. Larger pools retain the 256 processor hints.
   A new mark epoch sends a
   self-stopped worker to `rt_gcwork`. After the last attempt it checks
   for marking work and waits on the generation futex. A returning
   syscall keeps its result and waits without joining the mark. A
   wake in the same generation cannot renew the allowance. A single
   P, a single startup CPU or more Ps than startup CPUs skip polling.

   A change of generation means the worker can try to resume. The
   collector publishes `MsReleased` (10) for a self-stopped worker
   before advancing the generation and waking waiters. The worker
   samples the generation again and tries to change 10 to `MsRun` (0)
   atomically. If it succeeds, it checks for another request before
   returning. Until then its saved application stack remains stopped.

   A new stop can claim the same worker by changing 10 to `MsStopped`
   (4). The collector then decrements the outstanding count itself.
   The worker that lost the race checks for marking work and waits
   using the generation it sampled before the attempt. It cannot
   decrement again. This also covers a worker that sleeps through
   several stops. If the collector releases it before the wait, the
   kernel sees a changed generation. A bootstrap runtime without bit
   8 in `HRtCaps` still receives a direct release to `MsRun`. The
   [controlled test](../scripts/inject_gc_stop.py) exercises both
   outcomes of the race and the bootstrap path.

   A refill that sees a stop for collection joins it at the existing
   safe point, even below the heap ceiling. The allocator still runs
   during concurrent marking. An inspection alone does not request
   a collection and a runtime lock holder retains its refill exemption.
   After a stop longer than 50 µs, a concurrent mark on multiple Ps
   leaves at least 25 µs for the program before its next stop. Tracing
   beside the program counts toward that time. This gives workers a
   chance to fill and use their caches between successive stops.

   The last batch of active stacks can share a stop with mark termination.
   The collector has already visited parked stacks and traced the card
   jobs alongside the program. If the batch completes with time left
   in the pause budget and the collector's grey stack is empty, it goes
   straight to the final checks. These still revisit globals and late
   roots, flush the write buffers and check channel transfers. New work
   sends the collector back to concurrent tracing. The pause includes
   the whole interval from the original stop request. The
   [stop count test](../testdata/gclaststop.paslang) keeps a worker
   running and checks the empty queue, exhausted budget and live graph.

   To resume, the collector first withdraws the request, then releases
   the states it owns, then advances the generation and wakes waiters.
   A worker that regains its state cannot count against the old request.
   A waiter that saw a taken state can only sleep on the old generation.
   The final acquire of the count and `CheckStopped` precede root scans.
   The [controlled test](../scripts/inject_gc_stop.py) runs the linked
   worker and collector under GDB and exercises a new stop arriving
   before a worker has returned from the previous one.
   It also checks the range scanner on a stopped stack. The scanner
   can skip 64 adjacent slots when their mark bits are all set, or
   a page absent from the frozen index. Each hint ends at the edge
   of that range and lasts only for the current walk.
6. **Mark.** A grey stack in memory outside the heap; mark bits per span;
   an interior pointer (`@r.f`, `PChar` arithmetic) finds its object
   through the span table; a word that is not inside an allocated object
   is ignored.

   For a slot of up to 512 bytes, `ScanObj` reads one 64-bit bitmap
   word, or two if the slot crosses a word boundary. It masks out
   neighbouring slots and visits the set bits in address order.
   `ScanTiled` handles repeated type descriptors, including ranges
   starting inside an element. It limits each mask to the rest of the
   map word, element and requested range. A contiguous array of
   pointers uses the existing range scanner. The work counters still
   charge the full range. The [slot test](../testdata/gcslotmaps.paslang)
   keeps leaves live across young and full collections, including
   slots spanning two words and records spanning dirty pages.
7. **Sweep.** Lazily, span by span, when an `mcache` needs a span of
   that class, and whatever is left before the next cycle. An empty span
   goes back to `mheap`. Pages that stay free are returned to the kernel
   with `madvise(MADV_DONTNEED)` (Go's scavenger), so the resident size
   falls again.
8. **Pacing.** Each cycle sets the next goal from the surviving heap
   times `1 + Percent/100`, with a minimum goal in bytes.
   `PASLANG_GC` sets the startup percentage, 100 by default, or `off`.
   `GcConfigure` in `pasheap` updates the percentage and the minimum
   under the heap lock. The default minimum is 4 MiB. `GcReadStats`
   reads the same policy and the last completed cycle under that lock.
   This follows the locking approach in Go's `runtime/mgcpacer.go`.
9. **Stack growth.** `rt_newstack` keeps copying stacks; with precise
   maps it adjusts only the words the maps call pointers.
10. **What stays.** `FreeMem` stays a no-op, a destructor frees nothing,
    no finalizers.

### 2.4 Decisions (2026-09-26)

**D1, stacks: precise maps first, or conservative first.** (A) writes a
map for every call site first, then the collector. (B)
scans stacks and the assembly runtime's frames conservatively in the
first collector and adds precise maps for compiled frames as the next
step, checked against the conservative result. (B) was chosen:

- a pointer missing from a precise map frees a live block, which is
  silent corruption; a conservative word only keeps a block alive;
- the runtime's assembly has no maps and keeps pointers in registers;
  under (A) it needs maps too, or conservative scanning anyway;
- Go itself scans frames without a map conservatively;
- the heap does not move, so a conservative stack is correct.

The cost of (B) is some memory kept by an integer that looks like a
pointer, which is rare with 64-bit addresses. `CONSTRAINTS.md` records
the result.

**D2, heap precision:** typed pointer bitmaps for every typed site (the
noscan kind needs the types anyway), conservative
only for `GetMem`.

**D3, concurrency:** stop the world in P95. A concurrent mark needs a
write barrier in every pointer store the compiler emits, and is its own
milestone.

**D4, the knob:** the name and default of `PASLANG_GC`.

**D5, the steps:** P95 split as below, each closed on its own numbers.

### 2.5 Steps

All four are built (1.0.53 to 1.0.66); "Where it stands" tells each.

| step | what | proves it |
|---|---|---|
| P95a | Typed allocation, span allocator, tiny allocator; nothing collected yet | every site passes a type; b1–b5 at today's times (b2str ≤ Go); make check on both machines |
| P95b | Roots, stop the world, mark, lazy sweep, pacing, scavenger; stacks per D1 | p1alloccap under 64 MB; b2str resident ≤ Go; b5map resident about Go's; the compiler builds itself under the same ulimit; a stress mode (`PASLANG_GCSTRESS=n`, a cycle every n-th span refill) and a poison mode (`PASLANG_GCPOISON=1`, freed slots filled with 0xde) pass the concurrency tests 30 times on amd64 and 10 under qemu |
| P95c | Precise stack maps for compiled frames (under B), a verify mode that compares them with the conservative scan, `rt_newstack` adjusting by map | every golden test verifies on both machines |
| P95d | Parallel mark on every M (done, 1.0.66) | a cycle's pause scales with the Ms |

Later, apart: a concurrent mark with Go's hybrid write barrier and
escape analysis for temporaries. Go's table split for the map (P96),
listed here at first, was built in 1.0.59 (below).

**Where it stands.** P95a is built (1.0.53 types every allocation,
1.0.54 the span heap). Two changes from 2.3: the heap is not reserved
ahead in arenas but grows in place from a base address, in steps of
4 MiB with one page-to-span table below it, because the build runs
under `ulimit -v` and an address space limit counts a PROT_NONE
reservation too; and the cycle runs on a routine record of the
collector's own (`HGcG`), whose stack never grows, on the M that claimed
it, not on that M's g0.

P95b's collector is built (1.0.55 the roots, 1.0.58 the cycle). Three
changes from 2.3: the sweep runs in the same stop as the mark, since
with bitmaps it costs a pass over the spans and keeps `rt_alloc`'s fast
path as it was; an empty span stays on its central list one cycle, so a
program that makes garbage at a steady rate takes it again as it is;
and a reused run is cleared by `rt_alloc` with `rep stosq` (`stp` on
arm64). Since 1.0.68 `rt_alloc` also takes the next run of a swept span
from a bitmap of the 64 slots after the current run, as Go's
`allocCache`: a program that keeps one string and drops the next left
every other slot free, and paid a call into pasheap per slot (the keys
of `b6smap` took 60 ms against Go's 44, 33–38 now; `allocbits`). Measured on 2026-09-26 with `scripts/bench/run.py -n 9`, twice,
on a quiet machine (medians, peak resident) against Go 1.27.1, with
1.0.59; part 1 has the 1.0.54 figures for b2str (73 MB) and b5map
(73–75 MB):

| pair | time pl / Go | Go MB | paslang MB |
|---|---|---|---|
| b1loop | 1.0 | 11–12 | 11–12 |
| b2str | 0.96–0.98 | 12–14 | 11–12 |
| b3spawn | 0.9–1.0 | 28–30 | 11–12 |
| b4chan | 0.3–0.4 | 11–12 | 11–12 |
| b5map | 0.8 | 52–54 | 48 |

`p1alloccap`, which died at 256 MiB, runs to the end in 0.5 s and
12 MB. b5map was at 55 MB with 1.0.58: at its last doubling the old
table (18 MB) and the new one (36 MB) were alive together, whatever the
pacing. 1.0.59 split the map as Go does, into tables of at most 1024
slots that grow one at a time (P96), and that was P95b's last
criterion. b1loop is one chain of dependent additions, which bounds
paslang and Go alike: pinned to one CPU the two take the same cycles
(2.24 G) and the same time; unpinned, the few percent either way are
the clock of the core each lands on.

P95c's stack maps are built (1.0.60 the maps, the walk and the verify
mode, 1.0.61 `rt_newstack` by map). Every call of compiled code has a
descriptor of its frame; the collector reads a stopped routine's frames
by them, and the runtime's own frames, and the frame that called them,
word by word, as Go reads a frame without a map. The pushed temporaries
say what they hold (no push of the compiler's own code is left unknown;
38 frame words in it are, the registers a promoted loop keeps for its
caller). `PASLANG_GCVERIFY=1` reads the stacks again word by word after
the maps and poisons, without freeing, what only that keeps; it moves
every stack after each cycle and poisons the old copy, which stays
mapped for the next move at its size (P505); `make check` runs every
golden test so on both machines. The work found three older
faults: `PASLANG_GCSTRESS=1` never got past the refill that asked for a
cycle; `rt_newstack` did not move the head of the try records, so a
raise after the stack grew twice in a try read an unmapped stack
(`trygrow`); and on arm64 it did not adjust the copy at all, so the
first return past it went back to the old stack and every allocation
after that went to the persistent heap, never collected (`growgc`).

The walk finds the descriptor of a frame by its return address, in a
table of every call of the program that `MapFind` searches by halves.
Up to 1.3.125 the collector's walk searched it for each frame, half
the time of a walk of narrow frames. Since 1.3.126 it keeps the
descriptors of the last two return addresses at hand, which is all a
recursion through one function or through two in turn asks for, and
the last eight in the record of the worker that walks (`MapOf`), so
the routines of a server, parked at the same calls, share what the
first one found. Go keeps such pairs in each M, sixteen in two rows
chosen by the address, and puts a new one in the place of one chosen
at random, so that a cycle of calls a little longer than a row does
not miss every time (`pcvalueCache` and `pcvalue` in
`runtime/symtab.go`); paslang's row is eight, the room the worker's
record has, with the same replacement. The walk of a stack that moved
keeps the last two as well.

A growing stack first looks for a guarded spare of its exact size.
On a miss, the runtime can share a fresh 2 MiB mapping with other
stacks and the slabs that hold new routine records. The allocator
splits the smallest available range that fits, saving each unused
half. The first store in this mapping precedes any guard installation
so that Linux can supply a transparent huge page. Each grown stack
gets its own guard before the copy. A stack evicted from the cache
releases only its own range. The collector still uses each routine's
individual stack bounds. The reservation and the order of the first
store and guard are checked by `scripts/check_heap_hugepages.py`.

A stack of at most 32 KiB with at most 16 KiB in use can grow directly
to 64 KiB. The prologue's low address indicates whether the pending
frame needs more than 32 KiB and fits within 64 KiB, including the
guard. The runtime treats that address as a hint and never reads
through it. The prologue repeats its check after every move. A large
local table can thus fit without three intermediate copies or a
shared 2 MiB mapping. On arm64 the hint travels in `x1` after the
argument is saved. A check that returns without moving the stack,
because the routine holds a runtime lock, reloads that argument.
`scripts/check_nopre.py` compares the argument and preserved registers
across that return on both targets.

Otherwise a stack at 32 KiB can skip directly to 4 MiB (P752).
The runtime takes this path when the caller has more than the saved frame pointer and return PC. The distance from the
saved stack pointer to the caller's frame pointer exceeds 16 bytes
on both targets. A forced move keeps its size. A larger call can
still grow the stack again when its prologue retries.

`rt_deepstack` checks the existing spare cache first. On a miss, the
arena lock protects a cursor into a 64 MiB reservation. Each worker
claims a separate 4 MiB range, releases the lock, installs its guard
and asks Linux to populate the top 512 KiB for writing. When multiple
workers can fault pages concurrently, the runtime also requests base
pages for the reservation. Both requests are optional. A guard failure
remains fatal. If stack mappings already total at least 256 MiB at
refill time or Linux declines the reservation, ordinary growth resumes.
The same accounting covers both paths. Each released range can be
cached or unmapped independently.

The initial workers also reserve their 16 KiB signal stacks together,
immediately below the array of P records. Each worker finds its slot
by M number even if its P changes. M0 registers its own signal stack
before the P count is known. Replacement workers beyond the initial
set also map their own. The signal stacks stay separate from the
moving stacks the collector scans.

A direct recursive call with a reversible integer step can keep its
argument and result in registers (P870). Its frame holds the saved
frame pointer and return PC. The entry guard still calls `rt_morestack`
with a prologue map. The recursive call has a normal map of zero words
below the frame pointer. When a stack moves, `PasStackAdjust` can follow
a run of these frames by adjusting only their links. It first verifies
the empty map and the frame size. At every link it checks the saved PC,
the old address of the adjacent frame and the space for both records in
the copy. The general walk handles the last link and any change of map.
The checks in `scripts/check_recframe.py` cover both targets, including
a caller with a live pointer and an exception handler.

A frame's map is read from one set bit to the next, where it was read
bit by bit: a frame of 48 numbers and two pointers took 53 steps. With
the search gone the walk takes some 15 ns a frame and then waits for
memory, since frames wider than the lines the processor fetches ahead
by itself cost it a miss each: 182 ns a frame of 448 bytes. A
recursion puts the same frame every two frames, the same distance
apart, so the walk asks for the link of the frame eight such distances
above and for the words its map names (`Prefetch`), while they are
inside the stack and the two frames take 256 bytes or more: 34 ns a
frame. Narrower frames ask nothing; there it cost more than it gave.
Go's scan of a stack asks for nothing ahead. `testdata/gcframemaps`
walks rings of one to ten functions with ten frame layouts, two of them
with maps of two words, grown and moved, under young and full
collections, and bounds the searches of the table;
`scripts/check_gc_walk.py` reads the unit's assembly on both machines
(`scripts/bench/gc/README.md` has the numbers).

A move adjusts the words the maps call pointers and leaves a number
alone, as Go's collector does not update a `uintptr` (`unsafe.Pointer`:
"a uintptr is an integer, not a reference"). The routine of the
background collections read its eventfd into a local and handed the
address down as an `Integer`, kept in a register and a frame word
across the check of the read's loop. A stack moved at that check, as
every stack is after each cycle under `PASLANG_GCVERIFY`, left the
number on the old stack; the kernel wrote the count, 1, into the eight
bytes 56 below the top of it, and the old stack was already the first
one the spare cache gave out. Four routines that summed the last bytes
of their arrays found a slice of length 1 there, once in some hundreds
of runs. `BootRead` takes a `Pointer` now and makes it a number only as
an argument of the routine that makes the system call, whose prologue
moves the argument registers with the stack and which checks nothing
after it; Go's `runtime.read` takes `unsafe.Pointer` and is `NOSPLIT`
(`stubs2.go`, `sys_linux_amd64.s`, `sys_linux_arm64.s`), and
`netpoll_epoll.go` reads its eventfd into a local so. `gcstackread`
checks the sums, and under gdb `scripts/check_stackread.py` moves the
reader's stack at each check of that path, on both machines, and looks
at the buffer of every read, an interrupted one repeated too (P718,
1.3.118).

A collection runs on the thread of the routine that asked for it, on
the collector's stack, and that thread keeps its P for the whole cycle
without scheduling: the routines that P holds are run by the other
threads, which take them. A routine made or readied goes to its
maker's `runnext` and wakes a thread only when none is spinning and
one is idle. Two moments in the life of a thread with nothing to run
fell between those tests. A thread that had taken the last of its
spinning looks was still counted as spinning, so the maker woke
nobody, and the looks it took after it gave up the count did not see a
`runnext`. And a thread that had given up the count and had not yet
counted itself idle was neither, so with every thread started the
maker again woke nobody. The routine then waited for its own P: a time
slice, or the whole cycle when its maker's thread went on into a
collection. That sequence fits the failure of `gcyoungmark` in a
complete suite on a loaded machine (`probe: mutator did not run during
mark`): its marker waits after its first stop for such a routine.

The look a thread takes right after it gives up the spinning count now
has leave to take another P's `runnext`, where the last spinning look
had it, as Go's recheck sees one (`checkRunqsNoP` asks `runqempty`,
`runtime/proc.go`). A maker that can wake nobody leaves a mark,
`rt_needspin`, Go's `sched.needspinning`: a thread reads it once it is
counted idle, before it polls or sleeps on its futex, and spins again
when it is set; a thread that becomes spinning clears it. A `runnext`
is taken only when the same routine stayed there through ten looks,
and after a change the thief tries the queue again, as Go's `runqgrab`
starts over when its CAS fails: two routines that pass a value to each
other are no longer taken from their P in the middle of it.
`testdata/runnext` makes a routine and waits for it in a loop that
calls nothing, so its thread schedules no more than one that collects,
and under gdb `scripts/check_runnext.py` holds the only other thread
at each of the two moments while the routine is made, on both
machines: the routine must run (P727, 1.3.119).

A second handoff matters when a worker takes a batch from the global
queue (P845). The worker reserves the first routine for itself and puts
the rest on its P. Another worker can finish its last search while the
batch is in transit and then sleep in the poller. If the first routine
starts a collection, the collector can wait for a routine that only
its own worker knows about.

As in Go's `runtime.runqputbatch`, `rt_globgetbatch` reads every link
while it still owns the batch and publishes the local tail once. A
thief may reuse a link as soon as the tail advances. When the batch
has more than one routine, publication precedes a new `rt_wakep` check.
The locked exchange on amd64 and the release store followed by a
barrier on arm64 order the tail update before the spinning count is
read. The last worker to stop spinning orders its count change before
its final search. A singleton returns directly.

`scripts/check_rootnote.py` checks the generated sequence and runs
the two-processor case with GC verification as well as the ordinary
and debugger-held cases. The original four-second gate still requires
another routine to run during the mark.

A frame's locals are read by the map only where they hold something
(P284, 1.1.138). The prologue used to clear every local with a pointer
word, since each call's map counted it from the routine's start, the
calls before its first write too. A local, or Result, that every path
writes before reading it (`WritesFirst`) is now left as it is, and the
map of each call counts its pointer words only where it is written,
by the walk `WalkW` makes for `WritesFirst` (`DaWalk`: an assignment
writes, an if and a case keep what all branches write, a loop what
came before it, an exit or a break ends its path). Where such a local
is not written, no path reads it before writing it again, so its old
value is dead there: its slot holds whatever a frame before left, and
the collector does not read it. `lazyzero` keeps pointers and strings
across allocation on every shape of path under `PASLANG_GCVERIFY`,
`PASLANG_GCSTRESS=1` and `PASLANG_GCPOISON` on both machines.

P95d's parallel mark is built (1.0.66). The roots are jobs (the
globals, the Ms, the persistent heap, then one per routine) that any
worker takes by an atomic counter; each worker has a grey stack of its
own and, when another one waits with nothing and the shared stack is
empty, gives the oldest half of it there (in a tree, the roots of the
largest parts); a waiter claims half of what is there by compare and
swap before it takes the lock; a mark bit is set by compare and swap
only while more than one worker marks; an object larger than 128 KB is
scanned in slices of 128 KB put on the shared stack at once. The workers are the M
that runs the cycle and the Ms it stopped or found idle: each of them,
waiting on its futex for the world to start again, sees the cycle's
epoch and calls `rt_gcwork`, which runs `PasGcWorker` on the M's system
stack. The cycle ends as Go's `gcMarkDone` does: when no worker holds
anything and none is still inside. Measured on the development machine (32
threads, a Ryzen 9 5950X), the mark of one cycle on a finished heap,
against `PASLANG_GCWORKERS` (`HeapStat(17)`, average of 20 or 30
cycles):

| heap | 1 | 4 | 8 | 16 | all (31) |
|---|---|---|---|---|---|
| a million strings and their map, 83 MB | 37 ms | — | 6.3 | 3.7–4.5 | 3.6–3.9 |
| 16 binary trees of depth 15 and 500 000 strings, 78 MB | 67 | 18 | 8.4 | 5.0 | 4.2 |
| an array of 4 million strings, 122 MB | 61 | 17 | 8.8 | 5.1 | 4.5 |

and the total stop of the 5 cycles of `b6smap` (a million strings put
in a map while the heap grows):

| workers | 1 | 2 | 4 | 6 | 8 | 12 | 16 | all (31) |
|---|---|---|---|---|---|---|---|---|
| ms | 77–78 | 47–54 | 27–30 | 19–23 | 16.3–16.5 | 13–14 | 12.4–14 | 17–32 |

The sweep stays on the cycle's M: 0.2 ms after one worker, 0.6–0.9
after many, since the mark bits it reads were written on other cores.
While the heap grows, waking 31 threads for small cycles costs more
than they mark, so a cycle takes at most 16 unless `PASLANG_GCWORKERS`
says otherwise, never more than the Ps (0 one for each P).

Until P219 every cycle woke all of them, and a worker with nothing spun
on `pause` until the end: 2000 cycles of a heap of 64 KB took 1.4–1.6 s
of CPU in 130–150 ms, and `store1` under `PASLANG_GCSTRESS` 858 s in
140 s. Now a cycle wakes one worker for every 32 KB the cycle before
scanned (the cycle's M is one of them), as Go's pacer expects the scan
work of the last cycle (`scanWorkExpected`, `runtime/mgcpacer.go`): an
idle M first, each on its own futex word, then a stopped one. By the
bytes alive, `store1` under stress, 9 MB of mostly strings, which
nobody scans, woke 15 workers for a mark that one did in 245 µs; by the
bytes scanned it wakes 4. A worker that has scanned 128
blocks' weight while nobody waits gives half of its stack and asks for
one more, as Go's `putfull` and `balance` call `enlistWorker`
(`runtime/mgcwork.go`); one that puts oblets on the shared stack asks
for one for each, and one that ends a root job while 64 jobs for every
worker asked for still wait asks for one. A worker with nothing spins
256 times on `pause` and then sleeps on a futex word that every give
moves; the last to find nothing says that the marking is done, as Go's
last worker calls `gcMarkDone`. The mark of a cycle (`HeapStat(17)`,
averaged over 50 or 20 cycles) and the process's CPU against the wall
clock, the median of seven interleaved runs (five for the routines,
three for the large heaps), on the development machine as it is used:

| heap | before | after |
|---|---|---|
| trees, 53 KB alive | 160 µs, 12.0× | 40 µs, 2.8× |
| trees, 101 KB | 100 µs, 11.1× | 52 µs, 4.7× |
| trees, 196 KB | 169 µs, 12.5× | 95 µs, 6.6× |
| trees, 388 KB | 115 µs, 12.1× | 104 µs, 10.3× |
| trees, 772 KB | 402 µs, 12.2× | 188 µs, 9.7× |
| trees, 3 MB | 561 µs, 12.7× | 563 µs, 11.0× |
| 100 routines, each with a small tree | 40 µs, 10.5× | 48 µs, 1.8× |
| 1000 routines | 404 µs, 13.1× | 328 µs, 8.6× |
| 20 000 routines | 5.7 ms | 5.4 ms |
| a million strings in a map, 68 MB | 10.4 ms | 9.6 ms |
| 16 trees and 500 000 strings, 39 MB | 5.1 ms | 5.1 ms |
| 4 million strings in an array, 122 MB | 8.4 ms | 8.4 ms |

The fastest run of each, which needs the machine idle, still favours
the old way where little is scanned: 31, 39 and 56 µs against 36, 51
and 76 µs for the trees of 53 to 196 KB, since every worker was awake
from the start, and 468 against 533 µs for 3 MB, where a worker that
slept has to be woken; it spent four to twelve times the CPU for that,
and its medians spread from 40 to 670 µs. A worker that spins without
end gets the 3 MB back (464 µs) and loses the median (660 µs); waking
every worker as before but letting them sleep doubled the CPU of the
small cycles; a spin of 1024 was no faster than one of 256, and a
worker for every 16 KB or 64 KB no better than for every 32 KB. 2000
cycles of a list of 64 KB, which one worker marks alone, take 106–114
ms and 1.2 times as much CPU, against 139–142 ms and 11 times before.

The first version shared badly and was measured before it was kept.
16 workers marked the trees only 5 times as fast as one: a worker gave
on every block while anyone waited, taking the lock each time; every
waiter locked when blocks appeared, and the first took them all; the
heap's range, read for every pointer, sat on the cache line of the
counters the waiting workers add to; the top of a stack was given, the
smallest parts of a tree; and an oblet counted as one block, so the
worker that held them gave every 16 of them, 4 ms. Each was found by
sampling every CPU's instruction pointer (`perf_event_open`) and fixed as Go does it or better.
`HeapStat(14)` counts the workers that marked the last cycle and
`HeapStat(15)` how many may, 16 to 18 the last cycle's stop, mark and
sweep. `GcCollect` runs one cycle now, its call clearing the scratch
registers first, which are dead at any call (rt_gccollectcall, P423); `HeapCheck` counts inconsistent
heap spans (0 is sound). It waits for an active collection and stops
other heap writers for the walk. Inspection alone leaves the collection
count unchanged. `HeapMaskOf(p)` returns the pointer bitmap of the block
holding `p` (its first 64 words, -1 off the heap): the words
of `--help runtime` that a test uses to look at the collector. Since P91 the Ms have threads only when there is work for them,
so a cycle's winner first starts as many as it may mark with (heap
state +536, `rt_gcms`); `parmark` checks on both machines that a graph marked so
survives with one worker, two, the default and all, under poison,
verify and stress, and a runtime that drops what one worker gives the
other, or the oblets it puts on the shared stack, breaks it. Two Ms a
wake picked reached nobody until P337, and with `PASLANG_GCWORKERS=2`
one worker marked every cycle, with 4 three: the M that polls waits in
`epoll_wait`, not on its own futex word, and an M with no thread yet
(the start counts every M but M0 idle) waits nowhere. A pick of the
polling M now breaks its wait through the poller's eventfd, as
`rt_poke` does (Go's `netpollBreak`), and `rt_gcidle` takes it to the
marking when it comes back; an M the cycle took before it went to poll
does not wait there (`rt_idlepoll`); an M with no thread id is no
pick (heap state +584 and +592 hold the addresses of `rt_pollerm` and
`rt_evfd`, runtime bit 5). `gcwake` runs cycles over eight live trees
until twenty have marked with every worker the cap allows, with the cap
at 2 and at 4, on both machines: none did before.

**What later versions give the collector.** Each of these is read by
the rules above.

- *Strings (1.0.82).* A string's block is its length plus one byte,
  GC word 0, and the value points at block + 1: the byte before the
  characters is the shared mark of copy on write, and
  the value is an interior pointer, which marks the block. The empty
  string is `rt_zerobase`, outside the heap. A literal is in `.rodata`.
  A block made for appends (P242, 1.1.107) is rounded up to its size
  class and the byte before the characters keeps the class in bits 1
  to 7; one past 32 KiB grows where it is: `PasHeapGrowLarge` takes the
  pages right after its span, from the front of the free run there or
  from the fresh pages at the cursor, under the heap lock, moves the
  span's size, limit and pages in the table with it, and counts the
  bytes in use and free as `CheckGc` adds them up. The new pages keep
  what they held; the string writes every byte it shows.
- *Channels (1.0.83, 1.0.85).* A value wider than a word travels in a
  box allocated with its type's GC word, so a box is scanned as that
  type would be. A channel without a buffer is 64 bytes with GC word 0:
  its queues point into the waiting routines' stacks, which are scanned
  anyway. A buffered one is 80 bytes and a ring of `n * 8`, both with GC
  word 1 (a slot may hold a box, a pointer or a plain value, so every
  word is a candidate), and `rt_chbget` clears a slot it takes, so a
  consumed box is not kept.
- *Routine values (1.0.133).* A routine value is two words, the code
  and an environment; `GcMark` sets the bit of the second word only, so
  the environment is a pointer everywhere a type's bits are read: a
  frame's map (`MapBegin`), a pushed word (`VCls`), a global's root
  entry, a heap block's descriptor, a record's field. A nested routine's
  static link at -8 from its frame pointer is always a pointer in the
  map.
- *Closures (1.0.134).* A routine with a closure inside allocates its
  box with `rt_alloc(8 + its shared variables, 1)`: GC word 1, every
  word a candidate. Word 0 is the routine's own static link, the shared
  variables follow, each on 8 bytes; the hidden local `$box` holds
  block + 8, so the box looks like a frame to the link walk, and each
  shared variable's frame slot holds the address of its field; both are
  interior pointers, pointer words in the frame's map. A closure that
  pins loop cells has a scope box, `rt_alloc(8 + 8k, 1)`, the parent's
  link and then each cell's address, and the closure's environment is
  that block + 8. A cell (`cell.N`, one a pass) is `New` of the
  counter's type and is scanned by that type. `pas` of a nested routine
  or of any call keeps the environment at G+248 until `rt_execute` loads
  it; the routine's record is scanned whole and word by word
  (`GRecSize`, 288 bytes), so the box stays alive, and `PasStackAdjust`
  moves G+248 when it points into a stack that moved.
- *Private closure arrays (P748).* For a fixed table with one factory
  and only immediate calls, the compiler can prove that each replacement
  ends the old environment's lifetime. The factory must return a single
  anonymous function that only reads its captures. The table and one
  typed record per slot fit in 32 KiB of the caller's frame. The record
  layout matches the captured parameters in the ordinary box. The
  factory has no enclosing link. The call still reads the original
  code and the link to the current record. The frame map covers both
  links and captured pointers. String assignment marks shared storage
  before any later change to the original. A pointer still observes
  changes to its target at the time of the call.
- *Captured input (P748).* A complete pass over an otherwise unused
  local string array can put the input for each anonymous function
  in that array. The consumer must only observe the line and return
  an integer. The calls run after the fill at their original program
  points. The existing private input batch owns the bytes until the
  last call. A retained function, a second write to the captured
  variable or a possible publication through a select keeps the heap
  path. Both optimizations stay off with debugging, pointer checking
  or inlining disabled. See `gcclosureslots` and `gccapturedlines`
  under `check-gc-stores`.
- *Trees, heaps and the store (1.0.141–1.0.145, P110).* A tree's header
  and every node of it (`pastree`) come from two-argument `GetMem`,
  scanned word by word: a node holds its parent, its neighbours and its
  children or its string keys and values, so the collector follows them
  all, and an integer key that looks like an address is a candidate it
  looks up and drops. A heap's array is `GetMem(n, 0)` when `T` holds no
  pointer, else scanned too. The store's memtable is a tree and its
  blocks are strings.

### 2.6 Rules the code must keep

- An `Integer` holding an address does not keep the block alive (Go's
  `uintptr` rule). `pasmap` computes addresses in integers but always
  keeps the `Pointer` too (`t^.Groups`, and `TMap.Dir`); a program must
  do the same. The directory's entries are addresses inside the tables,
  in a block from two-argument `GetMem`, which is scanned word by word,
  and a word inside a block marks the block (1.0.59).
- A pointer one past the end of a block does not keep the block alive:
  it points where the next block starts, and a word there marks that
  one. The language allows such a pointer (a walk may end there, and
  `-checkptr` lets a step reach it, 1.0.111), so the manual tells a
  program to keep a pointer to the block while it uses one; the runtime
  itself never keeps one alone, and an empty string or slice points to
  nil or to its start.
- A stack that moves takes with it only the words that name its live
  part, from the stack pointer it stopped at up to its top (P869,
  1.3.204). A mapping that ends where a stack begins gives a pointer
  one past its end, or a limit kept as a number, the value of the
  stack's low bound. `PasStackAdjust` took that word for a stack
  address in a frame read by its map (a pointer) and in a frame that
  calls the runtime, read word by word (an integer too), and sent it
  into the new stack: a private batch of string copies whose 2 MiB
  mapping lay under the routine's stack then wrote past its end, about
  four runs in a thousand of the `grow-ring` program of
  `scripts/check_exclusivecopy.py`, which moves the stack after each
  collection (`PASLANG_GCVERIFY`). Nothing alive lies under the stack
  pointer of a routine stopped at a stack check, and `rt_newstack`
  copies nothing from there. Go tests the whole of the old bounds
  (`adjustpointer`, `runtime/stack.go`) because every Go frame has a
  map and no Go pointer rests past the end of its object.
  `testdata/gcstackedge` puts such a word in both kinds of frame at
  every depth of a stack that grows, on both machines.
- `-checkptr`'s cache of the last object (G+160/+168 on amd64, G+120 on
  arm64, 1.0.111) is a pointer to that object in the G, which the
  collector scans word by word: the cached object stays alive, and its
  span keeps its layout, while the cache holds it. That is what makes
  the cache safe without a generation count; `rt_pas` clears it when a
  record starts another routine.
- A pointer inside a block keeps the block: a string's characters
  (block + 1), a closure's `$box` and environment (block + 8) and a
  shared variable's field address are never the block's start. The
  value such a word is kept for must lie inside the block, not at its
  end.
- A string view (`PasStrView`, P198) points at any byte inside a block
  with no pointers, after a byte with the shared mark in the same
  block. The runtime never takes `p - 1` of a string for the start of
  its block (`PasStrBlock` asks the heap which object holds it, and in
  a block of more than 16 bytes a string whose byte before is not the
  block's first is never marked by it) and writes the byte before a
  string's characters only when its bit 0 is clear. A view's bit is
  set. Its mark and payload stay immutable while the view is live.
  `testdata/strview` holds 40 views of a block
  through 32 routines, the collector's stress, poison and verify modes
  and `-checkptr`, and reads the block's sum unchanged.
- For a counted loop reading string fields of a private local array
  (P868), `ScopeReads` can prove that only lengths and loaded bytes
  survive the routine. It checks the entire routine and the body of
  any admitted consumer of a field. Even a `const` parameter could
  publish a copy. Captured arrays, escaping descriptors, addresses,
  mutations and unknown consumers keep ordinary `ReadLn` allocation.
  The optimization is disabled with debugging or pointer checking.
  Each invocation holds a traced cursor. Each nonempty view occupies
  disjoint bytes with its own shared mark. When the initial 8 KiB runs
  out, earlier views keep that block alive. A block of at most 1 MiB
  serves further requests. A line that cannot fit uses its own string.
  Only normal completion returns the cursor and its last block to a
  single spare slot. Exceptions leave reclamation to the collector.
  A separate mutex lets a completed reader return storage even when
  another reader holds the input mutex waiting on a pipe. See
  [the reader checks](../scripts/check_readchunks.py).
- Nothing parks while it holds a runtime lock (a rule since 1.0.51).
- A routine whose result is a record, a static array or a set of 32
  bytes writes it into its caller's buffer at its end (P153, 1.1.213):
  the buffer's address comes in rax or x8, waits in the callee's frame
  as a pointer (class 1), which a stack's move adjusts, and in G+120
  (rax, amd64) or G+128 (x8, arm64) while `rt_morestack` grows or stops
  the routine, cleared once loaded. A scratch buffer of the caller is
  not read at its own call, where the callee's Result holds the value,
  typed, until it copies it with no call after, and what the slot held
  before is nobody's; from the call's return it is read by the value's
  type. Before, every such call took a typed block from the heap. A
  block of one to three words comes back in rax, rdx and r8 (x0, x2,
  x3) instead (P366, 1.1.217), with no call between the return and the
  caller's stores, so its pointers are never only in registers at a
  safe point; a stop by a signal there reads the registers as words.

### 2.7 What it should give, and what it gave

The estimates of the proposal were b2str from 73 MB to the size of its
heap goal, a few MB; b5map from 74 MB to about 51 MiB at the last
rehash, Go's 52, and below Go only with the table split; p1alloccap from
death at 256 MiB to a few MB. The runs replaced them (the table under
"Where it stands"): b2str 11–12 MB against Go's 12–14, b5map 48 MB with
the table split against Go's 52–54, p1alloccap to the end in 12 MB.

## 3. Generations and a mark that runs with the program (P698)

A node that holds 100,000 idle TLS sessions asked for it: every cycle of
the collector of section 2 marked the whole heap and every parked stack
with the world stopped, 161 ms with 40,000 sessions, whatever the
program had changed since the cycle before. From 1.3.107 a collection
reads what changed, and a full one marks while the program runs.

### 3.1 What the compiler writes at a store

The collector must hear of a pointer written into an object it will not
read again in a young collection, and of every pointer written while a
full mark runs. The compiler chooses a barrier according to the type
of the value.

- A pointer, a class or another reference of one word (a channel, a
  map, a tree, a JSON document) uses `rt_gcstorep`, an assembly routine
  of the runtime.
- A routine, method or interface assignment (P748) uses the same
  `rt_gcstorep` for its one managed pointer. In a routine or a method
  that is the second word (the environment or `Self`). In an interface
  it is the first word (the object).
- A string or a slice uses a routine of `pasheap` that stores its words.
- A record or static array containing pointers, or a `Move` or
  `FillChar` on a destination containing pointers, uses a block
  routine that examines the words it copies or clears.

The parser records the required barrier and the destination address
type on an assignment. When a function is inlined, `TOpt.InlineAt`
keeps that assignment and replaces its right side with the returned
place or the hidden result. Rebuilding the statement without `Track`
and `TrackTyp` could leave an old object pointing to a reclaimed young
object. `testdata/gcinlinestore.paslang` promotes the boxes first, then
checks each kind of field in a separate young collection against a
full trace.

For a private table of references, `TOpt.PrivateSlots` checks that
each update fully initializes a fresh record of integer fields. An
inlined decision keeps either that record or the current entry.
An alias to the table, a retained candidate during selection, a
partial initialization or an unrecognized use prevents the rewrite.

For a fixed local table or a single constant initial resize, the
frame can hold a typed pointer table, one record per slot and a
temporary candidate, together at most 64 KiB. When the candidate wins,
the compiler copies its value into the corresponding row and stores
that row's address. The previous entry remains unchanged on a loss.
The existing stack maps cover every live reference when the stack
moves. This path requires that no reference escapes.

For a run-time count or a larger table, `TOpt.FuseSlots` can combine
independent updates with an immediate reverse scan. It checks that
both loops cover the same slots, the first update always supplies a
winner and the only running total belongs to the scan. Each slot
now sees all its candidates in the original order before the scan
reads its winner. The candidate and winner occupy two typed records
in the frame. The producer's optional scalar temporary must be dead
after the loops. A later observation of the last winner requires a
fresh heap copy before any publication. A variable count that is
nonpositive or overflows the byte size takes the original path.

The emitter still checks the final destination of the store.
A heap array can become old during `New`, even immediately after
`SetLength`. Its age at creation cannot justify removing a barrier.
`testdata/gcprivateslots.paslang` checks the storage paths, including
an alias surviving the producer, a channel send in a select arm,
a loop-carried dependency and the identity of published winners.

For a two-word callback or interface, `StoreTo` saves both words before
evaluating the destination once. Where the address may call a routine,
a typed slot keeps the pointer visible to the collector and to a stack
move. A call may be implicit. In `testdata/twostore`, an index
`Ord(L < R)` compares strings through `rt_strcmp`, which overwrites a
register holding a callback word on each target. `KeptStore` now
requires a register-safe address for both heap and frame stores.

The compiler stores the code or dispatch table first. Neither
points into the heap. The pointer barrier still sees the old pointer
and the incoming one, including when a nil value replaces a callback.
There is no lock for copying the pair on the fast path. As with other
multiword assignments, readers and writers sharing a slot must
synchronize access to it.

An integer store through a pointer (`p^ := n`, `StoreLE64`), `Move` and
`FillChar` on bytes, and every store of a type without pointers are the
machine's store and `memmove`, as before: Go's `typedmemmove` asks
`typ.Pointers()` the same question. A pointer written as a number is
tracked only where the compiler sees it, the place of a pointer under an
integer type or a pointer made a number in the value; the manual states
the contract. `pasmap` and `pastree` track untyped words that may hold
pointers. Typed counters and control bytes need no barrier. A descriptor
with `SlotPtr = 0` also permits plain stores to typed integer slots.
Links between nodes and the tree root remain tracked in either case.

A store into the storing routine's own frame, a field of a local record
or an element of a local array, is the machine's store as well. Every
collection reads the stacks whole, so such a store owes the collector
nothing, and Go's compiler leaves its barrier out of a store into the
stack for the same reason (`needwb` asks `IsStackAddr` first, in
`cmd/compile/internal/ssacompile/writebarrier.go`). The emitter decides
it (`OwnFramePlace`), because only it knows which locals a closure took
to the heap: a var parameter, `Self`, an outer routine's variable, a
variable in the routine's box, a slice's element and a pointer's target
stay tracked. `testdata/gcframestore` and `scripts/check_framestore.py`
hold both sides in the assembly of the two machines, and the test runs
with every young collection checked against a full trace.

Two stores write no young pointer and still go through the collector,
for the pointers they erase. `x := Default(T)` of a type that holds a
pointer, where `x` is not in the frame, calls `GcProbeClear`; the
emitter zeroed such a place itself. And a function's record result
assigned to a global is copied by the collector from the statement's
buffer; the function's epilogue wrote the global with the machine's
moves. A mark that runs beside the program has read the stacks by then,
and a routine that took a pointer out of a place to its frame and then
cleared the place holds what nothing else names: the store must hand
the pointer over (3.2). Both were found by reading the emitter, and the
audit of 3.3 was written to find the next one by running.

Two more stores went past the collector and are tracked now; the young
collection's audit shows each on every run. A variable that a closure
or a nested routine uses lives in its routine's box, a block of the
heap, and a pointer, a string or a slice assigned to it was a plain
store: the parser names the collector's routine for a field, an element,
a dereference, a global and a var parameter, and cannot know which
variables go to a box, so the emitter adds it (`BoxVarTrack`;
`testdata/gcboxstore`). And a record that comes from neither a place
nor a routine's own result, but from an interface's method, a property,
a routine or method value, a receive or a map, was copied into its
place with the runtime's `memcpy`; it goes through the collector's
copy now (`testdata/gcblockstore`, `scripts/check_blockstore.py`).

Other statements write a named variable and are not assignments in the
source, or write it where the parser cannot see that it is in the heap.
Up to 1.3.131 these were machine stores, whatever the variable was:
the element of a `for x in` over a slice, an array, a list or a json,
the key and the value of one over a map or a tree, the value of
`TryGet`, `New(v)` of a variable in a box, any assignment to a loop's
variable that a closure keeps (it goes to the cell of the pass) and any
assignment in a nested routine to a `var` parameter of the routine
around it. A variable of the routine's own frame is a machine store
still. Anywhere else the value is told (`OuterPlace`, `NewTrack`,
`CopyTold` in the emitter; the parser passes the assignments it writes
itself through `TrackStore`, and `RenameCell` does it again for a store
it moved to a cell). A global is told too: a young collection reads
every global, but a full one that marks beside the program needs the
pointer the store erases (3.2). `scripts/check_namedstore.py` writes
each statement with each kind of value into each such place.

The parser leaves the statement an assignment and names the collector's
routine in it (`TStmt.Track`); the emitter writes the call. The
analyses between them (which local needs the heap, which string is
fresh, `s := s + c` appended in place) read the assignment they always
read. The destination is read before the call, so a store through nil
faults at the statement, as Go checks nil before its barrier.

The compiler applies the ordinary managed stores when it captures the
receiver and arguments of a `pas` call. Publishing the parent link and
pinned cells into a closure also uses the pointer barrier. The next
argument may run a collection after an earlier cell has been allocated.

When sending a string, slice or record through a channel, the compiler
keeps the managed words live in the sending frame while allocating the
box. The typed copy into that box publishes its pointers to the marker.
The channel can retain the value after the sending routine returns.

Each unit carries one byte in the current write-barrier section. The
linker counts those bytes across all linked units. `PasGcStart` enables
generations when every unit uses the current barriers. A program
linked with an older unit uses full collections. The current marker
is `pasgcunits4`. Units marked `pasgcunits3` may omit barriers after
inlining. Recompile all units and relink applications after upgrading.
Replacing the compiler alone cannot correct existing executables.
Stress, poison and
verify use the same barriers and concurrent marking. With verify or
poison enabled, sweeping finishes before the program runs again. Stress
can promote a span with only a few occupied slots on each refill. It
charges the full size of each span promoted by a young collection.
When those bytes exceed the allowance for growth since the last full
collection, the next collection marks both generations.

### 3.2 A store when nothing is marking

Nearly every store finds no cycle marking or sweeping and a place the
collector need not hear of: the storing routine's own stack, a young
object, or an old object on a page already remembered. `RangeIsQuiet`
answers that with no lock and no call, and `rt_gcstorep` is the same
test in assembly for the store of one pointer. It is sound because the
collector starts to mark and to sweep with every other routine stopped,
a routine stops for it only at a prologue's stack check, and no signal
stops the runtime's own code: from the test to the store there is no
place to stop. `scripts/check_quietstore.py` holds both to that in the
assembly of the two machines.

Otherwise the store takes the heap's lock. A place in an old object
remembers its page: one bit for each 8 KiB page of the heap, under two
levels of summary words, so a collection finds the written pages without
reading the table. While a concurrent mark runs, the store also gives the
collector the pointer it overwrites and the pointer it writes, both
ends, as Go's hybrid barrier does (`runtime/mbarrier.go`).

An address that may be in a stack is a `Pointer` in every one of these
routines, never a number: a call may grow the stack and move it, and
the stack's map moves pointers alone. `testdata/gcstackmove` makes 15
kinds of store at every depth of a stack that grows under them.

### 3.3 Young collections and full ones

The age belongs to the span. A fresh span is young. A nonempty span
becomes old after sweeping. Vacant slots of swept old spans take
allocations of the same class before the allocator requests more pages.
The span's allocation bitmap identifies its previous occupants. New
objects in its holes start young. The next young collection traces the
new objects, preserves the old occupants and returns dead slots to the
allocator. During concurrent marking, allocations use fresh spans until
the snapshot has been traced.

A young collection marks from stacks, globals and remembered pages.
At the cut it copies the nonempty words of the dirty-page bitmap. Each
mark worker can claim a word from the root job queue and scan its set
bits, up to 64 pages per job. With enough jobs the collector wakes the
workers budgeted for this cycle. `GcProbeCardWork(Workers, Busiest)` reports how
many workers scanned remembered pages in the last minor and the largest
number of pages scanned by one worker. The young collection then sweeps
the spans containing young objects. A full collection is due when the
bytes that survived have grown past the goal since the last full one,
or after two minutes, as Go bounds the wait with `forcegcperiod`.
An explicit `GcCollect` requests a full collection. It returns after one
that began after the call has ended, as Go's `runtime.GC`: a collection
that was running may have marked what the caller dropped just before.

The worker limit in `HeapStat(15)` is an upper bound. On a busy machine
one worker can finish scanning the queue before the others run. The
`gccardwork` test uses `GcProbeGateCardWorkers` to check that each worker
can take a job even on one CPU. During the next shared young mark with
enough jobs, each of the first readers waits after scanning its first
bitmap word. The last arrival releases them all. The probe leaves the
queue, page counts and reachability checks intact.

The test requests this once for sparse writes and once for dense writes.
The other ten collections run freely. In the test's `measure` output,
the first two mark times include the wait. Ordinary collections and
the `cards` benchmark run without this synchronization.

Most words of a remembered page point to old objects. The reader finds
the span of each word and tests its generation where it reads the word,
without a call, and only a pointer into a span that holds young objects
reaches the marking routine. A loop over one range also keeps the bounds
of the last span it found all old. A word that points inside them takes
two comparisons. No span stops being all old while a mark reads: the
allocator lends holes of old spans only between marks, and the sweep
runs after the mark.

Programs can replace the young allocation goal with a byte budget by
calling `GcSetYoungTrigger(Bytes)`. `GcYoungTrigger` reads the setting.
The default of zero follows the ordinary goal. Refills compare bytes
handed out since the last collection with a positive budget. The first
full collection starts when either budget is reached. Subsequent full
collections keep their retained-growth and elapsed-time tests, checked
at either threshold. A full-only executable keeps its ordinary goal.
The setting can be changed while other routines allocate. Negative
values are rejected and leave the previous setting in effect.

A program that holds little does not wait for the 4 MiB minimum goal
(P911). Each fresh page costs a page fault and stays resident, and a
trace of a few live kilobytes costs about as much as the faults of
the pages it saves. A refill can therefore run a short full trace on
one marker, with the world stopped, once 96 KiB have been handed out
since the last cycle and at least as much as the live bytes. With two to
four Ps the stopped workers still offer their turn and mark with it,
one for every 32 KiB handed out. Fewer
than 1 MiB may be live, the last full scan may have read at most
64 KiB and at most 256 routine records may exist.

Each such cycle is compared with the time since the one before, its
pause counted once per P. One that takes more than a tenth of that
time raises a score by one, or by four from a half on, and a cheaper
one lowers it. At eight the allowance doubles and stays there, so a
program with many Ps or a costly trace returns to the ordinary goal
after a few cycles. Two cycles in a row that each cost four times the
run before them turn the trigger off at once (P893). Workers that
allocate at full speed fill 96 KiB in some ten microseconds and made 14
such cycles before. From 2 MiB on the trigger is off for good.
`HeapStat(78)` reads the current allowance. An explicit
`GcConfigure`, another `PASLANG_GC` value, a positive young budget or
stress mode disables the trigger. The reported goal stays unchanged.

While less than 576 KiB of spans are in use, a new span takes at most
an eighth of them and holds at least one object. The first of these
cycles returns every empty span to the page pool at once, where later
ones keep it one more sweep for its class. The words a cycle
reads lie together ahead of the collector's tables, and a short cycle
clears only the entries it used. Groups that threads write are kept a
cache line apart by padding that `GcInit` writes, because the linker
drops a variable that no code reaches. `scripts/check_smallheap.py`
checks the peak, the contents kept across these cycles, the pacing
and those distances.

A successful stream read requesting at most 512 bytes sets a hint.
The next stop clears it. With the default automatic policy, a refill
can run a short full trace after at least one millisecond since
startup or the last completed full trace. It reuses slots even when
some earlier replies survived. The collector checks the conditions
again under the stop and uses a single marker.

* With fewer than 4 MiB live, growth must reach 160 KiB on one P
  or 256 KiB with multiple Ps and stay below 384 KiB.
* From 4 through 8 MiB live, growth can approach 2 MiB. On multiple
  Ps the lower bound is the larger of 256 KiB and 6 KiB per routine
  record, with the latter term capped at 1 MiB. This allows for the
  cost of visiting stacks while other workers are stopped. If the
  last full scan exceeded 128 KiB, growth must also reach 512 KiB.

At most eight Ps, 256 routine records and a previous full scan of
at most 256 KiB qualify. Explicit configuration, a positive young
budget, stress mode or page pressure disables this trigger. A due
ordinary collection always takes priority. The reported goal stays
unchanged. Each read owns its result. The regression in
`testdata/gcshortread.paslang` keeps replies across collections and
checks the allowance with 128 parked readers.

With the default adaptive policy and at least eight Ps, a live set
below 2 MiB at the 4 MiB minimum goal leaves half the growth allowance
for allocation during marking. With zero bytes retained the first
trigger is 2.5 MiB. A growing live set below 4 MiB also
triggers a full trace at the next collection if old spans occupy
at least 2 MiB and more than twice the retained bytes. These
tests use the last completed sweep. An explicit `GcConfigure`, a
positive young budget or stress mode disables both adjustments.

A young collection counts all old objects as survivors. When a
program replaces a large cache, the old entries can therefore raise
the goal for the next cycle even after the program drops them. With
the default young trigger and adaptive full collections, the sweep
counts pointer-free objects that occupy a small span of at least two
heap pages by themselves. When these account for at least 4 MiB and
half the survivors, the allocator starts a cycle a quarter of the
way from the surviving bytes to the goal, subject to the configured
minimum heap. An increase of at least 4 MiB in retained bytes since
the last full trace makes the next cycle a full one. The allocating
routine starts that trace itself. The reported goal stays unchanged.

On a full sweep under this pressure, dead spans of these classes in
the low third of the used range can stay available for four sweeps.
The range is capped at the previous count of surviving bytes in these
classes. Other dead old spans of these classes return directly to the
page pool. When the drop reaches both 8 MiB and half the new live
count, the scavenger lowers its dirty page target to 1 MiB for that
cycle. Releasing whole free runs lets a new sparse array pay for the
pages it writes. Reusing the low range avoids repeated faults there.
`testdata/gccache.paslang` checks the collection sequence, live bytes,
occupied pages, eventual release and the contents of reused entries.

In other workloads the runtime normally assigns a due full collection
after the first to its own routine and the allocator goes on. That
routine needs a thread and a processor, and the program may keep them
all. So there is a ceiling: the goal and as much again as the goal is
past what was alive after the last collection. A routine that allocates
past it waits for the collection that runs or, since 1.3.133, runs the
one that was asked for. Before 1.3.133 the ceiling was asked only while
a collection marked or swept: beside four routines that computed, a
program with a goal of 24 MiB reached 238 before its full collection
began. Go's goroutine that crosses the trigger starts the cycle itself
(`mallocgc` and `gcStart`, `runtime/malloc.go` and `runtime/mgc.go`).
The runtime's routine asks again once it has claimed the cycle, as
`gcStart` does under its lock, and makes none when the collection has
been made meanwhile.

Large services also use the coordinator for ordinary young cycles.
The first collection runs on the allocating routine. After a full
collection, with at least 4 MiB of survivors and more than one P,
the default growth allowance covers at least another 4 MiB. The
allocator can signal the coordinator and return to the request.
The event covers all allocating Ps. The coordinator checks the
trigger when it reads the event and again after claiming the cycle.
If the coordinator cannot start or the notification fails, the
allocator runs the cycle. The same allocation ceiling applies to
both kinds of collection.

This policy requires adaptive automatic collections, the default
percentage and a zero young budget. Explicit configuration through
`GcConfigure`, stress mode and page pressure keep the previous
young collection path. `testdata/gcyoungservice.paslang` holds
a young sweep until the allocating routine releases it and checks
the generation counts and the contents of both retained arrays.

With at most four Ps, more than 256 routine records and at least
32 MiB live, automatic service pacing treats short-lived allocations
and retained objects separately. Refills can trigger a young cycle
seven eighths of the way from live bytes to the goal. Old objects
remain charged until a full trace, even after their last reference
is gone. When checking for a full trace the collector allows one
third of the normal growth above the last full trace's live bytes,
subject to the minimum growth allowance. This limits the memory
touched by successive young cycles. Explicit policies retain their
own thresholds.

On up to four Ps the coordinator uses a single marker for a young
cycle with more than 256 stacks selected for scanning and the default
worker budget. This keeps the other Ps available for network wakeups.
The coordinator decides before the first batch of roots, when it can
still avoid waking helpers for remembered pages. A full trace or a
cycle on the allocating P can still enlist helpers. The service test
also checks the worker count and surviving references with 320 waiting
routines and pointers from 512 old pages.

When all units report pointer stores and more than one P is available,
even the first full collection can mark beside the program. The
allocator that requested this cycle still runs it. The barrier and the
span index are ready before the first collection. A young
collection detaches the dirty pages and the changed stack list. The
collector claims the selected parked stacks one at a time. When the budget allows, idle
workers and the collector share the page jobs. A write that erases or installs
a pointer shades that value. Channel transfers shade it on the system
stack before the receiver can run. A `pas` statement gives the new
routine a link and two words, and `rt_pas` shades them while a mark
runs (1.3.122): a full mark reads each routine once, and a routine whose
record was dead or not yet made when the mark listed the routines it
never reads, so what its maker gave it and no longer holds would be
named by nothing the mark reads. Go stores a new goroutine's closure
through its write barrier (`gostartcall`, `runtime/sys_x86.go`) and
for that reason leaves out the goroutines made after it listed the
stacks: "they begin life without any roots" (`gcMarkRootPrepare`,
`runtime/mgcmark.go`). Before 1.3.122 the sweep could free the block of
a `pas` statement's arguments while the routine waited in a queue, and
the routine started with what another allocation put there. A routine
whose nested routines use its variables keeps them in a block made at
each call, and copies into it its parent's link and each parameter they
use. A block made while a mark runs is one that mark never reads, so
each of those copies is a store the collector hears of (1.3.123): the
stub of a pointer's store for a pointer, `Self` and the link, the
assignment of a string and of a dynamic array, the move of a record,
with the marks of its strings. Go moves a parameter a closure takes to
the heap with a typed move (`paramsToHeap`,
`cmd/compile/internal/ssagen/ssa.go`) and keeps the barrier of a store
into an object it has just allocated when what it stores may be a heap
pointer (`needwb`, `cmd/compile/internal/ssacompile/writebarrier.go`).
Before 1.3.123 the copies were machine moves: the sweep could free what
the call alone named while the closure held it, and a closure that kept
a `const` string shared its caller's characters with no mark of it, so
what the caller wrote into its variable afterwards showed through the
closure. Allocations
made during the trace survive that cycle. Before termination the
collector follows scheduler events since the cut, including routines
that ran and parked again.

The scheduler and collector use the same 65,536 hints to suppress
duplicate notes. They index the table by the low 16 bits of
`(G shr 10) xor (G shr 26)`. Consecutive routine records start at least
1,360 bytes apart. Indexing by KiB groups their hints on a few pages.
A match requires the complete address. A collision can add a duplicate
note. The collector clears the matching hint on consumption so the
next dispatch can add a fresh note.

Those events are a list the scheduler writes. Whoever makes a routine,
readies one or gives one a thread notes it there: a place is taken with
one atomic add and the routine is written in it afterwards. A thread
that runs routines is never stopped between the two. The thread that
polls while it is idle, a thread that takes a last look before it
sleeps and the monitor are not stopped at all, and they ready the
routines the descriptors wake: Go's own do the same, and `injectglist`
"can run concurrently with GC" (`runtime/proc.go`). So the collector
reads the list as Go's `spanSet` is read (`runtime/mspanset.go`, whose
`pop` loads a place again until its `push` has stored it, and clears
it): a place that was taken and is still empty is waited for, a place
that was read is cleared, the collector's own entries take their places
with the same add, and the count goes back to zero only when every
place taken has been read, with a compare-and-swap (1.3.124). Before
1.3.124 the collector read the count and the places as if nothing wrote
them while the world was stopped, and wrote its own entries at a count
it had read: a note between the two took the same place or left the
next one empty for good. A young mark that found a place never written
died of it, a nil pointer dereference in the unit of the heap, about
once in ninety runs of `examples/proxy -selftest 2000`; one that found
a place written in an earlier cycle read that routine and ended without
the one being noted. `testdata/gcrootnote` parks a routine on a
descriptor and makes it readable beside a young mark it holds open, or
just before a collection; under a debugger, on both machines,
`scripts/check_rootnote.py` holds the thread that readies the routine
between its add and its write, the monitor or the one that polls, and
lets it go when the collector waits for the place: after the last stop
of the mark for a place never used, in that stop for one used before,
at the first stop of the collection, and in the last stop of a mark
beside which 70,000 routines were readied, more than the list holds.
`scripts/check_rootlog.py` reads the assembly of the unit on both
machines: the count is loaded atomically and changes only by an atomic
add or a compare-and-swap. Clearing the places costs a stop about 2 ns
for each routine noted (`scripts/bench/gc/README.md`).
It rereads their saved registers and stacks. It claims parked routines
outside the stop for a long list and checks the remaining routines in
short stopped visits. If the scheduler log overflows, it checks all
routines this way and rebuilds the root set at the next cut. It drains
pending writes and resumes the program for any further tracing before
it tries to finish again.

A routine that a thread is running is read in the stop that ends the
mark, with all the others that run, and in no other (1.3.125). Every
start puts such a routine back on the list, so the short stops, which
read eight of them under their budget, found eight more at the next
one: sixteen routines 30,000 frames deep took 8,508 ms for 20,000
replacements each in 1.3.124, 8,461 of them stopped in their one young
mark (`scripts/bench/gc/README.md`). The short stops now read only the
routines that do not run. The stop that finds none of those left reads
the stack of every routine that runs, all in that stop; if it found
work, the program runs while that is traced and the stop is tried
again, as Go's `gcMarkDone` starts the world again when its stop finds
work left (`runtime/mgc.go`). That stop is as long as the stacks that
run are deep. Go reads no stack twice: its barrier tells the collector
of every pointer that a store erases, and of every pointer stored while
the routine's own stack is not yet read (`runtime/mbarrier.go`).
paslang's own code keeps the temporaries of the main block in globals
with no barrier and a prologue spills where no map says, so the stacks
that ran are read once more. `testdata/gcdeepstacks` runs sixteen such
routines beside young marks, with a stop budget of one nanosecond and
with the ordinary one.

A thread's record names the routine it ran last, and a routine that
went to sleep, or ended, stays named there while its thread finds
nothing else to run. Since 1.3.131 such a routine is not one that runs:
it is read once with the routines that wait, under their budget, and
not again in the last stop. Go clears the name wherever a routine
leaves its thread (`dropg`, `runtime/proc.go`). Here a stop takes the
running routines off their threads into the queue, and the name is what
says which ones it interrupted, so it stays and the routine's state
tells the two apart.

For stacks that could not be claimed, each stop visits up to 8,192
records under a half-millisecond budget. Idle Ms join the collector
to trace the heap. A worker puts half its pending blocks on the shared
stack and asks for help as its work grows (section 2.5). When a routine
needs its M, the worker hands its blocks to the other markers. The polling M helps for 64 drain iterations
between checks of the network and timers. Go's concurrent mark is
helped the same way by the Ps that are idle: `gcDrain` with
`gcDrainIdle` returns when `pollWork` finds something to run
(`runtime/mgcmark.go`, `runtime/proc.go`). The collection stops the
world once more to finish, and sweeps with the program running.
`HeapStat(14)` gives the most workers the mark had at once.

The write barrier uses a page index to recognize destinations outside
the stacks of routines that have stayed asleep. A concurrent mark updates the
index while it owns each selected parked stack. It indexes the remaining stacks
during their stopped root visits. Until the collector publishes the
completed index, a store to an unclassified destination records the
incoming value or requests a full root scan. If a routine runs or
moves its stack after the visit, the scheduler records it for the next
young collection. When rebuilding the index, the collector clears just the
occupied slots if there are at most 8,192. Larger indexes use a full
reset. This keeps unused pages of the 4 MiB table untouched in small
services.

Until the heap asks for a second full collection, the routine that
allocates runs them. Then the runtime makes a routine of its own for
the full collections that are due. The runtime opens its eventfd and
initializes the shared poller when it first needs this worker. If Linux
cannot provide the descriptors, the allocating routine continues to run
full collections and later cycles can retry. The worker has no number and is not
counted among the program's routines, the debugger does not list it,
it does not keep the program alive, and a deadlock is still reported
with it asleep. A program that never needs it has the two threads it
always began with.

`PASLANG_GCAUDIT=1` checks both kinds of collection. It follows every
young collection with a full trace from the same stacks and all the
globals, through old objects whole and not by their remembered pages,
and stops the program at the first young object that trace reaches and
the young collection did not, with the slot that names it: a store the
collector did not hear of. The stacks are the ones the young collection
read, those of the routines that ran since the last collection; a
routine that has not run names nothing young, but a word it no longer
uses may hold the address of memory since freed and given to a young
object, and an oracle that read it marked what the collection rightly
did not.

A full collection that marks beside the program is audited from its
other end. Before it marks, with the world stopped, the collector
traces everything the globals reach through the heap, keeps those marks
aside and clears them; when its own mark ends, every object of that
trace must be marked. One that is not lost its last pointer to a store
that did not hand it over, whether or not the program still holds it,
so the fault shows on every run and not only when the freed memory is
used again. The stacks are left out of that trace: what a stack alone
holds its routine may drop before the mark reads it. The audited mark
reads every global in its first stop, as the trace did.
`testdata/gcsnapshot` runs four routines that take cells of aged
shelves to their frames and erase them six ways while full collections
run one after another; with the erased pointer withheld from the
collector in the store of one value, in a block copy or in the
compiler's `Default`, the audit stops all ten runs of ten.

The same audit reads the routines that have not started when the mark
ends, which the trace from the globals cannot see: a routine cannot
drop what it has not taken, so its link and its two words must name
marked blocks. `GcProbeAuditedRoutines` counts them. In
`testdata/gcnewroutine` three makers fill arrays in their frames with
cells and closures that nothing else names and spin until a full mark
runs beside them, then hand each one to a new routine, as its first
word, as its second or as its link, and spin on until the mark has
ended, so that the routines wait to start. With the shade of all three
words taken out of `rt_pas`, or of any one of them, the audit stops
every run at that word. 1.3.121, which has no such audit, fails the
test where a routine reads a cell after something else was written in
its block: in the first rounds of every run with `PASLANG_GCPOISON=1`
and of most runs without.

And it reads the blocks made while the mark ran, which the mark does
not: when it ends, every pointer in such a block must name a marked
block or another block of the mark. `GcProbeAuditedBlocks` counts
them. In `testdata/gcboxparam` three makers hold in their frames
cells, objects, strings and records that nothing else names, spin until
a full mark runs beside them, and then give each one to a routine that
keeps it in a closure, as a pointer parameter, as `Self`, as a `const`
string, as a `const` record of two pointers or of a string and a
pointer, or behind the link of a routine made inside another, and clear
the place it came from. With any one of those stores made by the
machine again, or all of them, the audit stops every run on both
machines, and `scripts/check_boxparam.py` refuses the assembly.
1.3.122, which has no such audit, fails every run of the test, plain
and with `PASLANG_GCPOISON=1`: a closure finds what another allocation
put where its cell was, or the program dies reading it.

P748 adds `Publish` to the same test. Each maker transfers an existing
closure, bound method and interface into a record allocated during
the mark and clears its local references. The record now holds the
only references to three distinct objects. After the collection the
test calls all three and checks their results. The assembly check
requires one pointer barrier for each transfer.

`testdata/boxconst` holds the value of a kept `const` parameter against
the caller's later writes.

#### Pause accounting and bounded work at a stop

`HeapStat(19)` records the lifetime maximum in nanoseconds. As in Go's
`runtime/mgc.go`, one sample sums all global stops of a completed
cycle. It includes the wait for the other threads and the intermediate
restarts. The final stop is timed before the last restart. Time spent
tracing beside the application and sweeping after restart is outside
this figure. The maximum of individual stops from `GcProbeStops` can
therefore be smaller than the cycle pause.

A stop ends when its last worker reaches a safe point. Linux can leave
that worker in the queue of a CPU, behind a kernel thread that frees the
memory of a process that has ended, behind interrupts or behind another
thread of the same program. It has run too recently to be moved
(`task_hot` in `kernel/sched/fair.c`), so it waits there for up to a
millisecond while other CPUs are idle. Go waits with it
(`stopTheWorldWithSema`, `runtime/proc.go`). Since P893 (1.3.257) the
collector reads the CPU clocks of up to eight running workers 10 us
after the request and again 20 us later. Some may have run for less than
a quarter of that time. Most of those wait for the collector's own CPU,
so the collector yields it once. It moves each one that still did not
run to its own CPU, gives its mask back and yields again, which leaves
that CPU to the worker. A worker that sleeps may be among them and sleeps
on. `HeapStat(79)` counts the moves. In a pool of up to four Ps the
collector looks in the same way at the workers it waits for at the end of
a marking.

Since P918 (1.3.259) the collector goes on looking without a sleep for
the first 250 us of a stop, because a sleep of 50 us takes 100 with the
timer slack of Linux, and it helps each of the workers that have no CPU
in one look. It reads those clocks once more right after each reading.
Linux counts a running thread up to the reading, so a clock that stands
still belongs to a thread without a CPU or asleep, and then the collector
comes back after 8 us in place of 20.

The collector can be the one without a CPU. In a pool of two to four Ps
with a CPU each, the stopped workers offer their turn for a while before
they sleep. Every 16 turns one of them reads the collector's clock in the
same way, and brings the collector to its CPU, four times a stop at most.
The collector writes down the word and the value it sleeps on, so one
that waits for another worker stays. `HeapStat(80)` counts those requests. A
worker that has marked with the cycle waits like this again. Since P918
a worker that comes back from a system call into a stop looks as well.

The worker that looks can be on the very CPU that the collector waits for.
Then the move changes nothing, and a yield can come back at once
(`yield_task_fair`), so it sleeps after the request and leaves its CPU.
`/proc` would tell where the collector waits, but reading it took 36 us in
a traced stop, longer than the rest of the rescue. When other programs want that
CPU too, a later look from another CPU brings the collector away.

Somebody has to look when those workers sleep, and in larger pools, where
they do not offer their turn. Since P918 the first worker that goes to
sleep in a stop keeps watch, whether it was stopped, ran out of work or
waited without a P. The worker that reads the poller does so only when no
other one is awake (`PasGcPoll`). The watcher looks and then sleeps for 1
us, to which Linux adds its timer slack of 50 us. After five times, when
the stop has lasted some 250 us, each sleep is longer than the one before,
up to 320 us (`PasGcNap`). When no other worker is awake, the collector
sets a POSIX timer just before it asks for the stop, while the program
still runs (`GuardStop`). A worker that falls asleep between the two has
it set after the request. A stop that still waits after 10 us sets it when
none of the workers it waits for is running, and after that in any case,
for those that seem awake can sleep on a lock whose owner has no CPU. The
timer signals the monitor after 40 us and then every 100 us
until the stop ends. The signal interrupts the monitor's sleep, and the
monitor looks (`PasGcWatch`). Setting the timer and stopping it takes 1.4
us. If the kernel refuses the timer, or `PASLANG_ASYNCPREEMPTOFF=1` asks for
a program without signals, the monitor looks at its own pace.
The first stop of a program is watched like any other.

The cycle waits for its helpers in the same way (`CycleWait`), and only its
own worker may, for the clocks belong to that wait. The cycle names this
worker before the helpers can come in. Before 1.3.259 it did so after
waking them, and the thread that had run the cycle before could take itself
for the cycle's own. `PASLANG_GCVERIFY=1` checks it, and the turns case of
`testdata/gcsnapshot.paslang` changes threads between collections.

A thread that may use one CPU only, or not the one it is wanted on,
stays. A new thread or process inherits the mask of the thread that
makes it, so a mask is narrowed only under a bit of the exec lock, taken
without waiting. It excludes an execve, a fork and the program's own
calls that set or read a mask. A C library that makes a thread by itself
takes no part in this. `rt_newm` counts in the same word but excludes no
move, since P918, because the worker that makes a thread can be the one
without a CPU. A number in the heap state changes when a mask is narrowed
and again when it has been given back. `rt_newm` leaves that number in
the record of the new thread. If the thread finds another one, or an odd
one, it takes the mask of its maker before it does anything else
(`PasNewMask`). `scripts/check_stuckstop.py` crowds the CPU of a worker,
of the collector and of a worker that makes a thread on both machines.

The last 256 durations form a ring. `HeapStat(75)`, `HeapStat(76)` and
`HeapStat(77)` copy that ring under the heap lock and select the p50,
p95 and p99 on the reader's stack after releasing the lock. The rank
is the one from Go's `runtime/debug.ReadGCStats`. Each call reads a
fresh window. See [the pause workloads](../scripts/bench/gc/README.md#cycle-pauses).

The first refill links each active P cache under the heap lock. A
stop flushes only linked caches, including the tiny allocation cursor.
When a helper becomes idle without waking the collector, a short
retry loop lets the collector take that idle thread before sleeping.
For up to 256 root notes the collector clears their hint slots as it
consumes them. A larger cut clears every hint. The count resets only
after all reserved slots have been published and read.

Up to 16 global records with at most 1,024 words of typed storage
fit in a private snapshot. The collector copies those words during
the first stop, follows their descriptors after restart and rechecks
changed words at termination. Larger global sets retain the batched
visits. The caller suspended by `rt_gccollect` keeps its stack until
the collector returns, so the marker can read it alongside the
claimed parked stacks. A small pending list uses private storage.

Spans allocated during marking form a separate list. Each starts
empty and takes consecutive allocations until the final cache flush.
Its used prefix survives the cycle. The last stop joins the lists
through the saved tail. The sweeper fills the prefix bits under its
existing lock before consuming those bits. Diagnostic checks that
read the bits earlier still get them before the check.

### 3.4 What it gave, and what is open

Medians on an AMD Ryzen 7 4800H, the programs of `scripts/bench/gc`:

| | Rust 1.100.0 | Go 1.27.4 | paslang 1.3.106 | paslang 1.3.107 |
|---|---:|---:|---:|---:|
| global pause of a full collection, 100,000 parked routines, ms | none | 0.051 | 13.289 | 0.201 |
| 2,097,152 objects replaced, ms | 21.48 | 49.85 | 26.65 | 38.19 |
| 64-bit stores through a pointer, ms | 243.2 | 244.3 | 241.9 | 243.1 |
| byte stores through a pointer, ms | 371.9 | 385.1 | 385.1 | 386.6 |
| `Move` of 64 bytes, ms | 9.7 | 13.3 | 8.0 | 10.3 |
| `FillChar` of 64 bytes, ms | 9.2 | 39.9 | 7.0 | 9.5 |
| pointers and strings stored into the routine's frame, ms | 77.0 | 85.6 | 169.1 | 169.7 |
| pointers stored into a slice, ms | 86.7 | 119.3 | 115.3 | 503.3 |
| strings stored into a slice, ms | 30.0 | 66.9 | 146.2 | 631.4 |

The pause no longer grows with the routines that sleep, and replacing
objects is faster than in Go and slower than it was. The last two
rows are the price of the generations today, and they are open work: a pointer store calls `rt_gcstorep` where Go's compiler
writes one compare and a branch into the store itself
(`cmd/compile/internal/ssacompile/writebarrier.go`), and a string store
calls a routine of `pasheap`, as does a slice store. P748 changed
tracked routine, method and interface assignments to use one
`rt_gcstorep` call each. `scripts/check_twostore.py` counts these
calls and rejects a return to the block copy. The test belongs in
the compiled store, with the instructions
between the test and the store marked as a place where a signal must
not stop the routine, as Go marks its own.

`make check-gc-stores` runs `gcquietstore` and `gcsnapshot` in each
diagnostic mode and with all three combined. They check writes into
aged objects across young collections and audit the objects reachable
from globals at the start of a concurrent full mark.
`testdata/gchelp` checks the helpers of the mark: a helper that
drops what it holds when it leaves is caught on every run. The audit of
a full collection starts from the globals: a pointer that only a stack
held when the mark began, stored into the heap and erased there, is
outside what it can show.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation; with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
