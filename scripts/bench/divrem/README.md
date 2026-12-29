# A walk through mailbox slots

Each step transposes a 1,024 by 75 table. The index of the next slot
is the result of the current step. This keeps the latency of the
quotient and remainder visible without copying messages or making
system calls. All four programs start at 317, take 50,000,000 steps
with signed 64-bit arithmetic and print the final slot and the sum of
the visited indices. The driver constructs the permutation by enumerating
rows and columns and verifies both numbers on every run.

P902 compares median elapsed time on one physical core. The 48 rounds
cover all 24 orders, then reverse both the order of rounds and the
order within each. Keep CPU time, peak RSS and page faults separately.
For the 95% interval of each median difference, resample whole rounds
10,000 times with seed 902. A negative upper endpoint and a strictly
lower median are required against each competitor.

From the source root on the Ryzen 9 5950X with an installed SDK, run

```sh
set -eu
b=$PWD/scripts/bench/divrem
mkdir -p build
out=$(mktemp -d "$PWD/build/divrem-run.XXXXXXXX")
cd "$out"
gcc -std=c17 -Wall -Wextra -Werror -O2 -o launch "$b/../stackgrow/launch.c"
gcc -O3 -march=native -std=c17 -Wall -Wextra -Werror -o c-native "$b/index.c"
rustc -O -C target-cpu=native --edition 2021 -o rust-native "$b/index.rs"
GOAMD64=v3 go build -trimpath -o go-native "$b/index.go"
paslangc -cpu native -tune native -o "$out/paslang-native" "$b/index.paslang"
taskset -c 11 python3 -IB "$b/run.py" "$out"
```

The [mailbox test](../mailbox/README.md) exercises the same calculation
in the server. Use the P900 four-language series on both CPU layouts.
The compiler test in scripts/check_divrem.py also covers negative inputs,
both signed limits, intervening assignments, aliases and error order.
