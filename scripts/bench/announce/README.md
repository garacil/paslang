# A wait that is announced first

One party puts itself on a list of waiters with a CAS and then goes to
sleep. Another takes it off the list, leaves it a number and wakes it. In
the `turn` case the waiter gives its turn away between the two steps, as
happens when the scheduler stops it there. They are two pasroutines, two
goroutines or two native threads, and the program runs on one CPU.

The waiter checks the number after each wait. A program that returns from a
wait although nobody woke the waiter prints a `wrong` other than 0, and
`run.py` rejects it. A mutex without a lock of its own waits like this.

- paslang: `WaitPush`, `ParkMarked`, `WaitTake` and `ReadyG`.
- C: a token for each thread and a futex, as in the parker of Rust's
  library.
- Rust: `thread::park` and `unpark`.
- Go: a channel with room for one value.

```bash
gcc -std=c17 -O3 -march=native -pthread -o DIRECTORY/c announce.c
rustc -O -C target-cpu=native --edition 2021 -o DIRECTORY/rust announce.rs
GOAMD64=v3 go build -trimpath -o DIRECTORY/go announce.go
paslangc -cpu native -tune native -o DIRECTORY/paslang announce.paslang
taskset -c 11 python3 run.py DIRECTORY paslang c rust go
```

## Results on 2 January 2027 (P925)

Medians of 24 balanced rounds of 200,000 waits on CPU 11 of a Ryzen 9 5950X
with Linux 7.3.8 and nothing else running. GCC 16.2.1, Rust 1.100.1, Go
1.27.5. Nanoseconds for a wait.

| Program | `park` | `turn` | CPU, `park` | CPU, `turn` |
|---|---:|---:|---:|---:|
| Paslang 1.3.262 | 53.8 | 101.7 | 54.9 | 102.6 |
| Go | 237.9 | 392.2 | 240.9 | 394.5 |
| C | 5,169 | 7,548 | 5,157 | 7,531 |
| Rust | 5,232 | 7,603 | 5,221 | 7,588 |

Every paired 95% interval is below zero. The closest is Go in the `park`
case, which takes 184.0 ns more [183.9, 184.6]. CPU 7 gives the same order
and the same medians within 1%.

C and Rust change threads in the kernel for each wait. Go changes goroutines
in its own scheduler, and so does paslang, where the waiter goes on the list
itself and needs no channel.

Paslang 1.3.261 fails the `turn` case. Giving the turn away cleared the
mark that `WaitPush` leaves, and 193,334 of 200,000 waits ended with
nobody's wake.
