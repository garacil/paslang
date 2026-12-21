# Identity of a reference to a live aggregate

The `identity` programs fill a 64-word local array from a seed, read the
whole array to produce the seed for the next call, and check its address
after both operations. In `global` mode a field in a global record holds
the typed pointer for the duration of the call. In `local` mode a field
in a local record holds it. The programs only compare the saved pointer.
A failed identity check exits with status 3. Rust's shared field is an
atomic pointer with relaxed loads and stores.

The `strings/record` programs hold a typed pointer to a local array of
64 strings while copying and scoring 4,096 inputs. They retain the last
64 strings with `ring` and all 4,096 with `all`. These inputs and
checksums are shared with the string-copy lifetime benchmark. The
holder is cleared while the declaring frame is still live. The original
three programs are in [the string-copy benchmark](../readplace/lifetime/).

Build and run from the repository root on GNU/Linux amd64 with x86-64-v3 support.

```sh
out=build/aggregate-identity
src=scripts/bench/aggregateidentity
mkdir -p "$out"
for stem in identity strings/record; do
    name=${stem##*/}
    paslangc -target amd64 -cpu v3 -o "$out/paslang-$name" "$src/$stem.paslang"
    GOAMD64=v3 go build -trimpath -o "$out/go-$name" "$src/$stem.go"
    rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust-$name" "$src/$stem.rs"
done
for lang in paslang go rust; do
    for mode in global local; do
        PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang-identity" "$mode" 65536
    done
    for mode in ring all; do
        PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang-record" "$mode"
    done
done
```

## Measurements on December 11, 2026

Whole-process milliseconds on a Ryzen 7 4800H, GNU/Linux amd64, using CPU 10
and one runtime processor. Each program ran twice to warm up and then
24 times in shuffled order. Values are medians, with the first and third
quartiles in parentheses. Both paslang applications used their own SDK
libraries. The Go compiler was 1.27.4 and rustc was 1.100.1 with LLVM
23.1.5. All three applications targeted x86-64-v3.

| Input | P782 | P783 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64-word array, one published call | 0.453 (0.436–0.524) | 0.427 (0.420–0.467) | 1.651 (1.539–1.965) | 0.796 (0.777–0.859) |
| 64-word array, 65,536 published calls | 15.606 (15.522–15.861) | 23.714 (23.480–24.231) | 17.562 (17.278–18.484) | 3.621 (3.575–3.787) |
| 64-word array, 65,536 local calls | 9.869 (9.743–10.134) | 9.880 (9.739–9.986) | 10.057 (9.861–10.319) | 3.631 (3.591–3.790) |
| 64 strings retained, array address published | 27.223 (26.655–27.834) | 27.454 (26.058–28.410) | 19.667 (18.653–21.090) | 4.991 (4.614–5.743) |
| 64 strings retained, original program | 5.850 (5.004–7.186) | 5.518 (5.072–6.026) | 20.582 (19.280–21.674) | 5.312 (4.969–6.707) |
| 4,096 strings retained, array address published | 42.858 (42.193–43.732) | 43.072 (42.546–43.715) | 25.882 (24.538–26.799) | 38.304 (37.761–39.295) |
| 4,096 strings retained, original program | 42.938 (42.388–43.920) | 42.751 (42.386–43.246) | 26.328 (24.460–27.062) | 38.634 (37.673–39.340) |

The 65,536-call checksum was `65536 490000440` in
both modes. With automatic collections held above the measured work,
P783 charged 33,554,432 bytes for the published arrays and 0 for local
arrays. Go allocated 33,554,432 bytes in
65,536 objects for publication and 0 bytes for
the local case. Rust requested 0 allocator bytes in either mode.
The linked P783 code allocates one 512-byte object in the published
function. The local function keeps the array in its frame. Go makes the
same placement decisions. Rust keeps both arrays in a native frame
and reloads the published pointer for comparison.

The string checksums were `4096 1389511872` for the ring and
`4096 2069217152` with all strings retained. Publishing the
array address makes paslang take the fresh-copy path for each row.
With 64 retained strings this charged 54,989,000 bytes during the
copy and scoring loops. The original program reuses displaced buffers.

## P785 string buffer reuse

The published and private arrays use the same inputs, retained lengths and checksums as above. Each cell gives the median whole-process time in milliseconds and the first and third quartiles over 24 shuffled rounds, after two warm-ups. These runs used CPU 10 on the same Ryzen 7 4800H, one runtime processor, default collection and x86-64-v3 on 2026-12-11.

| Array and retention | P783 | P785 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Published, last 64 | 33.493 (30.309–34.999) | 7.410 (5.944–9.245) | 28.399 (25.190–29.989) | 5.650 (5.442–8.550) |
| Published, all 4,096 | 47.850 (45.735–50.144) | 49.357 (45.398–51.543) | 53.966 (51.106–58.715) | 44.915 (42.543–47.668) |
| Private, last 64 | 7.978 (6.704–9.872) | 6.892 (5.698–9.804) | 28.357 (25.785–32.680) | 6.833 (4.967–8.216) |
| Private, all 4,096 | 48.010 (45.225–51.016) | 48.758 (46.938–52.333) | 55.107 (52.918–58.168) | 43.984 (40.484–46.411) |

With the address published and the last 64 copies retained, peak RSS fell from 18,736 to 3,504 KiB and median minor faults from 5,444 to 912. Separate runs with collection held above the measured work charged 54,989,000 and 1,744,096 bytes respectively. With all copies live, the corresponding charges were 54,989,000 and 54,989,000 bytes.

## P786 integer array fill

Run each executable with `phases 65536` to time the 64-word fill and score separately. Each batch fills up to 128 distinct arrays from known seeds, then scores every array. Outside both intervals, every word and score contributes to a digest. The original `local` and `global` modes still feed each score into the next call. Their timings include startup and the identity check.

Native x86-64-v3 on the Ryzen 7 4800H, CPU 10, one runtime processor, 2026-12-11. Medians in milliseconds, with first and third quartiles over 24 shuffled rounds, after two warm-ups.

| Input or timed interval | P785 | P786 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 65,536 arrays of 64 integers, fill phase | 6.509 (6.471–6.601) | 3.085 (3.069–3.103) | 6.452 (6.422–6.521) | 2.830 (2.813–2.849) |
| 65,536 arrays of 64 integers, score phase | 2.751 (2.716–2.790) | 2.778 (2.724–2.850) | 2.771 (2.737–2.827) | 1.460 (1.448–1.468) |
| 65,536 arrays of 64 integers, pointer held locally | 9.858 (9.708–10.019) | 6.019 (5.972–6.208) | 9.960 (9.862–10.168) | 3.640 (3.580–3.737) |
| 65,536 arrays of 64 integers, pointer held globally | 23.462 (23.290–23.638) | 19.846 (19.534–20.243) | 17.659 (17.188–18.420) | 3.662 (3.570–3.971) |

The width controls use the same source with only the array width changed. Their entries are milliseconds spent in the fill phase.

| Arrays × width | P785 | P786 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 65,536 × 4 | 1.058 | 1.048 | 1.098 | 0.791 |
| 65,536 × 67 | 6.813 | 3.266 | 6.750 | 2.885 |
| 4,096 × 1,027 | 6.711 | 2.784 | 7.091 | 2.586 |

The scalar fallback handles any remaining elements. The original end-to-end programs perform the fill and the score in sequence. The batched phase timings use independent seeds and therefore cannot be added to reproduce the end-to-end times.

## Shift and XOR on December 16, 2026

On a Ryzen 9 5950X running GNU/Linux amd64, each session used CPU 10,
one runtime processor and x86-64-v3. Each of the six possible orders ran
four times after two warm-ups. The table shows median milliseconds for
`phases 65536` in the score interval, with the first and third quartiles
in parentheses. Go was 1.27.5 and rustc was 1.100.1 with LLVM 23.1.7.

| Session | paslang before P838 | P838 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 1 | 2.213 (2.200–2.231) | 0.615 (0.612–0.622) | 2.413 (2.393–2.424) | 0.889 (0.886–0.896) |
| 2 | 2.218 (2.200–2.227) | 0.623 (0.616–0.630) | 2.405 (2.388–2.421) | 0.893 (0.886–0.897) |

Go and the earlier paslang loop shifted the running result for each word.
Rust grouped four words. The new AVX2 loop reads all 16 words in a group,
shifts each by its distance from the end, and folds the seed into the
next group. Both sessions produced `65536 837777878`. The local and
global programs both produced `65536 490000440`. Their whole-process
times still include the dependent fills and pointer handling.

## Packed integer fill

The fill recurrence also describes its own successive differences.
With seed `s`, multiplier `a`, index `i` and bias `b`, the first
difference is `d = (a - 1)*s + i + b`. Each subsequent difference
is `a*d + 1`. All arithmetic here is modulo the power of two selected
by the low-bit mask. This gives each output the form `s + f*d + c`,
where `f` and `c` depend only on the lane, multiplier and mask.

With AVX2, paslang computes sixteen consecutive residues using two
packed multiplies, masks them and widens them to 64 bits before storing.
The four-word scalar loop handles remaining groups on both targets.
The original body handles the final one to three words. The benchmark
still reads every generated word outside the fill and score intervals.

For the width controls, change only `Width`, `width` or `WIDTH` in the
corresponding program. The expected results below come from a separate
scalar recurrence. Run the same programs with `-cpu base` and `-cpu v3`
to compare the four-word and packed loops on AVX2 hardware. The
`-checkptr` control also disables grouping and retains checked accesses.

| Width | Arguments | First output line |
| ---: | --- | --- |
| 4 | `phases 65536` | `65536 410648583` |
| 64 | `phases 65536` | `65536 837777878` |
| 67 | `phases 65536` | `65536 1175150038` |
| 1,027 | `phases 4096` | `4096 1962651248` |

## Serial calls through a local holder on December 16, 2026

The 64-word fill and reduction now run together with all 65,536 seed
dependencies and the original identity check. The table gives elapsed
milliseconds for the whole process, including startup and teardown.
Each session used two warm-ups and 24 rounds in balanced order on
Ryzen 9 5950X logical CPU 10, GNU/Linux amd64, x86-64-v3, one runtime
processor. The controls used Go 1.27.5 and Rust 1.100.1.

| Session | paslang median (Q1–Q3) | Go median (Q1–Q3) | Rust median (Q1–Q3) |
| --- | ---: | ---: | ---: |
| 1 | 4.603 (4.594–4.614) | 10.757 (10.725–10.818) | 5.115 (5.090–5.126) |
| 2 | 4.598 (4.592–4.611) | 10.730 (10.711–10.772) | 5.106 (5.095–5.122) |

All three programs returned `65536 490000440`. In a separate control
with inlining disabled, paslang still called all three functions and
took 4.655 and 4.647 ms. At the default setting it inlined the pointer
comparison and kept both array operations as calls. The local program
charged zero bytes to the heap with either setting.

Run `make -j$(nproc) check-aggregateidentity` to check the original
program, a deliberately wrong pointer and a separate allocation probe.
The probe reads heap counters around the calls with automatic collection
disabled. The relocation tests in `testdata/typedidentity.paslang` also
keep a second array alive after its declaring function returns.

## Serial calls through a private global holder on December 16, 2026

The same machine and protocol as the local comparison above gave these
whole-process times for `global 65536` in milliseconds. Each row used
two warm-ups and 24 timed rounds with all six orders equally frequent.
All runs returned `65536 490000440`.

| Session | paslang median (Q1–Q3) | Go median (Q1–Q3) | Rust median (Q1–Q3) |
| --- | ---: | ---: | ---: |
| 1 | 3.428 (3.417–3.441) | 14.710 (14.653–14.809) | 4.952 (4.943–4.968) |
| 2 | 3.425 (3.418–3.427) | 14.671 (14.635–14.820) | 4.945 (4.937–4.955) |

The preceding compiler took 12.542 and 12.548 ms. Three separate builds
isolated the costs. Reusing the storage took 10.45 ms, also omitting
the two write barriers took 5.43 ms, and clearing the 512 bytes with
sixteen AVX stores took 3.42 ms. The local control still took 4.59
and 4.60 ms. The separate fill and score phases took 0.95 and 0.62 ms.

The compiler must prove that a private program routine is called only
directly from the main block, that the first and last stores publish
and clear the same typed field, and that no observer can retain or
inspect the address outside this use. The field still holds a typed
pointer and the code still reloads it. A private, fixed array of up to
4 KiB of scalar elements is reset on entry. Its address remains valid
when the stack moves. Both the old and new field values are either nil
or a static address. The collector has no heap reference to shade.

With automatic collection disabled, the call interval charged zero heap
bytes for both one call and 65,536 calls, down from 8,192 and 33,554,432
bytes respectively. Go charged 512 and 33,554,432 bytes. Rust charged
zero for both. With normal collection the median peak resident size of
the original paslang program fell from 6,168 to 1,688 KiB for 65,536
calls. Minor faults fell from 1,650 to 48. A separate counter probe
measured eight collections and 1.07 ms of pauses before the change and
zero collections after it.

`make -j$(nproc) check-aggregateidentity` checks the emitted stores,
reset across calls, forced stack growth and collection. Escaping pointers,
other readers, aliases, recursive and indirect calls, worker launches
and exceptional control flow exercise ordinary heap allocation. It
also verifies unaligned constant fills through the 512-byte boundary.

## Four-word fills on December 17, 2026

Change only the width constant from 64 to 4 in each identity source.
Build as above and run `phases 65536` with both runtime limits set to 1.
The programs fill batches of 128 rows and score them in a separate
interval. All three printed `65536 410648583`. The table gives only the
fill interval in milliseconds, with medians and first and third quartiles.

The Ryzen 9 5950X ran each program on CPU 10 with its sibling idle.
Each series used two warm-ups and 24 balanced rounds in shuffled order.
The first two included the preceding compiler. Two further series used
only the current builds. All used x86-64-v3, Go 1.27.5 and Rust 1.100.1
with LLVM 23.1.7.

| Series | Before | paslang | Rust | Go |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0.389 (0.383–0.397) | 0.161 (0.153–0.165) | 0.168 (0.167–0.173) | 0.325 (0.310–0.335) |
| 2 | 0.393 (0.385–0.404) | 0.154 (0.152–0.165) | 0.168 (0.167–0.168) | 0.328 (0.317–0.343) |
| 3 | — | 0.157 (0.153–0.164) | 0.168 (0.167–0.172) | 0.325 (0.317–0.336) |
| 4 | — | 0.159 (0.153–0.163) | 0.168 (0.167–0.175) | 0.327 (0.311–0.339) |

Rust folds the four steps into independent expressions and packs their
results. Go retains a counted loop. The paslang compiler now computes
each coefficient and offset at compile time. AVX2 evaluates all four
expressions together, leaving the high half of each word zero for a
single 32-byte store. For this input the older grouped loop spends more
time preparing the run than computing its one group.

The optimization requires a complete fixed four-word fill with a private
seed. A dynamic bound or an observable final seed still needs the ordinary
loop machinery. The longer controls took 0.957–0.958 ms for 64 words,
1.132–1.134 ms for 67 words and 1.292–1.294 ms for 1,027 words (4,096
rows for the last control). Their quartiles overlapped the preceding
build. The arm64 runs under QEMU checked results only.

## Retaining one batch of strings

P835 measures the `strings/record` programs above and the
[private control](../readplace/lifetime/). Both copy 54,637,568 bytes
from 104 templates in 64 batches. The published case also saves,
compares and clears a typed pointer to the row array. The final traversal
prints `4096 1389511872` for `ring` and `4096 2069217152` for `all`.

On December 20, 2026 the Ryzen 9 5950X ran Linux amd64 with boost off.
Build both sets as above for x86-64-v3 with Go 1.27.5 and Rust 1.100.1
(LLVM 23.1.7). Pin the parent and children to CPU 10. Set both runtime
processor limits to one. Each series starts with two warm-ups per
executable, then runs the 24 permutations of the four builds twice.
The second series reverses the order. To run one sample, adapt the
[native parent](../readplace/copies/launch.c) for one argument.
It reports nanoseconds, minor faults, major faults and peak KiB.

```sh
out=build/aggregate-identity
sed 's/argc != 5/argc != 3/' scripts/bench/readplace/copies/launch.c |
    cc -x c -std=c17 -O2 -Wall -Wextra -Werror -o "$out/launch" -
PASLANG_MAXPROCS=1 GOMAXPROCS=1 taskset -c 10 "$out/launch" "$out/paslang-record" ring
```

Times include process launch, initialization, copying, scoring and
exit. Each cell gives the two medians in milliseconds.

| Array and results retained | Before P835 | P835 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Published, last 64 | 3.608 / 3.649 | 2.612 / 2.614 | 5.506 / 5.443 | 3.693 / 3.690 |
| Private, last 64 | 3.595 / 3.594 | 2.591 / 2.629 | 5.550 / 5.550 | 3.672 / 3.677 |
| Published, all 4,096 | 13.566 / 13.451 | 13.620 / 13.511 | 9.802 / 9.802 | 30.690 / 30.249 |
| Private, all 4,096 | 13.137 / 13.113 | 13.125 / 13.117 | 9.807 / 9.781 | 30.196 / 30.011 |

Before P835 the middle halves of the published ring times overlapped
Rust's. In the first series they now span 2.577–2.794 ms for Paslang,
3.659–3.772 ms for Rust and 5.426–5.583 ms for Go. In a separate
24-round run, the Paslang median fell from 906 to 313 minor faults
and peak RSS from 3,608 to 3,464 KiB. With transparent huge pages
disabled for the children, the ring took 3.483 ms in Paslang,
3.742 ms in Rust and 9.324 ms in Go.

The Go binary allocates and calls `runtime.memmove` for each clone.
Rust's `String::clone` allocates and calls `memcpy`, then the consumer
moves the descriptor and drops the displaced string. Paslang still
rotates 128 buffers and keeps the write barriers. A debugger trace
confirmed 4,096 payload copies in each binary. With P835 the templates
and 65 destinations fit in one 2 MiB mapping on this machine.
The other 63 destinations use the heap. No additional heap bytes
were charged after batch two and no collection ran during the ring.

P835 used the ordinary heap for more than one batch. Go led both
all-live controls in that run. The middle halves of the
two Paslang builds overlapped in each of these controls. ARM64 under
QEMU checked correctness only. Run `make -j$(nproc) check-exclusivecopy`
for both architectures, including stack relocation, collection,
unwinding, aliases and a reader in another pasroutine.

## Retaining all string copies

P836 keeps all 4,096 results alive. Run the same programs and native
parent as above with the argument `all`. Each executable still prints
`4096 2069217152`. The two `ring` controls print `4096 1389511872`.

The Ryzen 9 5950X ran Linux 7.3.8 on December 21, 2026 with boost off
and transparent huge pages enabled. Both series used CPU 10, one
runtime processor, x86-64-v3, Go 1.27.5 and Rust 1.100.1 (LLVM 23.1.7).
Each cell gives the two medians in milliseconds from launch through
exit. Each series used two warm-ups and 48 measured processes per
build and case, with every order twice. The second reversed the first.

| Array and results retained | Before P836 | P836 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Published, all 4,096 | 13.545 / 13.522 | 7.325 / 7.283 | 9.838 / 9.813 | 29.959 / 29.911 |
| Published, last 64 | 2.591 / 2.602 | 2.627 / 2.628 | 5.441 / 5.431 | 3.719 / 3.668 |
| Private, all 4,096 | 13.148 / 12.938 | 7.035 / 6.971 | 9.817 / 9.657 | 29.948 / 29.396 |
| Private, last 64 | 2.564 / 2.585 | 2.584 / 2.554 | 5.561 / 5.516 | 3.715 / 3.670 |

For the published array with full retention the first series had
interquartile ranges of 7.282–7.371 ms in Paslang, 9.730–9.935 ms
in Go and 29.767–30.116 ms in Rust. The two Paslang builds overlapped
in the ring controls. A separate 24-round run with full retention
put Paslang's median minor faults at 104, down from 3,252, and its
peak RSS at 55,760 KiB, down from 59,352 KiB.

Go calls `runtime.mallocgc` and `runtime.memmove` for each clone.
Rust allocates in `String::clone` and calls `memcpy`. Paslang groups
the private payloads into a 54 MiB mapping and keeps the original
descriptor writes and barriers. A debugger trace found 4,096 disjoint
destinations and 54,637,568 bytes copied in each executable. Publishing
the array still adds a 1,024-byte heap object and two pointer stores
around the passes. The published case took about 0.3 ms more than
the private control. That difference includes the change in placement.

In 36 separate instrumented runs, the median number of collections
from template construction through the final traversal went from five
to zero. Median cumulative pause time in that interval fell from
1.10 ms to zero. The mapping is charged separately from heap allocations.
The [storage rules](../../../docs/GC.md) describe the limits and cleanup.
Run `make -j$(nproc) check-exclusivecopy` to test both architectures.
ARM64 under QEMU checked correctness only.

With transparent huge pages disabled only in the child processes,
two further series of 24 rounds put the published case at
29.016 / 29.752 ms in Paslang, 33.314 / 34.230 ms in Go and
29.110 / 29.889 ms in Rust. Both middle halves overlapped Rust's.
Treat these as parity. The table above uses the host policy throughout.
