# Regular expression searches on log lines

Each process reads an expression, an iteration count, a mode and the
same 2,048 synthetic ASCII log lines. The expression is a runtime input.
Each engine compiles it once. The programs report every answer before
the timer starts, then repeat the same searches 1,024 times. The main
measure is elapsed nanoseconds per line, including the checksum. The
CSV records the total timed nanoseconds in `ns` and the number of calls
in `searches`. Divide the former by the latter.

| Case | Work per line |
| --- | --- |
| Literal | Test for `permission denied` anywhere |
| Classes | Test for `status=[45][0-9]{2}` anywhere |
| Alternation | Test for `ERROR\|WARN\|FATAL` anywhere |
| Captures | Extract the month, day and time with `^([A-Z][a-z]{2}) (\d{2}) (\d{2}:\d{2}:\d{2}) ` including the last space |

The first three checksums count matching lines. The fourth
case adds all six offsets of the three captures as zero-based, half-open
byte ranges. All four programs use the same offsets. C uses PCRE2 JIT
with its match data, Rust uses `regex` with `captures_read`, Paslang uses
`FindInto` with a caller-owned slice and Go uses `FindStringSubmatchIndex`.
The driver verifies the answers byte for byte against Python and checks
the aggregate from every timed loop. A failed check stops the run.

## Reproduce

Run from this directory on Linux amd64 with AVX2, BMI and the other
x86-64-v3 features. Use an installed Paslang SDK, GCC and the PCRE2
8-bit static library with JIT, Rust with Cargo, Go and Python. Fetch
the locked crates before doing the offline build if needed. Run on a
quiet machine, with CPU 14 and its sibling free of other workloads.

```sh
out=$(mktemp -d)
gcc -std=c17 -Wall -Wextra -Werror -O2 -o "$out/launch" ../stackgrow/launch.c
gcc -std=c17 -O3 -march=native -Wall -Wextra -Werror classify.c \
  -Wl,-Bstatic -lpcre2-8 -Wl,-Bdynamic -o "$out/c-native"
GOAMD64=v3 go build -trimpath -o "$out/go-native" classify.go
export CARGO_TARGET_DIR="$out/target"
RUSTFLAGS='-C target-cpu=native' cargo build --offline --locked --release
cp "$CARGO_TARGET_DIR/release/classify" "$out/rust-native"
paslangc -cpu native -tune native -o "$out/paslang-native" "$PWD/classify.paslang"
taskset -c 14 python3 -IB run.py "$out" "$out/run.csv" --passes 1024
```

One block uses all 24 permutations of the languages once per case.
Use `--blocks` to repeat complete blocks. The driver fixes GOMAXPROCS
and PASLANG_MAXPROCS at one. CPU time in microseconds includes the
launcher. Wall time in nanoseconds runs from spawn through exit and
includes input, compilation, output and shutdown. The launcher reports
the program's peak RSS in KiB and minor and major page faults. Each
program prints its answers before its timed section.
The CSV retains the SHA-256 of that stream, excluding its final newline.

## Page faults per launch

For P901 the primary measure is the median of `minor` per case. Require
zero `major` in every sample. These are the child's Linux `wait4` counts
for the whole process. They include initialization, input, compilation
and the untimed checks. A minor fault can occur on a page already in
memory, for example when making a private writable copy.

Run the commands above in a new output directory for each SDK. Keep
the language order, inputs and number of passes unchanged. Compare
languages within the same block and check the per-line time, process
time, CPU time and peak RSS separately. The
[results and samples](https://github.com/garacil/paslang/wiki/RegExpr)
include the earlier block and the paired 95% intervals for the new one.

Separately, `scripts/check_regexpr.py` runs the cold compile test in
a fresh process with one P and automatic collection disabled. The
40 KiB bound is for heap spans opened by that compilation. The timed
comparison uses the default collection policy.

## Separate growth check

```sh
paslangc -cpu native -tune native -o "$out/growth" "$PWD/growth.paslang"
for i in $(seq 1 9); do
  taskset -c 14 env PASLANG_MAXPROCS=1 timeout 60 "$out/growth" >"$out/growth-$i.csv"
done
```

The general automaton rejects an almost matching string with `^(a+)+$`.
For `a.*z|a` every match must first rule out a longer alternative.
Replacing all matches exercises the cache of failed states across
successive searches. The program checks rejection and every output
byte as the input doubles from 16,385 to 1,048,577 bytes. These timings
are for Paslang alone.

## Regenerate the test inputs

From the repository root with Go 1.27.5 and Unicode 17.0.0, use
`go run scripts/gen_regexpr.go >src/lib/pasreunicode.paslang`.
Run `REGEXP_GO_SOURCE=/path/to/go python3 -IB ../scripts/regexpr_cases.py`
from `testdata` with the Go checkout containing `src/regexp`. The two
gzip files contain patterns, text, templates and answers. The test
suite uses them without requiring Go. To generate additional cases
in a scratch directory, pass a seed and count as positional arguments.
