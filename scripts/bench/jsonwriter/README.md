# JSON object writers

The input has twelve string fields, including a quoted value. Pass all
strings on the command line and rotate the values after each object.
One form has a single object of 312 bytes. The other has two groups of
six under source and target, 334 bytes. Both counts include LF.

Each program reuses its writer and returns the complete text in a
separate, reusable destination. The two-pass program sizes the destination
and writes directly into it. The checksum reads the length and a different
byte on each iteration. Before measuring, the driver checks every byte of
all twelve rotations against Python and requires rejection of a repeated
name, malformed UTF-8 and Unicode noncharacters.

* Paslang uses `Members` and `TakeText` on a memory writer. A batch has
  the same checks as individual calls to `Name` and `Add`.
* The hand-written Paslang encoder checks eight bytes at a time, measures
  escapes, filters possible duplicates by a bit and compares candidate
  names in full. It knows the shape in advance.
* Go uses `encoding/json/jsontext.Encoder`, which checks UTF-8 and
  duplicate names. A rune check rejects noncharacters.
* Rust uses `serde_json::Serializer`. It validates the byte inputs as
  I-JSON strings and rejects duplicate keys before serializing each entry.

## Repeat the comparison

Use an idle Linux amd64 machine supporting x86-64-v3. Set `cpu` to an
available logical processor. The first Cargo build needs the crates in
Cargo.lock. Run the programs from a scratch directory to keep the source
tree clean.

```sh
src=$PWD/scripts/bench/jsonwriter
work=$(mktemp -d)
cp "$src"/writer.* "$src"/manual.paslang "$src"/Cargo.* "$src"/refs.mk "$work/"
cd "$work"
make -j$(nproc) -f refs.mk all
cpu=10
taskset -c "$cpu" python3 -IB "$src/run.py" > results.log
grep median results.log
```

The native build uses Paslang and Rust native tuning and Go v3. The base
build uses Paslang base, Rust x86-64 and Go v1. The driver rotates the
execution order across 40 rounds per case, each of 200,000 objects.
Times come from the program's clock around the loop. Separate runs use
`scripts/bench/peak.py` for the whole process's peak RSS in KiB. Columns
are Paslang, Go, Rust and the hand-written encoder. For each shape and
profile, the median Paslang time and RSS must each be at most 99% of
Go's and Rust's, and at most 110% of the hand-written encoder's.
These limits apply to these inputs and builds. Code layout and the pages
Linux brings in with each fault matter for such small executables.

For ARM64 cross-builds install the Paslang ARM64 units, a Rust compiler
with the aarch64-unknown-linux-gnu target, the GNU cross linker and the
target's C library. Set `RUST_ARM` to the cross-capable rustc if needed.

```sh
make -j$(nproc) -f refs.mk arm
taskset -c "$cpu" python3 -IB "$src/run.py" --qemu /path/to/qemu-aarch64 --objects 2000
```

QEMU checks the same bytes, checksum and rejections. Its times describe
emulation and its RSS includes the emulator. They have no hardware budget.

## P638 results

The memory writer now stores offsets into the output for error paths.
Existing `Name`, `Add` and `Text` calls continue to work. Use `Members` to
pass arrays of string pairs together and `TakeText` to reuse an output
variable. See the [JSON writer manual](../../../docs/MANUAL.md)
for partial writes and retry semantics.

Medians on 19 December 2026 on a Ryzen 9 5950X, Linux amd64, logical
CPU 10, one processor per runtime, Go 1.27.5, Rust 1.100.1, serde_json
1.0.157. Each cell gives **milliseconds / peak KiB** for the separate
40-round series described above.

| Profile and shape | Paslang | Go | Rust | Two-pass Paslang |
| --- | ---: | ---: | ---: | ---: |
| Native flat | 53.650 / 504 | 265.422 / 2184 | 86.177 / 2452 | 136.663 / 464 |
| Native nested | 74.239 / 504 | 278.911 / 2192 | 84.986 / 2436 | 147.280 / 464 |
| Base flat | 55.133 / 504 | 267.464 / 2188 | 85.305 / 2434 | 136.244 / 468 |
| Base nested | 75.906 / 504 | 282.128 / 2198 | 84.012 / 2438 | 142.709 / 468 |

The library took less time on all four inputs. The two-pass program
used 36 to 40 KiB less peak memory. These objects have short strings
and one quoted value. Long strings and escape-heavy inputs use more
of the general encoder.
