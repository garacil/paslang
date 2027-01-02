# A loop on the clock

One party reads the monotonic clock without a pause, checks that it never
goes back and counts the reads. Another sleeps 1 ms at a time and notes
how late it wakes. They are two pasroutines, two goroutines or two native
threads, and the program runs on one CPU. After the last sleep the loop
ends and the program prints the median, p99 and maximum of the waits, the
number of reads and the time they took.

A service does this when a routine waits for a deadline or measures time
while others have work of their own. The primary comparison is how long
the sleeper waits. The cost of a read shows what the loop pays for that.

```bash
gcc -std=c17 -O3 -march=native -pthread -o DIRECTORY/c clockloop.c
rustc -O -C target-cpu=native --edition 2021 -o DIRECTORY/rust clockloop.rs
GOAMD64=v3 go build -trimpath -o DIRECTORY/go clockloop.go
paslangc -cpu native -tune native -o DIRECTORY/paslang clockloop.paslang
taskset -c 11 python3 run.py DIRECTORY paslang c rust go
```

## Results on 2 January 2027 (P924)

Medians of 24 balanced rounds of 100 sleeps each on CPU 11 of a Ryzen 9
5950X with Linux 7.3.8 and nothing else running. GCC 16.2.1, Rust 1.100.1,
Go 1.27.5.

| Program | Wait, median | Wait, p99 | One read |
|---|---:|---:|---:|
| Paslang 1.3.261 | 0.16 µs | 0.54 µs | 26.62 ns |
| C | 54.2 µs | 59.0 µs | 27.80 ns |
| Rust | 54.2 µs | 56.2 µs | 27.36 ns |
| Go | 19.1 ms | 39.2 ms | 29.43 ns |

Paslang is first in the three columns and every paired 95% interval is
below zero. The closest read is Rust's, which takes 0.74 ns more
[0.72, 0.76]. CPU 7 gives the same order and the same differences within
0.05 ns and 1 µs.

`Nanotime` looks at what the scheduler wants after each read. When a timer
of its P is due it lets the routine that slept run at once. C and Rust wait
for the kernel, which adds its timer slack of 50 µs to each sleep. In Go the
loop runs until the monitor stops it, 10 or 20 ms later.

In Paslang 1.3.260 the sleeper waited 683 ms at the median, because the
monitor's signal stops nothing in the runtime, where that loop spends its
time. A read there takes 1.18 ns more [1.17, 1.18].
