# Idle connections

Each program opens 4,800 Unix socket pairs and gives one end of each to a
reader of its own: a pasroutine, a goroutine or a native thread. The
reader waits for frames of two length bytes and a body. It inverts the
first byte, counts the frame in one of 24 classes and answers with that
count in the second byte. The main routine sends 64 bytes to every
connection and checks the answer, twice, and closes them all. Every
program prints the same sum of the bytes it received.

A connection is idle nearly all the time, so the peak resident memory is
what each program keeps for a waiting reader. That is the primary
comparison. The 24 counters stand for the state that a service keeps on
the stack of its reader. With them the read is as deep as that of the
[mailbox service](../mailbox/README.md).

```bash
gcc -std=c17 -O2 -DPRIVATE_RSS -o DIRECTORY/launch ../stackgrow/launch.c
gcc -std=c17 -O3 -march=native -pthread -o DIRECTORY/c idle.c
rustc -O -C target-cpu=native --edition 2021 -o DIRECTORY/rust idle.rs
GOAMD64=v3 go build -trimpath -o DIRECTORY/go idle.go
paslangc -cpu native -tune native -o DIRECTORY/paslang idle.paslang
taskset -c 11-13 python3 run.py DIRECTORY paslang c rust go
```

The hard limit of open files must be 9,700 or more.

## Results on 1 January 2027 (P912)

Medians of 48 balanced rounds on CPUs 11–13 of a Ryzen 9 5950X with Linux
7.3.8 and nothing else running. GCC 16.2.1, Rust 1.100.1, Go 1.27.5.

| Program | Peak RSS | Elapsed | CPU | Minor faults |
|---|---:|---:|---:|---:|
| Paslang 1.3.256 | 15,432 KiB | 297.5 ms | 415.2 ms | 1,999 |
| Go | 31,396 KiB | 299.2 ms | 310.4 ms | 1,936 |
| C | 45,720 KiB | 380.3 ms | 454.7 ms | 11,161 |
| Rust | 49,332 KiB | 463.9 ms | 614.0 ms | 11,926 |

Paslang keeps the least memory, 15,912 KiB less than Go
[−16,876, −15,088]. It beats C and Rust in the four columns. Go uses 105 ms
less CPU [102, 106] and takes 61 fewer minor faults [58, 70]. The elapsed
time of Paslang and Go is not resolved, −3.3 ms [−5.1, +0.5]. The CPU of
1.3.248 and 1.3.255 is higher still, so P912 did not cause this gap. It is
P917.

In another 48 rounds of the three Paslang builds, 1.3.255 and 1.3.248 peak
at 35,292 and 35,270 KiB: their readers did not fit in the first stack and
each kept another 4 KiB. Paslang 1.3.256 also takes 15 ms less [11, 20] than
1.3.255 and 43 ms less CPU [41, 44].
