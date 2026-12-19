# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
src := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
PC = paslangc
RUST_ARM ?= rustc
.PHONY: programs arm
programs: paslang-amd64 rust-amd64 go-amd64
arm: paslang-arm64 rust-arm64 go-arm64

paslang-amd64: tile.paslang
	$(PC) -cpu v3 -o $@ $<
paslang-arm64: tile.paslang
	$(PC) -target arm64 -cpu base -o $@ $<
rust-amd64: tile.rs
	rustc --edition 2021 -O -C target-cpu=x86-64-v3 -o $@ $<
rust-arm64: tile.rs
	$(RUST_ARM) --edition 2021 -O --target aarch64-unknown-linux-gnu -C linker=aarch64-linux-gnu-gcc -o $@ $<
go-amd64: tile.go vec_amd64.go
	GOEXPERIMENT=simd GOAMD64=v3 GO111MODULE=off GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $^
go-arm64: tile.go vec_arm64.go
	GOEXPERIMENT=simd GOARCH=arm64 GOOS=linux GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $^

tile.%: $(src)tile.%
	cp $< $@

vec_%.go: $(src)vec_%.go
	cp $< $@
