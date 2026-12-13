# Signed integer to Double

The sweep converts 4,096 signed 64-bit samples to binary64 in array order
and adds them to a running sum. Each of 8,192 passes carries its sum into
the next, giving 33,554,432 conversions and additions. The first twelve
samples cover both signed limits and representable integers and halfway
cases around ±2⁵³. The rest depend on the command-line argument count.
The programs print a rotate/XOR fingerprint of the twelve converted
binary64 values, then the final sum's binary64 bits, both as signed decimal
integers. With no arguments the expected output is

```text
8872871424948461598
4874565504726202168
```

With one argument the second line is `4874565504728011744`.
The timed loop contains neither instrumentation nor a volatile access.
Disassembly confirms all three compilers still convert every sample in
each pass and preserve the sequential order of the additions.

Build on GNU/Linux amd64 from this directory.

```sh
paslangc -cpu v3 -o ./isolated-pas inttodouble.paslang
GOAMD64=v3 go build -o ./isolated-go inttodouble.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o ./isolated-rust inttodouble.rs
```

On 2026-12-08, the sweep and the one-million-receive workload in
`../selectrecv` ran on logical CPU 10 of a Ryzen 7 4800H, Linux
6.18.67-1-lts. Each binary ran alone, with `PASLANG_MAXPROCS=1` and
`GOMAXPROCS=1`. Each workload had four warmups and 24 timed processes per
binary. The order rotated by one position per round and reversed every
four rounds. Wall time includes process startup and output collection.
Every process matched the expected output. Rust used LLVM 23.1.5 and
the select program used crossbeam-channel 0.5.15.

| Compiler | Sweep median ms (range) | Select median ms (range) |
|---|---:|---:|
| paslangc 1.3.135 | 27.148 (26.865–28.634) | 34.699 (32.111–46.845) |
| paslangc 1.3.136 | 27.183 (26.985–27.579) | 34.648 (33.096–45.285) |
| Go 1.27.4 | 27.006 (26.293–27.993) | 82.470 (80.730–84.993) |
| rustc 1.100.1 | 25.218 (24.886–26.682) | 42.189 (40.814–43.870) |

The two paslang timing ranges overlap in both workloads. Rust completed
the sweep 7.2% sooner than the candidate at the median. Paslang had the
lowest median for the buffered select.

The v3 sweep in paslang reads an array element directly with a six-byte
`vcvtsi2sdq` and accumulates in XMM8. The previous compiler loaded the
integer into RAX, cleared XMM0, then converted. The same change reduces
the select's conversion from twelve bytes to six for a stack receive slot.
The v3 sweep's object-code section fell from 298 to 260 bytes including
internal alignment, and the select routine from 452 to 446. Base amd64 uses
`xorps` and a memory-source SSE2 conversion. Its sections are 263 and 449
bytes. Both arm64 assembly files matched the preceding compiler and both
programs produced the expected output under QEMU.

In the isolated sweep Rust uses memory-source VEX conversions with eight
ordered scalar additions per loop trip. Go loads each integer into a
general register, clears the destination with `xorps`, then converts it
with SSE2. Go and Rust keep the array base available throughout the loop.
That paslang release reloaded its array parameter's address at each element. In the
select workload Rust converts one selected general register and Go
converts separately in the two arms. The compiler assembly, ELF
disassembly and REA/Ghidra instruction and procedure views were compared.
Ghidra omitted the floating-point accumulator from the recovered paslang
sweep. The ELF instructions and both printed fingerprints establish the
loop operations and the result.

## Ordered reductions

The compiler now reads eight successive elements through one array cursor
and advances it by 64 bytes. All eight additions feed the same binary64
sum in source order. The proof covers the whole ascending range in a
routine eligible for asynchronous preemption. A cooperative routine
checks at each run of at most 1,024 elements. Short runs, remainders and
failed range proofs use the ordinary scalar path. On x86-64-v3 each
conversion takes its operand from memory and `vaddsd` writes the sum. For
this accumulator the VEX addition takes four bytes, the legacy SSE2 form
five. Base amd64 uses SSE2. Arm64 loads each signed integer, converts it
with `scvtf` and adds it with `fadd`.

On 2026-12-09 (Europe/Madrid), the same sweep ran on CPU 10 of the Ryzen
7 4800H. Each process used one processor. Six binaries ran alone in
rotating order with six warmups and 24 timed processes apiece. Every
process printed the expected bits. This comparison used the whole-range
development build with legacy SSE2 additions and the preceding release's
SDK libraries.

| Implementation | Process wall time, median ms (range) |
|---|---:|
| Previous paslang release | 27.119 (26.868–28.272) |
| Stable array base, one element per trip | 27.132 (26.943–28.515) |
| Eight elements per trip, base reloaded for every element | 27.167 (26.991–28.282) |
| Stable cursor and eight elements per trip | 27.128 (26.955–28.442) |
| Go 1.27.4 | 27.125 (25.935–27.928) |
| Rust 1.100.1, LLVM 23.1.5 | 24.971 (24.823–26.405) |

The scalar base control used a compiler build that kept the array
parameter in a register. The eight-element reload control used the
whole-range build's assembly with the parameter reloaded from the frame
for each conversion. The four paslang ranges overlapped. Neither change
produced a measurable end-to-end speedup in this single dependent sum.

A separate comparison timed only the 8,192 passes with a monotonic clock.
The paslang sweep's object code matched the uninstrumented binary.
Keeping the cooperative chunk size in the asynchronous sweep took
24.460 ms at the median. Using the whole range took 24.431 ms. Go
took 24.358 ms with inlining and 24.365 ms with inlining disabled on
the sweep. Rust took 23.652 and 23.629 ms respectively. Both
non-inlined binaries contained a call to the sweep on every pass.

In another 24-round comparison the paslang sweep took 24.452 ms with
legacy additions, 24.450 ms with VEX additions and 24.446 ms with
Rust's instruction order and temporary-register use. The Rust executable
took 23.611 ms. A private diagnostic binary in which the newly created
monitor thread exited immediately took 23.773 ms with the same paslang
loop. A syscall trace of the ordinary binary counted 59 monitor sleeps
during one process. The monitor accounts for most of the measured gap
inside the loop on this single-CPU setup. The compiler retains scheduler
and collector preemption. Ghidra recovered the eight ordered additions in
Rust. Paslang's floating accumulator was absent from its decompiler view,
so the loop was checked against the ELF instructions and both printed
fingerprints.

### P775 scheduler monitor

On 2026-12-09 the same x86-64-v3 sweep ran on CPU 10 of the Ryzen 7
4800H, with one runtime processor, Go 1.27.4 and Rust 1.100.1.
Each development-build median below covers 24 independent processes per binary, rotating
the order and reversing it after each block. The two timing protocols
ran separately. Both output fingerprints matched on every run.

| Median milliseconds | Previous paslang | P775 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Whole process | 27.162 | 26.621 | 27.208 | 25.240 |
| Timed passes | 24.475 | 23.896 | 24.418 | 23.653 |

The monitor requested 59 sleeps in one trace of the previous release
and 12 in the candidate. Both requested the initial 20 µs scan. When
only one foreground routine was live, P775 combined the following 49
probes in a 980 µs wait. Preemption and standby polling kept their
deadlines. The arithmetic loop used the same eight ordered conversions
and adds. Go also used a monitor with an initial short-probe window.
Rust ran the computation on its main thread.

A separate run used blocking wait4 and a single 4,096-element pass to
distinguish launch and other fixed work from the long computation. In
48 rotated runs, median whole-process times were 2.399 ms for P775,
1.779 ms for Go and 1.304 ms for Rust. These include process launch,
input setup, one pass, output and process exit.

#### Installed SDK results

After the native and arm64 suites finished, the installed SDK ran the same
two timing protocols on CPU 10. Each binary had four warmups and 24 timed
processes per protocol. All runs produced both expected fingerprints.
The x86-64-v3 arithmetic loop had the same 358 bytes before and after P775.

| Median milliseconds | Previous paslang | P775 | Go | Rust |
|---|---:|---:|---:|---:|
| Whole process | 27.160 | 26.542 | 26.389 | 25.078 |
| Timed passes | 24.440 | 23.884 | 24.374 | 23.644 |

A separate service test used 64 Unix socket pairs. Each client exchanged
2,000 requests and replies of 64 bytes each. The two paslang releases’
elapsed-time ranges overlapped on both one and four processors.

In the one-pass startup experiment, the host’s transparent huge page
policy was `always`. A diagnostic run found 10,240 KiB of anonymous huge
pages in the writable mapping containing the runtime’s static data. Peak
resident memory reported by the child was 10,532 KiB. Disabling huge
pages for that process reduced the peak to 340 KiB. Across 48 interleaved
runs per setting, the same installed one-pass binary took 2.401 ms at the
median under the host policy and 0.504 ms with the process override.
Selective huge-page use at startup remains open in P239.

### Transparent huge pages at startup

On Linux with transparent huge pages set to `always`, the first store
into a sparse collector or scheduler table could allocate a 2 MiB page.
P239 gives these two sets of tables `MADV_NOHUGEPAGE` before the runtime
stores its argument count. Full heap chunks retain their own huge-page
policy. The assembly and disassembly show the two advice calls at process
entry. Rust's executable has 194 bytes of BSS and Go has 219,744 bytes of
BSS including pointer-free data. The previous paslang executable reserved
about 16 MiB for collector and runtime storage.

The same three programs ran on CPU 10 of the Ryzen 7 4800H on 2026-12-09.
One build kept all 8,192 passes. A second changed the pass count to one
in each source to expose startup cost. Every process printed the expected
bits. Each median covers 48 interleaved runs with the host's default page
policy. The compilers used the x86-64-v3 settings above.

| Compiler | One pass, median ms | Full sweep, median ms |
|---|---:|---:|
| paslangc 1.3.138 | 2.560 | 26.478 |
| paslangc 1.3.139 | 0.487 | 24.670 |
| Go 1.27.4 | 1.552 | 26.179 |
| rustc 1.100.1 | 1.038 | 25.076 |

In a separate 24-run check, the one-pass process's median peak resident
memory fell from 10,528 to 328 KiB. Disabling transparent huge pages for
the child gave 332 and 328 KiB respectively.
