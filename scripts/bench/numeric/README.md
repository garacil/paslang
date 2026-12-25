# Four scalar programs on Linux amd64

The C, Rust and Paslang sources are the original 1B1S comparison programs.
The Go program performs the same work. The runner omits the first line
with the maintainer notice when copying each source into the work
directory. The files it compiles match the hashes in the wiki.

Each program takes a case and a positive
input size. The Paslang program writes buffered output with the Linux
amd64 system call number. Run this comparison on Linux amd64 with AVX2.

From the root of the repository, put the installed SDK on PATH alongside
GCC, rustc, Go and Python 3. Choose an idle logical CPU and leave its SMT
sibling idle. Stop any builds or test suites before measuring. The output
directory must be new.

```sh
python3 scripts/bench/numeric/measure.py --cpu 14 /tmp/numeric
```

The driver builds all four programs, verifies the Benchmarks Game sample
hashes and compares the complete output bytes at both input sizes. Add
`--verify-only` to stop there. The builds use native optimization, with
floating-point contraction disabled in GCC and Go set to AMD64 v3.
The [driver](measure.py) lists the exact options and sample hashes.

| Case | Sample | Timed input | Result |
|---|---:|---:|---|
| nbody | 1,000 | 5,000,000 | Initial and final energy of five bodies |
| mandelbrot | 200 | 3,200 | Square PBM with up to 50 iterations per pixel |
| spectralnorm | 100 | 2,200 | Norm to nine decimal places |
| fasta | 1,000 | 2,500,000 | Three sequences with the random generator seeded at 42 |

Each series runs 12 rounds. Every language occupies each position three
times. The second series visits the rounds in reverse order. A single
calculation thread runs in each process with output sent to `/dev/null`.
Elapsed time includes process startup and all output. The resulting
`times.csv` contains 384 launches. Group by case and language for the
combined medians or keep the series separate to check for order effects.

The [results and measurements](https://github.com/garacil/paslang/wiki/Numeric-benchmarks)
also include separate controls with an earlier compiler and explicit SIMD.
