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

Build on Linux amd64 from this directory.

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
Paslang reloads its array parameter's address at each element. In the
select workload Rust converts one selected general register and Go
converts separately in the two arms. The compiler assembly, ELF
disassembly and REA/Ghidra instruction and procedure views were compared.
Ghidra omitted the floating-point accumulator from the recovered paslang
sweep. The ELF instructions and both printed fingerprints establish the
loop operations and the result.
