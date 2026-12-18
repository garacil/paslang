# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
S := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
ifneq ($(filter default undefined,$(origin PC)),)
PC = paslangc
endif
RUST_ARM ?= rustc
.PHONY: programs arm
programs: paslang-amd64 required-amd64 rust-amd64 go-amd64
arm: paslang-arm64 rust-arm64 go-arm64

paslang-amd64: $(S)lookup.paslang
	$(PC) -cpu native -tune native -o $@ $<
required.paslang: $(S)lookup.paslang
	printf '%s\n' '{$$define REQUIRED_IMPORT}' | cat - $< > $@
required-amd64: required.paslang
	$(PC) -cpu native -tune native -o $@ $<
rust-amd64: $(S)lookup.rs
	rustc --edition 2021 -O -C target-cpu=native -o $@ $<
go-amd64: $(S)lookup.go
	GOAMD64=v3 GO111MODULE=off GOPROXY=off GOTOOLCHAIN=local CGO_ENABLED=1 go build -p $$(nproc) -trimpath -o $@ $<
paslang-arm64: $(S)lookup.paslang
	$(PC) -target arm64 -cpu base -o $@ $<
rust-arm64: $(S)lookup.rs
	$(RUST_ARM) --edition 2021 -O --target aarch64-unknown-linux-gnu -C linker=aarch64-linux-gnu-gcc -o $@ $<
go-arm64: $(S)lookup.go
	CC=aarch64-linux-gnu-gcc GOARCH=arm64 GOOS=linux CGO_ENABLED=1 GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<
