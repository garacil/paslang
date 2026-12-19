# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
RUST_ARM ?= rustc
refs: go-base go-native rust-base rust-native
arm: go-arm rust-arm
go-base go-native: go-%: writer.go
	GOEXPERIMENT=jsonv2 GOAMD64=$(if $(filter base,$*),v1,v3) GOTOOLCHAIN=local GO111MODULE=off GOPROXY=off go build -p $$(nproc) -o $@ $<
go-arm: writer.go
	GOEXPERIMENT=jsonv2 GOARCH=arm64 GOTOOLCHAIN=local GO111MODULE=off GOPROXY=off go build -p $$(nproc) -o $@ $<
rust-base rust-native: rust-%: writer.rs Cargo.toml Cargo.lock
	CARGO_TARGET_DIR=target-$* RUSTFLAGS="-C target-cpu=$(if $(filter base,$*),x86-64,native)" cargo build -j$$(nproc) --release --locked
	cp target-$*/release/writer $@
rust-arm: writer.rs Cargo.toml Cargo.lock
	CARGO_TARGET_DIR=target-arm RUSTC=$(RUST_ARM) CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=aarch64-linux-gnu-gcc cargo build -j$$(nproc) --release --target aarch64-unknown-linux-gnu --locked
	cp target-arm/aarch64-unknown-linux-gnu/release/writer $@

PC ?= paslangc
.PHONY: all refs arm
all: refs paslang-base paslang-native manual-base manual-native
arm: paslang-arm manual-arm

paslang-base paslang-native paslang-arm: paslang-%: writer.paslang
	$(PC) $(if $(filter arm,$*),-target arm64 $(ARMFU),$(FU)) -cpu $(if $(filter native,$*),native,base) -o $@ $<
manual-base manual-native manual-arm: manual-%: manual.paslang
	$(PC) $(if $(filter arm,$*),-target arm64 $(ARMFU),$(FU)) -cpu $(if $(filter native,$*),native,base) -o $@ $<
