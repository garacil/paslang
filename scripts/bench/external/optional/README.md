# Optional C calls

All three clients look up the same glibc memcmp entry once. The Paslang
client checks ExternalAvailable before the loop. The required-import
control uses the same Pascal source with an ordinary external declaration.
Rust calls a resolved function pointer. Go uses a cgo trampoline for
each comparison. The programs compare two buffers with a difference in
the last byte and count the negative results. Each prints the count and
elapsed nanoseconds. Lookup, allocation and output are outside the clock.

On Linux amd64 with a native compiler and Go v3 support, build in a fresh
directory. Use a single quiet machine, rotate the program order, and
divide each time by the reported count to get nanoseconds per call.

```sh
src=$PWD/scripts/bench/external/optional
out=$(mktemp -d)
make -j$(nproc) -C "$out" -f "$src/bench.mk" programs
cd "$out"
python3 -IB "$src/measure.py"
```

The two sizes are 65,536 bytes for 32,768 calls and 16 bytes for
1,000,000 calls. The short case measures the call and the counting loop. The longer case includes the memory scan. The arm build
target requires a cross compiler, a Rust compiler with the AArch64 GNU
target (set RUST_ARM if needed), and a target sysroot. Run those
binaries for correctness only under QEMU. The external test in the
main suite separately removes a fixture from the loader search path.

See the [two balanced series](../README.md#fixed-signature-calls-on-the-ryzen-9-5950x-p849)
and [raw samples](../p849.csv) for the updated comparison. The script
above retains the original 16-round rotation. For the balanced design,
run all 24 permutations of the four clients and reverse each order
for the second series, with two warm-ups per client before each series.
