# SQLite through the C ABI

Each program opens an in-memory database and times 256 complete queries.
Each query prepares the same recursive SQL expression, binds the iteration
number, sums the integers 1 through 2,048, reads the result, checks for
the end of the rows and finalizes the statement. Opening and closing the
database are outside the timed interval. The output is the checksum
(`537165696`) and elapsed nanoseconds. Pass any argument for a single
verification run with checksum `2098176`.

On Linux x86-64-v3 with SQLite development files installed, build from
this directory with the installed compiler and run on the same core.

```sh
paslangc -cpu v3 -o /tmp/query-paslang query.paslang
GOAMD64=v3 CGO_ENABLED=1 go build -p "$(nproc)" -trimpath -o /tmp/query-go query.go
rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o /tmp/query-rust query.rs
export PASLANG_MAXPROCS=1 GOMAXPROCS=1
for lang in paslang rust go
do
    taskset -c 10 /tmp/query-"$lang"
done
```

Choose an available CPU on your machine, keep its SMT sibling idle and
verify that all three programs load the same libsqlite3.so.0. Warm up each
program twice, then rotate execution order over all six permutations four
times. Report the median and quartiles of the internal times. This measures
a complete SQLite workload, including the cost of the calls across the ABI.
Use emulation for correctness checks only.
