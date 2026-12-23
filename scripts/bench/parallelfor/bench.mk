# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
src := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
ifneq ($(filter default undefined,$(origin PC)),)
PC = paslangc
endif
OLD_PC ?= $(PC)
.PHONY: programs
programs: paslang manual condition go rust c

paslang: $(src)dispatch.paslang
	$(PC) -cpu native -tune native -o $@ $<

manual.paslang: $(src)dispatch.paslang
	printf '%s\n' '{$$define MANUAL_TEAM}' | cat - $< > $@

manual: manual.paslang
	$(OLD_PC) -cpu native -tune native -o $@ $<

condition.paslang: $(src)dispatch.paslang
	printf '%s\n' '{$$define COND_TEAM}' | cat - $< > $@

condition: condition.paslang
	$(PC) -cpu native -tune native -o $@ $<

go: $(src)dispatch.go
	GOAMD64=v3 GO111MODULE=off GOPROXY=off GOTOOLCHAIN=local go build -p $$(nproc) -trimpath -o $@ $<

rust: $(src)dispatch.rs
	rustc --edition 2021 -O -C target-cpu=native -o $@ $<

c: $(src)spinning.c
	$(CC) -O3 -march=native -pthread -o $@ $<
