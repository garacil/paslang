# Time to report the end of an attached program

A program can finish between the debugger waking its last routine and
sending the reply to `continue`. The console must print `the program ended`
exactly once in either order. The [regression test](../../check_debug_attach.py)
also checks rejected commands, failed writes, connection resets, incomplete
replies, new stops, stepping, explicit quits and restarts.

## Measurement

The [driver](compare.py) plays the debugger on a Linux abstract Unix socket.
[Paslang](attach.paslang) runs the production console. The [Go](attach.go)
and [Rust](attach.rs) clients implement just this fixed session. The driver
checks the requests and console transcript, including the final newline.

Timing starts once the driver has received `continue g1` and the echoed
command. It either closes its write side immediately or sends `ok`, reads
`wait 200` and closes its write side. Timing ends when the driver reads
the end message from the stdout pipe. These intervals include scheduling
and the peer's work. Process startup, initial stop, source listing and
process teardown are outside the timer.

On 2026-12-12 an AMD Ryzen 7 4800H ran the driver on logical CPU 2 and
each client on CPU 4. The builds used paslang P776, Go 1.27.4-X:nodwarf5
and Rust 1.100.1. Six warm-up rounds preceded 120 measured rounds with
rotating order. Times in microseconds show the median and the middle 50%
of [the samples](samples.csv). The CSV records nanoseconds, with
`candidate` for paslang and `ack=1` for the extra exchange.

| Last exchange | paslang | Go | Rust |
|---|---:|---:|---:|
| EOF before reply | 14.60 (13.27–15.45) | 27.55 (24.79–32.74) | 17.67 (17.25–18.25) |
| Reply, wait, EOF | 26.78 (25.04–28.57) | 43.23 (41.96–45.69) | 27.17 (21.07–30.52) |

Paslang had the lowest median for an immediate close. With the extra
exchange, the paslang and Rust distributions overlap. The comparison
covers this final exchange only.

In the amd64 binaries, Go checks the error against `io.EOF` and the
length of the returned line. Rust tests the read result and byte count
separately. Paslang's `Request` checks the full write and reads into the
console buffer. A zero count selects the closed state, a negative count
keeps the failure state and positive counts go to the line reader.
This distinction prevents a reset with an unread request from appearing
as program completion.

## Reproduce

From the repository root with a native paslang SDK on GNU/Linux x86-64-v3,
choose two logical CPUs on separate cores. Run on an idle machine.

```sh
out=build/debugattach
src=scripts/bench/debugattach
mkdir -p "$out/candidate" "$out/go" "$out/rust"
paslangc -cpu native -o "$out/candidate/attach" "$src/attach.paslang"
GOAMD64=v3 go build -o "$out/go/attach" "$src/attach.go"
rustc --edition 2021 -O -C target-cpu=native -o "$out/rust/attach" "$src/attach.rs"
python3 -IB "$src/compare.py" "$out" --cpu 2 --client-cpu 4 > "$out/samples.csv"
```
