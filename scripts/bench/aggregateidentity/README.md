# Identity of a reference to a live aggregate

The `identity` programs fill a 64-word local array from a seed, read the
whole array to produce the seed for the next call, and check its address
after both operations. In `global` mode a field in a global record holds
the typed pointer for the duration of the call. In `local` mode a field
in a local record holds it. The programs only compare the saved pointer.
A failed identity check exits with status 3. Rust's shared field is an
atomic pointer with relaxed loads and stores.

The `strings/record` programs hold a typed pointer to a local array of
64 strings while copying and scoring 4,096 inputs. They retain the last
64 strings with `ring` and all 4,096 with `all`. These inputs and
checksums are shared with the string-copy lifetime benchmark. The
holder is cleared while the declaring frame is still live. The original
three programs are in [the string-copy benchmark](../readplace/lifetime/).

Build and run from the repository root on Linux amd64 with x86-64-v3 support.

```sh
out=build/aggregate-identity
src=scripts/bench/aggregateidentity
mkdir -p "$out"
for stem in identity strings/record; do
    name=${stem##*/}
    paslangc -target amd64 -cpu v3 -o "$out/paslang-$name" "$src/$stem.paslang"
    GOAMD64=v3 go build -trimpath -o "$out/go-$name" "$src/$stem.go"
    rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o "$out/rust-$name" "$src/$stem.rs"
done
for lang in paslang go rust; do
    for mode in global local; do
        PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang-identity" "$mode" 65536
    done
    for mode in ring all; do
        PASLANG_MAXPROCS=1 GOMAXPROCS=1 "$out/$lang-record" "$mode"
    done
done
```

## Measurements on December 11, 2026

Whole-process milliseconds on a Ryzen 7 4800H, Linux amd64, using CPU 10
and one runtime processor. Each program ran twice to warm up and then
24 times in shuffled order. Values are medians, with the first and third
quartiles in parentheses. Both paslang applications used their own SDK
libraries. The Go compiler was 1.27.4 and rustc was 1.100.1 with LLVM
23.1.5. All three applications targeted x86-64-v3.

| Input | P782 | P783 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| 64-word array, one published call | 0.453 (0.436–0.524) | 0.427 (0.420–0.467) | 1.651 (1.539–1.965) | 0.796 (0.777–0.859) |
| 64-word array, 65,536 published calls | 15.606 (15.522–15.861) | 23.714 (23.480–24.231) | 17.562 (17.278–18.484) | 3.621 (3.575–3.787) |
| 64-word array, 65,536 local calls | 9.869 (9.743–10.134) | 9.880 (9.739–9.986) | 10.057 (9.861–10.319) | 3.631 (3.591–3.790) |
| 64 strings retained, array address published | 27.223 (26.655–27.834) | 27.454 (26.058–28.410) | 19.667 (18.653–21.090) | 4.991 (4.614–5.743) |
| 64 strings retained, original program | 5.850 (5.004–7.186) | 5.518 (5.072–6.026) | 20.582 (19.280–21.674) | 5.312 (4.969–6.707) |
| 4,096 strings retained, array address published | 42.858 (42.193–43.732) | 43.072 (42.546–43.715) | 25.882 (24.538–26.799) | 38.304 (37.761–39.295) |
| 4,096 strings retained, original program | 42.938 (42.388–43.920) | 42.751 (42.386–43.246) | 26.328 (24.460–27.062) | 38.634 (37.673–39.340) |

The 65,536-call checksum was `65536 490000440` in
both modes. With automatic collections held above the measured work,
P783 charged 33,554,432 bytes for the published arrays and 0 for local
arrays. Go allocated 33,554,432 bytes in
65,536 objects for publication and 0 bytes for
the local case. Rust requested 0 allocator bytes in either mode.
The linked P783 code allocates one 512-byte object in the published
function. The local function keeps the array in its frame. Go makes the
same placement decisions. Rust keeps both arrays in a native frame
and reloads the published pointer for comparison.

The string checksums were `4096 1389511872` for the ring and
`4096 2069217152` with all strings retained. Publishing the
array address makes paslang take the fresh-copy path for each row.
With 64 retained strings this charged 54,989,000 bytes during the
copy and scoring loops. The original program reuses displaced buffers.

## P785 string buffer reuse

The published and private arrays use the same inputs, retained lengths and checksums as above. Each cell gives the median whole-process time in milliseconds and the first and third quartiles over 24 shuffled rounds, after two warm-ups. These runs used CPU 10 on the same Ryzen 7 4800H, one runtime processor, default collection and x86-64-v3 on 2026-12-11.

| Array and retention | P783 | P785 | Go | Rust |
| --- | ---: | ---: | ---: | ---: |
| Published, last 64 | 33.493 (30.309–34.999) | 7.410 (5.944–9.245) | 28.399 (25.190–29.989) | 5.650 (5.442–8.550) |
| Published, all 4,096 | 47.850 (45.735–50.144) | 49.357 (45.398–51.543) | 53.966 (51.106–58.715) | 44.915 (42.543–47.668) |
| Private, last 64 | 7.978 (6.704–9.872) | 6.892 (5.698–9.804) | 28.357 (25.785–32.680) | 6.833 (4.967–8.216) |
| Private, all 4,096 | 48.010 (45.225–51.016) | 48.758 (46.938–52.333) | 55.107 (52.918–58.168) | 43.984 (40.484–46.411) |

With the address published and the last 64 copies retained, peak RSS fell from 18,736 to 3,504 KiB and median minor faults from 5,444 to 912. Separate runs with collection held above the measured work charged 54,989,000 and 1,744,096 bytes respectively. With all copies live, the corresponding charges were 54,989,000 and 54,989,000 bytes.
