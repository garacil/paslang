# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
src := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
PC = paslangc
RUST_ARM ?= rustc
.PHONY: programs arm
programs: paslang-amd64 rust-amd64 go-amd64
arm: paslang-arm64 rust-arm64 go-arm64

paslang-amd64: consume.paslang payload.txt
	$(PC) -cpu native -tune native -o $@ $<
paslang-arm64: consume.paslang payload.txt
	$(PC) -target arm64 -cpu base -o $@ $<
rust-amd64: consume.rs payload.txt
	rustc --edition 2021 -O -C target-cpu=native -o $@ $<
rust-arm64: consume.rs payload.txt
	$(RUST_ARM) --edition 2021 -O --target aarch64-unknown-linux-gnu -C linker=aarch64-linux-gnu-gcc -o $@ $<
go-amd64: consume.go payload.txt
	GOAMD64=v3 GO111MODULE=off GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<
go-arm64: consume.go payload.txt
	GOARCH=arm64 GOOS=linux GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<

consume.%: $(src)consume.%
	cp $< $@
payload.txt: $(src)fixture.py
	python3 -IB $<
