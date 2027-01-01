# Kernels: one body per machine, written once

Every hot routine that a processor extension does better than the base
instruction set is written **once per machine** as a kernel with a fixed
contract, read from the manual and from Go, validated against an oracle,
and reused from then on. The program is compiled for a processor set
(`-cpu`, `paslangc --help flags`): the compiler calls the `Cpu` body or
the `Base` body of a word, and writes `popcnt`, the AVX2 vectors or the
SSE2 ones, directly. **Nothing is tested at run time**; a binary compiled
for a processor the machine is not dies with an illegal instruction, as
with `-march=native`. `-cpu base` compiles the base paths and `make check`
runs the tests both ways on both machines.

The portable MD5, SHA-1 and SHA-256 rounds use the compiler's `UInt32`
arithmetic directly. `Crc32Plain`, shared by IEEE and Castagnoli, keeps
its accumulator in `UInt32` while its length, index and eight-byte input
word remain `Integer`. The compiler can combine a shift and low mask
into ARM `UBFX`, and a shifted accumulator with a four-byte table read
into an amd64 memory `XOR` or an ARM shifted-register `EOR`. These forms
preserve the original read width, evaluation order and fault location.
`uint32legacy`, `uint32rotate`, `crc32width`, `uint32bounds`,
`uint32memxor` and `uint32tune`, plus the independent integer model and
ELF checks, exercise both architectures and CPU paths in `make check`.

A unit chooses its kernels where it is compiled. Every installed unit
has a base build and a build for its platform level (P143).
The platform levels are x86-64-v3 with AES-NI and PCLMULQDQ (`v3+aes+pclmul`, in the
directory `v3`; v3 alone has neither and pascipher's kernels need both,
P465) and ARMv8.2 with crypto (`v8.2+crypto`, in a directory of that
name), beside the base build. A program whose `-cpu` has
every feature of the level links the level's objects. The SHA-NI build
in `v3+sha` covers `pashash`, `pascipher`, `pasnist`, `pastls` and
`httpserver`. The compiler uses it when the target enables SHA and the
object is at least as recent as its fallback. The interface is shared
by all builds. A unit's `UpCase` of a string calls `PasUpperCpu` in a program
compiled `-cpu native` on an AVX2 machine and `PasUpperBase` under `-cpu
base`, as Go compiles every package at the program's `GOAMD64`.

The manuals: Intel's Software Developer's Manual and Arm's Architecture
Reference Manual (what each instruction does), Intel's optimization
manual, AMD's software optimization guide for family 19h and Arm's for
Neoverse N2 (what is fast on the machines we have: branch cost, loop
streams, unrolling, alignment). The kernels follow Go 1.23's assembly
for each machine (its license is in `LICENSE-GO`);
`scripts/asm_from_go.py` turns Go's arm64 syntax into GNU's.

| Kernel | What | Extension (`-cpu` name) | Base path | Test and oracle | Where |
|---|---|---|---|---|---|
| `Sha256BlocksCpu` | SHA-256 and SHA-224 rounds, N blocks, at most 1024 a call from `Sha256OfCpu` (P270) | amd64 SHA-NI with SSSE3 and SSE4.1 (`sha2 ssse3 sse41`: PSHUFB, PALIGNR, PINSRQ, PBLENDW, as Go's gate; no VEX moves, so no AVX); arm64 FEAT_SHA256 (`sha2`) | `Sha256BlocksPlain`, the 64 rounds written out | `testdata/hash1` against `scripts/hashmodel.py` (Python hashlib), FIPS 180-4 vectors | `src/lib/pashash.paslang`, after Go's `sha256block_{amd64,arm64}.s` |
| `Sha1BlocksCpu` | SHA-1 rounds, at most 1024 blocks a call from `PasSha1Cpu` (P270) | amd64 SHA-NI with SSSE3 and SSE4.1 (`sha1 ssse3 sse41`: PSHUFB, PINSRQ, PINSRD); arm64 FEAT_SHA1 (`sha1`) | `Sha1BlocksPlain`, 80 rounds written out | `hash1` | `pashash`, after `SHA1RNDS4`, `SHA1NEXTE`, `SHA1MSG1` and `SHA1MSG2` in the SDM vol. 2B (Go 1.23 has no SHA-NI body for SHA-1) and Go's `sha1block_arm64.s` |
| `Sha512BlocksCpu` | SHA-512 and SHA-384 rounds, at most 512 blocks a call from `Sha512OfCpu` (P270) | arm64 FEAT_SHA512 (`sha512`); amd64 none (no processor here answers for its SHA512 extension) | `Sha512BlocksPlain`, 80 rounds written out | `hash1` | `pashash`, after Go's `sha512block_arm64.s` |
| `FeMulCpu`, `FeSquareBlockCpu` | Curve25519 field product and repeated squaring for Ed25519 and X25519. Accumulate each full-width column with its incoming radix-2^51 carry. Keep the output limbs in registers until both inputs have been read. At most 128 squares per call. | amd64 BMI2 (`bmi2`), `mulx` with `add`, `adc` and `shrd` | Scalar Pascal `FeMulBase` and `FeSquareNBase` | `scripts/check_curve25519.py` against Python integers, plus `ed25519kat`, `x25519kat` and `x25519wyche` | `src/lib/pasfield25519.paslang`, after Go's `edwards25519/field/fe_amd64.s` and `fe_generic.go` |
| `P256MulCpu` | P-256 Montgomery field product and squaring with canonical inputs. | amd64 BMI2, with `mulx`, add-with-carry chains and a conditional final subtraction. | Generated Pascal `P256MulBase` and `P256SquareBase`. arm64 also uses those routines. | `nistwyche`, `nistsign` and the TLS server matrix. | `src/lib/pasnist.paslang`, after Go's `p256_asm_amd64.s` and the ring BMI2 product |
| `Crc32cCpu`, `Crc32cTriple` | CRC-32C (Castagnoli), at most 64 KiB a call (P270) | amd64 SSE4.2 `crc32` (`sse42`), three chains at once over pieces of 21504, 1344 and 168 bytes joined by shift tables built at first use (Go's `castagnoliSSE42Triple` with a longer group for large inputs, as in Rust crc32c; a PCLMULQDQ fold with Castagnoli's constants gave 18 and was dropped); arm64 FEAT_CRC32 (`crc32`) | the 256-entry table | `hash1` against RFC 3720's definition | `pashash`, after Go's `crc32_{amd64,arm64}.s` and `crc32_amd64.go` |
| `Crc32Cpu` | CRC-32 (IEEE, zlib), at most 64 KiB a call, the last piece keeping the 64 bytes of the folding (P270) | amd64 PCLMULQDQ folding (`pclmul`, `sse41`), 64 bytes and up; arm64 FEAT_CRC32 (`crc32`) | the table | `hash1` against zlib | `pashash`, after Go's `ieeeCLMUL` and Intel's paper on PCLMULQDQ CRC |
| `rt_xxh3` long path | XXH3 over 1 KiB blocks (maps, `XxHash3`), with rt_yieldpoint every 256 blocks (P271) | amd64 AVX2 (`avx2`); arm64 NEON, part of the base (one body, no choice) | the SSE2 stripes | `testdata/xxh3` against xxhash 0.8 | `src/compiler/pasemit.paslang`, `EmitXxh3X86` and `EmitXxh3Arm` |
| `Fma`, `PasFma`, `PasFmaS` | fused `a*b+c`, rounded once as Double or Single (P602) | amd64 FMA: `VFMADD213SD` or `VFMADD213SS`; arm64 baseline FP: `FMADD` | `PasFmaSoft`, integer-exact binary64 after Go math.FMA; `PasFmaSoftS`, binary64 with odd rounding before one binary32 rounding; selected at compile time | `fmafused`, `fmatarget`, independent rational bit oracle and linked-code/fault controls in `scripts/check_fma_target.py`, both targets and CPU paths | `src/lib/pasnum.paslang`, FMA lowering in `src/compiler/pasparse.paslang` |
| Signed integer to `Double` | Round a signed 64-bit register or memory operand to binary64 under the current rounding mode. | amd64 AVX (`avx`, including `v3`): `VCVTSI2SD` reads an idle register for the unused upper lane. Under register pressure it reads a freshly cleared destination. | amd64 SSE2 clears the destination before `CVTSI2SD`. arm64 uses `SCVTF`. | `testdata/signedtodouble`, exact binary64 patterns at signed limits and around 2^53, and `scripts/check_signedtodouble.py` | `pasemit`, `SignedToDouble`, `RealInto` |
| Four-word modular affine fill | Fold the four powers and offsets of a complete fixed array fill into constants when the seed and counter die on return. | On amd64 AVX2 (`-cpu v3` or higher), keep alternate dwords zero and write all four Integers with one unaligned store. | Base amd64 uses four independent scalar products. Arm64 uses NEON `mla`, masks, widens both halves and stores a pair of Q registers. Other loops retain the general paths below. | `testdata/affinefill.paslang` and `scripts/check_affinefill.py` compare both forms of the upper bound against a scalar oracle and check escaping storage, final state and failing bounds. | `pasemit`, `AffineLeaf` and `EmitAffineLeaf` |
| Modular affine fill over an integer array | Compute successive values of `s := (a*s + i + b) and mask` from their common seed and first difference. Store each machine integer in index order. | On amd64 with AVX2 (`-cpu v3` or higher), two packed multiplies compute sixteen residues. Mask before widening to 64 bits. | Both base targets compute groups of four using integer multiplies on amd64 and multiply-add on arm64. The original loop handles tails, unproved bounds, observable state and checked operations. Recompute the cursor at cooperative guards. | `testdata/affinefill.paslang` and `scripts/check_affinefill.py` check contents, aliases, failing bounds, grouped stores and preemption. | `pasemit`, `EmitAffineFill` and `AffineVectors` |
| Byte generation and table walks | Fill a slice with bytes from successive `x := a*x + b` steps, substitute bytes through a table or count them in integer bins. Process eight proved indices in order. | On amd64 with AVX2 (`-cpu v3` or higher), multiply and add eight sets of coefficients, shift by 1 through 24 and mask before packing. Advance the seed at full width. | Base amd64 uses integer multiplies and arm64 uses multiply-add. Table walks retain the original store order on both targets. The checked loop handles tails and failed bounds proofs. | `scripts/check_growth.py` compares the bytes and final state with a modular integer model and checks tails, repeated bins and shifted indices. | `pasemit`, `BytePass` and `EmitBytePass` |
| Logical shift and XOR | Fold `v := (v shr k) xor a[i]` over increasing 64-bit integer indices for constant shifts from 1 to 4. | With `avx2` (including `v3`), shift 16 words by their distance from the end of each group using `VPSRLVQ`. Combine the four lanes after the last group. | Base amd64 folds four words with scalar shifts. Arm64 pairs loads and uses shifted `EOR`. The original loop handles tails, unproved bounds, aliases and descending order. | `check-shiftxor` checks both targets against a serial integer model, including signed data and saved bounds. | `pasemit`, `EmitShiftXor` |
| Record field sum | Add four consecutive native Integer fields through the same pointer in a register. The result wraps at 64 bits. | AVX on amd64 folds the second half from memory. Arm64 uses LDP, ADD and ADDP. | SSE2 loads both halves unaligned. Different bases, gaps, narrower fields and checked pointers keep scalar loads. | `check_gc_new.py` runs `newloop` with high bits, mixed owners, repeated fields and a signed narrow field. | `pasemit`, `RecordSum`, `VecReduceX` and `VecSum64A` |
| Integer reductions | Combine a seed with every counter or every element of a proved range using `+`, `xor`, `and` or `or` in either direction. | Four independent vectors of 8-, 16-, 32- or 64-bit lanes. AVX2 on amd64 with `avx2` (including `v3`), NEON on arm64. | SSE2 on base amd64. Forward AVX2 sums, OR and XOR of 64-bit elements process 32 words per iteration, then an optional 16 and up to 15 with masked loads. Other cases finish with a scalar loop. Counter reductions use exact endpoint formulas in signal-preemptible routines. | `check-reductions` compares results and counters with a Python integer model, checks the emitted instructions and runs `testdata/reductions` for bounds, protected pages, aliases and cooperative stack movement. | `pasemit`, `FoldEndpoints`, `EmitArrayReduction`, `ReduceX86` and `ReduceNeon` |
| Ordered slice search | Find the first false comparison with a Double and an increasing index. | amd64 AVX and AVX2 use four comparisons, VMOVMSKPD and BSF. | The checked loop handles tails and invalid indices. | `testdata/realloops` checks unsorted slices, NaN, signed zeros, empty inputs and errors. | `pasemit`, `ScanDoubles` |
| Ordered quotients | Divide four slice elements by exact integer expressions and add in source order. | amd64 AVX and AVX2 use VCVTDQ2PD, VDIVPD and four VADDSD operations. | Original checked loop for large inputs and tails. | `scripts/check_quotientrun.py` compares result bits, state, aliases and bounds with an independent model. | `pasemit`, `QuotientRun` |
| Independent bounded recurrences | Evaluate four sequences with early exits. Keep the final ordered predicate and the effects of each iteration in order. | amd64 AVX and AVX2 track stopped lanes with a mask and VMOVMSKPD. | One to four scalar iterations restore the final state. The original loop handles dependent inputs. | `testdata/predicate` checks exits, unordered comparisons, callback order and dependencies. | `pasemit`, `PredicateGroups` |
| Packed record fields | Combine independent sums of squares and update two or three adjacent fields at a time. | amd64 AVX and AVX2 group two or four square roots with VSQRTPD. | Scalar last iteration and checked scalar fallback where dependencies or signs cannot be proved. | `testdata/realpacks` checks the field and temporary bits against the scalar results. | `pasemit`, `PackedFields` |
| Ordered sum over an integer array | Convert eight consecutive signed machine integers to binary64 and add each to the same accumulator in array order. | amd64 uses memory-source conversions with SSE2 or AVX. Arm64 loads each word and uses `SCVTF` and `FADD`. | Bounds proofs cover each complete group. Short runs, remaining elements and failing bounds use the scalar loop. Signal-preemptible loops use the proved range. Cooperative loops rebuild the cursor after each 1,024-element guard check. | `testdata/orderedsum`, exact bits across run boundaries, aliasing, bounds faults and cooperative preemption | `pasemit`, `EmitOrderedSum` |
| `PopCount` | bits set | `popcnt` | the SWAR count | `testdata/bitwords` | `pasemit`, `uoPopCnt` and `rt_popcntmem` |
| `PasUtf8BlocksCpu` | UTF-8 checked 64 bytes a block (RFC 3629, and I-JSON's noncharacters, RFC 7493 2.1): JSON's strings, SysUtils' strict encodings | amd64 AVX2 (`avx2`): simdjson's lookup4, `vperm2i128` and `vpalignr` for the bytes one to three back, three `vpshufb` nibble tables ANDed, `vpsubusb` for the third and fourth bytes, a block of ASCII by `vpmovmskb`; arm64 NEON, part of the base: `ext`, `tbl`, `uqsub`, `umaxv` | `PasUtf8BlocksBase`: SSE2's ASCII skip 64 bytes a step (four `movdqu`, `por`, one `pmovmskb`) then 16 with `bsf`, and Go's `utf8.Valid` automaton in compares (`Utf8ScanBase`); `PasUtf8Plain` the reference; `PasUtf8Valid` finds the exact byte with it and reads the tail through a padded block; `PasUtf8Valid` and `PasUtf8Feed` give either kernel at most 1024 blocks (64 KiB) a call, `Prev` carried between them, so the routine can be stopped between two (P269) | `testdata/utf8kern` (45 classes at every place of every length to 70 and around two blocks, four fillers, both modes, in three pieces: 1,144,832 cases; at the end of a page whose next is unmapped; and six classes around each edge of the slices of 64 KiB in texts of 200,000 bytes) native, base, arm64 max and base, against `scripts/utf8kern_model.py` (Python's strict decoder); `testdata/utf8slice` (a routine of 1 ms runs inside two calls of 256 MiB on one processor) | `passtr`, after simdjson 5.0.3's `utf8_lookup4_algorithm.h` and Go's `unicode/utf8` |
| `PasJsonIndexCpu` | JSON's structural scan, 64 bytes a block (P202, after simdjson 5.0.3's stage 1): each byte's class by two nibble tables (a comma, a colon, a bracket or brace, a space, a tab, line feed or carriage return, a control byte, an opening bracket or brace; exact, where simdjson's take 0Ch, 1Ah or FFh for operators too), the escaping backslashes by the borrow over the odd bits, the bytes inside strings by a prefix XOR of six shifts, the scalars' first bytes; the index (every quote, every operator and scalar start outside a string, every escaping backslash and control byte inside one) and the counts of the document's values, scalars and bytes | amd64 AVX2 with BMI1 and POPCNT (`avx2 bmi1 popcnt`, the x86-64-v3 build): two `vpshufb` for the class, `vpcmpeqb` and `vpmovmskb` for six masks, `andn`, `popcnt`, the index of a block of more than eight places a byte of its mask a step from `JFlatTab`, the places of each byte value (`vpmovzxbd` of its eight, `vpaddd` of the block's offset, one 32-byte store, the pointer moved by the byte's `popcnt`, P211), of fewer by `tzcnt` and `blsr` eight places a step (Zen 2: `andn` and `popcnt` one operation, `tzcnt` and `blsr` two, `shld` microcode, so a mask's carry is a shift and an or); a prefix XOR by `pclmulqdq` measured within the noise end to end (P211); arm64 NEON, part of the base: two `tbl`, `cmeq`, `cmtst`, `cmlt`, each mask by the AND of its bits' weights and three `addp`, two masks a register, the prefix XOR by `eor` with a shifted register, `cnt` and `uaddlp` for the counts into 64-bit lanes, `rbit` once and `clz` for the index | `PasJsonIndexBase`: SSE2's `pcmpeqb` per character (brackets and braces after an OR with 20h), `pminub` for control bytes, four `pmovmskb` a mask, counts by halves (SWAR) only when the scan wants them (`NoCount`), the escapes only in a block with a backslash or one escaped from the block before, the index past eight places from `JFlatTab` a byte a step (`movq`, `punpcklbw`, `punpcklwd` and `punpckhwd`, `paddd`, two `movdqu`, the count from `JFlatCnt`), of fewer by `tzcnt`'s encoding, which a processor without BMI1 runs as `bsf` (SDM vol. 2B 4-731; 2 operations where `bsf` takes 6 on Zen 2, P211); `PasJsonIndexPlain` | `testdata/jsonkern`: every length to 300 at every place to 63, two offsets (one near 2^32), the kernels in two calls; patterns across the blocks' edges (runs of backslashes and quotes across bit 63), outside and inside a string; a text that ends at an unmapped page; Plain against `scripts/jsonkern_model.py` (the definitions); each kernel again with no counts (`NoCount`, P211); native, base, arm64 max and base | `src/lib/pasjson.paslang` |
| `PasJsonEscIndexCpu` | the first byte of a string that JSON writes escaped: a quote, a backslash, a byte below 20h and, for HTML, `&`, `<`, `>` (P202); at most 64 KiB a call from `PasJsonEscIndex` (P270) | amd64 AVX2 with BMI1 (`avx2 bmi1`): two `vpshufb` of nibble tables, `vptest` 32 bytes a step from the string's start rounded down to 32, `vpcmpeqb`, `vpmovmskb` and `tzcnt` for the place; arm64 NEON: two `tbl`, `umaxv` 16 bytes a step, `cmtst` and `shrn` by 4 into a syndrome, `rbit` and `clz`; aligned blocks never cross a page, what lies outside the string is dropped | `PasJsonEscIndexBase`: SSE2's `pcmpeqb` and `pminub` 16 bytes a step, the HTML bytes ANDed with a mask of the mode, `tzcnt`'s encoding (`bsf` without BMI1, P211); `PasJsonEscIndexPlain` | `testdata/jsonkern`: every length to 200 at every place to 63, both modes; every byte at every place of a string; strings that end at an unmapped page and that begin after one | `pasjson` |
| `WordBoundCpu` | First signed key greater than or equal to a target in a B+ tree node. All 32 key slots are allocated. Clamp the first match to the number of live keys. | amd64 AVX2 and BMI1 (`v3`) use `vpcmpgtq`, `vmovmskpd` and `tzcnt` on the inverted mask. Arm64 NEON uses `cmge`, `uzp1`, `shrn`, `rbit` and `clz` on two sets of 16 keys. | `WordBoundBase` uses Pascal binary search. NEON is part of the arm64 base. | `testdata/treewide` checks every count, signed extremes, rank, deletion, replacement and pointers across collection. `tree2` checks splits, merges and ordered walks. | `src/lib/pastree.paslang` |
| `MemberRun` | Check and copy short JSON names and string values, up to 64 pairs. Return before an escape, non-ASCII byte or possible duplicate. | amd64 SSE2, with `vzeroupper` on AVX2 targets such as `v3`. Arm64 NEON compares signed bytes and reduces the mask with `umaxv`. | Both vector operations are available on their base CPUs. The Pascal path uses `Name` and `Add` for individual pairs and confirms possible duplicates byte for byte. | `testdata/jsonmembers` compares with the general sequence writer for all ASCII bytes and checks errors, buffer growth and concurrent writers. | `pasjson`, `TJsonWriter.Members` |
| `TrailingZeros`, `LeadingZeros` | the zeros below the lowest 1 and above the highest, the width for 0 | amd64 BMI1 `tzcnt` (`bmi1`) and `lzcnt` (`lzcnt`), which count a zero's width themselves (P261): `tzcnt` 2 ops of latency 2 against `bsf`'s 6 of latency 3 on Zen to Zen 3, the same as `bsf` on Zen 5 and Skylake; `lzcnt` 1 of latency 1 against `bsr`'s 6 of latency 4 (AMD's latency tables, Intel 336289-001); arm64 `rbit` and `clz`, part of the base | `bsf` over a sentinel bit, `bsr` with a `cmov` for 0 | `testdata/bitwords`, `testdata/cputune` (the `.s` of each processor) | `pasemit`, `EmitBitUn` |
| `VFmaF32`, `VFmaF64` | `a*b+c` in 128 or 256 bits | amd64 `fma` (`zen1`, `v3`) selects packed VFMADD231 or VFMADD213. AVX2 controls width independently. With both features, call-free V256 reductions whose variables fit in registers can process eight steps per branch, keeping the original order of operations. Arm64 uses NEON FMLA, including a scalar lane shared by both halves. | amd64 without FMA rounds twice as VMul then VAdd. Arm64 always fuses. | `check_vfma.py` compares with libm fmaf/fma and separate rounded operations. The 4 × 16 and 3 × 32 tiles check indirect stores and register use. | `pasemit`, `VecTreeX`, `VecTreeA`, `VecFmaLaneA`, `VecChoose`, `VectorLeaf` |
| `VSumF32` | Add opposite halves first for V256, then adjacent pairs, then the two pair sums in Single | AVX2 extracts the upper half, then VADDPS, VMOVSHDUP, VPSHUFD and VADDSS. Arm64 uses FADD and FADDP. | SSE2 ADDPS, PSHUFD and ADDSS. Arm64 baseline NEON. | `testdata/vfma` and the order-sensitive scalar model in `scripts/check_vfma.py` | `pasemit`, `VecReduceX`, `VecSumPairsX`, `VecSinkA` |
| `Prefetch`, `PrefetchWrite`, `PrefetchNTA` | Request a cache line without ordering accesses. Keep promoted values live when the address is safe to compute inline. Fold a constant byte offset into the hint when it fits. | AMD64 PREFETCHT0, PREFETCHW and PREFETCHNTA. Arm64 PRFM PLDL1KEEP, PSTL1KEEP and PLDL1STRM. | The processor may ignore the hint. Addresses requiring calls still use the ordinary call path. | `testdata/shmviews` and `scripts/check_service_units.py` | `pasemit`, `PromoStmtOK` and `PrefetchOperand` |
| `VSplat64` | Broadcast a word to two or four lanes | AMD64 AVX2 uses VPBROADCASTQ directly from an address or VMOVQ from the computed register followed by VPBROADCASTQ. | Two SSE2 halves for V256 on amd64 base and NEON on arm64. | `testdata/vectors` and `testdata/shmviews` check mapped data, parameters and arithmetic. | `pasemit`, `VecTreeX` and `VecScalarMem` |
| `VAdd64` and `VSum64` | Add or reduce 64-bit lanes modulo 2 to the power 64 | AVX2 on amd64 folds an unaligned direct memory operand into VPADDQ. For a sum, combine halves and shuffle the high lane down before one scalar transfer. | SSE2 loads unaligned operands separately and uses PADDQ and PSHUFD. Arm64 uses NEON. | `testdata/vecmore` and `testdata/shmviews` compare with integer sums, including a vector at byte offset eight. | `pasemit`, `VecTreeX` and `VecReduceX` |
| `RegExpr` fixed ASCII filters | Test 32 legal starts with byte pairs or their sums. Verify every hit in order. Anchored fixed ranges use 16 unsigned distances at a time. | amd64 AVX2 (`v3`) for V256. Arm64 NEON. | Two SSE2 or NEON halves, scalar checks for short input, ordered automaton for general expressions. | `scripts/check_regexpr.py` compares with Go on all four profiles, including short tails and false candidates. | `src/lib/regexpr.paslang` uses `VAdd8`, `VSub8`, `VCmpGtU8`, `VCmpEq8`, `VAnd`, `VOr`, `VMoveMask8`, `TrailingZeros`. |
| `V256` words | 32-byte vectors | AVX2 (`avx2`); `VShuffle8` SSSE3 (`ssse3`) | two SSE2 halves | `testdata/vectors`, `vecmore`, `vecpool` | `pasemit`, `EmitVecStmt` |
| Sets of 32 bytes | `+ - *` of two sets of up to 256 elements, `=`, `<>`, and `<=` and `>=` as subset tests; a set made one of another range | amd64 AVX2 (`avx2`): one `vpor`, `vpand`, `vpandn`, and `vptest` whose CF says the subset; SSE4.1 (`sse41`) `ptest` for the subset; arm64 NEON, part of the base (`orr`, `and`, `bic`, `eor` on two q registers) | two SSE2 halves, `pcmpeqb` and `pmovmskb` for the tests | `testdata/set256` against Free Pascal 3.2.2, native, `-cpu v2` and `-cpu base`, arm64 `max` and `base` | `pasemit`, `EmitSetBin`, `EmitSetConv` |
| Set walk and words | `for x in s`, the next element; `x - y` and the subset of sets of one word | BMI1 (`bmi1`): `tzcnt` and `blsr`, `andn` (whose ZF is the subset test); arm64 `rbit` and `clz`, part of the base | `bsf`, and `lea` and `and`; `not` and `and` | `testdata/set256`, as above | `pasemit`, `EmitSetFor`, `EmitSetBin` |
| `PasIndexByteCpu` | Find the first matching byte in `IndexByte`, `ReadLn` and `Pos`. Callers split long searches into runs of at most 64 KiB (P270). | On amd64 with AVX2, `vpcmpeqb` compares four 32-byte vectors. `vpor` and `vpmovmskb` rule out 128 bytes at once. On a hit, test the vectors in order and use `bsf` for the byte. ARM64 NEON combines two 16-byte comparisons in a 64-bit syndrome and uses `rbit` and `clz`. | `PasIndexByteBase` on amd64 uses the same filter over four 16-byte SSE2 vectors. On a hit, it joins the four masks in address order and uses one 64-bit `bsf` without rereading the group. Both amd64 paths keep short loads within one page. `PasIndexBytePlain` is the reference. | `testdata/strkern` covers lengths through 160 at every alignment through 33, plus repeated matches and page boundaries at lengths 255–385. `scripts/check_readchunks.py` checks line order across refills. | `src/lib/passtr.paslang` (P832, P866), Go's `internal/bytealg/indexbyte_amd64.s` and `indexbyte_arm64.s`, Rust's `core/src/slice/memchr.rs` |
| `PasMemEqCpu` | two runs of bytes equal: `Pos`'s check of the rest of a match, at most 64 KiB a call (a longer needle a slice at a time, P270) | amd64 AVX2 (`avx2`): two `vpcmpeqb` over 64 bytes a step; arm64 NEON: 64 bytes compared as words, then `ldp` 16 at a time | `PasMemEqBase`: SSE2's four `pcmpeqb` over 64 bytes, then 8 bytes a step and one load for the last 8; `PasMemEqPlain` | `testdata/strkern`, `strwords` | `passtr`, after Go 1.23's `equal_amd64.s` and `equal_arm64.s`; `Pos`'s search is written once for each body, `IndexOfCpu` and `IndexOfBase`, each calling its own kernels, so a program for the base links no AVX2 kernel (P268; `scripts/check_cpubin.py`) |
| `PasCmpByteCpu` | `CompareByte(a, b, n)`: the difference of the first bytes that differ (SysUtils' `CompareStr` and `CompareMem`); at most 64 KiB a call from `PasCompareByteCpu`, `CompareStr` and `CompareMem` (P270) | amd64 AVX2 (`avx2`): `vpcmpeqb` over 64 bytes a step, then 32, the last 32 read ending at the end, the equal mask inverted by `xor` (`not` sets no flag) and `bsf` for the place; arm64 NEON, part of the base: `cmeq`, `not`, `shrn` by 4 into a 64-bit syndrome of four bits a byte, `rbit` and `clz` | `PasCmpByteBase`: SSE2's `pcmpeqb` 16 bytes a step, the last 16 ending at the end; under 16 two 8-byte words and `bsf` of their `xor`, under 8 a byte at a time; `PasCmpBytePlain` | `testdata/strkern` (every length to 200 at every alignment of both runs, a byte above and below at each place, ending at a page's end, counts below 1) native, base, arm64 max and base; `cmpwords` against Free Pascal 3.2.2 | `passtr`, after Go 1.23's `compare_amd64.s` and `compare_arm64.s`, the place of the difference kept |
| `PasCaseCmpCpu` | SysUtils' `CompareText`, `SameText`, `AnsiCompareText`: the difference of the first bytes that differ once the ASCII letters of both runs are capitals; at most 64 KiB a call from `CompareText` (P270) | amd64 AVX2 (`avx2`): both 32-byte blocks made capitals as `PasCaseMap` makes them (`vpsubb`, `vpminub`, `vpcmpeqb`, `vpand`, `vpxor`), then `vpcmpeqb`, `vpmovmskb` inverted by `xor` and `bsf`, the last 32 read ending at the end; arm64 NEON, part of the base: `sub`, `cmhi` against 26, `and`, `eor`, then `cmeq`, `not`, `shrn` and `rbit`, `clz` | `PasCaseCmpBase`: the same on SSE2, 16 bytes a step; under 16 a byte at a time; `PasCaseCmpPlain` | `testdata/strkern` (bytes around the letters' ranges, the other run's case changed at random, a byte that differs as a capital at each place, every length and alignment) native, base, arm64 max and base; `sysutils1` against Free Pascal 3.2.2 | `passtr`; SysUtils chooses it with `{$ifdef CPU_AVX2}` (P148), so its level build takes the AVX2 body |
| `PasCaseMapCpu` | `UpCase` and `LowerCase` of a string: its ASCII letters' case bit flipped, at most 64 KiB a call (P270) | amd64 AVX2 (`avx2`): `vpsubb`, `vpminub` and `vpcmpeqb` mark the letters, `vpand` and `vpxor` flip bit 32, 32 bytes a step; arm64 NEON: `sub`, `cmhi`, `and`, `eor`, 16 a step | `PasCaseMapBase`: the same on SSE2, 16 bytes a step; `PasCaseMapPlain` | `testdata/strkern`, `strwords` | `passtr` |
| `rt_streq`, `rt_strcmp` | string `=` and `<>`, and `<`, `<=`, `>`, `>=` (the first differing byte, then the length), a chunk of 256 KiB at a time with rt_yieldpoint between two (P271) | amd64 AVX2 (`avx2`): `vpcmpeqb` 64 bytes a step, `vpmovmskb` and `bsf` (`tzcnt` on BMI1, P261) for the first difference, the highest differing bit of the last 8 bytes by `bsr`, or `63 - lzcnt` where the processor tuned for has it cheaper (`-tune`, Zen to Zen 3); arm64 NEON, part of the base: 64 bytes compared as words (`v16` on, no callee-saved register), `ldp` 16 at a time, `rev` to order the first differing word | SSE2's `pcmpeqb` 16 or 64 bytes a step, 8 a step and one load for the last 8, under 8 one load of each that stays in its page (the emitter writes the one `-cpu` asks for into the runtime) | `testdata/strcmpk` (every length to 150, equal, prefixes, a byte above and below at each place, 0 and 255) native, `-cpu v2`, base, arm64 max and base | `src/compiler/pasemit.paslang`, `EmitRuntime` and `EmitRuntimeArm`, after Go 1.23's `equal_*.s` and `compare_*.s` |
| Pointer reductions | Sum 1024 consecutive unsigned 32-bit words into a promoted 64-bit integer on a single aligned page | amd64 AVX2 widens four words with `vpmovzxdq`, SSE4.1 widens two with `pmovzxdq`. Arm64 NEON accumulates with `uadalp` | SSE2 zero-unpacks the low and high doublewords. Partial or unaligned runs and checked builds use the scalar Pascal loop. | `ptrchunk` checks high-bit words, accumulator wrap, offsets and chunk lengths against a separate scalar sum | `pasemit`, `SumDWordRun` |
| `rt_memcpy` | `Move` and runtime payload copies, with a scheduler check between 256 KiB pieces | amd64 AVX (`-cpu avx`, `v3`): for disjoint ranges of 33–257 bytes, read the first byte separately and copy both ends and up to seven aligned interior words with one saved YMM register. Above 257 bytes copy four 32-byte words per iteration. Copy forward when the source starts 1–256 bytes ahead of the destination modulo 4096 and backward otherwise. Both directions align stores and prefetch destination lines inside the current piece. SSE2 covers disjoint copies of 17–32 bytes with AVX and 17–128 bytes on the base CPU. Fresh substrings and variable-length moves from separately compiled SSE units (`rt_memcpy_base`) use the SSE2 entry for disjoint ranges of 17–128 bytes. AVX units clear upper lanes after a variable-length Move when no vector is live. See `scripts/check_streamcopy.py` for the cross-unit overlap tests. arm64 NEON: paired loads and stores in 64-byte steps for forward copies of at least 128 bytes | amd64 SSE2: eight 16-byte words per aligned iteration from 2 KiB. Both amd64 paths load the first byte separately for 1–3 bytes. A one-byte Move between plain pointers with a shared byte index loaded from memory can execute inline. Overlapping ranges copy in the safe direction on both machines | `testdata/memmove` compares with a byte-by-byte Pascal copy, checks protected page boundaries and live vector lanes. `testdata/rtlong` checks large operations. `testdata/streamcopy` checks every size from 32 to 258 at all destination alignments modulo 32 against the source bytes | `pasemit.paslang`, `EmitMemcpyX86`, `EmitMediumCopyX86`, `EmitIndexedMoveX86` and `EmitRuntimeArm`, after Go's `runtime/memmove_amd64.s` and `runtime/memmove_arm64.s` |
| `rt_movent` | `MoveNT` copies disjoint cold buffers in aligned groups. Both amd64 paths prefetch within the current piece and fence before a scheduler handoff and before the tail or return. | AVX on amd64 (`-cpu avx`, `v3`) uses four 32-byte stores per step. Arm64 streams two pairs of Q registers and fences each piece. | SSE2 uses eight 16-byte stores. Short ranges, overlap and the tail use ordinary copies. Managed stores keep the `Move` barrier. | `testdata/streamcopy` compares both copies with the source between guards. `scripts/check_streamcopy.py` checks fences and CPU selection. `rtslice` exercises preemption. | `pasemit`, `EmitMemcpyX86`, `EmitCopyStepX86` and `EmitStreamArm` |
| `VStoreNT` and `PrefetchNTA` | Stream one vector or request a read with low locality. | AVX for 32-byte stores on amd64. Arm64 uses `stnp` and `prfm pldl1strm`. | SSE2 `movntdq` and `prefetchnta`. Misaligned amd64 vectors use ordinary stores. | `testdata/streamcopy` checks both widths, publication and single evaluation. `scripts/check_streamcopy.py` checks code generation. | `pasemit`, `EmitStreamStore` and `EmitInlineStmt` |
| Fixed-size `New` | Take a clean slot for a pointer-free type of 16 through 32,768 bytes | Base ISA on both targets | Direct cursor and limit offsets, paired loads on arm64 where encodable. Jump to `rt_alloc` for dirty or exhausted runs and missing caches. | `scripts/check_gc_new.py` compares with `GetMem(n, 0)` across every class and checks zeroing after string copies | `pasemit`, `EmitNewBlock` and `EmitNewClass` |
| Fixed zero fill | Clear up to 512 bytes. The last store ends at the exact byte limit and may overlap a previous zero store. | amd64 AVX (`-cpu v3` or `avx`) uses VEX.128 `vpxor` to clear the full YMM register and up to sixteen unaligned `vmovdqu` stores. Above 256 bytes the destination must have a fixed address and no vector promotion may be live. | Up to 128 bytes use small stores on both bases. Larger fills use the existing general paths, including `rep stosq` for whole words and NEON on arm64. | `scripts/check_aggregateidentity.py` compares unaligned clears and nonzero fills with byte values and guards on both targets and checks the 512-byte instruction count. | `pasemit`, `EmitSmallFill` and `WideChunks`, after Go's `runtime/memclr_amd64.s` and Intel SDM PXOR and VMOVDQU |
| `rt_fill`, `rt_fillbig` | `FillChar`, a zero value from 64 bytes, a large block made ready (P271, P272) | arm64 NEON, part of the base: `dup` of the byte into v31 (Arm ARM C7.2.41), `stp` of two Q registers 32 bytes a store, four a loop over 128 bytes as the Neoverse V2 and N2 guides write memset, the head and the tail by stores that overlap and end at the end; amd64 `rep stosb` (ERMS) | none on arm64 (NEON is the base); a frame's words by `stp xzr` pairs | `testdata/fillkern` (every length to 300 at every place to 63 with the bytes around untouched, lengths about the 128-byte step and the 256 KiB pieces, zero values of 8 to 520 bytes, frames of 17 to 41 words) on both machines and processors | `src/compiler/pasemit.paslang` (the runtime), after Go's `memclr_arm64.s`; zeros of 256 bytes and more by DC ZVA, two a loop, when `-cpu` names an Arm core (its TRM: a 64-byte block), the size checked at start (P273, `fillkern` under QEMU's `-cpu neoverse-n1` and `neoverse-v1`, and a stop on `a64fx`) |
| `AesEncCpu`, `AesDecCpu`, `AesXorBlocksCpu` | AES-128/192/256 (FIPS 197): one block each way, and counter mode's blocks encrypted and xored with eight interleaved AES states per round and a one-block tail, at most 64 blocks a call from `CtrXor` (P428, P628) | amd64 AES-NI (`aes`): `aesenc`, `aesenclast`, `aesdec`, `aesdeclast` (SDM vol. 2A); arm64 FEAT_AES (`aes`): `aese`, `aesmc`, `aesd`, `aesimc` (Arm ARM C7.2) | `AesEncryptPlain`, `AesDecryptPlain`: the S-box as the inverse in GF(2^8) and the affine map, eight bytes of a word at once, no table | `testdata/cipherkat` (FIPS 197, Go's GCM table, SP 800-38A F.5.1) and `testdata/cipherwyche` (Wycheproof), native, base, arm64 max and base | `src/lib/pascipher.paslang`, after Go's `crypto/internal/fips140/aes` |
| `GhashBlocksCpu` | GHASH (SP 800-38D §6.4). Prepare powers of H. Accumulate Karatsuba products across groups of six on amd64 or four on arm64 and perform one Montgomery reduction per group. At most 1024 blocks per call. | amd64 `pclmul` and `ssse3`, using `pclmulqdq` and `pshufb`. arm64 `pmull`, using `pmull` and `pmull2`. | `GhashMulPlain` uses BearSSL's carry-less integer products with spaced bits and a fixed reduction. | `cipherkat` and `cipherwyche` on all four profiles, including Go's ciphertext and tag digests around both group sizes and the call cap. | `src/lib/pascipher.paslang`, after Go's `gcm_amd64.s` and `gcm_arm64.s` |
| `GcmSealBlocksCpu` | AES-128-GCM sealing interleaves AES on the current group with GHASH on the previous one. The call handles whole blocks and returns with one group pending for the caller. It supports in-place sealing for the TLS record buffer. | amd64 `aes`, `avx`, `pclmul` and `ssse3`, six blocks using `vaesenc` and `vpclmulqdq`. Uses `vpaddb` for counters within a byte and folds plaintext into the final round key. arm64 `aes` and `pmull`, four blocks using `aese`, `aesmc` and `pmull`. | `CtrXor` and `GhashUpdate` handle small inputs, other key sizes, partial blocks and the base profiles. `GcmOpen` authenticates before decrypting. | `cipherkat`, `cipherwyche`, emitted instruction checks and `check_tls_server.py`. | `src/lib/pascipher.paslang`, after ring's six-block amd64 and four-block arm64 schedules and Go's GHASH representation. |

PBKDF2-HMAC-SHA1/SHA256 adapt the existing SHA-1/SHA-256 kernels above,
without another compression implementation. `PasPbkdf2HmacSha1Cpu/Base`
and `PasPbkdf2HmacSha256Cpu/Base` retain prepared HMAC pad states; each
subsequent U round calls the chosen existing block kernel twice with one
64-byte block. The parser uses the same SHA feature gates, checked by
`cpufeat`; RFC 6070/7914 and the independent hashlib byte oracle accompany
`pbkdf2`, `pbkdf2bytes`, `pbkdf2oracle`, `pbkdf2slow` and
`pbkdf2routines`. The template lives in `scripts/hashgen.py`.

Encrypted ZIP reuses these same kernels. `paszip`'s WinZip adapter counts
LE128 blocks from one over `pascipher.AesEncryptBlock`; it does not change
`AesCtr`'s BE counter or implement AES again. `CipherEqual` is the narrow
public wrapper around the existing tag comparison. `pashash.PasCrc32Byte`
updates one raw IEEE CRC state without checksum complements, reusing the
existing scalar tail after table readiness, or the existing ARM CRC32 byte
kernel when `CPU_CRC32` is compiled in. It never uses AMD64's Castagnoli
instruction or calls the IEEE CLMUL kernel with fewer than 64 bytes. No
mutable table or new assembly primitive is exported. ZIP AES uses explicit
PBKDF2-HMAC-SHA1 and HMAC-SHA1, selected through existing SHA feature gates.

Currency's checked arithmetic reuses `pasfmt`'s existing `Mul128` and
`DivMod128` pair: exact signed magnitudes, one scale adjustment and one
nearest-even rounding. Decimal parse/format and binary64/binary128 conversion
use its common exact big-integer/IEEE helpers, not another assembly
implementation. `scripts/check_currency.py` supplies an
independent rational oracle for 11,005 cases, exercised for both raw kernels
and typed language/SysUtils paths on both machines and CPU selections.

The scheduler's G-state CAS has one arm64 emitter kernel, `ArmGStatusCas`
in `pasemit`: address x9, expected w1, new w2, observed w3 and exclusive
status w4. Ready, park, park-unlock and IO park reuse it. `-cpu` with
`atomics`/`lse` chooses `CASAL`; the ARMv8.0 base uses `LDAXR`/`STLXR`.
Both acquire an early wake and release transferred values/saved contexts,
after current Go's `atomic_arm64.s`; there is no runtime feature branch.
The debugger gate decodes all five sites, and concurrency/GC gates run
both CPU paths. AMD64 already uses locked `CMPXCHG`.

The scheduler allocates a routine ID in `pasemit`'s `EmitPasEntry` and
`EmitPasEntryArm`. Both ordinary and background starts reserve one ID.
On amd64, `LOCK XADD` returns the old counter in a register. On arm64,
`-cpu` with `atomics` selects `LDADDAL` (Arm DDI 0487, C6.2.180).
Both add one to the returned value. ARMv8.0 uses the new value from
the successful `LDAXR`/`STLXR` retry, as in Go's `Xadd64`.
`make check-routine-ids` starts children concurrently and checks each
new ID against all the preceding IDs on both machines.


On arm64, `rt_dit_enter`, `rt_dit_leave` and `rt_execute` use the DIT
system register (Arm DDI 0487, B1.5.6 and MSR). The final program's
`-cpu` selects these instructions through the `dit` feature. An ARMv8.0
base program leaves the hardware setting alone. Each scope saves its
current pasroutine's setting, and the scheduler reapplies that setting on
resume, following Go's `runtime.execute`. `scripts/check_dit_scope.py`
reads DIT inside the RSA operation and tests nesting, exceptions and
migration. Its cost report times pairs of scope calls on the same QEMU
CPU with `-cpu base` and `-cpu base+dit`.

Words with no kernel yet (the Pascal body serves every processor):
MD5 (no instruction exists), SHA-3 (arm64 FEAT_SHA3 could serve it),
Adler-32, FNV-1a, MurmurHash3, SipHash, the B+ tree and the heap. `Pos` searches as Go's `strings.Index` does, `IndexByte` and `MemEq` above and Rabin-Karp when the first byte keeps matching in vain; Go's brute-force `IndexString` for needles under 64 bytes is not taken, the search stays linear without it.

## Stack arrays and bulk moves

`TEmitter.ZeroFrame` in [pasemit](../src/compiler/pasemit.paslang)
clears ordinary frame ranges on amd64 with AVX (`-cpu avx` or `v3`)
from 256 bytes through 256 KiB. Like Go's `runtime/memclr_amd64.s`,
it clears four 32-byte words per step. The first unaligned store covers
the gap up to the aligned loop. The last four stores end exactly at the
range boundary. The base path uses `rep stosq` for these sizes. Larger
ranges retain the scheduler checks in `rt_fillbig`. Arm64 uses paired
stores and `rt_zerobig`. On either target the frame layout and pointer
maps stay the same when `ZeroLocals` omits a checked `{$noinit}` array.

`ZeroWide` emits this same AVX loop for dirty runs of at least
256 bytes in `rt_alloc`. Both a refill and a run from cached free
bits supply an exact range. Only the free slots can be cleared.
Shorter refills and base amd64 keep `rep stosq`, and arm64 retains
paired stores. `scripts/check_gc_new.py` checks zeroes across size
classes and live neighbours around 240, 264 and 504 byte gaps.

On amd64, `EmitMoveCall` emits `vzeroupper` after a constant bulk
`Move` beyond the inline AVX limit when no promoted vector is live.
This avoids paying for a transition to scalar SSE. The shared copier
preserves the caller's upper lanes. See AMD 56665 §2.11.6, Intel SDM
`VZEROUPPER` and Go's `runtime/memmove_amd64.s`.

[scripts/check_noinit.py](../scripts/check_noinit.py) checks the
generated code, frame descriptors, zeroed bytes and live vector lanes.
[The comparison programs](../scripts/bench/noinit/README.md) exercise
a borrowed address and a full overwrite.

## Rotations and shifts of memory

[`PasRotMem`](../src/lib/pasheap.paslang) finds the runs of complete
words on both sides of a wrap or funnel. The output is disjoint from
the inputs. Each run has at most 8,192 words and one more readable
source word. A pair of loads eight bytes apart gives every lane its
own neighbour. The two shifts combine the low and high bits without
a serial carry chain. A left shift by 64 contributes zero.

On amd64 the program emitter selects the width of `rt_rotwords` in
[`EmitRotWordsX86`](../src/compiler/pasemit.paslang). The base loop
uses SSE2 and the AVX2 loop (`-cpu v3` or `-cpu avx2`) processes four
32-byte vectors per step. Results of at least 2 MiB use streaming
stores for full cache lines in runs of at least 4 KiB. The loop
holds 128 bytes in registers and reads each pair of input windows
for the next block before storing the corresponding vector. This
avoids a slowdown measured on Zen 3 when both buffers start at the
same offset in a large page. The final block needs no further load.
An SFENCE orders these stores before the ordinary edge stores and
the next scheduler check. For heap results of at least 8 MiB, the amd64
runtime checks residency two runs into each eligible chunk with
`mincore`. When the page is absent it requests writable pages with
`MADV_POPULATE_WRITE` over at most one chunk of the destination.
Both calls use the scheduler. Errors leave the same store loop to
fault the pages. On arm64 both profiles use NEON USHL on signed
counts and write 32 bytes per step. The portable bootstrap loop and
the boundary reads in `RotGet` give the Pascal definitions.

[`check_rotbounds.py`](../scripts/check_rotbounds.py) checks every
output byte and Carry against the Python integer model with read-only
inputs and guard pages. [The benchmark](../scripts/bench/rotation/README.md)
measures two rotations on one CPU. The separate `kernslice` test
requires three ticker wakes while both calls are active.

## Guarded first-byte tests in string arrays

[`StringWalk` and `EmitStringWalk`](../src/compiler/pasemit.paslang)
recognize forward loops that check the length before comparing the first
byte with a constant. A local string loaded by index must be private to
the loop. A typed cursor must advance by one string. A matching walk can
increment a counter or update a Boolean and a counter in registers.
Debug and pointer-checked builds retain the original loop.

Both base targets group eight descriptors and consume the remaining
four, two and one as needed. amd64 compares the byte in memory. arm64
loads the descriptor with LDP and branches on zero length before LDRB.
The [test](../scripts/check_stringwalk.py) checks both targets against
a scalar calculation and covers observable string copies and captures.
The [benchmark](../scripts/bench/driver/README.md) includes both forms
alongside Rust and Go.

## Hashing bytes in place

The pointer forms of `Crc32c`, `XxHash3` and `XxHash64` check a byte
count and a borrowed address in `pashash`. The string and buffer forms
share the CRC tables, SSE4.2 triple chains, arm64 CRC32C kernel and
`rt_xxh3` and `rt_xxh64` entries. The xxHash adapters pass the two words
straight to the builtin. No operation on a string header is valid here.

On amd64 with SSE4.2 the pointer path requests the first 21 cache lines
of each 1344-byte lane in parallel order when at least 4032 bytes are
available. Every hint falls within the input. The scalar chain reads
a full 64-byte remainder with eight successive `crc32q` instructions,
then checks the length before smaller reads. The table path remains
the baseline on both targets. The first caller builds each table and
publishes it only after the last write. Other routines yield while it
is being built.

[Tests](../testdata/hashrange.paslang) check both ends of a protected
mapping, all short paths, split checksums and allocation counts.
[Block measurements](../scripts/bench/hashrange/README.md) compare
direct reads and copies.

## Aligned 32-bit and 64-bit atomic operations

`src/lib/passhm.paslang` implements `ShmFetchAdd32` and `ShmCas32`
on naturally aligned addresses. Addition returns the old word. CAS
checks the observed word against the expected value. amd64 uses
`lock xaddl` and `lock cmpxchgl` at every CPU level. arm64 base
uses an `ldaxr` and `stlxr` retry loop. The comparison path clears
the reservation with `clrex`. With CPU_ATOMICS (for example
`-cpu v8.2`), arm64 selects `ldaddal` and `casal` at compile time.
`ShmCas32` is `AtomicCas` on 4 bytes, which `TEmitter.HalfCas` writes
in place. [Its test](../testdata/cas32.paslang) checks the neighbours.
The 64-bit wrappers reuse the runtime atomic primitives.
`ShmWords64` validates a borrowed range for direct typed access.
In optimized routines that allow asynchronous preemption,
`TEmitter.WordAtomic` emits `lock xaddq` or `lock cmpxchgq` on amd64
and `ldaddal` or `casal` on arm64 with LSE. Other calls keep the
runtime entries, including the exclusive loop on base arm64.
`AtomicSlotX` emits one memory access for an aligned word at a
constant index through a local integer pointer on amd64. It keeps
the original acquire or release ordering and the checked path under
`-checkptr`. Store forwarding stops at these accesses. An aligned
acquire can use the single memory source of a register addition or
equality comparison. Go uses an exchange for its sequentially
consistent store. The release defined by paslang needs only a move
on amd64. For a constant step, `AtomicStepX`
uses a locked add when the new value is unused. For
`AtomicAdd(P, d) - d` with matching signed 32-bit constants,
`AtomicPreviousX` keeps the old value supplied by XADD. Adding
the delta and subtracting it again would cancel at 64 bits, even
across a wrap. Other uses still get the updated value.
`AtomicBranchX` can branch directly on the result of a locked compare-and-swap
when the desired word adds a constant to the expected local word.
The spin hint is `pause` on amd64 and `yield` on arm64.

Within a call-free block between clock calls, the vector allocator
can retain a private broadcast in registers. It checks for a first
write, references elsewhere, captured or shared storage and escaped
addresses. The SHM service tests check both the inlined fill and
the named vector in the short sender for stack traffic.

For register-held pointers, `WordAssign` applies a scaled constant
step with LEA on amd64 or `AddImmArm` on arm64. `OrdJcc` compares
end pointers directly in registers. `check-pointer-walks` exercises
both compiler targets with and without pointer checking.

`testdata/shmviews.paslang` checks the previous value, wraparound,
success and failure of replacement, neighboring words, alignment and
a single writer with four concurrent readers. The independent 64-bit
counter must agree with the 32-bit total. The base path needs an
atomic operation even on machines without LSE, since an ordinary
Pascal read followed by a write can lose an update.

## Native C calls

`TEmitter.ExternalAdapter` in `src/compiler/pasemit.paslang` allocates
registers and aligned overflow slots using AMD64 psABI 3.2 and AAPCS64
6.8 and 6.9. `rt_ccall` and `rt_cdone` share the syscall save, GC stop,
P handoff and resume paths on each machine. Both base targets implement
the full contract. AMD64 with AVX clears the upper vector lanes at the
boundary. The ELF target chooses the ABI at compile time. Run
`make -j$(nproc) check-external` for the C oracle, scalar boundaries,
thread stacks, GC, shared library calls and the static control.

For optional imports, `TEmitter.ExternalImports` emits one ELF initializer
per declaring module. It groups lookups by library and stores the addresses
before main. The Pascal entry checks its slot before the stack switch.
The adapter calls through that slot with an indirect call on AMD64 and
`blr` on ARM64. Both reuse the same argument and result mapping as required
calls. The external test also runs the blocking C oracle with optional
imports, hides the library at link and run time, and checks the ELF
dependencies, missing symbols and catches across stack growth.

The shared monitor keeps its scan count and delay when the sole
foreground routine returns from C or a syscall with its P attached.
A successful P handoff still restarts the fast scans. Both targets
recheck the syscall generation after arming the note. The debugger
test in `scripts/inject_syscall_handoff.py` forces the return between
arming the note and entering the wait. See
[the SQLite comparison](../scripts/bench/external/README.md).

## Linux system calls before the first spawn

On both targets, `TEmitter.SingleCall` in `src/compiler/pasemit.paslang`
publishes the stack and frame pointers, clears the saved PC, advances the
syscall generation and sets the worker state to 2. Linux preserves the
live registers across `syscall` or `svc`. The worker restores state 0 on
return. These are base instructions on all CPU profiles.

The shortcut requires exactly one registered routine and one started
worker. Both counts only grow. Main alone can create the second routine
that starts the monitor. With no other worker, nobody can scan a saved
register, retake a processor or claim the worker state. This is why the
transition can omit the spill frame and atomic exchange used in the
shared case. Once either count grows, even a return to one live routine
uses the shared path. Close, fork, clone, exec and foreign calls retain
their existing paths. See Go runtime/proc.go, reentersyscall,
exitsyscall and retake.

For a fixed syscall number, `EmitSyscall` can place up to six integer
constants or plain memory words directly in Linux argument registers.
A file mapping in the aligned I/O test exercises all six. Expressions
and register residents retain the general argument sequence. For a
known pread64 in a wrapper without asynchronous preemption, the compiler
can also emit the same transition in the caller. Other states still
enter `rt_syscall`. In `src/lib/paslinux.paslang`, `FileReadAt` uses the
heap cursor and span class to recognize pointer-free storage. The cursor
load has acquire ordering (MOV on amd64, LDAR on arm64). A typed pointer
keeps the allocation live. Other destinations and interrupted calls go
through `PasGcReadAt` with its ordinary staging and write barrier rules.

The GDB probes in `scripts/inject_syscall_handoff.py` check the published
frame, generation, state, return value and both exclusions. The EINTR
probe intercepts the result of either kernel entry. The aligned I/O test
checks partial transfers, alignment, allocation size and progress with
one processor during delayed reads into mapped and heap storage.
See the [read and UDP measurements](../scripts/bench/alignedio/README.md).

## Parallel loop scheduling

The scheduler in `src/lib/pasroutines.paslang` uses the ordinary Pascal
atomic words, wait group and condition on all CPU profiles. LoopCapacity
and LoopCpus read the runtime's P limit and startup CPU count with MOV
on AMD64 or ADRP and LDR on ARM64. LoopBackground and SetLoopBackground
read and write the current routine's background byte with MOVZX and MOV
or LDRB and STRB. The flag at G+257 follows a routine across migrations.
A worker uses the caller's flag for children and restores its own before
waiting. LoopLive locates the foreground count with LEA or ADRP and
ADD. The caller counts the cached helpers once per foreground dispatch
so the monitor can hand off processors during blocking calls.

In `src/compiler/pasemit.paslang`, rt_teamwake takes one idle thread
under the scheduler lock. It increments the spin count with LOCK INC on
AMD64 or an LDAXR and STLXR loop on base ARM64. ARM64 with CPU_ATOMICS
(for example `-cpu v8.2`) uses LDADDAL. The existing rt_wakep code
publishes the new owner and wakes its futex. The parallel loop asks
for extra idle threads only when multiple helpers were parked.
The entry has its own text section. Type and instance descriptors
also have separate read-only sections. References from live code,
global roots and method tables retain their descriptors. The linker
can discard the team entry and unused descriptors in plain programs.

Run `make -j$(nproc) check-parallelfor` for the index, lifetime and
single-processor controls on both targets. The
[dispatch comparison](../scripts/bench/parallelfor/README.md) measures
active and parked teams separately.

## Select deadlines and task completion

A timed select in `src/compiler/pasemit.paslang` shares the existing
per-processor timer heap. The low bit in the timer token marks the
select control on the parked stack. Under the heap lock, a due timer
claims the control before removing the timer. A channel can then
cancel the wait without leaving a stack pointer in the wake batch.
The claimed value is 1 for a channel and 2 for a deadline.
The selector and its two private try operations share the ELF section
`.text.rt_select`. The linker drops it when no reachable code selects.

AMD64 uses LOCK CMPXCHG. ARM64 shares ArmSelectClaim between channel
and timer paths. It uses LDAXR and STLXR with CLREX on a failed
comparison, or CASAL on CPU_ATOMICS targets. See the queue in Go
runtime/chan.go and Cas64 in internal/runtime/atomic. The Pascal
fallback for an application is a buffered channel and a sleeping
routine, as in the [comparison](../scripts/bench/futures/README.md).
Futures and task groups in `src/lib/pasroutines.paslang` use the same
wait group and atomic primitives as parallel loops. Run
`make -j$(nproc) check-futures` for both targets.

## Adding a kernel

1. Read the instruction in the manual and Go's routine for that
   machine; port it with the converter when it is arm64.
2. Write it as an `asm amd64` and an `asm arm64` block in the core unit,
   with the contract `(State, Data, N)` or `(Crc, P, N)`, and keep the
   Pascal body beside it. `pashash` is written by `scripts/hashgen.py`:
   change the template there and run it.
3. Export the word twice, `XxxCpu` and `XxxBase`; in the parser, choose by
   `CpuSuffix('<features>')`, naming every extension the body's
   instructions belong to (P196: the SHA-NI bodies also need SSSE3 and
   SSE4.1); `scripts/check_cpufeat.sh` proves the choice for a matrix
   of `-cpu`.
4. Give it at most 64 KiB a call from the words that call it, the state
   carried from one call to the next (P269, P270): an `asm` block is not
   preempted, and the loop head between two calls is where the routine
   can be stopped, for the collector or for another routine. A short
   run goes to the kernel at once past one compare, a longer one to a
   function with the loop: a loop's test, with its preemption check,
   costs every call (P270 measured 1 to 13 per cent on the string
   pairs with the loop on the way of every call). `testdata/kernslice`
   shows another routine running inside a long call, and fails when one
   call takes it all. The [rotation comparison](../scripts/bench/rotation/README.md)
   explains how to measure throughput separately and check the sensitivity
   of the three-wake test on a single processor.
5. Add the oracle's vectors to the test and run it with `-cpu native`,
   `-cpu base` and, on arm64, `-cpu max` under qemu, with lengths that
   cross the edges of the slices (`testdata/longslice`).
6. Add the row above.

## Adding a hash word (a new algorithm)

Every algorithm of §14 of the manual went in this way; a new one
follows the same steps, in this order, and is not done until the last.

1. The algorithm is written from its standard's text, never from
   memory, and its test vectors come from it.
2. The Pascal body goes into the template of `scripts/hashgen.py`: the
   rounds written out (a loop only over the blocks), the
   entry point `PasXxx(const S: string): string` (a digest) or
   `...: Integer` (a checksum, with the value so far when the algorithm
   chains). A word with a kernel gets its `asm amd64` and `asm arm64`
   blocks beside the Pascal body, read from the manuals and Go's
   assembly (`scripts/asm_from_go.py` turns Go's arm64 syntax into
   GNU's), and two entry points from `variant()`, `PasXxxCpu` and
   `PasXxxBase`. Then `python3 scripts/hashgen.py` writes
   `src/lib/pashash.paslang`; the unit's text is what the compiler
   reads, so the script runs after every change.
3. The parser: the name joins `AddReserved` in `InitReserved`
   (`src/compiler/pasparse.paslang`), and the lowering beside the other
   hash words turns `Xxx(s)` into `CoreProc('PasXxx' +
   CpuSuffix('<feature>'), args, TyString)` (or `'PasXxx'` alone for a
   word with one body), checking the arguments and dying with plain
   words on the wrong ones. The feature names are those of
   `CpuFeatBit` in `pasast` (`sha1`, `sha2`, `sha512`, `crc32`,
   `sse42`, `pclmul`, `avx2`, …); every name in the space-separated
   list is needed, and a name no machine knows stops the compile (P196).
   A body for one machine names that machine's features: the SHA words
   go through `ShaSuffix`, `sha2 ssse3 sse41` on amd64 and `sha2` on
   arm64.
4. The model: `scripts/hashmodel.py` computes the word over the same
   inputs with Python's `hashlib`, `hmac`, `zlib` or the reference
   definition, and writes `testdata/hash1.out`; `testdata/hash1.paslang`
   prints the word over the standard's vectors, every length from 0 to
   300 bytes, and a long message. `make check` runs it on both
   machines, native and `-cpu base`, and requires the base build to
   call the `Base` body.
5. The words of the manual: the table in §14 (algorithm, what it
   gives, what it takes, the feature, what it is for), §21's list, the
   `lib` section of `paslangc --help` (`src/compiler/pashelp.paslang`,
   with the version raised), and a row in the table above
   when there is a kernel.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation; with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
