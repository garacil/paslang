# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
src := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
PC = paslangc
RUST_ARM ?= rustc
.PHONY: programs arm
programs: paslang-amd64 rust-amd64 go-amd64
arm: paslang-arm64 rust-arm64 go-arm64

paslang-amd64: rotate.paslang
	$(PC) -cpu v3 -o $@ $<
paslang-arm64: rotate.paslang
	$(PC) -target arm64 -cpu base -o $@ $<
rust-amd64: rotate.rs
	rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o $@ $<
rust-arm64: rotate.rs
	$(RUST_ARM) --edition 2021 -O --target aarch64-unknown-linux-gnu -C linker=aarch64-linux-gnu-gcc -o $@ $<
go-amd64: rotate.go
	GOAMD64=v3 GO111MODULE=off GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<
go-arm64: rotate.go
	GOARCH=arm64 GOOS=linux GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<

rotate.%: $(src)rotate.%
	cp $< $@
