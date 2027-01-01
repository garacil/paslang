# Notifications between two processes

Two processes share one page with a request word, a reply word and a value
each way. The caller stores a value and publishes its number. The helper
waits for that number, multiplies the value by seven and answers. A token
is 188 of these round trips, one after another. Both sides check every
value and the script checks the last ones.

The four programs follow one protocol: a compare-and-swap publishes a
number, a waiter that is going to sleep marks the word, and only then does
the publisher write to an eventfd. They sleep through the poller of their
runtime, and C and Rust through `epoll_wait`. Each process has one
processor.

* `park` sleeps at once.
* `spin` first looks at the word 2,000 times in the caller and 4,000 in the
  helper, with a pause between looks.
* `control` is the earlier prototype in the spin mode: each request makes a
  futex call, and the helper is `control.c`.

`progress.paslang` parks 0, 1, 64 and 256 routines on one processor and
times the work of another one.

```bash
d=DIRECTORY
paslangc -cpu native -tune native -o $d/paslang-native notify.paslang
paslangc -cpu native -tune native -o $d/progress progress.paslang
gcc -std=c17 -O3 -march=native -o $d/c-native notify.c
gcc -std=c17 -O3 -march=native -o $d/helper control.c
rustc -C opt-level=3 -C target-cpu=native -o $d/rust-native notify.rs
(cd go && GO111MODULE=off GOAMD64=v3 go build -o $d/go-native .)
python3 measure.py $d --rounds 192 --cpus 8 9 > series.csv
python3 measure.py --report series.csv
python3 progress.py $d/progress
```

## Results on 1 January 2027 (P821)

Medians of 192 balanced rounds of 64 tokens, every one kept, on CPUs 8 and
9 of a Ryzen 9 5950X with Linux 7.3.8 and nothing else running. They are
two cores with one L3 cache. GCC 16.2.1, Rust 1.100.1, Go 1.27.5.

| Sleeping at once | Token | p50 | p95 | p99 | Threads |
|---|---:|---:|---:|---:|---:|
| Paslang 1.3.258 | 738 µs | 3,890 ns | 3,990 ns | 4,450 ns | 1 |
| C | 1,685 µs | 9,230 ns | 9,650 ns | 10,330 ns | 1 |
| Rust | 1,696 µs | 9,250 ns | 9,670 ns | 10,370 ns | 1 |
| Go | 2,060 µs | 9,930 ns | 17,341 ns | 21,881 ns | 3 |

| Spinning | Token | p50 | p95 | p99 | Threads |
|---|---:|---:|---:|---:|---:|
| Paslang 1.3.258 | 22.7 µs | 90 ns | 110 ns | 130 ns | 1 |
| C | 24.4 µs | 100 ns | 140 ns | 140 ns | 1 |
| Rust | 27.3 µs | 110 ns | 140 ns | 140 ns | 1 |
| Go | 29.8 µs | 100 ns | 120 ns | 150 ns | 3 |
| Prototype | 123.2 µs | 610 ns | 715 ns | 760 ns | 1 |

The paired 95% intervals of these four columns are below zero against C,
Rust and Go in both modes. The closest ones are the p99 of the spin, −5.8 ns
against C [−7.9, −3.6] and −6.2 ns against Rust [−8.2, −3.8]. The clock has
steps of 10 ns. The longest trip of a round is an interrupt and is not
resolved against C or Rust when they spin.

A helper that waits uses no processor time in any program.

With 1, 64 or 256 parked routines on one processor the process keeps three
threads and uses 0.1 % of a CPU. A piece of work of another routine takes
10 µs in place of 6, whatever the number of parked ones.

## Where it does not win

The learned wait depends on the distance between the two processors. In 12
rounds on each of the pairs 2–3, 4–7, 12–13 and 24–25 Paslang also has the
shortest token and p50, but the p95 and p99 of 2–3, 4–7 and 12–13 are mixed.
On the two threads of one core (12 and 28) it loses: 26.4 µs a token against
20.1 in C, 22.5 in Rust and 24.2 in Go. This is P920.

In eleven patterns of work, fixed and irregular, of up to 1.3 µs a round
trip, the learned wait takes no longer per token than looking all the time.
With irregular answers its p99 can be 5 to 20 ns higher.
