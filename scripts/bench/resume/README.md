# The resume path alone

This is the public test for P913. Four tasks share one processor and
hand it to one another two million times each, eight million
hand-overs in all. Between two hand-overs a task does one addition, so
the elapsed time is the cost of leaving a task and resuming the next.
Paslang calls `Yield` and Go calls `runtime.Gosched`, which switch
routines inside the process. C calls `sched_yield` and Rust calls
`std::thread::yield_now`, which ask the kernel to run another thread.
Every program prints 8000004000000.

The comparisons are the median elapsed time and the median CPU time.
Retain peak RSS and page faults.

```sh
out=/tmp/resume; mkdir -p "$out"
gcc -std=c17 -Wall -Wextra -Werror -O2 -o "$out/launch" ../stackgrow/launch.c
gcc -std=c17 -Wall -Wextra -Werror -O3 -march=native -pthread -o "$out/c-native" resume.c
rustc -O -C target-cpu=native --edition 2021 -o "$out/rust-native" resume.rs
GOAMD64=v3 go build -trimpath -o "$out/go-native" resume.go
paslangc -cpu native -tune native -o "$out/paslang-native" "$PWD/resume.paslang"
taskset -c 7 python3 run.py "$out"
taskset -c 7 python3 run.py "$out" --reverse
```

The two commands give 48 rounds in balanced orders. To compare two
Paslang builds, copy the earlier one to `previous-native` and run
`taskset -c 7 python3 run.py "$out" --pairs 48`. Compare per-process
medians and the paired differences within a round.
