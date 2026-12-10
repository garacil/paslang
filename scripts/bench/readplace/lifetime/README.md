# Lifetime of owned string copies

The three programs build 104 templates, make 4,096 owned copies, and score every batch of 64 in order. With `ring` they retain the most recent 64 results. With `all` they retain all 4,096. A final traversal scores the retained strings a second time. Both workloads request 54,637,568 bytes of payload copies. Lengths range from 17 to 65,539 bytes.

From the repository root, build and run on Linux amd64 with x86-64-v3 support:

```sh
out=build/lifetime
src=scripts/bench/readplace/lifetime
mkdir -p "$out"
paslangc -target amd64 -cpu v3 -o "$out/paslang" "$src/lifetime.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/lifetime.go"
rustc -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/lifetime.rs"
for lang in paslang go rust; do
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" ring
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" all
done
```

The expected outputs are `4096 1389511872` for the ring and `4096 2069217152` with all results retained.

## Measurements on December 10, 2026

Whole-process medians in milliseconds on a Ryzen 7 4800H, one logical processor (CPU 10), x86-64-v3, Go 1.27.4 and Rust 1.100.1. The paslang applications used identical SDK libraries.

| Retained results | Previous paslang | P780 candidate | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64 | 26.203 | 5.226 | 19.136 | 5.462 |
| 4,096 | 43.846 | 43.991 | 38.558 | 37.206 |

For the ring, the candidate and Rust had overlapping middle halves. Paslang's median minor page faults fell from 4,804.5 to 923 and peak RSS from 16,462 to 3,504 KiB. Replacing a retained slot makes its old buffer available again after the producer's last reader. In a separate allocation-count run, the bounded workload charged 1,987,552 bytes and charged zero after the first two batches. Keeping every result alive charged 61,032,136 bytes on both compilers.

## Keeping a pointer into the first result

The three programs in `escape/` publish the address of the first row's middle byte after storing the row in the result array. They read that byte after all 4,096 replacements, check that it is still `A`, and include it in the checksum. For the 64-slot ring, Rust keeps the displaced first string alive until the read. The other displaced strings can be dropped normally. Go and paslang trace the interior pointer.

```sh
out=build/lifetime-escape
src=scripts/bench/readplace/lifetime/escape
mkdir -p "$out"
paslangc -target amd64 -cpu v3 -o "$out/paslang" "$src/escape.paslang"
GOAMD64=v3 go build -trimpath -o "$out/go" "$src/escape.go"
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust" "$src/escape.rs"
for lang in paslang go rust; do
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" ring
    PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang" all
done
```

The expected outputs are `4096 125195137` with the last 64 held and `4096 1868705985` with all held. Whole-process medians below are from 24 interleaved runs per cell, following two warm-ups, on the same Ryzen 7 4800H and compiler profiles described above. All runs used CPU 10. The two paslang programs used their respective runtime libraries.

| Published pointers | Results held | Previous paslang (ms) | P781 (ms) | Go (ms) | Rust (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| One | 64 | 26.535 | 5.432 | 22.263 | 5.328 |
| One | 4,096 | 44.366 | 44.309 | 45.893 | 37.780 |
| None | 64 | 5.624 | 5.269 | 22.506 | 5.267 |
| None | 4,096 | 44.461 | 44.516 | 45.053 | 37.706 |

With the pointer and the 64-slot ring, paslang's peak resident memory fell from 16,576 to 3,504 KiB and median minor page faults fell from 4,967 to 928. The middle half of paslang's times was 5.173–5.844 ms. Rust's was 4.903–6.107 ms. In separate instrumented runs, collections fell from 13 to zero. With a high collection goal, the heap charged 1,995,744 bytes, down from 61,032,136. For the private 64-slot ring the heap charged 1,987,552 bytes on both compilers.

When all results stay live, the 4,096 payloads contain 54,637,568 bytes. On paslang the corresponding heap slots occupy 60,936,192 bytes including their ownership headers and allocator rounding. The Rust allocator received 4,096 requests totalling 54,637,568 bytes. In a separate all-live control, reducing each of the 512 largest strings from 65,539 to 65,535 bytes let each fit in one fewer 8 KiB page in paslang. Peak resident memory fell from 61,360 to 59,184 KiB. This boundary cost remains even when no pointer escapes.
