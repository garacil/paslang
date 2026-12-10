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

The three-mode control also tested a pointer into the first result that outlives every replacement. Paslang preserved the byte and used its ordinary copying path for the whole loop. Whole-process medians for this bounded control were 26.579 ms in paslang, 19.483 ms in Go and 5.396 ms in Rust. This case measures the cost of one escaped buffer among many private ones.
