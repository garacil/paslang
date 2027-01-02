# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
#
# paslang is free software: you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# paslang is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
# General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with paslang.  If not, see <https://www.gnu.org/licenses/>.

# GNU installation directories. ./configure writes config.mk.
# Defaults match the GNU coding standards, so make works before configure.
-include config.mk

prefix ?= /usr/local
exec_prefix ?= $(prefix)
bindir ?= $(exec_prefix)/bin
sbindir ?= $(exec_prefix)/sbin
libexecdir ?= $(exec_prefix)/libexec
libdir ?= $(exec_prefix)/lib
includedir ?= $(prefix)/include
datarootdir ?= $(prefix)/share
datadir ?= $(datarootdir)
docdir ?= $(datarootdir)/doc/paslang
htmldir ?= $(docdir)
dvidir ?= $(docdir)
pdfdir ?= $(docdir)
psdir ?= $(docdir)
mandir ?= $(datarootdir)/man
infodir ?= $(datarootdir)/info
localedir ?= $(datarootdir)/locale
MSGFMT ?= msgfmt
SQLAPI_JOBS ?= $(shell nproc)
MSGCMP ?= msgcmp
srcdir ?= .
INSTALL ?= install
INSTALL_PROGRAM ?= $(INSTALL)
INSTALL_DATA ?= $(INSTALL) -m 644
MAKEINFO ?= makeinfo
TEXI2DVI ?= texi2dvi
TEXI2PDF ?= texi2pdf
DVIPS ?= dvips
ETAGS ?= etags
INSTALL_INFO ?= install-info
NORMAL_INSTALL = :
PRE_INSTALL = :
POST_INSTALL = :

# Every tool a recipe runs writes its messages in one language and compares
# text one way, whatever the locale of who types make: the checks read what
# objdump, readelf and others print (P653; started with LANG=es_ES.UTF-8,
# objdump wrote "Desensamblado de la sección" and scripts/check_loopmaps.py
# reported a routine without its calls). LANGUAGE is what GNU gettext reads
# before the locale's own messages.
export LC_ALL := C.UTF-8
unexport LANGUAGE

OUTDIR   := ./bin
BUILDDIR := ./build
# paslang is built by paslangc alone (P262, Reglas 9 and 15). The oldest
# paslangc that compiles these sources (cmd/paslangc says it with $if
# too), and the seed a machine with none starts from: the assembly
# paslangc writes for itself, built with as and ld (scripts/bootstrap_seed.py).
BOOT_MIN := 1.1.156
SEED_DIR := bootstrap
ifneq ($(srcdir),.)
# Keep generated seeds and Python caches out of the source tree.
SEED_DIR := $(BUILDDIR)/bootstrap
export PYTHONDONTWRITEBYTECODE := 1
endif
# The processor bin/paslangc is built for (P264, Reglas 14 and 15): the
# machine building it, as every program is by default; make
# SELF_CPU=<processor, level or features> another, base for any machine
# of its kind. Its units and the core units it links are built for it
# too, in the stage's own directory; the installed core units stay built
# for base and their level (P143). What a release carries for other
# machines, bin/paslangc-base and bin/paslangc-arm64, is built for base.
SELF_CPU ?= native

# The ordinary comparison retains the complete Go suite under the reviewed
# CPU policy. Select the host/OS Go level explicitly; Rust is opt-in.
BENCH_REFERENCE ?= go
BENCH_PAIRS ?=
BENCH_CPU ?=
BENCH_GO_NATIVE_LEVEL ?=
BENCH_RUST_TARGET ?=
BENCH_RUST_SYSROOT ?=
BENCH_RUST_PROVIDER ?=
BENCH_RUST_CAPABILITY_PROOF ?=
BENCH_REF_ARGS = $(if $(BENCH_REFERENCE),--reference "$(BENCH_REFERENCE)") $(if $(BENCH_CPU),--cpu "$(BENCH_CPU)") $(if $(BENCH_GO_NATIVE_LEVEL),--go-native-level "$(BENCH_GO_NATIVE_LEVEL)") $(if $(BENCH_RUST_TARGET),--rust-target "$(BENCH_RUST_TARGET)") $(if $(BENCH_RUST_SYSROOT),--rust-sysroot "$(BENCH_RUST_SYSROOT)") $(if $(BENCH_RUST_PROVIDER),--rust-provider "$(BENCH_RUST_PROVIDER)") $(if $(BENCH_RUST_CAPABILITY_PROOF),--rust-capability-proof "$(BENCH_RUST_CAPABILITY_PROOF)")
BENCH_PAIR_ARGS = $(if $(BENCH_PAIRS),--pairs "$(BENCH_PAIRS)")
BENCH_RUST_PAIRS := b1loop,b2str,b5map,b6smap,b7narrow,b8ptr,b10rot,b14sort,b24math,b26slice,b31map,b44fma

PASLANG_SRC := \
	src/compiler/pasast.paslang \
	src/compiler/paslex.paslang \
	src/compiler/pasparse.paslang \
	src/compiler/pasopt.paslang \
	src/compiler/pasemit.paslang \
	src/compiler/pasiface.paslang \
	src/compiler/pashelp.paslang \
	src/lib/paslib.paslang \
	src/lib/paslinux.paslang \
	cmd/paslangc/paslangc.paslang

.PHONY: package distpkg release-assets check-release bench-rust bench-rust-rounds bench-rounds all hello check check-arm64 check-sha-sdk check-gc-policy clean bootstrap-seed check-seeds reproduce-seeds check-bootstrap self self-arm64 stage compilers core core-arm64 libs libs-arm64 bench manual \
	install install-strip uninstall installdirs installcheck \
	mostlyclean distclean maintainer-clean info html pdf dvi ps check-manual pot check-po \
	install-info install-html install-pdf install-dvi install-ps uninstall-manual dist distcheck check-offline

SELF_UNITS := \
	src/lib/paslinux.paslang \
	src/lib/paslib.paslang \
	src/compiler/pasast.paslang \
	src/compiler/paslex.paslang \
	src/compiler/pasiface.paslang \
	src/compiler/pashelp.paslang \
	src/compiler/pasparse.paslang \
	src/compiler/pasopt.paslang \
	src/compiler/pasemit.paslang

A64DIR := $(BUILDDIR)/a64

# The machine make runs on, which configure found (config.mk), else
# uname: make builds and installs that machine's units. paslangc
# assembles amd64 with /usr/bin/as, so the amd64 units are built on amd64
# alone. The arm64 units are built on arm64, and on amd64 when asked for
# (./configure --enable-arm64, or ARM64=yes), which needs the arm64
# binutils by the paths paslangc runs them (Assemble and the link in
# cmd/paslangc). make check, on amd64, needs both.
ifeq ($(origin MACHINE),undefined)
ifneq ($(filter aarch64 arm64,$(shell uname -m)),)
MACHINE := arm64
else
MACHINE := amd64
endif
endif
ARM64 ?=
ifeq ($(MACHINE),arm64)
AMD64 :=
override ARM64 := yes
else
AMD64 := yes
endif

# Every unit is built again for one processor level of each machine
# (P143), x86-64-v3 and ARMv8.2 with its crypto extension, in a
# directory beside the base build: a program compiled for a -cpu with
# every feature of the level links those objects, so a unit's words
# that choose a kernel by -cpu take the program's, as Go compiles every
# package at its GOAMD64 level. The interfaces (.pi) are the same.
# amd64's level is x86-64-v3 with AES-NI and PCLMULQDQ (P465), which v3
# leaves out and pascipher's kernels need, in the directory v3.
LVL_X64 := v3
LVL_X64_CPU := v3+aes+pclmul
LVL_X64_SHA := v3+sha
LVL_X64_SHA_CPU := $(LVL_X64_CPU)+sha
SHA_LIB_UNITS := src/lib/pascipher.paslang src/lib/pasnist.paslang src/lib/pastls.paslang src/lib/httpserver.paslang
SHA_UNITS := src/lib/pashash.paslang $(SHA_LIB_UNITS)
SHA_SDK_ARGS := $(foreach u,$(SHA_UNITS),--extra-level-object amd64 $(BUILDDIR) $(LVL_X64_SHA) $(notdir $(basename $(u))))
LVL_A64 := v8.2+crypto
A64_OBJDUMP ?= aarch64-linux-gnu-objdump

# The golden tests: testdata/<t>.paslang must print testdata/<t>.out.
GOLDEN := hello arith ifthen loops const caseof procs recfn records ptrs arrs strs grow paswork pingpong chclose sel exc excg nest cls gen enums sets dbg opt gdbg inherit rtti args8 mevent slice chlit armmeth propacc runes variant opadd args20 iface opmore props pindex dwarfloc shift dynnil xor inhcall isas sysid forward defaults abstract overload methov strdef trig logexp arctan invpow logx trig2 hyper miscmath xxh32 xxh64 map1 map2 sync1 sync2 finexit zerolocal pchar selx selstress wrchar chstr lookpath strcmp dupparam recarg funcval constk regloop reszero divconst bareln gctypes chr charcat heapspan blobzero gcbasic mapsplit stackmap trygrow growgc xxh3 mapgetstr bounds fairq sized fwdptr constexpr int2real typedconst caserange emptystmt writefmt realparse realfmt valpar strcow chanany chanbuf memmove overnarrow slicegrow fatexit narrow narrowmem recalign narrowbounds dwarfnarrow narrowgo forlimit bce inplace narrowasm slicereg forrun addrform bcerun inspine framearr realstep f32conv single dwarfreal ptrtyped ptrarith ptrsafe memview checkptr ptrreach cpwalk realint quadcore quadfmt quad quadconst dwarfquad bitops declorder convchain bitwords bitmem bitany views blocks wide ifdef quadfast memwords cas32 cpuwords vectors vecmore inlineasm vecpool addrlocal rotwords rotmem ctxwords append funcval2 closures pasargs ifaceargs vshrs64 auditfix closurebox audit2 visibility freedestroy reservedall nodeadlock mapfix tree1 tree2 hash1 store1 immwide constref inline1 stackargs mainexit networds charcmp unixsock sigpipe sleepmany deadlines strfill narrowpop tobject1 excobj1 excobj2 excobj3 classref1 ctorargs aconst1 aconst2 methdef1 set256 subrange1 subrange2 helper1 helper2 strwords strkern slicedit strcmpk scope1 classfwd ifacebind overconv overrank valunsigned sysutils1 sysutils2 initvar extended1 valround valround2 cmpwords fmtfloat1 fmtfloat2 format1 realtext quadtext valrange hidesys arrindex constround dates1 dates2 nestscope recmeth
GOLDEN_A64 := map1 map2 sync1 sync2 finexit zerolocal pchar pingpong sel chclose paswork selx selstress wrchar args8 arith arrs caseof chlit cls const enums exc excg gen grow hyper ifthen inherit loops mevent miscmath nest procs ptrs recfn records sets strs trig2 xxh32 xxh64 rtti gdbg chstr strcmp recarg funcval constk regloop reszero divconst bareln gctypes chr charcat heapspan blobzero gcbasic mapsplit stackmap trygrow growgc xxh3 mapgetstr bounds fairq sized fwdptr constexpr int2real typedconst caserange emptystmt writefmt realparse realfmt valpar strcow chanany chanbuf memmove overnarrow slicegrow fatexit narrow narrowmem recalign narrowbounds dwarfnarrow narrowgo forlimit bce inplace narrowasm slicereg forrun addrform bcerun inspine framearr realstep f32conv single dwarfreal ptrtyped ptrarith ptrsafe memview checkptr ptrreach cpwalk realint quadcore quadfmt quad quadconst dwarfquad bitops declorder convchain bitwords bitmem bitany views blocks wide ifdef quadfast memwords cas32 cpuwords vectors vecmore inlineasm vecpool addrlocal rotwords rotmem ctxwords append funcval2 closures pasargs ifaceargs vshrs64 auditfix closurebox audit2 visibility freedestroy reservedall nodeadlock mapfix tree1 tree2 hash1 store1 immwide constref inline1 stackargs mainexit networds charcmp unixsock sigpipe sleepmany deadlines strfill narrowpop tobject1 excobj1 excobj2 excobj3 classref1 ctorargs aconst1 aconst2 methdef1 set256 subrange1 subrange2 helper1 helper2 strwords strkern slicedit strcmpk scope1 classfwd ifacebind overconv overrank valunsigned sysutils1 sysutils2 initvar extended1 valround valround2 cmpwords fmtfloat1 fmtfloat2 format1 realtext quadtext valrange hidesys arrindex constround dates1 dates2 nestscope recmeth

# P523: typed allocation stays usable in safe code, including across a park.
GOLDEN += safenew
GOLDEN_A64 += safenew

# P584: actual string views retain their zero, nil, length and mark checks.
GOLDEN += strviewrange
GOLDEN_A64 += strviewrange

# P591: deferred cooperative checks keep every map with its code.
GOLDEN += loopmaporder
GOLDEN_A64 += loopmaporder

# P457: a field reader keeps every byte when a property has a method setter.
GOLDEN += propfield
GOLDEN_A64 += propfield

# P577: a debugger can still stop around calls put in as expressions.
GOLDEN += inlinebreak
GOLDEN_A64 += inlinebreak

# P589: value snapshots do not depend on a routine or unit name prefix.
GOLDEN += callprovenance
GOLDEN_A64 += callprovenance

# P594: RFC6979 signing, fixed-width ES256/ES384 and secure key generation.
GOLDEN += nistsign
GOLDEN_A64 += nistsign

# P166: record operands bind once, including a with inside recursion.
GOLDEN += withonce withcapture withmap
GOLDEN_A64 += withonce withcapture withmap
# P343: HMAC with its pad in the hash state, no copy of the message.
GOLDEN += hmacstream
GOLDEN_A64 += hmacstream
# P678: RFC vectors, exact-byte boundaries and per-routine roots.
GOLDEN += pbkdf2 pbkdf2bytes pbkdf2routines pbkdf2args
GOLDEN_A64 += pbkdf2 pbkdf2bytes pbkdf2routines pbkdf2args
# P850: ordinary routine lookup after the innermost with operands.
GOLDEN += withcalls
GOLDEN_A64 += withcalls
# P172: with on an object.
GOLDEN += withobj
GOLDEN_A64 += withobj
GOLDEN += treewide
GOLDEN_A64 += treewide
GOLDEN += recstatic
GOLDEN_A64 += recstatic
GOLDEN += nestednames nestedmore nestedgeneric genericlocal
GOLDEN_A64 += nestednames nestedmore nestedgeneric genericlocal
GOLDEN += forkguard forksignals
GOLDEN_A64 += forkguard forksignals
GOLDEN += textcasts
GOLDEN_A64 += textcasts
GOLDEN += ult
GOLDEN_A64 += ult
GOLDEN += carry
GOLDEN_A64 += carry
GOLDEN += funnel
GOLDEN_A64 += funnel
GOLDEN += slots
GOLDEN_A64 += slots
GOLDEN += regs
GOLDEN_A64 += regs
GOLDEN += flatelen
GOLDEN_A64 += flatelen
GOLDEN += dloop
GOLDEN_A64 += dloop
GOLDEN += adler
GOLDEN_A64 += adler
GOLDEN += civil
GOLDEN_A64 += civil
GOLDEN += outw
GOLDEN_A64 += outw
GOLDEN += divnn
GOLDEN_A64 += divnn
GOLDEN += mathgo
GOLDEN_A64 += mathgo
GOLDEN += dflat
GOLDEN_A64 += dflat
GOLDEN += signs
GOLDEN_A64 += signs
GOLDEN += stackpool
GOLDEN_A64 += stackpool
GOLDEN += syshelpers sysguid
GOLDEN_A64 += syshelpers sysguid
GOLDEN += sysfamilies
GOLDEN_A64 += sysfamilies
GOLDEN += currency1 syscurrency corekinds
GOLDEN_A64 += currency1 syscurrency corekinds
GOLDEN += placeonce dwarfcurrency selectflow realincplace quadincplace intcompplace
GOLDEN_A64 += placeonce dwarfcurrency selectflow realincplace quadincplace intcompplace
GOLDEN += arrayidentity
GOLDEN_A64 += arrayidentity
GOLDEN += debuggrow
GOLDEN_A64 += debuggrow
# P197: maps made by 64 routines at once each take a seed of their own.
GOLDEN += mapseed
GOLDEN_A64 += mapseed
# P198: strings that are views of a block nothing writes (PasStrView).
GOLDEN += strview
GOLDEN_A64 += strview
# P199: the one loop of I/O that parks (PasIoRetry): EINTR, EAGAIN on
# pipes and sockets, deadlines, failed waits, 64 routines parked.
GOLDEN += ioretry
GOLDEN_A64 += ioretry
# P212: standard output and standard error, a lock each; a WriteLn that
# fits in 4096 bytes is one write, so two streams on one pipe keep their
# lines whole.
GOLDEN += stdlocks
GOLDEN_A64 += stdlocks
# P213: WaitMs with no time left answers 0 at once, on a pipe and a
# socket, from main and from a routine while main goes on.
GOLDEN += waitms0
GOLDEN_A64 += waitms0
# P214, P222: SetLength that shortens a string it owns keeps its block
# while the string fills more than half of it; a shared string, a
# literal and a view are still copied.
GOLDEN += strshrink
GOLDEN_A64 += strshrink
# P215: UdpRecvFrom and UdpRecvFromMs are one body: an IPv6 sender, an
# IPv4 one and an empty datagram named alike by both, on both machines.
GOLDEN += udpfrom socketbuffers shmviews
GOLDEN_A64 += udpfrom socketbuffers shmviews
# P216: connecting waits as Go's netFD.connect does: slow connects while
# the listener's queue is full, closed ports, unreachable addresses and
# a deadline that bounds a name's resolution (check_syscalls.py adds
# EINTR, a spurious wake and a silent nameserver under gdb).
GOLDEN += connwait
GOLDEN_A64 += connwait
# P227: TryGet of a map marks the strings it copies out, as TryGet of a
# tree does: a write to the copy left the map's value changed.
GOLDEN += trygetshare
GOLDEN_A64 += trygetshare
# P228: an element of a tree given as a var or out argument is its
# value's slot on both machines, as a map's is.
GOLDEN += treevarg
GOLDEN_A64 += treevarg
# P221: a string a routine builds and returns is stored without the
# shared mark; one another variable holds is marked whichever way it
# reaches Result, and the holder never changes.
GOLDEN += resultmark
GOLDEN_A64 += resultmark
# P242: s := s + x and s += x grow s in its own block when it has room,
# and a block past 32 KiB grows where it is: every answer is the
# concatenation's, through every kind of place, shared strings, places
# x's routines change, the collector and two large strings in turn.
GOLDEN += strappend
GOLDEN_A64 += strappend
# a condition as branches against the same condition as a value (P265)
GOLDEN += condjump
GOLDEN_A64 += condjump
# a function of one expression goes in as its expression (P266)
GOLDEN += exprinline
GOLDEN_A64 += exprinline
# the processor in the code: $CPU and $TUNE, LZCNT and TZCNT (P261)
GOLDEN += cputune
GOLDEN_A64 += cputune
# UTF-8 validation, one kernel per machine (P201)
GOLDEN += utf8kern
GOLDEN_A64 += utf8kern
GOLDEN += longslice
GOLDEN_A64 += longslice
GOLDEN += rtlong
GOLDEN_A64 += rtlong
# P806. Streaming stores, overlap, guarded boundaries and publication.
GOLDEN += streamcopy
GOLDEN_A64 += streamcopy
GOLDEN += fillkern
GOLDEN_A64 += fillkern
# JSON's scans, one kernel per machine (P202)
GOLDEN += jsonkern
GOLDEN_A64 += jsonkern
# the json type (P203): reading, the errors, the numbers, RFC 8785, and a
# document read by 64 routines at once
GOLDEN += json1 json2 jsonnum jsoncanon jsonshare
GOLDEN_A64 += json1 json2 jsonnum jsoncanon jsonshare
# P203: a register-held index scaled for a record of 56 bytes in a loop
# whose run end lives in r11
GOLDEN += chunkidx
GOLDEN_A64 += chunkidx
# P263: code chooses by the version of paslangc compiling it: {$if},
# {$elseif}, PASLANG_FULLVERSION and its parts, defined(), skipped branches.
GOLDEN += condver
GOLDEN_A64 += condver
# P274: paslib reads a whole file in place: every length about 512
# and 4096, some MB, a pipe a child writes, a file of /proc, a
# directory, ReadPrefix and RunCapture, the bytes compared.
GOLDEN += readwhole
GOLDEN_A64 += readwhole
# P275: a var or out parameter of a record goes in place; a place found
# through a variable another var parameter is given stays a call.
GOLDEN += inlinevar
GOLDEN_A64 += inlinevar
# P276: SysUtils reads a whole file into the result itself: lengths about
# 512 and 4096 and some MB, budgets either side, a handle in the middle,
# GetFileAsString, /proc, a pipe a routine writes.
GOLDEN += syswhole
GOLDEN_A64 += syswhole
# P277: every descriptor paslib opens closes on exec: the flag in
# /proc/self/fdinfo, and a child another routine runs has none of them.
GOLDEN += cloexec
GOLDEN_A64 += cloexec
# P204: json with the rest of the language: channels, select, map, tree,
# fields, arrays, generics, closures, pas, helpers, case, array of const,
# Format, Write widths, safe.
GOLDEN += jsonlang
GOLDEN_A64 += jsonlang
# P205: JsonEncode and JsonOf of a value of any type with a JSON form,
# through the encoder the compiler writes for it, every directive.
GOLDEN += jsonbind1 jsonbind2 jsonbind3
GOLDEN_A64 += jsonbind1 jsonbind2 jsonbind3
# P282: a loop reads and writes the fields of a var or const parameter
# through a register that keeps its address, on a stack that grows.
GOLDEN += varparts
GOLDEN_A64 += varparts
# P283: a while and a repeat that count run in runs of 1024 passes with
# one preemption test a run, as a for does.
GOLDEN += whilerun
GOLDEN_A64 += whilerun
# P284: a local or a Result that every path writes first starts as it
# is, and a call's stack map counts it only where it is written.
GOLDEN += lazyzero
GOLDEN_A64 += lazyzero
# P285: a map of up to eight keys is one group, as Go's small map, and
# takes less memory than Go's at every count of keys.
GOLDEN += mapsmall
GOLDEN_A64 += mapsmall
# P286: a string of one character takes no memory, as Go's: the
# runtime's table of the 256, shared.
GOLDEN += strone
GOLDEN_A64 += strone
# P287: a slice's frontier costs no size class, the guarantees of 1.0.88
# kept.
GOLDEN += slicefront
GOLDEN_A64 += slicefront
# P288: a small leaf routine has no stack check and no frame, and a
# routine that calls nothing no stack check.
GOLDEN += leafcall
GOLDEN_A64 += leafcall
# P289: a bounds check the index's range proves is left out.
GOLDEN += bceprove
GOLDEN_A64 += bceprove
# P290: arm64 works on a register variable where it lives.
GOLDEN += armregs
GOLDEN_A64 += armregs
# P291: a field of a local record is read and written from the frame
# pointer.
GOLDEN += framefield
GOLDEN_A64 += framefield
# P292: a range test is one unsigned compare.
GOLDEN += rangetest
GOLDEN_A64 += rangetest
# P293: a loop that does not count is preempted by a signal, as Go's.
GOLDEN += asyncspin asyncgc asyncleaf
GOLDEN_A64 += asyncspin asyncgc asyncleaf
# P350: a Sleep pokes the poller only for a timer before the earliest,
# the first one and one after the heap emptied beside a poller's wait.
GOLDEN += pokewait
GOLDEN_A64 += pokewait
# P352: each P keeps its own timers: sleeps and deadlines spread over the
# Ps, one poller, a deadline's timer off the P that holds it.
GOLDEN += ptimers
GOLDEN_A64 += ptimers
# P345: a global only the main block names lets its value go after its last use.
GOLDEN += mainlive
GOLDEN_A64 += mainlive
# P328: a word worked out in the pool lands in the register that reads it.
GOLDEN += argreg
GOLDEN_A64 += argreg
# P332: several arguments worked out in the pool push nothing.
GOLDEN += manyargs
GOLDEN_A64 += manyargs
# P355: every argument that calls nothing pushes nothing.
GOLDEN += heldargs
GOLDEN_A64 += heldargs
# P359: the lowest Int64 divided by -1 wraps on amd64 as on arm64.
GOLDEN += divwrap
GOLDEN_A64 += divwrap
# P356: a division's value lands in the register that reads it.
GOLDEN += divreg
GOLDEN_A64 += divreg
# P357: a nested routine reads its outer routine's variables in the pool.
GOLDEN += uplevel
GOLDEN_A64 += uplevel
# P358: a routine with nested ones zeroes only the locals a read may reach first.
GOLDEN += nestzero
GOLDEN_A64 += nestzero
# P360: a binary operation keeps its left side in a register while a right side that calls nothing is worked out.
GOLDEN += keepleft
GOLDEN_A64 += keepleft
# P150: among overloads the nearest conversion wins.
GOLDEN += overnear
GOLDEN_A64 += overnear
# P334: a closure or nested routine that calls nothing has no frame.
GOLDEN += nestflat
GOLDEN_A64 += nestflat
# P361: a routine with no frame works its value out in the register it returns it in.
GOLDEN += retreg
GOLDEN_A64 += retreg
# P362: a label no jump reaches stands in no fold's way.
GOLDEN += adrplast
GOLDEN_A64 += adrplast
# P153: a record result without the heap.
GOLDEN += recres
GOLDEN_A64 += recres
# P364: for x in a static array a call gives takes the array once.
GOLDEN += forinonce
GOLDEN_A64 += forinonce
# P365: a field of the record a property's getter gives.
GOLDEN += propblob
GOLDEN_A64 += propblob
# P366: a record of up to three words comes back in registers.
GOLDEN += regres
GOLDEN_A64 += regres
# P367: a record Result written field by field before it is read starts as it is.
GOLDEN += fieldfirst
GOLDEN_A64 += fieldfirst
# P370: a block assigned is copied or zeroed in line, and a copy through nil stops.
GOLDEN += blockcopy
GOLDEN_A64 += blockcopy
# P368: a routine whose result is a block is put in place.
GOLDEN += blockinl
GOLDEN_A64 += blockinl
# P369: a method no override can change is put in place.
GOLDEN += methinl
GOLDEN_A64 += methinl
# P371: Result and the main block's own globals are operands no call put in place changes.
GOLDEN += aheadres
GOLDEN_A64 += aheadres
# P373: the address of an element goes straight into the register that reads it.
GOLDEN += elemaddr
GOLDEN_A64 += elemaddr
# P377: High of a slice reads its length alone, and a test of an index against both its ends is one compare.
GOLDEN += boundsidiom
GOLDEN_A64 += boundsidiom
# P374: on arm64 a global's field or element at a constant offset is one adrp and one access.
GOLDEN += globoff
GOLDEN_A64 += globoff
# P378: the hidden variables of routines put in place share the frame's slots.
GOLDEN += hidshare
GOLDEN_A64 += hidshare
# P157: operators on two types with no name are two routines.
GOLDEN += opanon
GOLDEN_A64 += opanon
# P170: a class helper's constructor and static method through the class's name.
GOLDEN += helpctor
GOLDEN_A64 += helpctor
# P380: a class's helper is searched at the class's own level.
GOLDEN += helplevel
GOLDEN_A64 += helplevel
# P171: operators declared in a record.
GOLDEN += recops
GOLDEN_A64 += recops
# P381: the rest of the operators, top level and a record's.
GOLDEN += opunary recops2
GOLDEN_A64 += opunary recops2
# P224: Resolve asks as Go's resolver does.
GOLDEN += resolveask
GOLDEN_A64 += resolveask
# P225: no pasnet word ends the program over a host it cannot read.
GOLDEN += hostread
GOLDEN_A64 += hostread
# P207: building and transforming json.
GOLDEN += jsonbuild jsonmod
GOLDEN_A64 += jsonbuild jsonmod
# P382: a write to a broken pipe is EPIPE.
GOLDEN += brokenpipe
GOLDEN_A64 += brokenpipe
# P208: json streams that park.
GOLDEN += jsonstream jsonpark
GOLDEN_A64 += jsonstream jsonpark
# P638: streaming names, string batches and reusable output.
GOLDEN += jsonmembers
GOLDEN_A64 += jsonmembers
# P401: a descriptor the poller holds leaves its set before it is closed.
GOLDEN += pollclose
GOLDEN_A64 += pollclose
# P209: json constants checked by the compiler.
GOLDEN += jsonconst
GOLDEN_A64 += jsonconst
# P354: a routine's record keeps no saved register once it is loaded back.
GOLDEN += gstale
GOLDEN_A64 += gstale
# P294: arithmetic in one instruction where it took several.
GOLDEN += leaform
GOLDEN_A64 += leaform
# P299: a check's failure out of line, the checked path without a branch.
GOLDEN += coldfail
GOLDEN_A64 += coldfail
# P301: a loop whose only calls sit on slow paths keeps its variables in
# registers.
GOLDEN += coldloop
GOLDEN_A64 += coldloop
# P303: a pointer a region keeps in a register is read and tested where
# it lives.
GOLDEN += ptrwalk
GOLDEN_A64 += ptrwalk
# P305: an if without an else jumps over nothing.
GOLDEN += ifcase
GOLDEN_A64 += ifcase
# P304: Move and FillChar of a constant count up to 128 bytes in line.
GOLDEN += movefill
GOLDEN_A64 += movefill
# P306: a constant an instruction can take is its immediate.
GOLDEN += immconst
GOLDEN_A64 += immconst
# P295: a product by a constant is shifts and adds where that is faster.
GOLDEN += mulconst
GOLDEN_A64 += mulconst
# P308: an arm64 prologue takes its frame size as immediates.
GOLDEN += framesize
GOLDEN_A64 += framesize
# P307: an if whose arms only assign a word is a conditional select.
GOLDEN += selectif
GOLDEN_A64 += selectif
# P298: a lea of three components is two where the processor makes it slow.
GOLDEN += leasplit
GOLDEN_A64 += leasplit
# P310: an element's index is scaled by shifts and leas.
GOLDEN += idxscale
GOLDEN_A64 += idxscale
# P311: a field of an element is read and written through one address.
GOLDEN += fieldaddr
GOLDEN_A64 += fieldaddr
# P312: every product by a constant takes its recipe, the remainder's too.
GOLDEN += modconst
GOLDEN_A64 += modconst
# P313: an index that is a sum takes its constant into the displacement.
GOLDEN += idxsum
GOLDEN_A64 += idxsum
# P314: an element's index is scaled once for its fields.
GOLDEN += fieldcse
GOLDEN_A64 += fieldcse
# P315: an arm64 constant goes into its register with no literal load.
GOLDEN += armconst
GOLDEN_A64 += armconst
# P316: a bounds check an earlier one proves is left out.
GOLDEN += chkcse
GOLDEN_A64 += chkcse
# P317: a product inside a conversion reads its variable in its register.
GOLDEN += convmul
GOLDEN_A64 += convmul
# P318: a variable a register keeps is assigned there, a narrow one read there.
GOLDEN += regassign
GOLDEN_A64 += regassign
# P319: a run's head proves a slice by its length, in a register or at home.
GOLDEN += runlen
GOLDEN_A64 += runlen
# P320: an and with $FF, $FFFF or $FFFFFFFF is a zero extension.
GOLDEN += andmask
GOLDEN_A64 += andmask
# P321: a constant from 0 to 2^32 - 1 by a movl, 0 by an xorl where the flags die.
GOLDEN += movconst
GOLDEN_A64 += movconst
# P322: an and compared with 0 is one test of its source.
GOLDEN += andtest
GOLDEN_A64 += andtest
# P296: a routine that calls nothing keeps its variables in registers, no frame.
GOLDEN += flatproc
GOLDEN_A64 += flatproc
GOLDEN += flattail
GOLDEN_A64 += flattail
# P323: a product by a constant with no recipe is one imulq from its variable.
GOLDEN += imulconst
GOLDEN_A64 += imulconst
# P324: a check against a slice's length at its home is kept, eight at a time.
GOLDEN += memlen
GOLDEN_A64 += memlen
# P297: a call inside an expression pushes nothing, its operands in their order.
GOLDEN += callexpr
GOLDEN_A64 += callexpr
# P327: a for loop whose body calls reads its counter once a pass.
GOLDEN += forstep
GOLDEN_A64 += forstep
# P330: a value goes to its place without the stack.
GOLDEN += twostore
GOLDEN_A64 += twostore
GOLDEN += elemop
GOLDEN_A64 += elemop
# P331: an arm64 global is loaded and stored by adrp and its low twelve bits.
GOLDEN += globfold
GOLDEN_A64 += globfold
# P333: an exec and a new thread do not race (amd64: qemu-user does not
# execve an arm64 program, so arm64 reads the runtime's forms).
GOLDEN += execrace
# P326: an inlined call is put ahead only of what it cannot change.
GOLDEN += inlineorder
GOLDEN_A64 += inlineorder
# P336: an unrolled loop keeps its counter where what it calls reads it.
GOLDEN += unrollctr
GOLDEN_A64 += unrollctr
# P614: empty ranges and bounded distances at both Integer limits.
GOLDEN += unrollrange
GOLDEN_A64 += unrollrange
# P325: a var parameter through a routine value or a method value.
GOLDEN += varvalue
GOLDEN_A64 += varvalue
# P339: a token at the end of its line has that line, SrcLine its own.
GOLDEN += lineend
GOLDEN_A64 += lineend
# P338: a routine value, a method value and an interface take their kind.
GOLDEN += valkinds
GOLDEN_A64 += valkinds
# P384: a loop that calls keeps its variables in registers.
GOLDEN += isles
GOLDEN_A64 += isles
# P385: the address of a pointer's element is one instruction.
GOLDEN += ptrelem
GOLDEN_A64 += ptrelem
# P386: a store whose place is registers alone pushes no value.
GOLDEN += storereg
GOLDEN_A64 += storereg
# P390: a comparison deeper than the pool, as a condition, makes no Boolean.
GOLDEN += cmpdeep
GOLDEN_A64 += cmpdeep
# P391: an expression deeper than the pool keeps its partial values in registers.
GOLDEN += parkleft
GOLDEN_A64 += parkleft
# P392: a slice's element from its pointer and length alone.
GOLDEN += slicehead
GOLDEN_A64 += slicehead
# P211: JsonValid where its window ends, a text again by Token, a decode's
# arrays counted within a bound and grown past it, escapes undone in place.
GOLDEN += jsonvalidwin jsontoken jsondecgrow jsondecesc
GOLDEN_A64 += jsonvalidwin jsontoken jsondecgrow jsondecesc
# P387: a byte's test against a constant set, its bit in the set's word.
GOLDEN += bytesetin
GOLDEN_A64 += bytesetin
# P394: a bit count of a value an if proved not zero, no sentinel.
GOLDEN += bitnz
GOLDEN_A64 += bitnz
# P395: the token reader's errors in Go's Decoder's words.
GOLDEN += jsontokerr
GOLDEN_A64 += jsontokerr
# P396: a routine's straight code keeps its variables in registers.
GOLDEN += straight
GOLDEN_A64 += straight
# P397: a field of an object a register holds is a leaf of an expression.
GOLDEN += regleaf
GOLDEN_A64 += regleaf
# P402: Inc and Dec of a place in memory are one add or sub.
GOLDEN += incplace
GOLDEN_A64 += incplace
# P398: an element of a slice a field holds is reached with no push.
GOLDEN += sliceat
GOLDEN_A64 += sliceat
# P399: Move's three arguments go straight to their registers.
GOLDEN += moveregs
GOLDEN_A64 += moveregs
# P400: a statement whose expression calls keeps the rest of it in the region.
GOLDEN += splitcall
GOLDEN_A64 += splitcall
# P474: JsonEncode still takes a set, a typed variable and JsonArray of a list.
GOLDEN += jsonlistok
GOLDEN_A64 += jsonlistok
# P463: ToLower of a string with no capital is the string itself.
GOLDEN += tolowershare
GOLDEN_A64 += tolowershare
# P403: SQLite named in a uses clause, uses sqlite since P418, a database in memory.
GOLDEN += sqluses
GOLDEN_A64 += sqluses
# P419: SetLength(a, 0) of a dynamic array leaves it nil and lets its
# block go; a nil array set to length 0 and the literal [] take no block.
GOLDEN += setlenzero
GOLDEN_A64 += setlenzero
# P421: a routine value, a closure and a method value called with 7, 9
# and 12 arguments, past the registers on the stack.
GOLDEN += callvalargs
GOLDEN_A64 += callvalargs
# P422: var and out parameters given variables of their own types, open
# arrays any array of their element type.
GOLDEN += varparamtype
GOLDEN_A64 += varparamtype
# P423: GcCollect frees a block whose address only dead scratch registers
# hold, put there by inline assembly before the call.
GOLDEN += gcdeadreg
GOLDEN_A64 += gcdeadreg
# P439: signals as the os/signal of Go sends them, uses passignal; on arm64 in
# its own block, whose children run under qemu.
GOLDEN += signals
# P434: the HTTP server, every limit, deadline, error and feature.
GOLDEN += httpsrv httpflush
GOLDEN_A64 += httpsrv httpflush
# P438: Argon2 and BLAKE2b against their published vectors, the PHC string.
GOLDEN += argon2kat
GOLDEN_A64 += argon2kat
# P428: AES, GCM, ChaCha20-Poly1305, HKDF and the TLS 1.2 PRF against Go's tests and Wycheproof.
GOLDEN += cipherkat cipherwyche
GOLDEN_A64 += cipherkat cipherwyche
# P429: X25519, P-256 and P-384, RSA against RFC 7748 and Wycheproof.
GOLDEN += x25519kat x25519wyche nistwyche rsawyche
GOLDEN_A64 += x25519kat x25519wyche nistwyche rsawyche
# RFC 8032 signatures, concurrent initialization, and Wycheproof encodings.
GOLDEN += ed25519kat
GOLDEN_A64 += ed25519kat
# P616: RSA private keys and signatures against OpenSSL, PSS with its salts, the key files and their refusals.
GOLDEN += rsasign rsasigwyche
GOLDEN_A64 += rsasign rsasigwyche
# P617: HPACK against RFC 7541's examples, and an HTTP/2 connection against a peer the test plays frame by frame.
GOLDEN += hpack http2fake
GOLDEN_A64 += hpack http2fake
# P430: X.509 against Go's crypto/x509, PEM, routines sharing roots.
GOLDEN += x509verify x509pem x509conc
GOLDEN_A64 += x509verify x509pem x509conc
# P440: the digests in pieces equal the whole-message words, every cut.
GOLDEN += hashpieces
GOLDEN_A64 += hashpieces
# P443: HMAC and SHA-3 in pieces equal the whole-message words, every cut.
GOLDEN += hashpieces2
GOLDEN_A64 += hashpieces2
# P435: base64, URL, CSV and letters against Go's own output; LoadZone
# against time.LoadLocation (the system's zoneinfo).
GOLDEN += codec zones
GOLDEN_A64 += codec zones
# P445: a closure over a const parameter of every kind, kept past the call.
GOLDEN += closureconst
GOLDEN_A64 += closureconst
# P456: Default of a block passed as an argument and stored where no plain variable is.
GOLDEN += defaultarg
GOLDEN_A64 += defaultarg
# P426: the XML reader against expat on 2672 documents, and the tree's edits.
GOLDEN += xmlcorpus xmldom xmlentity
GOLDEN_A64 += xmlcorpus xmldom xmlentity
# P477: external parsed entities read through a resolver the program gives, 36 documents against pyexpat and the checks expat has no word for.
GOLDEN += xmlext
GOLDEN_A64 += xmlext
# P478: a document written after an edit keeps the reference to an entity whose nodes were not touched.
GOLDEN += xmlkeep
GOLDEN_A64 += xmlkeep
# P427: DEFLATE, zlib and gzip read against zlib and Go on 1893 streams, the writer round trip, ZIP against zipfile and Go.
GOLDEN += flate flatec zip
GOLDEN_A64 += flate flatec zip
# P679: password and structure contracts against checked ZIP fixtures.
GOLDEN += zippassword
GOLDEN_A64 += zippassword
GOLDEN += md5lens
GOLDEN_A64 += md5lens
GOLDEN += crclens
GOLDEN_A64 += crclens
GOLDEN += sha3lens
GOLDEN_A64 += sha3lens
GOLDEN += sha512lens
GOLDEN_A64 += sha512lens
GOLDEN += realdest
GOLDEN_A64 += realdest
GOLDEN += mathacc
GOLDEN_A64 += mathacc
GOLDEN += bitview
GOLDEN_A64 += bitview
GOLDEN += arrparam
GOLDEN_A64 += arrparam
GOLDEN += mapiter
GOLDEN_A64 += mapiter
GOLDEN += maprmw
GOLDEN_A64 += maprmw
GOLDEN += descparts
GOLDEN_A64 += descparts
GOLDEN += descproof
GOLDEN_A64 += descproof
GOLDEN += maprmw2
GOLDEN_A64 += maprmw2
GOLDEN += sdnotify
GOLDEN_A64 += sdnotify
# P436: XLSX templates filled, the entries not written kept as they were.
GOLDEN += xlsx
GOLDEN_A64 += xlsx
# P454: shared strings written, rows given a model row's attributes.
GOLDEN += xlsxsst
GOLDEN_A64 += xlsxsst
# P563: the date a numeric cell holds, in the 1900 and the 1904 date systems, and the text of a t="d" cell.
GOLDEN += xlsxdate
GOLDEN_A64 += xlsxdate
# P562: Windows-1252 there and back, and UTF-8 told from what is not, against Python's codecs.
GOLDEN += codec1252
GOLDEN_A64 += codec1252
# P565: the HTML tokenizer, the character references and HtmlToText against Python's html.parser.
GOLDEN += htmltok
GOLDEN_A64 += htmltok
# P566: the text of a message, plain or through HtmlToText.
GOLDEN += mailtext
GOLDEN_A64 += mailtext
# P564: the cookie jar of httpclient, against Go's cookiejar, and through a login on the loopback.
GOLDEN += cookiejar cookiehttp
GOLDEN_A64 += cookiejar cookiehttp
# P567: the runtime's checked failures as exceptions, and a server whose handlers fail.
GOLDEN += faults httpfault
GOLDEN_A64 += faults httpfault
# P571: a constant index outside its array beside a call's value or an operand that waits in a register.
GOLDEN += constidx
GOLDEN_A64 += constidx
# P568: a nil pointer and the processor's other faults of memory as exceptions a handler takes; nilnative
# has the two that only a run on the processor itself shows.
GOLDEN += nilfault nilnative
GOLDEN_A64 += nilfault
# P569: the library's own failures as exceptions.
GOLDEN += libfault
GOLDEN_A64 += libfault
# P585: a waitgroup used again.
GOLDEN += wgagain
GOLDEN_A64 += wgagain
# P583: the failures of a channel as exceptions.
GOLDEN += chanfault chanshut chanoff eofname hexchar openarr bgroutine bgfirst bglibexit jsoncanonrange sqlcols sqltx rmall inotify inotifylimits inotifyerrors
GOLDEN_A64 += chanfault chanshut chanoff eofname hexchar openarr bgroutine bgfirst bglibexit jsoncanonrange sqlcols sqltx rmall inotify inotifylimits inotifyerrors
# P179/P639: per-G errno, Carry and background state occupy separate fields.
GOLDEN += syserrorstate
GOLDEN_A64 += syserrorstate
# Typed FP constants retain their semantic types through folding.
GOLDEN += fpbaselinedirectsingle fpbaselinedirectdouble fpbaselinenilarysingle fpbaselinenilarydouble fpconstant constfoldtypes
GOLDEN_A64 += fpbaselinedirectsingle fpbaselinedirectdouble fpbaselinenilarysingle fpbaselinenilarydouble fpconstant constfoldtypes
GOLDEN += chrboundary chrsideeffects
GOLDEN_A64 += chrboundary chrsideeffects
GOLDEN += charliteralconst
GOLDEN_A64 += charliteralconst
# P681: whole type operands and ordinary expressions share validation.
GOLDEN += typeargcore typeargdirectives typeargkeywords
GOLDEN_A64 += typeargcore typeargdirectives typeargkeywords

GOLDEN += paslineszero
GOLDEN_A64 += paslineszero
# P573: a server stops whatever became of its sockets.
GOLDEN += httpstop
GOLDEN_A64 += httpstop
# P432: URLs and HTTP messages against Go, and the HTTP client over loopback.
GOLDEN += url httpmsg httpcli connread
GOLDEN_A64 += url httpmsg httpcli connread
# P453: a head fed a byte at a time costs time linear in its size.
GOLDEN += httpslow
GOLDEN_A64 += httpslow
# P433: mail against Go (mime, net/mail, net/smtp) and Python (email), SMTP and IMAP over loopback.
GOLDEN += mime mailtree mailbuild mailscale mailtls smtp imap
GOLDEN_A64 += mime mailtree mailbuild mailscale mailtls smtp imap
# P451: base64 as it was written first, against the faster one.
GOLDEN += base64fast
GOLDEN_A64 += base64fast
# P480: Val and StrToInt on the short path and the long, as the compiler before it read them.
GOLDEN += valdec
GOLDEN_A64 += valdec
# P481: FloatToStr of a Double and a Single, as the compiler before it wrote them.
GOLDEN += ftoashort
GOLDEN_A64 += ftoashort
# P482: StrToFloat on the short path and the long, as the compiler before it read them.
GOLDEN += atoffast
GOLDEN_A64 += atoffast
# P483: Format on its short paths and the long, as the compiler before it wrote them.
GOLDEN += fmtfast
GOLDEN_A64 += fmtfast
# P484: Hex by pairs, as the compiler before it wrote it.
GOLDEN += hexfast
GOLDEN_A64 += hexfast
# P485: what the scavenger gives back, and what it keeps.
GOLDEN += scavenge
GOLDEN_A64 += scavenge
# P487: the rwmutex as Go's, and once on its word.
GOLDEN += rwstress oncefast
GOLDEN_A64 += rwstress oncefast
# P486: real expressions in the xmm registers, against the compiler before.
GOLDEN += realregs
GOLDEN_A64 += realregs
# P491: RandBelow and RandReal, as they drew before.
GOLDEN += randfast
GOLDEN_A64 += randfast
# P492: a heap of integers on the words, against the general sifts it replaces.
GOLDEN += heapfast
GOLDEN_A64 += heapfast
# P425: Fma against Python's math.fma and the exact rational, by every way to write it.
GOLDEN += fmafused fmatarget
GOLDEN_A64 += fmafused fmatarget
# P476: PDF files read, their text, and the same bytes bent.
GOLDEN += pdftext
GOLDEN_A64 += pdftext
# P437: PDF forms filled and text laid over a page, and the same bytes bent.
GOLDEN += pdfform
GOLDEN_A64 += pdfform
# P494: encrypted PDF files read with the empty password, and bent.
GOLDEN += pdfenc
GOLDEN_A64 += pdfenc
# P495: PDF files whose fonts carry no map to text: the 14 standard fonts' widths and encodings, and the same bytes bent.
GOLDEN += pdffont
GOLDEN_A64 += pdffont
# P514: PDF files that draw a string twice in one place, and the same bytes bent.
GOLDEN += pdfdup
GOLDEN_A64 += pdfdup
# P517: PDF files whose simple fonts leave codes 0x80 to 0xFF to their encoding, in every kind and flag, and the same bytes bent.
GOLDEN += pdfcodes
GOLDEN_A64 += pdfcodes
# P516: PDF files whose marked content says the text it shows (ActualText), and the same bytes bent.
GOLDEN += pdfactual
GOLDEN_A64 += pdfactual
# P518: PDF files whose strings are apart by different gaps (letter-spaced text, words, TJ arrays), and the same bytes bent.
GOLDEN += pdfgap
GOLDEN_A64 += pdfgap
# P520: PDF files whose forms draw forms, read under limits of content small enough to be reached, and the same bytes bent.
GOLDEN += pdfwork
GOLDEN_A64 += pdfwork
# P521: PDF files with annotations and form fields, whose appearance is text, and the same bytes bent.
GOLDEN += pdfannot
GOLDEN_A64 += pdfannot
# P497: calls that pass words on the stack, at every stack depth, under the collector's stress.
GOLDEN += stkargs
GOLDEN_A64 += stkargs
# P505: stacks that move at the same size under the collector's verify mode, six routines at once.
GOLDEN += stkpool
GOLDEN_A64 += stkpool
# P498: constructors with var and out parameters.
GOLDEN += ctorvar
GOLDEN_A64 += ctorvar
# P412: sqllogictest's format run over uses sqlite: its own evidence scripts, scripts made by SQLite, scripts that must fail.
GOLDEN += sqllogic
GOLDEN_A64 += sqllogic
# P506: a connection used after Disconnect raises ESqliteError, SQLITE_MISUSE.
GOLDEN += sqlclosed
GOLDEN_A64 += sqlclosed

# P805. CRC-32C and xxHash over guarded byte ranges.
GOLDEN += hashrange
GOLDEN_A64 += hashrange
# P548: typed arithmetic, bounds, protected memory reads and width/tune switches.
GOLDEN += uint32legacy uint32rotate crc32width uint32bounds uint32memxor uint32tune
GOLDEN_A64 += uint32legacy uint32rotate crc32width uint32bounds uint32memxor uint32tune
# P667: a routine parked reading a descriptor and one parked writing it are two
# waits; before, the second took the place of the first and the reader was never
# woken. Both orders, with deadlines, both ways at once, TCP, numbers used again.
GOLDEN += twowait
GOLDEN_A64 += twowait
# P441: a close wakes every routine parked on the descriptor, whatever the wait
# (accept, read, write, connect, a datagram, WaitFd, WaitIo, WaitMs, WaitAny) and
# whoever closes; a number given out again is the new file's; any number of
# routines wait on one descriptor (P668's two readers, five accepting, forty
# listeners); a close racing an octet, and accept loops under a close.
GOLDEN += closewake
GOLDEN_A64 += closewake
# P672/P673: starvation handoff during cond.Wait, and ticket order across wrap.
GOLDEN += condstarve condtickets
GOLDEN_A64 += condstarve condtickets
# P618: a closure shares a variable a select names only as an arm's channel or value.
GOLDEN += selclosure selcounterflow selchannelindex selwalkerflow selvaluecapture selboundedwrite
GOLDEN_A64 += selclosure selcounterflow selchannelindex selwalkerflow selvaluecapture selboundedwrite
# P660: Exception is the root of every error class: SQLite's, JSON's and Currency's too.
GOLDEN += excroot excown
GOLDEN_A64 += excroot excown
# P629: TcpRead and TcpReadDeadline give up to MaxN bytes, no hidden 512 or 65536.
GOLDEN += tcpreadmax
GOLDEN_A64 += tcpreadmax
# P666: paslib's CString for a system call, nil for a string with a NUL inside.
GOLDEN += cstring
GOLDEN_A64 += cstring
# P231: pointer walks across chunk and page boundaries, and main-frame GC roots.
GOLDEN += ptrchunk
GOLDEN_A64 += ptrchunk

# P746: a closure that keeps a const parameter keeps its value.
GOLDEN += boxconst
GOLDEN_A64 += boxconst

# The core units are part of the language: every program links pasmap
# (map[K] of V) and sees pasroutines (mutex, waitgroup, ...) without a
# uses clause. They are compiled by paslangc itself, once per target.
CORE_UNITS := \
	src/lib/pasnum.paslang \
	src/lib/pasobject.paslang \
	src/lib/pasfmt.paslang \
	src/lib/passtr.paslang \
	src/lib/pasroutines.paslang \
	src/lib/pasmap.paslang \
	src/lib/pashash.paslang \
	src/lib/pastree.paslang \
	src/lib/pasheap.paslang \
	src/lib/pasquad.paslang \
	src/lib/pasjson.paslang \
	src/lib/pasmath.paslang

# The library units a program reaches with a uses clause. They are not
# part of the language, but they are part of the installation, so a
# project outside this tree (lazlang, for one) can compile against
# them. Order matters: each one only uses the ones before it.
LIB_UNITS := \
	src/lib/ctypes.paslang \
	src/lib/paslinux.paslang \
	src/lib/paslib.paslang \
	src/lib/pasnet.paslang \
	src/lib/passignal.paslang \
	src/lib/pasinotify.paslang \
	src/lib/pasdebug.paslang \
	src/lib/pasrand.paslang \
	src/lib/passort.paslang \
	src/lib/pastime.paslang \
	src/lib/pasx11.paslang \
	src/rtl/sysutils.paslang \
	src/lib/passhm.paslang \
	src/lib/passystemd.paslang \
	src/lib/pashtml.paslang \
	src/lib/argon2.paslang \
	src/lib/pascipher.paslang \
	src/lib/pasfield25519.paslang \
	src/lib/pased25519.paslang \
	src/lib/pasx25519.paslang \
	src/lib/pasnist.paslang \
	src/lib/pasrsa.paslang \
	src/lib/pascodec.paslang \
	src/lib/pasxml.paslang \
	src/lib/pasflate.paslang \
	src/lib/paszip.paslang \
	src/lib/pasxlsx.paslang \
	src/lib/paspdfcrypt.paslang \
	src/lib/paspdfenc.paslang \
	src/lib/pasfontnames.paslang \
	src/lib/pasfonttt.paslang \
	src/lib/pasfontcff.paslang \
	src/lib/paspdfafm.paslang \
	src/lib/paspdf.paslang \
	src/lib/paspdfform.paslang \
	src/lib/pasconn.paslang \
	src/lib/pasurl.paslang \
	src/lib/pasx509.paslang \
	src/lib/pastls.paslang \
	src/lib/paspostgres.paslang \
	src/lib/pashttp2.paslang \
	src/lib/pastextproto.paslang \
	src/lib/pashttp.paslang \
	src/lib/httpclient.paslang \
	src/lib/pasmime.paslang \
	src/lib/pasreunicode.paslang \
	src/lib/regexpr.paslang \
	src/lib/passmtp.paslang \
	src/lib/pasimap.paslang \
	src/lib/httpserver.paslang \
	src/lib/sqlite.paslang

# GNU gettext catalogs are architecture independent. Separate builds
# write their own template and catalogs, even with read-only sources.
PODIR := $(srcdir)/po
LINGUAS := $(basename $(notdir $(wildcard $(PODIR)/*.po)))
MOFILES := $(foreach l,$(LINGUAS),$(BUILDDIR)/locale/$(l)/LC_MESSAGES/paslang.mo)
POT := $(if $(filter .,$(srcdir)),po,$(BUILDDIR)/po)/paslang.pot

all: $(OUTDIR)/paslangc $(if $(AMD64),core libs) $(if $(ARM64),core-arm64 libs-arm64) $(OUTDIR)/pasdbg $(MOFILES) $(OUTDIR)/pasbind

pot:
	mkdir -p $(dir $(POT))
	python3 -IB scripts/messages.py $(POT)

$(BUILDDIR)/locale/%/LC_MESSAGES/paslang.mo: $(PODIR)/%.po
	mkdir -p $(@D)
	$(MSGFMT) --check --statistics -o $@.tmp $<
	mv $@.tmp $@

check-po: $(MOFILES)
	python3 -IB scripts/messages.py --check "$(PODIR)/paslang.pot"
	$(MSGCMP) "$(PODIR)/es.po" "$(PODIR)/paslang.pot"
	@set -e; for l in $(LINGUAS); do \
	  test "$$l" = es || $(MSGCMP) --use-untranslated "$(PODIR)/$$l.po" "$(PODIR)/paslang.pot"; \
	  $(MSGFMT) --check -o /dev/null "$(PODIR)/$$l.po"; \
	done

# GNU etags recognizes Pascal by its older file suffixes.
TAGS: $(sort $(PASLANG_SRC) $(CORE_UNITS) $(LIB_UNITS) cmd/pasdbg/pasdbg.paslang cmd/pasbind/pasbind.paslang)
	$(ETAGS) --language=pascal -o $@ $^

# Update the combined book and the three distributed editions together.
# Separate builds synchronize a local copy of MANUAL.md.
manual:
ifeq ($(srcdir),.)
	python3 -I scripts/check_helpdoc.py --sync .
	python3 scripts/manual_html.py
	MAKEINFO='$(MAKEINFO)' python3 -IB scripts/manual_texi.py
else
	mkdir -p $(BUILDDIR)/docs
	$(INSTALL_DATA) docs/MANUAL.md $(BUILDDIR)/docs/
	python3 -I scripts/check_helpdoc.py --sync $(BUILDDIR) .
	python3 scripts/manual_html.py $(BUILDDIR)/docs
	MAKEINFO='$(MAKEINFO)' python3 -IB scripts/manual_texi.py --manual $(BUILDDIR)/docs/MANUAL.md --output-dir $(BUILDDIR)/doc
endif

# Prefer the local edition after a separate build of the manual.
TEXIDIR = $(if $(and $(filter-out .,$(srcdir)),$(wildcard $(BUILDDIR)/doc/paslang.texi)),$(BUILDDIR)/doc,$(srcdir)/doc)
info html:
	mkdir -p $(BUILDDIR)/doc
	cd $(BUILDDIR)/doc && $(MAKEINFO) --no-split --$@ -o paslang.$@ "$(abspath $(TEXIDIR))/paslang.texi"

# TeX writes intermediate files with fixed names. Keep the two jobs independent.
pdf dvi:
	mkdir -p $(BUILDDIR)/doc/$@
	cp "$(TEXIDIR)/paslang.texi" "$(srcdir)/doc/texinfo.tex" $(BUILDDIR)/doc/$@/
	cd $(BUILDDIR)/doc/$@ && $(if $(filter pdf,$@),$(TEXI2PDF),$(TEXI2DVI)) --batch --quiet paslang.texi
	cp $(BUILDDIR)/doc/$@/paslang.$@ $(BUILDDIR)/doc/

ps: dvi
	$(DVIPS) -o $(BUILDDIR)/doc/paslang.ps $(BUILDDIR)/doc/paslang.dvi

check-manual: info html pdf ps
	MAKEINFO='$(MAKEINFO)' python3 -IB scripts/manual_texi.py --check
	cmp "$(srcdir)/doc/paslang.info" $(BUILDDIR)/doc/paslang.info
	python3 -IB scripts/check_manual.py --formats $(BUILDDIR)/doc

libs: $(OUTDIR)/paslangc core $(LIB_UNITS) | $(BUILDDIR)
	@set -e; \
	for u in $(LIB_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "lib $$b"; \
	  $(OUTDIR)/paslangc -cpu base -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$$b $$u; \
	done; \
	mkdir -p $(BUILDDIR)/$(LVL_X64); \
	for u in $(LIB_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "lib $(LVL_X64) $$b"; \
	  $(OUTDIR)/paslangc -cpu $(LVL_X64_CPU) -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$(LVL_X64)/$$b $$u; \
	done; \
	for u in $(SHA_LIB_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "lib $(LVL_X64_SHA) $$b"; \
	  $(OUTDIR)/paslangc -cpu $(LVL_X64_SHA_CPU) -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$(LVL_X64_SHA)/$$b $$u; \
	done

# The library units for arm64 too (1.0.80): the installed compiler could
# not build an arm64 program that uses paslib.
libs-arm64: $(OUTDIR)/paslangc core-arm64 $(LIB_UNITS) | $(BUILDDIR)
	@set -e; mkdir -p $(A64DIR); \
	for u in $(LIB_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "lib-arm64 $$b"; \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -c -Fu $(A64DIR) -o $(A64DIR)/$$b $$u; \
	done; \
	mkdir -p '$(A64DIR)/$(LVL_A64)'; \
	for u in $(LIB_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "lib-arm64 $(LVL_A64) $$b"; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $(LVL_A64) -c -Fu $(A64DIR) -o '$(A64DIR)/$(LVL_A64)'/$$b $$u; \
	done

core: $(OUTDIR)/paslangc $(CORE_UNITS) | $(BUILDDIR)
	@if [ -z '$(AMD64)' ]; then \
	  echo 'the amd64 units are built on an amd64 machine: paslangc assembles them with /usr/bin/as'; \
	  exit 1; \
	fi
	@set -e; \
	for u in $(CORE_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "core $$b"; \
	  $(OUTDIR)/paslangc -cpu base -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$$b $$u; \
	done; \
	mkdir -p $(BUILDDIR)/$(LVL_X64); \
	for u in $(CORE_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "core $(LVL_X64) $$b"; \
	  $(OUTDIR)/paslangc -cpu $(LVL_X64_CPU) -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$(LVL_X64)/$$b $$u; \
	done; \
	mkdir -p $(BUILDDIR)/$(LVL_X64_SHA); \
	$(OUTDIR)/paslangc -cpu $(LVL_X64_SHA_CPU) -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$(LVL_X64_SHA)/pashash src/lib/pashash.paslang

core-arm64: $(OUTDIR)/paslangc $(CORE_UNITS) | $(BUILDDIR)
	@if [ -z '$(ARM64)' ]; then \
	  echo 'the arm64 units are not built on this amd64 machine: ./configure --enable-arm64 (or make ARM64=yes) builds them'; \
	  exit 1; \
	fi
	@if [ -n '$(AMD64)' ] && { [ ! -x /usr/bin/aarch64-linux-gnu-as ] || [ ! -x /usr/bin/aarch64-linux-gnu-ld ]; }; then \
	  echo 'the arm64 units need /usr/bin/aarch64-linux-gnu-as and /usr/bin/aarch64-linux-gnu-ld (binutils-aarch64-linux-gnu on Debian, aarch64-linux-gnu-binutils on Arch)'; \
	  exit 1; \
	fi
	@set -e; mkdir -p $(A64DIR); \
	for u in $(CORE_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "core-arm64 $$b"; \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -c -Fu $(A64DIR) -o $(A64DIR)/$$b $$u; \
	done; \
	mkdir -p '$(A64DIR)/$(LVL_A64)'; \
	for u in $(CORE_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "core-arm64 $(LVL_A64) $$b"; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $(LVL_A64) -c -Fu $(A64DIR) -o '$(A64DIR)/$(LVL_A64)'/$$b $$u; \
	done

compilers: $(OUTDIR)/paslangc core $(OUTDIR)/paslangc-arm64 $(OUTDIR)/paslangc-base

# The amd64 compiler a release carries (P264): built for the base
# processor, so it runs on any amd64 machine, where bin/paslangc is
# built for the one that built it (SELF_CPU). Its units go to their own
# directory; it links the base core units of build/.
$(OUTDIR)/paslangc-base: $(OUTDIR)/paslangc core $(SELF_UNITS) cmd/paslangc/paslangc.paslang | $(OUTDIR) $(BUILDDIR)
	mkdir -p $(BUILDDIR)/ccbase
	@set -e; ulimit -v 2097152; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "base $$b"; \
	  $(OUTDIR)/paslangc -cpu base -c -Fu $(BUILDDIR)/ccbase -o $(BUILDDIR)/ccbase/$$b $$u; \
	done; \
	$(OUTDIR)/paslangc -cpu base -Fu $(BUILDDIR)/ccbase -o $@ cmd/paslangc/paslangc.paslang

# Compiler units have their own directory, as ccbase does. Rebuilding the
# compiler must not age or replace the SDK's base/level library objects.
$(OUTDIR)/paslangc-arm64: $(OUTDIR)/paslangc core-arm64 $(SELF_UNITS) cmd/paslangc/paslangc.paslang | $(OUTDIR) $(BUILDDIR)
	mkdir -p $(BUILDDIR)/ccarm64
	@set -e; ulimit -v 2097152; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "arm64 $$b"; \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -c -Fu $(BUILDDIR)/ccarm64 -Fu $(A64DIR) -o $(BUILDDIR)/ccarm64/$$b $$u; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(BUILDDIR)/ccarm64 -Fu $(A64DIR) -o $@ cmd/paslangc/paslangc.paslang

$(OUTDIR) $(BUILDDIR):
	mkdir -p $@

# The compiler the boot compiler builds runs that compiler's runtime;
# built again by itself it runs its own, so a fix to the runtime
# (rt_setlength, 1.0.88) is in bin/paslangc, and so in what make check
# tests and make install installs, from its own version on. The boot
# compiler is the installed paslangc or bin/'s when it is BOOT_MIN or
# later, else the one the seed of this machine gives with as and ld
# (bootstrap/seed-<machine>.tar.xz, P262): no other compiler is ever
# needed, on amd64 or on arm64 (Regla 15, as Go builds itself with an
# earlier Go).
$(OUTDIR)/paslangc: $(PASLANG_SRC) $(CORE_UNITS) | $(OUTDIR) $(BUILDDIR)
	@set -e; \
	boot=""; \
	for c in "$(bindir)/paslangc" "$(OUTDIR)/paslangc"; do \
	  if [ -z "$$boot" ] && [ -x "$$c" ]; then \
	    v=$$("$$c" -v 2>/dev/null | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | head -1); \
	    if [ -n "$$v" ] && printf '%s\n%s\n' "$(BOOT_MIN)" "$$v" | sort -V -C; then boot="$$c"; \
	    else echo "$$c is $$v, older than $(BOOT_MIN): the seed builds the boot compiler"; fi; \
	  fi; \
	done; \
	if [ -z "$$boot" ]; then \
	  echo "paslangc from the seed $(srcdir)/bootstrap/seed-$(MACHINE).tar.xz with as and ld"; \
	  rm -rf "$(BUILDDIR)/seed"; \
	  python3 scripts/bootstrap_seed.py build --shipped "$(MACHINE)" --seed "$(srcdir)/bootstrap/seed-$(MACHINE).tar.xz" --out "$(BUILDDIR)/seed"; \
	  boot="$(BUILDDIR)/seed/paslangc"; \
	fi; \
	echo "stage paslangc via $$boot"; \
	absboot=$$(readlink -f "$$boot"); \
	abstarget=""; \
	if [ -x "$(OUTDIR)/paslangc" ]; then abstarget=$$(readlink -f "$(OUTDIR)/paslangc"); fi; \
	if [ -n "$$abstarget" ] && [ "$$absboot" = "$$abstarget" ]; then \
	  cp "$(OUTDIR)/paslangc" "$(BUILDDIR)/paslangc.prev"; \
	  boot="$(BUILDDIR)/paslangc.prev"; \
	fi; \
	$(MAKE) stage HOST="$$boot" STAGE="$(OUTDIR)/paslangc"; \
	echo "paslangc by itself, for $(SELF_CPU)"; \
	$(MAKE) stage HOST="$(OUTDIR)/paslangc" STAGE="$(BUILDDIR)/paslangc.self" STAGECPU="$(SELF_CPU)"; \
	mv "$(BUILDDIR)/paslangc.self" "$(OUTDIR)/paslangc"

# Checking the distributed pair works from a source tarball. Recreating
# them also needs a local copy of the historical Git objects.
check-seeds:
	python3 -IB scripts/check_seeds.py

# Build from the host seed in a fresh directory, even in a configured tree.
check-offline: | $(BUILDDIR)
	python3 -IB scripts/check_offline.py

SEED_REPOSITORY ?= $(srcdir)
reproduce-seeds: check-seeds | $(BUILDDIR)
	cd $(BUILDDIR) && python3 -IB "$(abspath $(srcdir))/scripts/reproduce_seeds.py" --repository "$(abspath $(SEED_REPOSITORY))"

check-bootstrap: check-seeds $(BUILDDIR)/qemu-aarch64
	@sh scripts/check_bootstrap.sh "$(BUILDDIR)" "$(QEMU_A64)" $(CORE_UNITS) $(SELF_UNITS)

# The seeds of the bootstrap (P262): the assembly bin/paslangc writes for
# itself, every unit and the program for -cpu base, for amd64 and for
# arm64, with the link line, packed by scripts/bootstrap_seed.py into
# bootstrap/. Written again when BOOT_MIN moves past the seeds' version.
bootstrap-seed: $(OUTDIR)/paslangc
	mkdir -p $(SEED_DIR)
	python3 scripts/bootstrap_seed.py make --compiler "$(OUTDIR)/paslangc" --arch amd64 \
	  --out "$(SEED_DIR)/seed-amd64.tar.xz" -- $(CORE_UNITS) $(SELF_UNITS) cmd/paslangc/paslangc.paslang
	python3 scripts/bootstrap_seed.py make --compiler "$(OUTDIR)/paslangc" --arch arm64 \
	  --out "$(SEED_DIR)/seed-arm64.tar.xz" -- $(CORE_UNITS) $(SELF_UNITS) cmd/paslangc/paslangc.paslang

# The compiler reproduces itself: bin/paslangc builds the compiler into
# self2, that compiler builds it again into self3, and the assembly of
# every unit must be the same both times; then both compilers compile
# every golden test for both machines and must write the same assembly. A code generator that
# miscompiles the compiler shows here, on the biggest program there is,
# and not only on hello (1.0.40 passed every test and still miscompiled
# SetLength in the parser, P94).
self: $(OUTDIR)/paslangc $(OUTDIR)/paslangc-base core | $(BUILDDIR)
	@set -e; ulimit -v 2097152; \
	S2=$(BUILDDIR)/self2; S3=$(BUILDDIR)/self3; \
	rm -rf $$S2 $$S3; mkdir -p $$S2 $$S3; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "self2 $$b"; \
	  $(OUTDIR)/paslangc -cpu base -c -Fu $$S2 -o $$S2/$$b $$u; \
	done; \
	$(OUTDIR)/paslangc -cpu base -Fu $$S2 -o $$S2/paslangc cmd/paslangc/paslangc.paslang; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "self3 $$b"; \
	  $$S2/paslangc -cpu base -c -Fu $$S3 -o $$S3/$$b $$u; \
	done; \
	$$S2/paslangc -cpu base -Fu $$S3 -o $$S3/paslangc cmd/paslangc/paslangc.paslang; \
	for u in $(SELF_UNITS) cmd/paslangc/paslangc.paslang; do \
	  b=$$(basename $$u .paslang); \
	  cmp $$S2/$$b.s $$S3/$$b.s; \
	done; \
	: the same two stages for the processor bin/paslangc is built for, P264; \
	N2=$(BUILDDIR)/self2n; N3=$(BUILDDIR)/self3n; \
	rm -rf $$N2 $$N3; mkdir -p $$N2 $$N3; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "self2 $(SELF_CPU) $$b"; \
	  $(OUTDIR)/paslangc -cpu $(SELF_CPU) -c -Fu $$N2 -o $$N2/$$b $$u; \
	done; \
	$(OUTDIR)/paslangc -cpu $(SELF_CPU) -Fu $$N2 -o $$N2/paslangc cmd/paslangc/paslangc.paslang; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "self3 $(SELF_CPU) $$b"; \
	  $$N2/paslangc -cpu $(SELF_CPU) -c -Fu $$N3 -o $$N3/$$b $$u; \
	done; \
	$$N2/paslangc -cpu $(SELF_CPU) -Fu $$N3 -o $$N3/paslangc cmd/paslangc/paslangc.paslang; \
	for u in $(SELF_UNITS) cmd/paslangc/paslangc.paslang; do \
	  b=$$(basename $$u .paslang); \
	  cmp $$N2/$$b.s $$N3/$$b.s; \
	done; \
	$$N3/paslangc -o $(BUILDDIR)/hello-n3 testdata/hello.paslang; \
	$(BUILDDIR)/hello-n3; \
	for t in $(GOLDEN); do \
	  $(OUTDIR)/paslangc -o $$S2/g_$$t testdata/$$t.paslang; \
	  $$S3/paslangc -o $$S3/g_$$t testdata/$$t.paslang; \
	  cmp $$S2/g_$$t.s $$S3/g_$$t.s; \
	done; \
	for t in $(GOLDEN_A64); do \
	  $(OUTDIR)/paslangc -target arm64 -o $$S2/a_$$t testdata/$$t.paslang; \
	  $$S3/paslangc -target arm64 -o $$S3/a_$$t testdata/$$t.paslang; \
	  cmp $$S2/a_$$t.s $$S3/a_$$t.s; \
	done; \
	$$S3/paslangc -o $(BUILDDIR)/hello-s3 testdata/hello.paslang; \
	$(BUILDDIR)/hello-s3; \
	: the compiler a release carries, P264: built for base it writes what S2 writes, and on amd64 it has no instruction past SSE2; \
	B=$(BUILDDIR)/selfb; rm -rf $$B; mkdir -p $$B; \
	for u in $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  $(OUTDIR)/paslangc-base -cpu base -c -Fu $$B -o $$B/$$b $$u; \
	  cmp $$S2/$$b.s $$B/$$b.s; \
	done; \
	if [ -n "$(AMD64)" ]; then \
	  python3 -I scripts/check_cpubin.py base $(OUTDIR)/paslangc-base; \
	  if [ "$(SELF_CPU)" = native ]; then python3 -I scripts/check_cpubin.py native $(OUTDIR)/paslangc; fi; \
	fi; \
	echo ok self

HOST ?= $(bindir)/paslangc
STAGE ?= $(BUILDDIR)/paslangc-stage
# The processor a stage builds the compiler, its units and the core
# units it links for: STAGECPU when the caller gives it (the last stage,
# SELF_CPU: P264), else the base processor, which every host takes. A
# host older than 1.0.144 does not know -cpu, so the flag is passed only
# when its help names it.
STAGECPU ?=
# check-bootstrap runs the host, the new compiler and hello under
# the same emulator. Normal builds run all three directly.
STAGE_RUN ?=
HOSTCPU = $$(if $(STAGE_RUN) $(HOST) --help flags 2>/dev/null | grep -q '^-cpu'; then echo -cpu base; fi)
STAGECPUFLAG = $(if $(STAGECPU),-cpu $(STAGECPU),$(HOSTCPU))
STAGE_DIR := $(BUILDDIR)/stage

# The compiler links the core units (its lexer reads reals with pasfmt), so
# they are among its prerequisites: an edit of pasfmt alone left the old
# compiler in place (P101 found it with a sabotage).
# The host compiles the core units too, into the stage directory, so the
# stage compiler links cores its own runtime can satisfy; the cores the
# stage compiler emits go to stage/core, since they may name runtime
# symbols the host does not have (rt_divzero did, P86).
stage: $(PASLANG_SRC) $(CORE_UNITS) | $(BUILDDIR)
	@test -n "$(HOST)"
	@test -x "$(HOST)"
	@v=$$($(STAGE_RUN) "$(HOST)" -v 2>/dev/null | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | head -1); \
	if [ -z "$$v" ] || ! printf '%s\n%s\n' "$(BOOT_MIN)" "$$v" | sort -V -C; then \
	  echo "stage: $(HOST) is $${v:-of no version}, older than BOOT_MIN $(BOOT_MIN): it cannot build these sources"; \
	  exit 1; \
	fi
	@set -e; ulimit -v 2097152; \
	: a clean directory each time, 1.1.2: a .pi another compiler wrote there, of another format, was read before this host rewrote it; \
	rm -rf $(STAGE_DIR); \
	mkdir -p $(STAGE_DIR) $(STAGE_DIR)/core; \
	for u in $(CORE_UNITS) $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "stage $$b"; \
	  $(STAGE_RUN) $(HOST) $(STAGECPUFLAG) -c -Fu $(STAGE_DIR) -o $(STAGE_DIR)/$$b $$u; \
	done; \
	echo "stage paslangc"; \
	$(STAGE_RUN) $(HOST) $(STAGECPUFLAG) -Fu $(STAGE_DIR) -o $(STAGE) cmd/paslangc/paslangc.paslang; \
	for u in $(CORE_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "stage core $$b"; \
	  $(STAGE_RUN) $(STAGE) -cpu base -c -Fu $(STAGE_DIR)/core -o $(STAGE_DIR)/core/$$b $$u; \
	done; \
	$(STAGE_RUN) $(STAGE) -Fu $(STAGE_DIR)/core -o $(BUILDDIR)/stage-hello testdata/hello.paslang; \
	$(STAGE_RUN) $(BUILDDIR)/stage-hello; \
	echo ok stage

self-arm64: $(OUTDIR)/paslangc-arm64 $(BUILDDIR)/qemu-aarch64 | $(BUILDDIR)
	@set -e; ulimit -v 2097152; \
	mkdir -p $(BUILDDIR)/a64self; \
	for u in $(CORE_UNITS) $(SELF_UNITS); do \
	  b=$$(basename $$u .paslang); \
	  echo "self-arm64 $$b"; \
	  timeout 2400 taskset -c 0 $(QEMU_A64) $(OUTDIR)/paslangc-arm64 -c -Fu $(BUILDDIR)/a64self -o $(BUILDDIR)/a64self/$$b $$u; \
	done; \
	echo "self-arm64 paslangc"; \
	timeout 2400 taskset -c 0 $(QEMU_A64) $(OUTDIR)/paslangc-arm64 -Fu $(BUILDDIR)/a64self -o $(BUILDDIR)/paslangc-arm64-s2 cmd/paslangc/paslangc.paslang; \
	timeout 180 taskset -c 0 $(QEMU_A64) $(BUILDDIR)/paslangc-arm64-s2 -o $(BUILDDIR)/hello-a64s2 testdata/hello.paslang; \
	timeout 20 taskset -c 0 $(QEMU_A64) $(BUILDDIR)/hello-a64s2; \
	echo ok self-arm64

hello: $(OUTDIR)/paslangc $(if $(AMD64),core,core-arm64) testdata/hello.paslang | $(BUILDDIR)
	$(OUTDIR)/paslangc -o $(OUTDIR)/hello testdata/hello.paslang
	$(OUTDIR)/hello

# P260 compares both Paslang targets with native Go. Run serially
# after the other measurements even under a parallel make.
GC_PAUSE_COMMAND = PATH="$(abspath $(OUTDIR)):$$PATH" python3 -I scripts/bench/gc/pauses.py $(BUILDDIR)/bench/pauses --units $(BUILDDIR) $(if $(BENCH_CPU),--cpu "$(BENCH_CPU)") --go-native-level "$(BENCH_GO_NATIVE_LEVEL)"
bench_comma := ,
GC_PAUSE_PAIR = $(and $(filter go,$(subst $(bench_comma), ,$(BENCH_REFERENCE))),$(if $(BENCH_PAIRS),$(filter b30gc b30gc:trees,$(subst $(bench_comma), ,$(BENCH_PAIRS))),yes))

.PHONY: bench-gc-pauses
bench-gc-pauses: $(OUTDIR)/paslangc core libs
	@$(GC_PAUSE_COMMAND)

# P89: paslang against Go (scripts/bench/run.py): every pair built with
# this tree's compiler for -cpu native and -cpu base and with go, seven
# alternating rounds, time and memory against the budgets in run.py (all
# below 1.00 since P223; exit 1 when one passes it or an output differs),
# then the robustness probes; then paslangc against go build on one
# generated program (scripts/bench/build.py, P223). P260 adds the pause budget when
# comparing b30gc with Go. Any failure fails the target.
# Go remains optional for make check.
bench: $(OUTDIR)/paslangc core libs
	@mkdir -p $(BUILDDIR)/bench; rc=0; \
	PATH="$(abspath $(OUTDIR)):$$PATH" python3 scripts/bench/run.py $(BENCH_REF_ARGS) $(BENCH_PAIR_ARGS) -n 7 --json $(BUILDDIR)/bench/last.json || rc=1; \
	PATH="$(abspath $(OUTDIR)):$$PATH" python3 scripts/bench/build.py $(BENCH_REF_ARGS) -n 8 --json $(BUILDDIR)/bench/build.json || rc=1; \
	$(if $(GC_PAUSE_PAIR),$(GC_PAUSE_COMMAND) || rc=1;) \
	exit $$rc

# Rust has twelve audited twins, covering all twenty-nine sections of
# those programs. Keep all other Go pairs in the ordinary bench target.
# Native/base provider identity and baseline proof are explicit; failures
# remain failures against the same strict time and memory budgets.
bench-rust:
	$(MAKE) bench BENCH_REFERENCE=rust BENCH_PAIRS="$(BENCH_RUST_PAIRS)"

bench-rust-rounds:
	$(MAKE) bench-rounds BENCH_REFERENCE=rust BENCH_PAIRS="$(BENCH_RUST_PAIRS)"

# The debugger's terminal (P118): pasdbg <socket> speaks to a program
# compiled with -debug and run with PASLANG_DEBUG=<socket>.
# Build pashelp and its compiler dependency in a private directory.
# Only the version and license routines are linked into the client.
$(BUILDDIR)/dbg-amd64/pasdbg: libs
$(BUILDDIR)/dbg-arm64/pasdbg: libs-arm64
$(BUILDDIR)/dbg-%/pasdbg: $(OUTDIR)/paslangc src/compiler/pasast.paslang src/compiler/pashelp.paslang cmd/pasdbg/pasdbg.paslang
	@mkdir -p $(@D)
	@set -e; \
	for u in pasast pashelp; do \
	  $(OUTDIR)/paslangc -target $* -cpu base -c -Fu $(@D) -Fu $(if $(filter arm64,$*),$(A64DIR),$(BUILDDIR)) -o $(@D)/$$u src/compiler/$$u.paslang; \
	done
	$(OUTDIR)/paslangc -target $* -cpu base -Fu $(@D) -Fu $(if $(filter arm64,$*),$(A64DIR),$(BUILDDIR)) -o $@ cmd/pasdbg/pasdbg.paslang

$(OUTDIR)/pasdbg: $(BUILDDIR)/dbg-$(MACHINE)/pasdbg | $(OUTDIR)
	cp $< $@

# The translator is a static Pascal program. Clang is invoked only to
# translate a header. Keep both target builds independent.
$(BUILDDIR)/bind-amd64/pasbind: libs
$(BUILDDIR)/bind-arm64/pasbind: libs-arm64
$(BUILDDIR)/bind-%/pasbind: $(OUTDIR)/paslangc src/compiler/pasast.paslang src/compiler/pashelp.paslang cmd/pasbind/pasbind.paslang scripts/check_predefined_names.py
	@mkdir -p $(@D)
	@set -e; units="$(if $(filter arm64,$*),$(A64DIR),$(BUILDDIR))"; \
	python3 -IB scripts/check_predefined_names.py --emit-pasbind "$$units" "$(@D)/pasbindnames.paslang"; \
	for u in src/compiler/pasast src/compiler/pashelp $(@D)/pasbindnames; do \
	  $(OUTDIR)/paslangc -target $* -cpu base -c -Fu $(@D) -Fu "$$units" -o $(@D)/$${u##*/} $$u.paslang; \
	done; \
	$(OUTDIR)/paslangc -target $* -cpu base -Fu $(@D) -Fu "$$units" -o $@ cmd/pasbind/pasbind.paslang

$(OUTDIR)/pasbind: $(BUILDDIR)/bind-$(MACHINE)/pasbind | $(OUTDIR)
	cp $< $@

# The four servers against their Go twins: scripts/bench/servers.py.
# The pairs again in alternating rounds (scripts/bench/rounds.py), the
# median of each round's ratio: steadier than a median of runs on a
# machine that runs anything else. After make bench, which builds them.
bench-rounds:
	PATH="$(abspath $(OUTDIR)):$$PATH" python3 scripts/bench/rounds.py $(BENCH_REF_ARGS) $(BENCH_PAIR_ARGS) -n 40 --json $(BUILDDIR)/bench/rounds.json

# JSON's stages one at a time, GB/s and the time stamp counter's ticks a
# byte, for this processor and the base one (P211): scripts/bench/k12json.
bench-stages: $(OUTDIR)/paslangc core libs
	@mkdir -p $(BUILDDIR)/bench
	PATH="$(abspath $(OUTDIR)):$$PATH" python3 scripts/bench/run.py stages

bench-servers: $(OUTDIR)/paslangc core libs
	PATH=$(OUTDIR):$$PATH python3 scripts/bench/servers.py -n 3 --json $(BUILDDIR)/bench/servers.json

# pashash exports the two kernels together. Inspect the linked TLS caller:
# even a v3 executable can retain the SHA-NI body via the shared HMAC entry
# point, which v3 uses with SHA-384 and SHA-512.
check-sha-sdk: libs
	@set -e; \
	for level in $(LVL_X64) $(LVL_X64_SHA); do \
	  case $$level in \
	    $(LVL_X64)) cpu=$(LVL_X64_CPU); expected=base; other=cpu ;; \
	    *) cpu=$(LVL_X64_SHA_CPU); expected=cpu; other=base ;; \
	  esac; \
	  bin=$(BUILDDIR)/tls-hash-$$level; \
	  $(OUTDIR)/paslangc -cpu $$cpu -Fu $(BUILDDIR) -o $$bin testdata/tlsinterop.paslang; \
	  for unit in pastls pashash; do \
	    grep -qF "/$$level/$$unit.o" $$bin.link || { echo "$$cpu: wrong $$unit object"; exit 1; }; \
	  done; \
	  objdump -d --no-show-raw-insn --disassemble=p_f.6_pastls6_hashof $$bin > $$bin.hash; \
	  grep -qE "call.*<p_f[.]7_pashash[0-9]+_passha256$$expected>" $$bin.hash || { echo "$$cpu: missing SHA-256 $$expected call"; exit 1; }; \
	  if grep -qE "call.*<p_f[.]7_pashash[0-9]+_passha256$$other>" $$bin.hash; then echo "$$cpu: unexpected SHA-256 $$other call"; exit 1; fi; \
	done; \
	objdump -d --no-show-raw-insn --disassemble=p_f.7_pashash15_sha256blockscpu $$bin > $$bin.kernel; \
	grep -qw sha256rnds2 $$bin.kernel

check: check-po $(OUTDIR)/paslangc core core-arm64 libs libs-arm64 check-sha-sdk check-gc-policy check-gc-stores check-pointer-walks check-bmi1 check-routine-ids check-foldaway check-forvar check-forgone check-plainfor check-reductions check-stringwalk check-unitvar check-chanops check-selectjoin check-signedtodouble check-realloops check-orderedsum check-quotientrun check-exclusivecopy check-affinefill check-parallelfor check-futures check-alignedio check-includetext check-shiftxor check-aggregateidentity check-external check-pasbind $(BUILDDIR)/qemu-aarch64 $(OUTDIR)/pasdbg
	@python3 -IB scripts/manual_texi.py --verify
	@python3 -IB scripts/check_manual.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_messages.py $(OUTDIR)/paslangc $(OUTDIR)/pasdbg $(BUILDDIR)
	@python3 -IB scripts/check_build_tree.py amd64
	@python3 -IB scripts/check_hashrange.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_streamcopy.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_noinit.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_rotbounds.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_vfma.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_static_tail.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_regexpr.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_recframe.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_service_units.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
	@python3 -IB scripts/check_dist.py --offline
	@python3 -I scripts/check_notices.py --units $(CORE_UNITS) $(LIB_UNITS)
	@python3 -I scripts/check_sdk_state.py capture --manifest $(BUILDDIR)/sdk-state-check.json --profile amd64 $(BUILDDIR) $(LVL_X64) --profile arm64 $(A64DIR) $(LVL_A64) --debugger amd64 $(OUTDIR)/pasdbg $(SHA_SDK_ARGS) -- $(CORE_UNITS) $(LIB_UNITS)
	@set -e; \
	for cpu in base native; do \
	  p=$(BUILDDIR)/typedidentity-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -checkptr -Fu $(BUILDDIR) -o $$p testdata/typedidentity.paslang; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=0 timeout 45 $$p; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=0 timeout 45 $$p grow; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=1 timeout 45 $$p move; \
	  $(OUTDIR)/paslangc -cpu $$cpu -checkptr -Fu $(BUILDDIR) -o $(BUILDDIR)/typedrefs testdata/units/typedrefs.paslang; \
	  p=$(BUILDDIR)/typedrefsuse-amd64-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -checkptr -Fu $(BUILDDIR) -o $$p testdata/units/typedrefsuse.paslang; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=1 timeout 45 $$p; \
	  p=$(BUILDDIR)/tlsdeadline-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -Fu $(BUILDDIR) -o $$p testdata/tlsdeadline.paslang; \
	  python3 -I scripts/check_tls_deadlines.py $$p; \
	  p=$(BUILDDIR)/http2linger-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -Fu $(BUILDDIR) -o $$p testdata/http2linger.paslang; \
	  python3 -I scripts/check_http2_linger.py $$p; \
	  p=$(BUILDDIR)/tlsservermany-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -Fu $(BUILDDIR) -o $$p testdata/tlsservermany.paslang; \
	  python3 -I scripts/check_tls_concurrency.py $$p; \
	  p=$(BUILDDIR)/httphooks-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -Fu $(BUILDDIR) -o $$p testdata/httphooks.paslang; \
	  timeout 120 python3 -I scripts/check_http_hooks.py $$p; \
	done
	@python3 scripts/check_recipes.py
	@python3 -I -B scripts/select_walkers.py --self-test
	@python3 -I -B scripts/check_select_diagnostics.py "$(OUTDIR)/paslangc" "$(BUILDDIR)"
	@python3 -I scripts/check_model_outputs.py $(BUILDDIR)
	@python3 -B scripts/check_uint32.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -B scripts/check_uint32_focus.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_mulwide.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_curve25519.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -B scripts/check_fma_target.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_poll_init.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_clock_yield.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_park_marked.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_gc_poll_resources.py $(OUTDIR)/paslangc amd64 $(BUILDDIR)
	@python3 -I scripts/check_gc_poll_resources.py $(OUTDIR)/paslangc arm64 $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_poll_generations.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_cpu_affinity.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_heap_hugepages.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_guard_diagnostics.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_journal_priorities.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_sqlite_sync.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_accept_registration.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_reproducible.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -IB scripts/check_write_place.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" amd64
	@python3 -I scripts/check_output_names.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_int_prefix.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -IB scripts/check_growth.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_httpunixproxy.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_routine_shadow.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_main_globals.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" "$(BUILDDIR)/qemu-aarch64"
	@python3 -I scripts/check_predefined_names.py "$(OUTDIR)/paslangc" "$(BUILDDIR)"
	@python3 -I scripts/check_inotify_failures.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_rmall_parent.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/check_rmall_fd_pressure.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/bench/check_harness.py
	@python3 -I scripts/check_tls_interop_ready.py
	@python3 -I scripts/check_tls_server.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@python3 -I scripts/bench/check_peak.py
	@python3 -IB scripts/bench/check_servers.py
	@python3 -IB scripts/bench/check_reference_caps.py
	@python3 -I scripts/bench/check_reference_policy.py
	@python3 -I scripts/bench/check_metadata_scope.py
	@python3 -I scripts/bench/check_build_report.py
	@python3 -I scripts/check_nist_tables.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@set -e; \
	: P594: deterministic ECDSA raw signatures and key generation across CPU, inline and GC modes; \
	python3 -I scripts/check_nist_sign.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_nist_order.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_nist_faults.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_nist_retry.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_nist_ct.py $(OUTDIR)/paslangc $(BUILDDIR); \
	echo ok nist-sign
	@set -e; \
	: P616: the vectors of RSA signing worked out again from their keys, and faults written into the private operation; \
	python3 -I scripts/rsasign_vectors.py --check; \
	python3 -I scripts/check_rsa_faults.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_rsa_ct.py $(OUTDIR)/paslangc $(BUILDDIR); \
	python3 -I scripts/check_dit_scope.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok rsa-sign
	@set -e; \
	: P617: the tables of HPACK in pashttp2 are those kept from RFC 7541, and the unit at limits its own constants keep out of reach; \
	python3 -I scripts/hpack_tables.py --check; \
	python3 -I scripts/check_http2_variants.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok http2
	@set -e; \
	: P576: lifecycle faults, independent eligibility, metadata and real stop-room ownership; \
	python3 -I scripts/check_unit_life.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_symbols.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_class_values.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_unit_cycles.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_import_diagnostics.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok unit-life
	@set -e; \
	: P589: exact declaration provenance preserves value snapshots and the existing core borrowing contract; \
	python3 -I scripts/check_call_provenance.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64) $(STAGE_DIR); \
	echo ok call-provenance
	@set -e; \
	: P457: mixed accessor properties pass the backing block address on both targets with inlining disabled; \
	python3 -I scripts/check_propfield.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok propfield-address
	@python3 -I scripts/check_httpstop_pipe.py --evidence-parent $(BUILDDIR)
	@set -e; \
	: P588: runtime units have no async entries and retain cooperative frames while user code stays eligible; \
	python3 -I scripts/check_runtime_units.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok runtime-units
	@python3 -I scripts/check_sqlapi_process.py scripts/check_sqlapi.py $(BUILDDIR)
	@set -e; \
	: P591: cooperative promoted loop maps cover every call and stay paired and ordered on both targets; \
	python3 -I scripts/check_loopmaps.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok loop-map-order
	@set -e; \
	: P584: the production range predicate accepts the last address and rejects a wrap and the removed generic map put has no exported entry; \
	python3 -I scripts/check_strview_range.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok strview-range
	@set -e; \
	: P523: safe code refuses raw allocation and the manual free word in every scope on both targets; \
	python3 -I scripts/check_safe_memory.py $(OUTDIR)/paslangc $(BUILDDIR); \
	echo ok safe-memory
	@set -e; \
	: P582: the gdb stub of QEMU keeps a breakpoint that gdb removes and inserts again at two thousand stops while the guest makes threads, in twenty sessions, and the emulator does not die of it, and a guest that forks three hundred times while another of its threads makes threads comes to its end, five times of five; \
	python3 -I scripts/check_gdbstub_threads.py $(BUILDDIR) $(QEMU_A64) 20; \
	echo ok gdbstub-threads
	@python3 scripts/check_debug_growth.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@python3 -I scripts/check_inline_place.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@$(MAKE) check-bootstrap
	@sh scripts/check_cpufeat.sh "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@set -e; \
	rm -f $(BUILDDIR)/fh.txt; \
	echo "==== spawnrace ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/spawnrace testdata/spawnrace.paslang; \
	timeout 30 $(BUILDDIR)/spawnrace > $(BUILDDIR)/spawnrace.got; \
	diff -u testdata/spawnrace.out $(BUILDDIR)/spawnrace.got; \
	echo ok spawnrace; \
	echo "==== idlerace ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/idlerace testdata/idlerace.paslang; \
	timeout 60 $(BUILDDIR)/idlerace > $(BUILDDIR)/idlerace.got; \
	diff -u testdata/idlerace.out $(BUILDDIR)/idlerace.got; \
	echo ok idlerace; \
	echo "==== mutexfair ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/mutexfair testdata/mutexfair.paslang; \
	timeout 20 $(BUILDDIR)/mutexfair > $(BUILDDIR)/mutexfair.got; \
	diff -u testdata/mutexfair.out $(BUILDDIR)/mutexfair.got; \
	echo ok mutexfair; \
	echo "==== lockpreempt ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/lockpreempt testdata/lockpreempt.paslang; \
	timeout 20 $(BUILDDIR)/lockpreempt > $(BUILDDIR)/lockpreempt.got; \
	diff -u testdata/lockpreempt.out $(BUILDDIR)/lockpreempt.got; \
	echo ok lockpreempt; \
	echo "==== parkrace ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/parkrace testdata/parkrace.paslang; \
	timeout 60 $(BUILDDIR)/parkrace > $(BUILDDIR)/parkrace.got; \
	diff -u testdata/parkrace.out $(BUILDDIR)/parkrace.got; \
	echo ok parkrace; \
	echo "==== sortunit ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/sortunit testdata/sortunit.paslang; \
	$(BUILDDIR)/sortunit > $(BUILDDIR)/sortunit.got; \
	diff -u testdata/sortunit.out $(BUILDDIR)/sortunit.got; \
	echo ok sortunit; \
	echo "==== randunit ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/randunit testdata/randunit.paslang; \
	$(BUILDDIR)/randunit > $(BUILDDIR)/randunit.got; \
	diff -u testdata/randunit.out $(BUILDDIR)/randunit.got; \
	echo ok randunit; \
	echo "==== filehandle ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/filehandle testdata/filehandle.paslang; \
	$(BUILDDIR)/filehandle > $(BUILDDIR)/filehandle.got; \
	diff -u testdata/filehandle.out $(BUILDDIR)/filehandle.got; \
	echo ok filehandle; \
	echo "==== timeunit ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/timeunit testdata/timeunit.paslang; \
	$(BUILDDIR)/timeunit > $(BUILDDIR)/timeunit.got; \
	diff -u testdata/timeunit.out $(BUILDDIR)/timeunit.got; \
	echo ok timeunit; \
	for t in $(GOLDEN); do \
	  echo "==== $$t ===="; \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/$$t testdata/$$t.paslang; \
	  timeout 300 $(BUILDDIR)/$$t > $(BUILDDIR)/$$t.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.got; \
	  echo ok $$t; \
	done; \
	echo "==== inline ===="; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/inline0 testdata/inline1.paslang; \
	$(BUILDDIR)/inline0 > $(BUILDDIR)/inline0.got; \
	diff -u testdata/inline1.out $(BUILDDIR)/inline0.got; \
	for f in tally swap clamp sq twice huge; do \
	  if grep -q "call p_f[.]0_$${#f}_$$f$$" $(BUILDDIR)/inline1.s; then echo "inline1.s still calls $$f, which should be in place"; exit 1; fi; \
	done; \
	for f in count fact len2 big; do \
	  grep -q "call p_f[.]0_$${#f}_$$f$$" $(BUILDDIR)/inline1.s || { echo "inline1.s does not call $$f, which should stay a call"; exit 1; }; \
	done; \
	grep -q "call p_f[.]0_2_sq$$" $(BUILDDIR)/inline0.s || { echo "inline0.s (-inline 0) does not call Sq"; exit 1; }; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/jsonbind10 testdata/jsonbind1.paslang; \
	$(BUILDDIR)/jsonbind10 > $(BUILDDIR)/jsonbind10.got; \
	diff -u testdata/jsonbind1.out $(BUILDDIR)/jsonbind10.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/jsonbind20 testdata/jsonbind2.paslang; \
	$(BUILDDIR)/jsonbind20 > $(BUILDDIR)/jsonbind20.got; \
	diff -u testdata/jsonbind2.out $(BUILDDIR)/jsonbind20.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/jsonlang0 testdata/jsonlang.paslang; \
	$(BUILDDIR)/jsonlang0 > $(BUILDDIR)/jsonlang0.got; \
	diff -u testdata/jsonlang.out $(BUILDDIR)/jsonlang0.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/inlinevar0 testdata/inlinevar.paslang; \
	$(BUILDDIR)/inlinevar0 > $(BUILDDIR)/inlinevar0.got; \
	diff -u testdata/inlinevar.out $(BUILDDIR)/inlinevar0.got; \
	: a var or out parameter of a record goes in place P275, and a place found through a variable another var parameter is given stays a call; \
	for f in step sum wipe tag shift inner; do \
	  if grep -q "call p_f[.]0_$${#f}_$$f$$" $(BUILDDIR)/inlinevar.s; then echo "inlinevar.s still calls $$f, which should be in place"; exit 1; fi; \
	done; \
	for f in bump bumppos repoint; do \
	  grep -q "call p_f[.]0_$${#f}_$$f$$" $(BUILDDIR)/inlinevar.s || { echo "inlinevar.s does not call $$f, which should stay a call"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/trygetshare0 testdata/trygetshare.paslang; \
	$(BUILDDIR)/trygetshare0 > $(BUILDDIR)/trygetshare0.got; \
	diff -u testdata/trygetshare.out $(BUILDDIR)/trygetshare0.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/treevarg0 testdata/treevarg.paslang; \
	$(BUILDDIR)/treevarg0 > $(BUILDDIR)/treevarg0.got; \
	diff -u testdata/treevarg.out $(BUILDDIR)/treevarg0.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/resultmark0 testdata/resultmark.paslang; \
	$(BUILDDIR)/resultmark0 > $(BUILDDIR)/resultmark0.got; \
	diff -u testdata/resultmark.out $(BUILDDIR)/resultmark0.got; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/strappend0 testdata/strappend.paslang; \
	$(BUILDDIR)/strappend0 > $(BUILDDIR)/strappend0.got; \
	diff -u testdata/strappend.out $(BUILDDIR)/strappend0.got; \
	grep -q 'call rt_strappendc$$' $(BUILDDIR)/strappend.s || { echo "strappend.s does not append a character through rt_strappendc"; exit 1; }; \
	grep -q 'call rt_strappend$$' $(BUILDDIR)/strappend.s || { echo "strappend.s does not append a string through rt_strappend"; exit 1; }; \
	echo ok inline; \
	echo "==== dead code ===="; \
	: hello links the runtime and the collector alone. The limit was 160000 up to 1.3.106, 157054 measured, and the generations, the mark that runs with the program, their barriers and their audits added 52160 P698. It was 220000 up to 1.3.120, 219678 measured, and the word of a remembered page tested where a young collection reads it added 3386 P726. It was 230000 up to 1.3.124, 228726 measured, and the running stacks read in the stop that ends a young mark added 1821 P733; \
	: P881 adds 3193 bytes for shared spans and GC pacing, from 238362 to 241555. Keep the same headroom and check the discarded units by name; \
	: P894 adds 643 bytes for background young cycles, from 243159 to 243802. Keep the 34-byte margin and check every linked unit; \
	: P895 adds 1672 bytes for pacing, clearing reused runs and page placement, from 243802 to 245474. Keep the 34-byte margin and check every linked unit; \
	: P897 adds 2241 bytes for slab placement, collector pacing and short reads, from 245474 to 247715. Keep the 34-byte margin and check every linked unit; \
	: P898 adds 144 bytes for the stack allowance on short reads, from 247715 to 247859. Keep the 34-byte margin and check every linked unit; \
	: P899 adds 532 bytes for the two bitmap walks, from 247866 to 248398. Keep the remaining 27-byte margin and check every linked unit; \
	: P900 adds 160 bytes for worker handoff and heap pacing, from 248398 to 248558. Keep the 27-byte margin and check every linked unit; \
	: P904 adds 32 bytes for growing a shallow stack to the pending frame, from 248558 to 248590. Keep the 27-byte margin and check every linked unit; \
	: P905 adds 64 bytes for scheduler polls and GC handoff, from 248558 measured at P902 to 248622. Keep the 27-byte margin and check every linked unit; \
	: P817 adds 132 bytes for a pending stack move kept across a stop, the count of stops served and the guard rt_execute puts back, from 248622 to 248754. Keep the 27-byte margin and check every linked unit; \
	: P723 adds 32 bytes for the comparison that sends a routine with room enough back from rt_morestack and the loop entry rt_morestackpoll, from 248754 to 248786. Keep the 27-byte margin and check every linked unit; \
	: P913 adds 32 bytes for the ring of the global lock written in line in rt_lock and rt_unlock and the restore of the guard out of line in rt_execute, from 248786 to 248818. Keep the 27-byte margin and check every linked unit; \
	: P914 takes 96 bytes out, since only a debug build writes the ring of the global lock, from 248818 to 248722. Keep the 27-byte margin and check every linked unit; \
	: P910 adds 4826 bytes for the monitor that separates busy workers on one CPU, from 248722 to 253548. Keep the 27-byte margin and check every linked unit; \
	: P912 adds 112 bytes for the second routine of a wait, which keeps the stack of an idle reader 80 bytes shorter, from 253564 to 253676. Keep the 27-byte margin and check every linked unit; \
	: P893 adds 5850 bytes for a stop that looks for a worker or a collector without a CPU and brings it, from 253676 to 259526. Keep the 27-byte margin and check every linked unit; \
	: P918 adds 6639 bytes for the watch of a collector without a CPU by a stopped worker or the monitor and for a new thread that takes its mask again, from 259526 to 266165. Keep the 27-byte margin and check every linked unit; \
	: P917 adds 512 bytes for the hand-off of a lone event to the thread that found it and the short naps of the monitor that guard it, from 266165 to 266677. Keep the 27-byte margin and check every linked unit; \
	: P924 adds 256 bytes for the monitor that repeats a refused stop while another routine waits, from 266677 to 266933. Keep the 27-byte margin and check every linked unit; \
	sz=$$(size $(BUILDDIR)/hello | awk 'NR==2 {print $$1}'); \
	[ "$$sz" -lt 266960 ] || { echo "hello's text is $$sz bytes, expected less than 266960"; exit 1; }; \
	nm $(BUILDDIR)/hello > $(BUILDDIR)/hello.nm; \
	if grep -E 'p_[a-z][.]' $(BUILDDIR)/hello.nm | grep -Ev ' p_f[.](7_pasheap|7_pasmath|9_pasobject|11_pasroutines)[0-9]+_'; then echo "hello links unused core routines"; exit 1; fi; \
	grep -q '^\.section \.text\.p_f[.]7_pastree10_pastreeget,' $(BUILDDIR)/pastree.s || { echo "pastree.s has no section per routine"; exit 1; }; \
	grep -q '^\.section pasgcmaps\.p_f[.]7_pastree10_pastreeget,"awo"' $(BUILDDIR)/pastree.s || { echo "pastree.s has no map section per routine"; exit 1; }; \
	if grep -q "_waitcardworkers$$" $(BUILDDIR)/hello.nm; then echo "hello links the card worker probe"; exit 1; fi; \
	echo ok deadcode; \
	echo "==== gctypes descriptors ===="; \
	grep -q 'gctype TNode size 32 words 1 mask 0x0000000000000009' $(BUILDDIR)/gctypes.s; \
	grep -q 'gctype TPair size 32 words 1 mask 0x0000000000000005' $(BUILDDIR)/gctypes.s; \
	grep -q 'gctype TBox instance size 48 words 1 mask 0x000000000000000a' $(BUILDDIR)/gctypes.s; \
	if grep -q 'gctype TPlain' $(BUILDDIR)/gctypes.s; then echo "gctypes.s has a descriptor for TPlain, which holds no pointer"; exit 1; fi; \
	grep -qx '.section pasgcroots.v_pl,"awo",@progbits,v_pl' $(BUILDDIR)/gctypes.s; \
	grep -A1 -x '  .quad v_pl' $(BUILDDIR)/gctypes.s | grep -qx '  .quad 8'; \
	grep -A1 -x '  .quad v_pairs' $(BUILDDIR)/gctypes.s | grep -qx '  .quad 24'; \
	if grep -qx '  .quad v_total' $(BUILDDIR)/gctypes.s; then echo "gctypes.s lists v_total, which holds no pointer, as a root"; exit 1; fi; \
	echo ok gctypes-descriptors; \
	echo "==== stdin ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/readlines testdata/readlines.paslang; \
	$(BUILDDIR)/readlines < testdata/readlines.in > $(BUILDDIR)/readlines.got; \
	diff -u testdata/readlines.out $(BUILDDIR)/readlines.got; \
	(sleep 0.05; head -c 3000 testdata/readlines.in; sleep 0.05; tail -c +3001 testdata/readlines.in) | $(BUILDDIR)/readlines > $(BUILDDIR)/readlines.got; \
	diff -u testdata/readlines.out $(BUILDDIR)/readlines.got; \
	: the same input nonblocking, as a shell may hand it over: ReadLn parks on the poller, P217; \
	(sleep 0.05; head -c 3000 testdata/readlines.in; sleep 0.05; tail -c +3001 testdata/readlines.in) | python3 scripts/nonblocking.py $(BUILDDIR)/readlines > $(BUILDDIR)/readlines.got; \
	diff -u testdata/readlines.out $(BUILDDIR)/readlines.got; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/spurwake testdata/spurwake.paslang; \
	(sleep 0.2; printf 'x\n'; head -c 100000 /dev/zero | tr '\0' y) | timeout 20 $(BUILDDIR)/spurwake > $(BUILDDIR)/spurwake.got; \
	diff -u testdata/spurwake.out $(BUILDDIR)/spurwake.got; \
	(sleep 0.2; printf 'x\n'; head -c 100000 /dev/zero | tr '\0' y) | timeout 20 python3 scripts/nonblocking.py $(BUILDDIR)/spurwake > $(BUILDDIR)/spurwake.got; \
	diff -u testdata/spurwake.out $(BUILDDIR)/spurwake.got; \
	: P665 Eof tells the end of standard input from an empty line and ReadLn with a second argument says whether a line feed ended the line: eofcopy gives back eight inputs byte for byte, empty lines, a last line without a line feed, an empty input, a megabyte of lines with and without the last line feed, from a file, a pipe and a nonblocking pipe, with each spelling of Eof, and eofpark waits in Eof while another routine runs; \
	mkdir -p $(BUILDDIR)/p665; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/p665/eofcopy testdata/eofcopy.paslang; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/p665/eofpark testdata/eofpark.paslang; \
	sh scripts/eofinputs.sh $(BUILDDIR)/p665 "" ""; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/p665/readchunks testdata/readchunks.paslang; \
	python3 -I scripts/check_readchunks.py $(BUILDDIR)/p665/readchunks; \
	echo ok stdin; \
	echo "==== collector ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gcoff testdata/gcoff.paslang; \
	$(BUILDDIR)/gcoff > $(BUILDDIR)/gcoff.got; \
	diff -u testdata/gcoff.out $(BUILDDIR)/gcoff.got; \
	PASLANG_GC=off $(BUILDDIR)/gcoff > $(BUILDDIR)/gcoff.got; \
	diff -u testdata/gcoff-off.out $(BUILDDIR)/gcoff.got; \
	for i in 1 2 3; do \
	  PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/gcbasic > $(BUILDDIR)/gcbasic.got; \
	  diff -u testdata/gcbasic.out $(BUILDDIR)/gcbasic.got; \
	done; \
	for t in heapspan map2 sync2 strs mapsplit closurebox tree1 tree2 hash1 store1 mapseed strview ioretry stdlocks strshrink json1 jsonshare jsonstream jsonpark; do \
	  PASLANG_GCSTRESS=5 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/$$t > $(BUILDDIR)/$$t.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.got; \
	done; \
	echo ok collector; \
	echo "==== stop race ===="; \
	for r in 1 2 3 4 5; do \
	  pids=""; \
	  for k in 1 2 3 4; do \
	    PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 120 $(BUILDDIR)/gcbasic > $(BUILDDIR)/gcrace$$k.got & \
	    pids="$$pids $$!"; \
	  done; \
	  wait $$pids; \
	  for k in 1 2 3 4; do diff -u testdata/gcbasic.out $(BUILDDIR)/gcrace$$k.got; done; \
	done; \
	echo ok stoprace; \
	echo "==== stack maps ===="; \
	python3 -I scripts/check_gc_golden.py --arch amd64 --build "$(BUILDDIR)" $(GOLDEN); \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gcwatchhang testdata/gcwatchhang.paslang; \
	if timeout 15 python3 -I scripts/check_gc_golden.py --arch amd64 --build "$(BUILDDIR)" --limit 3 gcwatchhang > $(BUILDDIR)/gcwatchhang.log 2>&1; then \
	  echo "the amd64 GC watchdog accepted its hanging fixture"; exit 1; \
	else status=$$?; if [ "$$status" -ne 124 ]; then cat $(BUILDDIR)/gcwatchhang.log >&2; exit 1; fi; fi; \
	grep -q -x -F "amd64/gcwatchhang timed out after 3 seconds" $(BUILDDIR)/gcwatchhang.log; \
	grep -q -E "^thread [0-9]+: state .*wchan " $(BUILDDIR)/gcwatchhang.log; \
	grep -q -x -F "GC watchdog fixture is waiting" $(BUILDDIR)/gcwatchhang.log; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/stackmap > $(BUILDDIR)/stackmap.vgot; \
	diff -u testdata/stackmap.out $(BUILDDIR)/stackmap.vgot; \
	echo ok stackmaps; \
	echo "==== the base processor (-cpu base) ===="; \
	for t in inotifylimits inotifyerrors selchannelindex selwalkerflow selvaluecapture selboundedwrite hashrange streamcopy vectors vecmore vecpool bitwords xxh3 inlineasm hash1 tree1 store1 mapsplit set256 strwords strkern strcmpk cmpwords sysutils1 utf8kern jsonkern longslice rtlong memmove fillkern json1 jsoncanon hmacstream hashpieces hashpieces2 cipherkat cipherwyche x25519kat ed25519kat nistwyche nistsign rsawyche rsasign rsasigwyche fmafused; do \
	  $(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/$$t-base testdata/$$t.paslang; \
	  $(BUILDDIR)/$$t-base > $(BUILDDIR)/$$t.bgot; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.bgot; \
	  PASLANG_CPU=base $(BUILDDIR)/$$t-base > $(BUILDDIR)/$$t.bgot; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.bgot; \
	done; \
	grep -q 'p_f[.]7_pashash12_passha256cpu' $(BUILDDIR)/hash1.s; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/fmafused-v3 testdata/fmafused.paslang; \
	grep -q 'vfmadd213sd' $(BUILDDIR)/fmafused-v3.s; \
	grep -q 'call p_f[.]6_pasnum10_pasfmasoft' $(BUILDDIR)/fmafused-base.s; \
	grep -q 'call p_f[.]6_pasnum11_pasfmasofts' $(BUILDDIR)/fmafused-base.s; \
	if grep -q 'vfmadd213sd' $(BUILDDIR)/fmafused-base.s; then echo "fmafused-base.s carries vfmadd213sd"; exit 1; fi; \
	grep -q 'p_f[.]7_pashash13_passha256base' $(BUILDDIR)/hash1-base.s; \
	grep -q 'p_f[.]7_pashash18_passha256updatecpu' $(BUILDDIR)/hashpieces.s; \
	grep -q 'p_f[.]7_pashash19_passha256updatebase' $(BUILDDIR)/hashpieces-base.s; \
	if grep -q 'p_f[.]7_pashash18_passha256updatecpu' $(BUILDDIR)/hashpieces-base.s; then echo "hashpieces-base.s calls the SHA-NI body"; exit 1; fi; \
	: the HMAC in pieces calls the Cpu or the Base body of its hash by the processor, P443; \
	grep -q 'p_f[.]7_pashash16_pashmacupdatecpu' $(BUILDDIR)/hashpieces2.s; \
	grep -q 'p_f[.]7_pashash17_pashmacupdatebase' $(BUILDDIR)/hashpieces2-base.s; \
	if grep -q 'p_f[.]7_pashash16_pashmacupdatecpu' $(BUILDDIR)/hashpieces2-base.s; then echo "hashpieces2-base.s calls the SHA-NI body"; exit 1; fi; \
	if grep -q 'p_f[.]7_pashash12_passha256cpu' $(BUILDDIR)/hash1-base.s; then echo "hash1-base.s calls the SHA-NI body"; exit 1; fi; \
	if grep -q 'popcntq' $(BUILDDIR)/bitwords-base.s; then echo "bitwords-base.s carries popcnt"; exit 1; fi; \
	: pastls against Go crypto/tls and openssl s_server, each case a server on 127.0.0.1, P431; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/tlsinterop testdata/tlsinterop.paslang; \
	: the manual shows the program that sets a TTlsConfig and make check runs it against Go, P473; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/tlsdoc testdata/tlsdoc.paslang; \
	python3 scripts/check_tlsdoc.py docs/MANUAL.md testdata/tlsdoc.paslang; \
	if command -v go > /dev/null 2>&1; then \
	  (cd scripts/tlsoracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/tlsoracle .); \
	  sh scripts/tls_interop.sh go $(BUILDDIR)/tlsoracle $(BUILDDIR)/tlsinterop '' $(BUILDDIR)/tlsdoc > $(BUILDDIR)/tlsinterop-go.got; \
	  diff -u testdata/tlsinterop-go.out $(BUILDDIR)/tlsinterop-go.got; \
	fi; \
	if command -v openssl > /dev/null 2>&1; then \
	  sh scripts/tls_interop.sh openssl - $(BUILDDIR)/tlsinterop > $(BUILDDIR)/tlsinterop-openssl.got; \
	  diff -u testdata/tlsinterop-openssl.out $(BUILDDIR)/tlsinterop-openssl.got; \
	fi; \
	: pashttp2 against Go net/http, a server a case on 127.0.0.1, over TLS with h2 by ALPN and in the clear, P617; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/http2go testdata/http2go.paslang; \
	: the manual shows the program that makes a connection and a request and make check runs it against Go, P617; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/http2doc testdata/http2doc.paslang; \
	python3 scripts/check_tlsdoc.py docs/MANUAL.md testdata/http2doc.paslang; \
	if command -v go > /dev/null 2>&1; then \
	  (cd scripts/h2oracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/h2oracle .); \
	  sh scripts/http2_interop.sh $(BUILDDIR)/h2oracle $(BUILDDIR)/http2go '' $(BUILDDIR)/http2doc > $(BUILDDIR)/http2go.got; \
	  diff -u testdata/http2go.out $(BUILDDIR)/http2go.got; \
	fi; \
	if command -v nginx > /dev/null 2>&1; then \
	  sh scripts/http2_interop.sh nginx $(BUILDDIR)/http2go > $(BUILDDIR)/http2nginx.got; \
	  diff -u testdata/http2nginx.out $(BUILDDIR)/http2nginx.got; \
	fi; \
	: httpserver streams: Flush sends each event as it is written, and Go net/http and curl -N read them 300 ms apart, P661; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httpflush testdata/httpflush.paslang; \
	if command -v go > /dev/null 2>&1 && command -v curl > /dev/null 2>&1; then \
	  (cd scripts/flushoracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/flushoracle .); \
	  sh scripts/flush_interop.sh $(BUILDDIR)/httpflush $(BUILDDIR)/flushoracle > $(BUILDDIR)/httpflushgo.got; \
	  diff -u testdata/httpflushgo.out $(BUILDDIR)/httpflushgo.got; \
	fi; \
	: the system roots pasx509 loads are those Go loads, in the same order, P430; \
	if command -v go > /dev/null 2>&1; then \
	  (cd scripts/x509oracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/x509roots-go ./rootcheck); \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/x509roots testdata/x509roots.paslang; \
	  $(BUILDDIR)/x509roots-go > $(BUILDDIR)/x509roots.want; \
	  $(BUILDDIR)/x509roots > $(BUILDDIR)/x509roots.got; \
	  diff -u $(BUILDDIR)/x509roots.want $(BUILDDIR)/x509roots.got; \
	fi; \
	: pascipher compiled for this processor seals through AES-NI and PCLMULQDQ, its base build through neither, P428; \
	mkdir -p $(BUILDDIR)/cipherk; \
	$(OUTDIR)/paslangc -c -Fu $(BUILDDIR) -o $(BUILDDIR)/cipherk/pascipher src/lib/pascipher.paslang; \
	grep -q 'aesenc %xmm1, %xmm0' $(BUILDDIR)/cipherk/pascipher.s; \
	grep -qF 'aesenc %xmm0, %xmm8' $(BUILDDIR)/cipherk/pascipher.s; \
	grep -q 'pclmulqdq' $(BUILDDIR)/cipherk/pascipher.s; \
	if grep -q 'aesenc %xmm\|pclmulqdq' $(BUILDDIR)/pascipher.s; then echo "pascipher's base build carries AES-NI"; exit 1; fi; \
	for t in cipherkat cipherwyche; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR)/cipherk -Fu $(BUILDDIR) -o $(BUILDDIR)/$$t-k testdata/$$t.paslang; \
	  $(BUILDDIR)/$$t-k > $(BUILDDIR)/$$t.kgot; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.kgot; \
	done; \
	if grep -q 'btq \$$13, rt_cpufeat' $(BUILDDIR)/vectors.s; then echo "vectors.s tests rt_cpufeat at run time"; exit 1; fi; \
	$(OUTDIR)/paslangc -cpu v2 -o $(BUILDDIR)/set256-v2 testdata/set256.paslang; \
	$(BUILDDIR)/set256-v2 > $(BUILDDIR)/set256.v2got; \
	diff -u testdata/set256.out $(BUILDDIR)/set256.v2got; \
	if grep -qw 'vptest' $(BUILDDIR)/set256-base.s; then echo "set256-base.s carries AVX2"; exit 1; fi; \
	if grep -qw 'ptest' $(BUILDDIR)/set256-base.s; then echo "set256-base.s carries SSE4.1"; exit 1; fi; \
	if grep -qw 'tzcntq' $(BUILDDIR)/set256-base.s; then echo "set256-base.s carries BMI1"; exit 1; fi; \
	grep -qw 'vptest' $(BUILDDIR)/set256.s; \
	grep -q 'p_f[.]6_passtr9_pasposcpu' $(BUILDDIR)/strwords.s; \
	$(OUTDIR)/paslangc -cpu v2 -o $(BUILDDIR)/strcmpk-v2 testdata/strcmpk.paslang; \
	$(BUILDDIR)/strcmpk-v2 > $(BUILDDIR)/strcmpk.v2got; \
	diff -u testdata/strcmpk.out $(BUILDDIR)/strcmpk.v2got; \
	grep -q 'vpcmpeqb %ymm1, %ymm0, %ymm4' $(BUILDDIR)/strcmpk.s; \
	if grep -q 'vpcmpeqb' $(BUILDDIR)/strcmpk-base.s; then echo "strcmpk-base.s carries AVX2"; exit 1; fi; \
	grep -q 'p_f[.]6_passtr12_pasupperbase' $(BUILDDIR)/strwords-base.s; \
	if grep -q 'p_f[.]6_passtr9_pasposcpu' $(BUILDDIR)/strwords-base.s; then echo "strwords-base.s calls the AVX2 search"; exit 1; fi; \
	grep -qw 'tzcntq' $(BUILDDIR)/set256.s; \
	grep -qw 'ptest' $(BUILDDIR)/set256-v2.s; \
	if grep -qw 'vptest' $(BUILDDIR)/set256-v2.s; then echo "set256-v2.s carries AVX2"; exit 1; fi; \
	: a program for the base processor links no instruction past it, P268: inlineasm writes AVX2 itself and strkern calls the AVX2 kernels to test them; \
	for t in streamcopy vectors vecmore vecpool bitwords xxh3 hash1 tree1 store1 mapsplit set256 strwords strcmpk cmpwords sysutils1 utf8kern jsonkern longslice rtlong memmove fillkern json1 jsoncanon hmacstream cipherkat cipherwyche x25519kat ed25519kat nistwyche nistsign rsawyche rsasign rsasigwyche fmafused; do \
	  python3 -I scripts/check_cpubin.py base $(BUILDDIR)/$$t-base > /dev/null || { python3 -I scripts/check_cpubin.py base $(BUILDDIR)/$$t-base; exit 1; }; \
	done; \
	: the UTF-8 kernels against the strict decoder of Python, P201: the expected output is the model output; \
	python3 -I scripts/utf8kern_model.py testdata/utf8kern.paslang | diff -u testdata/utf8kern.out -; \
	: every front of a kernel against Python across the edges of its slices of 64 KiB, P270; \
	python3 -I scripts/longslice_model.py testdata/longslice.paslang | diff -u testdata/longslice.out -; \
	: the copies, clears, comparisons and hashes of the runtime across the edges of their pieces, the hashes against xxhsum when it is there, P271; \
	if command -v xxhsum > /dev/null; then python3 -I scripts/rtlong_model.py testdata/rtlong.paslang | diff -u testdata/rtlong.out -; fi; \
	: pashash is what scripts/hashgen.py writes from its template, P270; \
	python3 -IB scripts/hashgen.py --check; \
	: paspdfenc is what scripts/gen_pdfenc.py writes and testdata/pdftext.txt what scripts/gen_pdf_tests.py writes, P476; \
	python3 -I scripts/gen_pdfenc.py --check; \
	python3 -I scripts/gen_pdf_tests.py --check; \
	python3 -I scripts/gen_pdf_bidi.py --check; \
	: paspdfafm is what scripts/gen_pdfafm.py writes and testdata/pdfform.txt what scripts/gen_pdf_forms.py writes, P437; \
	python3 -IB scripts/gen_pdfafm.py --check; \
	python3 -IB scripts/gen_pdf_forms.py --check; \
	: testdata/pdffont.txt is what scripts/gen_pdffont.py writes, P495; \
	python3 -IB scripts/gen_pdffont.py --check; \
	: pasfontnames is what scripts/gen_fontnames.py writes from Apple TrueType post chapter and Adobe note 5176, P512 and P513; \
	python3 -I scripts/gen_fontnames.py --check; \
	: testdata/pdfdup.txt is what scripts/gen_pdfdup.py writes, P514; \
	python3 -IB scripts/gen_pdfdup.py --check; \
	: testdata/pdfcodes.txt is what scripts/gen_pdfcodes.py writes, P517; \
	python3 -IB scripts/gen_pdfcodes.py --check; \
	: testdata/pdfactual.txt is what scripts/gen_pdfactual.py writes, P516; \
	python3 -IB scripts/gen_pdfactual.py --check; \
	: testdata/pdfgap.txt is what scripts/gen_pdfgap.py writes, P518; \
	python3 -IB scripts/gen_pdfgap.py --check; \
	: testdata/pdfwork.txt is what scripts/gen_pdfwork.py writes, P520; \
	python3 -IB scripts/gen_pdfwork.py --check; \
	: testdata/pdfannot.txt is what scripts/gen_pdfannot.py writes, P521; \
	python3 -IB scripts/gen_pdfannot.py --check; \
	grep -q 'call p_f[.]6_passtr14_pasfindbytecpu$$' $(BUILDDIR)/longslice.s || { echo "longslice.s does not call the AVX2 front of IndexByte"; exit 1; }; \
	grep -q 'call p_f[.]6_passtr17_pascomparebytecpu$$' $(BUILDDIR)/longslice.s || { echo "longslice.s does not call the AVX2 front of CompareByte"; exit 1; }; \
	grep -q 'call p_f[.]6_passtr15_pasfindbytebase$$' $(BUILDDIR)/longslice-base.s || { echo "longslice-base.s does not call the base front of IndexByte"; exit 1; }; \
	if grep -q 'call p_f[.]6_passtr[0-9]*_pas[a-z]*cpu$$' $(BUILDDIR)/longslice-base.s; then echo "longslice-base.s calls an AVX2 front"; exit 1; fi; \
	grep -q 'call p_f[.]6_passtr16_pasutf8blockscpu$$' $(BUILDDIR)/$(LVL_X64)/passtr.s || { echo "passtr's v3 build does not call the AVX2 UTF-8 kernel"; exit 1; }; \
	if grep -q 'call p_f[.]6_passtr16_pasutf8blockscpu$$' $(BUILDDIR)/passtr.s; then echo "passtr's base build calls the AVX2 UTF-8 kernel"; exit 1; fi; \
	: the scans of JSON against their definitions, P202: the expected output is the model output, the v3 build calls the AVX2 kernels and the base build the SSE2 ones; \
	python3 -I scripts/jsonkern_model.py testdata/jsonkern.paslang | diff -u testdata/jsonkern.out -; \
	for k in pasjsonindex pasjsonescindex; do \
	  grep -q "call p_f[.]7_pasjson$$(( $${#k} + 3 ))_$${k}cpu$$" $(BUILDDIR)/$(LVL_X64)/pasjson.s || { echo "pasjson's v3 build does not call $${k}cpu"; exit 1; }; \
	  grep -q "call p_f[.]7_pasjson$$(( $${#k} + 4 ))_$${k}base$$" $(BUILDDIR)/pasjson.s || { echo "pasjson's base build does not call $${k}base"; exit 1; }; \
	  if grep -q "call p_f[.]7_pasjson$$(( $${#k} + 3 ))_$${k}cpu$$" $(BUILDDIR)/pasjson.s; then echo "pasjson's base build calls $${k}cpu"; exit 1; fi; \
	done; \
	echo ok cpu-base
	@set -e; \
	echo "==== the json type (P203) ===="; \
	: the parser and the writer held to the encoding json v2 of Go when Go is there and to expect.txt always, the index and a byte at a time alike on every document, for this processor and the base one; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/jsoncheck testdata/jsoncheck.paslang; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/jsoncheck-base testdata/jsoncheck.paslang; \
	if command -v go > /dev/null; then \
	  (cd testdata/json && GOEXPERIMENT=jsonv2 go build -o $(abspath $(BUILDDIR))/json-oracle oracle.go); \
	  python3 -I scripts/check_json.py $(BUILDDIR)/jsoncheck $(BUILDDIR)/json-oracle; \
	else \
	  python3 -I scripts/check_json.py $(BUILDDIR)/jsoncheck -; \
	fi; \
	python3 -I scripts/check_json.py $(BUILDDIR)/jsoncheck-base -; \
	: every document of the suite, the corpus and the cases as a json constant, taken or refused at its byte as JsonParse does, P209; \
	python3 -I scripts/check_jsonconst.py $(OUTDIR)/paslangc $(BUILDDIR); \
	: typed JSON held to the Go v2 of the model, schema by schema P205; \
	python3 -I scripts/jsonmodel.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	: what the compiler refuses of a json, each with its message; \
	for f in 'fromstr:string does not go into json: JsonParse reads JSON text at 10:8' \
	  'toint:a json does not go into Integer: j.AsString, j.AsInteger and the other members read its value at 10:8' \
	  'tostr:a json does not go into string' \
	  'intcast:a json is no number: j.AsInteger reads one at 10:8' \
	  'boolcast:a json is no Boolean: j.AsBoolean reads one, j.IsNull says null at 10:16' \
	  'ptrcast:a json becomes Pointer through its members' \
	  'lessthan:json values compare with = and <> only at 10:8' \
	  'plus:+ does not take a json: its members read its value at 10:8' \
	  'strarith:+ does not take a json' \
	  'realidx:a json is indexed by a name, a string, or a place, an Integer, not Real at 10:10' \
	  'downto:for x in a json walks it forward: downto does not at 10:3' \
	  'forreal:for in a json decodes each value into a variable of a type with a JSON form, and Pointer has none at 10:3' \
	  "kvbad:for k, v in a json: k is a string, an object's names, or an Integer, an array's places, not Boolean at 10:3" \
	  'nottest:a json does not go into Boolean' \
	  'inint:in a json looks for a member' \
	  'ifjson:a json is no condition: j.AsBoolean reads one, j.IsNull says null at 10:6' \
	  'tryreal:TryGet of a json takes a name, a string, or a place, an Integer at 10:8' \
	  'mapkey:a json is no map key' \
	  'treej:a json is no tree key' \
	  'heapj:a json is no heap element: json values have no order, = and <> only; a heap of its text, JsonEncode(j, JsonCanonical), has one at 3:14' \
	  'bindname2:a json name names one member, and this declaration gives 2 at 4:19' \
	  'bindopt:bogus is no json option: omitzero, omitempty, quoted, required, ignore, unknown, embed or rfc3339 at 4:21' \
	  'bindquoted:json quoted writes a number inside a string, and string is no number at 4:15' \
	  'bindignore:json ignore leaves the member out and takes nothing else at 4:16' \
	  'bindunknown:json unknown takes a json, which keeps the members no other takes, not Integer at 4:16' \
	  'bindembed:json embed takes a record or a pointer to one, not Integer at 4:16' \
	  'bindrfc:json rfc3339 takes a TDateTime, a Double, not Integer at 4:16' \
	  'bindtwice:json omitzero twice at 4:30' \
	  "bindempty:a json name is not empty: leave the name out for the member's own at 4:16" \
	  "binddup:two members of TR are 'x' in JSON: json 'name' gives one another, json ignore leaves one out at 5:5" \
	  "bindbare:json after a member's type takes its name, a string, or its options at 4:16" \
	  'bindvariant:a member of a variant part takes json ignore alone: json writes no variant at 5:22' \
	  "bindvarenc:TR.A is in a variant part and has no JSON form: json ignore on each of the part's fields leaves it out at 10:11" \
	  'bindchan:TR.C has no JSON form (a channel): json ignore leaves it out at 9:11' \
	  'bindptr:JsonEncode takes a value with a JSON form, and Pointer has none at 5:11' \
	  'bindclassvar:a class variable is no member of an object: json writes none at 5:15' \
	  'bindrecprop:a record is its fields in JSON, not its properties: json goes after a field at 7:33' \
	  'bindwprop:TC.A is read by no accessor, or by an index: json writes no such property at 12:11' \
	  'bindutf8:a json name is UTF-8 with no noncharacter (RFC 7493 2.1) at 4:16' \
	  'jsonofargs:JsonOf takes a value at 5:11' \
	  'jsonvar:json is a reserved word, not a name at 3:3' \
	  'corename:JsonParse is a predefined name of the language at 3:3' \
	  'decabstract:JsonDecode makes a TA with its Create, and TA is abstract at 9:3' \
	  'decctor:JsonDecode makes a TA with Create, and TA.Create takes arguments at 14:3' \
	  'decnotvar:JsonDecode(s, x): x needs a variable at 7:3' \
	  'decform:JsonDecode takes a variable of a type with a JSON form, and Pointer has none at 5:3' \
	  'decsrc:JsonDecode reads JSON text, a string, or a json, not Integer at 5:14' \
	  'decargs:JsonDecode takes the text or a json, a variable and the options if any at 5:3' \
	  'tryargs:TryJsonDecode takes the text or a json, a variable, the error and the options if any at 5:6' \
	  'tryerr:TryJsonDecode(s, x, err): err is Integer, not EJsonError at 5:28' \
	  'trygetform:TryGet of a json takes a v of a type with a JSON form, and Pointer has none at 6:21' \
	  'decchan:TR.C has no JSON form (a channel): json ignore leaves it out at 10:3' \
	  'decvar:JsonDecode is a predefined name of the language at 3:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/jb_$$n testdata/jsonbad/$$n.paslang >$(BUILDDIR)/jb_$$n.err 2>&1; then \
	    echo "jsonbad/$$n should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/jb_$$n.err || { cat $(BUILDDIR)/jb_$$n.err; exit 1; }; \
	done; \
	echo ok json; \
	echo "==== the benchmark programs compile (P197) ===="; \
	mkdir -p $(BUILDDIR)/benchcheck; \
	for f in scripts/bench/*.paslang; do \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/benchcheck/$$(basename $$f .paslang) $$f; \
	done; \
	rm -rf $(BUILDDIR)/benchcheck; \
	echo ok bench programs; \
	echo "==== parallel mark ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/parmark testdata/parmark.paslang; \
	for w in "" "" "" PASLANG_GCWORKERS=1 PASLANG_GCWORKERS=2 PASLANG_GCWORKERS=0 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1" "PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1"; do \
	  env $$w timeout 300 $(BUILDDIR)/parmark > $(BUILDDIR)/parmark.got; \
	  diff -u testdata/parmark.out $(BUILDDIR)/parmark.got; \
	done; \
	echo ok parmark; \
	: with a cap on the workers every M a cycle may mark with marks, the poller and Ms with no thread no pick, P337; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gcwake testdata/gcwake.paslang; \
	for w in PASLANG_GCWORKERS=2 PASLANG_GCWORKERS=4; do \
	  env $$w timeout 300 $(BUILDDIR)/gcwake > $(BUILDDIR)/gcwake.got; \
	  diff -u testdata/gcwake.out $(BUILDDIR)/gcwake.got; \
	done; \
	echo ok gcwake; \
	echo "==== lazy Ms ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/lazym testdata/lazym.paslang; \
	for w in "" "" PASLANG_GCWORKERS=1 PASLANG_GCWORKERS=0; do \
	  env $$w timeout 120 $(BUILDDIR)/lazym > $(BUILDDIR)/lazym.got; \
	  diff -u testdata/lazym.out $(BUILDDIR)/lazym.got; \
	done; \
	echo ok lazym; \
	echo "==== idle mark workers (P219) ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/markidle testdata/markidle.paslang; \
	for w in "" PASLANG_GC=off PASLANG_GCWORKERS=1 PASLANG_GCWORKERS=0; do \
	  env $$w timeout 120 $(BUILDDIR)/markidle > $(BUILDDIR)/markidle.got; \
	  diff -u testdata/markidle.out $(BUILDDIR)/markidle.got; \
	done; \
	taskset -c 0 timeout 120 $(BUILDDIR)/markidle > $(BUILDDIR)/markidle.got; \
	diff -u testdata/markidle.out $(BUILDDIR)/markidle.got; \
	echo ok markidle; \
	echo "==== a kernel's calls give way (P269) ===="; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/utf8slice testdata/utf8slice.paslang; \
	taskset -c 0 timeout 120 $(BUILDDIR)/utf8slice > $(BUILDDIR)/utf8slice.got; \
	diff -u testdata/utf8slice.out $(BUILDDIR)/utf8slice.got; \
	echo ok utf8slice; \
	echo "==== the core units' kernels give way (P270) ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/kernslice testdata/kernslice.paslang; \
	taskset -c 0 timeout 300 $(BUILDDIR)/kernslice all > $(BUILDDIR)/kernslice.got; \
	diff -u testdata/kernslice.out $(BUILDDIR)/kernslice.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/kernslice-base testdata/kernslice.paslang; \
	taskset -c 0 timeout 300 $(BUILDDIR)/kernslice-base str > $(BUILDDIR)/kernslice.bgot; \
	head -n 7 testdata/kernslice.out | diff -u - $(BUILDDIR)/kernslice.bgot; \
	echo ok kernslice; \
	echo "==== the runtime's copies, clears, comparisons and hashes give way (P271) ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/rtslice testdata/rtslice.paslang; \
	PASLANG_GC=20000 taskset -c 0 timeout 300 $(BUILDDIR)/rtslice > $(BUILDDIR)/rtslice.got; \
	diff -u testdata/rtslice.out $(BUILDDIR)/rtslice.got; \
	PASLANG_GC=20000 PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1 taskset -c 0 timeout 600 $(BUILDDIR)/rtslice > $(BUILDDIR)/rtslice.vgot; \
	diff -u testdata/rtslice.out $(BUILDDIR)/rtslice.vgot; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/rtslice-base testdata/rtslice.paslang; \
	PASLANG_GC=20000 taskset -c 0 timeout 300 $(BUILDDIR)/rtslice-base > $(BUILDDIR)/rtslice.bgot; \
	diff -u testdata/rtslice.out $(BUILDDIR)/rtslice.bgot; \
	echo ok rtslice; \
	echo "==== alloc bits ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/allocbits testdata/allocbits.paslang; \
	for w in "" PASLANG_GCPOISON=1 "PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1" "PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=10 PASLANG_GCPOISON=1" PASLANG_GC=off; do \
	  env $$w timeout 300 $(BUILDDIR)/allocbits > $(BUILDDIR)/allocbits.got; \
	  diff -u testdata/allocbits.out $(BUILDDIR)/allocbits.got; \
	done; \
	echo ok allocbits; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/ownedcopy testdata/ownedcopy.paslang; \
	PASLANG_MAXPROCS=1 PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 timeout 90 $(BUILDDIR)/ownedcopy > $(BUILDDIR)/ownedcopy.got; \
	diff -u testdata/ownedcopy.out $(BUILDDIR)/ownedcopy.got; \
	echo ok ownedcopy; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/stringalloc testdata/stringalloc.paslang; \
	PASLANG_MAXPROCS=1 PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 timeout 90 $(BUILDDIR)/stringalloc > $(BUILDDIR)/stringalloc.got; \
	diff -u testdata/stringalloc.out $(BUILDDIR)/stringalloc.got; \
	echo ok stringalloc; \
	echo "==== dwarf ===="; \
	for t in dbg dwarfloc regloop dwarfnarrow dwarfreal dwarfquad gdbg; do \
	  $(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/$$t testdata/$$t.paslang; \
	done; \
	readelf -S $(BUILDDIR)/dbg | grep -q debug_line; \
	readelf --debug-dump=line $(BUILDDIR)/dbg | grep -q 'dbg.paslang'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_AT_name.*Kept'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_AT_name.*Arg'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_OP_reg6'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_OP_fbreg: -16'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_OP_fbreg: -8'; \
	if readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_AT_name.*Title'; then echo "dwarfloc describes Title, which it should not"; exit 1; fi; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc | grep -q 'DW_AT_stmt_list'; \
	readelf --debug-dump=loc $(BUILDDIR)/regloop | grep -q 'DW_OP_reg3 (rbx)'; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break regloop.paslang:18 if j == 500' \
	  -ex 'run > /dev/null' -ex 'print j' -ex 'print N' -ex kill $(BUILDDIR)/regloop > $(BUILDDIR)/regloop.gdb 2>&1; \
	grep -q '^.1 = 500$$' $(BUILDDIR)/regloop.gdb; \
	grep -q '^.2 = 1000$$' $(BUILDDIR)/regloop.gdb; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfnarrow | grep -q 'DW_AT_name *: Int8'; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break dwarfnarrow.paslang:23' \
	  -ex 'run > /dev/null' -ex 'print s8' -ex 'print u32' -ex 'print s16' -ex 'ptype w' -ex kill \
	  $(BUILDDIR)/dwarfnarrow > $(BUILDDIR)/dwarfnarrow.gdb 2>&1; \
	grep -q '^.1 = -1 ' $(BUILDDIR)/dwarfnarrow.gdb; \
	grep -q '^.2 = 4000000000$$' $(BUILDDIR)/dwarfnarrow.gdb; \
	grep -q '^.3 = -2$$' $(BUILDDIR)/dwarfnarrow.gdb; \
	grep -q '^type = Word$$' $(BUILDDIR)/dwarfnarrow.gdb; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break dwarfreal.paslang:16' \
	  -ex 'run > /dev/null' -ex 'print s' -ex 'print d' -ex 'ptype s' -ex kill \
	  $(BUILDDIR)/dwarfreal > $(BUILDDIR)/dwarfreal.gdb 2>&1; \
	grep -q '^.1 = 0.300000012$$' $(BUILDDIR)/dwarfreal.gdb; \
	grep -q '^.2 = 0.10000000000000001$$' $(BUILDDIR)/dwarfreal.gdb; \
	grep -q '^type = Single$$' $(BUILDDIR)/dwarfreal.gdb; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break dwarfquad.paslang:12' \
	  -ex 'run > /dev/null' -ex 'print q' -ex 'ptype q' -ex kill \
	  $(BUILDDIR)/dwarfquad > $(BUILDDIR)/dwarfquad.gdb 2>&1; \
	grep -q '^.1 = 0.333333333333333333333333333333333317$$' $(BUILDDIR)/dwarfquad.gdb; \
	grep -q '^type = _Float128$$' $(BUILDDIR)/dwarfquad.gdb; \
	: a leaf keeps its parameters in the registers they came in, and the debugger reads them there, P288; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/leafgdb testdata/leafcall.paslang; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break leafcall.paslang:66' \
	  -ex 'run > /dev/null' -ex 'print A' -ex 'print B' -ex 'print C' -ex kill \
	  $(BUILDDIR)/leafgdb > $(BUILDDIR)/leafgdb.gdb 2>&1; \
	grep -q '^.1 = 2$$' $(BUILDDIR)/leafgdb.gdb; \
	grep -q '^.2 = 3$$' $(BUILDDIR)/leafgdb.gdb; \
	grep -q '^.3 = 4$$' $(BUILDDIR)/leafgdb.gdb; \
	: a routine with no frame keeps its parameters and locals in registers, and the debugger reads them there, P296; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/flatgdb testdata/flatproc.paslang; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break flatproc.paslang:32' \
	  -ex 'run > /dev/null' -ex 'print X' -ex 'print Lo' -ex 'print Hi' -ex 'print r' -ex kill \
	  $(BUILDDIR)/flatgdb > $(BUILDDIR)/flatgdb.gdb 2>&1; \
	grep -q '^.1 = 5$$' $(BUILDDIR)/flatgdb.gdb; \
	grep -q '^.2 = 1$$' $(BUILDDIR)/flatgdb.gdb; \
	grep -q '^.3 = 9$$' $(BUILDDIR)/flatgdb.gdb; \
	grep -q '^.4 = 5$$' $(BUILDDIR)/flatgdb.gdb; \
	: a nested routine with no frame keeps its own variables in registers, and the debugger reads them there, P334; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/nestflatgdb testdata/nestflat.paslang; \
	gdb -batch -nx -ex 'set debuginfod enabled off' -ex 'break nestflat.paslang:50' \
	  -ex 'run > /dev/null' -ex 'print A' -ex 'print B' -ex 'print m' -ex kill \
	  $(BUILDDIR)/nestflatgdb > $(BUILDDIR)/nestflatgdb.gdb 2>&1; \
	grep -q '^.1 = 4$$' $(BUILDDIR)/nestflatgdb.gdb; \
	grep -q '^.2 = 5$$' $(BUILDDIR)/nestflatgdb.gdb; \
	grep -q '^.3 = 4$$' $(BUILDDIR)/nestflatgdb.gdb; \
	echo ok dwarf; \
	grep -q 'cmpq 16(%r14)' $(BUILDDIR)/opt.s; \
	grep -A30 '^pas_main:' $(BUILDDIR)/opt.s | grep -q 'call rt_morestack'; \
	if grep -qF '$$99' $(BUILDDIR)/opt.s; then echo "opt.s kept the dead WriteLn(99)"; exit 1; fi; \
	echo ok opt-prologue; \
	echo "==== sleep ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sleep testdata/sleep.paslang; \
	$(BUILDDIR)/sleep > $(BUILDDIR)/sleep.got; \
	diff -u testdata/sleep.out $(BUILDDIR)/sleep.got; \
	echo ok sleep; \
	echo "==== readln ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/readln testdata/readln.paslang; \
	printf 'hello\n' | $(BUILDDIR)/readln > $(BUILDDIR)/readln.got; \
	diff -u testdata/readln.out $(BUILDDIR)/readln.got; \
	echo ok readln; \
	echo "==== busy ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/busy testdata/busy.paslang; \
	$(BUILDDIR)/busy > $(BUILDDIR)/busy.got; \
	diff -u testdata/busy.out $(BUILDDIR)/busy.got; \
	echo ok busy; \
	echo "==== blockrd ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/blockrd testdata/blockrd.paslang; \
	: blockrd, the line comes once main has written 1 or after 20 s, so R waits in ReadLn while main runs whatever the load, where a line 0.2 s late came after main under the chain once; \
	rm -f $(BUILDDIR)/blockrd.got; \
	{ timeout 20 sh -c 'until grep -qx 1 $(BUILDDIR)/blockrd.got 2>/dev/null; do sleep 0.02; done'; printf 'x\n'; } | $(BUILDDIR)/blockrd > $(BUILDDIR)/blockrd.got; \
	diff -u testdata/blockrd.out $(BUILDDIR)/blockrd.got; \
	rm -f $(BUILDDIR)/blockrd.got; \
	{ timeout 20 sh -c 'until grep -qx 1 $(BUILDDIR)/blockrd.got 2>/dev/null; do sleep 0.02; done'; printf 'x\n'; } | python3 scripts/nonblocking.py $(BUILDDIR)/blockrd > $(BUILDDIR)/blockrd.got; \
	diff -u testdata/blockrd.out $(BUILDDIR)/blockrd.got; \
	echo ok blockrd; \
	echo "==== lines ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/lines testdata/lines.paslang; \
	$(BUILDDIR)/lines > $(BUILDDIR)/lines.got; \
	test $$(wc -l < $(BUILDDIR)/lines.got) -eq 40; \
	test $$(grep -c '^xxxxxxxxxx$$' $(BUILDDIR)/lines.got) -eq 40; \
	echo ok lines; \
	echo "==== pasrut ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/pasrut testdata/pasrut.paslang; \
	$(BUILDDIR)/pasrut > $(BUILDDIR)/pasrut.got; \
	diff -u testdata/pasrut.out $(BUILDDIR)/pasrut.got; \
	echo ok pasrut; \
	echo "==== wrout ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/wrout testdata/wrout.paslang; \
	$(BUILDDIR)/wrout > $(BUILDDIR)/wrout.got; \
	test $$(wc -l < $(BUILDDIR)/wrout.got) -eq 5; \
	test $$(grep -c '^aaaa$$' $(BUILDDIR)/wrout.got) -eq 1; \
	test $$(grep -c '^bbbb$$' $(BUILDDIR)/wrout.got) -eq 1; \
	test $$(grep -c '^cccc$$' $(BUILDDIR)/wrout.got) -eq 1; \
	test $$(grep -c '^dddd$$' $(BUILDDIR)/wrout.got) -eq 1; \
	tail -n 1 $(BUILDDIR)/wrout.got | grep -q '^done$$'; \
	echo ok wrout; \
	echo "==== store short file ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/storeshort testdata/storeshort.paslang; \
	rm -f $(BUILDDIR)/storeshort.txt $(BUILDDIR)/storeshort.txt.wal; \
	printf 'forty bytes of a text file, not a store\n' > $(BUILDDIR)/storeshort.txt; \
	cp $(BUILDDIR)/storeshort.txt $(BUILDDIR)/storeshort.orig; \
	set +e; $(BUILDDIR)/storeshort $(BUILDDIR)/storeshort.txt > $(BUILDDIR)/storeshort.got 2> $(BUILDDIR)/storeshort.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	grep -q 'paslang: store magic' $(BUILDDIR)/storeshort.err; \
	cmp $(BUILDDIR)/storeshort.orig $(BUILDDIR)/storeshort.txt; \
	if [ -e $(BUILDDIR)/storeshort.txt.wal ]; then echo "storeshort made a log beside a file it refused"; exit 1; fi; \
	rm -f $(BUILDDIR)/storeshort.new $(BUILDDIR)/storeshort.new.wal; \
	$(BUILDDIR)/storeshort $(BUILDDIR)/storeshort.new | grep -q '^opened '; \
	echo ok storeshort; \
	echo "==== debug ===="; \
	$(OUTDIR)/paslangc -debug -Fu $(BUILDDIR) -o $(BUILDDIR)/debug1 testdata/debug1.paslang; \
	PASLANG_DEBUG=@paslang-debug1-$$$$ timeout 60 $(BUILDDIR)/debug1 @paslang-debug1-$$$$ > $(BUILDDIR)/debug1.got; \
	diff -u testdata/debug1.out $(BUILDDIR)/debug1.got; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/debug1-plain testdata/debug1.paslang; \
	if nm $(BUILDDIR)/debug1-plain | grep -q pasdebug; then echo "a program compiled without -debug carries the debugger"; exit 1; fi; \
	if ! nm $(BUILDDIR)/debug1 | grep -q p_f[.]8_pasdebug12_pasdebugline; then echo "the -debug program has no debugger"; exit 1; fi; \
	echo ok debug; \
	echo "==== debug console ===="; \
	$(OUTDIR)/paslangc -debug -Fu $(BUILDDIR) -o $(BUILDDIR)/debug2 testdata/debug2.paslang; \
	python3 -IB scripts/check_debug_attach.py $(BUILDDIR)/debug2 --debug-attach; \
	DEBUG2_ENV=yes timeout 60 $(BUILDDIR)/debug2 --debug-mode one two < testdata/debug2.in > $(BUILDDIR)/debug2.got 2>&1; \
	diff -u testdata/debug2.out $(BUILDDIR)/debug2.got; \
	DEBUG2_ENV=yes timeout 60 $(BUILDDIR)/debug2 --debug-mode < testdata/debug2run.in > $(BUILDDIR)/debug2run.got 2>&1; \
	diff -u testdata/debug2run.out $(BUILDDIR)/debug2run.got; \
	for t in debug2attach debug2attrun; do \
	  s=@paslang-$$t-$$$$; \
	  DEBUG2_ENV=yes timeout 60 $(BUILDDIR)/debug2 --debug-listen $$s x y > $(BUILDDIR)/$$t.prog 2>&1 & p=$$!; \
	  timeout 60 $(BUILDDIR)/debug2 --debug-attach $$s < testdata/$$t.in > $(BUILDDIR)/$$t.got 2>&1; \
	  wait $$p; \
	  echo '--- the program' >> $(BUILDDIR)/$$t.got; \
	  cat $(BUILDDIR)/$$t.prog >> $(BUILDDIR)/$$t.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.got; \
	done; \
	: a json in the console, its text, from --debug-mode and attached P204; \
	$(OUTDIR)/paslangc -debug -Fu $(BUILDDIR) -o $(BUILDDIR)/jsondbg testdata/jsondbg.paslang; \
	timeout 60 $(BUILDDIR)/jsondbg --debug-mode < testdata/jsondbg.in > $(BUILDDIR)/jsondbg.got 2>&1; \
	diff -u testdata/jsondbg.out $(BUILDDIR)/jsondbg.got; \
	s=@paslang-jsondbg-$$$$; \
	timeout 60 $(BUILDDIR)/jsondbg --debug-listen $$s > $(BUILDDIR)/jsondbgattach.prog 2>&1 & p=$$!; \
	timeout 60 $(BUILDDIR)/jsondbg --debug-attach $$s < testdata/jsondbg.in > $(BUILDDIR)/jsondbgattach.got 2>&1; \
	wait $$p; \
	echo '--- the program' >> $(BUILDDIR)/jsondbgattach.got; \
	cat $(BUILDDIR)/jsondbgattach.prog >> $(BUILDDIR)/jsondbgattach.got; \
	diff -u testdata/jsondbgattach.out $(BUILDDIR)/jsondbgattach.got; \
	echo ok debug-console; \
	echo "==== tcppark ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/tcppark testdata/tcppark.paslang; \
	timeout 15 $(BUILDDIR)/tcppark > $(BUILDDIR)/tcppark.got; \
	diff -u testdata/tcppark.out $(BUILDDIR)/tcppark.got; \
	echo ok tcppark; \
	echo "==== udppark ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/udppark testdata/udppark.paslang; \
	timeout 15 $(BUILDDIR)/udppark > $(BUILDDIR)/udppark.got; \
	diff -u testdata/udppark.out $(BUILDDIR)/udppark.got; \
	echo ok udppark; \
	echo "==== ip6park ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ip6park testdata/ip6park.paslang; \
	timeout 15 $(BUILDDIR)/ip6park > $(BUILDDIR)/ip6park.got; \
	diff -u testdata/ip6park.out $(BUILDDIR)/ip6park.got; \
	echo ok ip6park; \
	echo "==== deadln ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/deadln testdata/deadln.paslang; \
	timeout 15 $(BUILDDIR)/deadln > $(BUILDDIR)/deadln.got; \
	diff -u testdata/deadln.out $(BUILDDIR)/deadln.got; \
	echo ok deadln; \
	echo "==== edgeacc ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/edgeacc testdata/edgeacc.paslang; \
	timeout 15 $(BUILDDIR)/edgeacc > $(BUILDDIR)/edgeacc.got; \
	diff -u testdata/edgeacc.out $(BUILDDIR)/edgeacc.got; \
	echo ok edgeacc; \
	echo "==== reals ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/reals testdata/reals.paslang; \
	$(BUILDDIR)/reals > $(BUILDDIR)/reals.got; \
	diff -u testdata/reals.out $(BUILDDIR)/reals.got; \
	echo ok reals; \
	echo "==== fastmath ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/fastmath testdata/fastmath.paslang; \
	$(BUILDDIR)/fastmath > $(BUILDDIR)/fastmath.got; \
	diff -u testdata/fastmath.out $(BUILDDIR)/fastmath.got; \
	echo ok fastmath; \
	echo "==== unknown type ===="; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/typebad testdata/typebad/unknown.paslang >$(BUILDDIR)/typebad.err 2>&1; then \
	  echo 'an unknown type should fail'; exit 1; \
	fi; \
	grep -q 'unknown type Wrod at 4:6' $(BUILDDIR)/typebad.err; \
	echo ok typebad; \
	echo "==== exception rejects (P122) ===="; \
	for n in raiseint raiseat onint onunknown onscope; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/excbad_$$n testdata/excbad/$$n.paslang >$(BUILDDIR)/excbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'raise takes an object of a class, not Integer at 5:9' $(BUILDDIR)/excbad_raiseint.err; \
	grep -q 'raise ... at takes a pointer, not Integer at 5:27' $(BUILDDIR)/excbad_raiseat.err; \
	grep -q 'on takes a class, not Integer at 8:11' $(BUILDDIR)/excbad_onint.err; \
	grep -q 'unknown type ENowhere at 8:11' $(BUILDDIR)/excbad_onunknown.err; \
	grep -q 'unknown identifier Err at 12:11' $(BUILDDIR)/excbad_onscope.err; \
	echo ok excbad; \
	echo "==== class method and class reference rejects (P123) ===="; \
	for n in cmfield cmobjmeth staticvirt refdesc classofint cctorargs cmnoprefix objbyclass cpropnotstatic; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/classbad_$$n testdata/classbad/$$n.paslang >$(BUILDDIR)/classbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'N is a field of an object, and a class method has none at 10:13' $(BUILDDIR)/classbad_cmfield.err; \
	grep -q 'Show is an object.s method, and a class method has no object at 13:3' $(BUILDDIR)/classbad_cmobjmeth.err; \
	grep -q 'a static class method is not virtual at 5:21' $(BUILDDIR)/classbad_staticvirt.err; \
	grep -q 'class of TA does not go into TBClass: TA does not descend from TB' $(BUILDDIR)/classbad_refdesc.err; \
	grep -q 'class of takes a class, not Integer at 4:17' $(BUILDDIR)/classbad_classofint.err; \
	grep -q 'a class constructor takes no parameters at 5:23' $(BUILDDIR)/classbad_cctorargs.err; \
	grep -q 'Get is declared as a class method: class goes before its body at 7:13' $(BUILDDIR)/classbad_cmnoprefix.err; \
	grep -q 'Show is an object.s method: it is called on an object, not on TA at 11:6' $(BUILDDIR)/classbad_objbyclass.err; \
	grep -q 'Get, the accessor of class property P, is a static class method or a class variable at 13:14' $(BUILDDIR)/classbad_cpropnotstatic.err; \
	echo ok classbad; \
	echo "==== array of const rejects (P124) ===="; \
	for n in keep addr closure paslist varparam vartype recval range; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/aconstbad_$$n testdata/aconstbad/$$n.paslang >$(BUILDDIR)/aconstbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'an array of const is read, indexed, measured, walked or passed on to another, not kept in array of TVarRec at 7:12' $(BUILDDIR)/aconstbad_keep.err; \
	grep -q 'an array of const lives for the call: its address is not taken at 7:9' $(BUILDDIR)/aconstbad_addr.err; \
	grep -q 'A, an array of const, lives for the call: a closure in P may not keep it' $(BUILDDIR)/aconstbad_closure.err; \
	grep -q 'pas passes values, and an array of const lives for the call it is given to at 7:9' $(BUILDDIR)/aconstbad_paslist.err; \
	grep -q 'an array of const is given to a routine, not a var or out parameter at 3:20' $(BUILDDIR)/aconstbad_varparam.err; \
	grep -q 'array of const is the type of a parameter at 4:15' $(BUILDDIR)/aconstbad_vartype.err; \
	grep -q 'an array of const takes ordinals, reals, strings, pointers, objects, classes, interfaces and json, not TR at 13:6' $(BUILDDIR)/aconstbad_recval.err; \
	grep -q 'an array of const takes values, not a range at 7:6' $(BUILDDIR)/aconstbad_range.err; \
	echo ok aconstbad; \
	echo "==== default parameter rejects (P125) ===="; \
	for n in mvar mlast mimpl nilint mcount mfew; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/defbad_$$n testdata/defbad/$$n.paslang >$(BUILDDIR)/defbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'default on var parameter at 5:30' $(BUILDDIR)/defbad_mvar.err; \
	grep -q 'default parameters must be last at 5:31' $(BUILDDIR)/defbad_mlast.err; \
	grep -q 'the default of X is the declaration.s at 7:14' $(BUILDDIR)/defbad_mimpl.err; \
	grep -q 'nil is the default of a pointer, an object, a class, a routine, an interface or a slice, not of Integer at 3:24' $(BUILDDIR)/defbad_nilint.err; \
	grep -q 'wrong number of arguments for P at 14:5' $(BUILDDIR)/defbad_mcount.err; \
	grep -q 'wrong number of arguments for P at 16:5' $(BUILDDIR)/defbad_mfew.err; \
	echo ok defbad; \
	echo "==== set rejects (P126) ===="; \
	for n in range ofint strelem kinds outside forvar writeset divide inclconst charint inkind; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/setbad_$$n testdata/setbad/$$n.paslang >$(BUILDDIR)/setbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'a set holds elements 0 to 255, not 0..300 at 3:17' $(BUILDDIR)/setbad_range.err; \
	grep -q 'a set is of Char, Byte, Boolean, an enumeration or a subrange, not Integer at 3:18' $(BUILDDIR)/setbad_ofint.err; \
	grep -q 'a set holds ordinals, not string at 5:14' $(BUILDDIR)/setbad_strelem.err; \
	grep -q 'TBytes and TChars are sets of other elements at 10:8' $(BUILDDIR)/setbad_kinds.err; \
	grep -q 'set element out of 0..7 at 7:12' $(BUILDDIR)/setbad_outside.err; \
	grep -q 'for x in TBytes: x is a Char, not an element of it at 9:12' $(BUILDDIR)/setbad_forvar.err; \
	grep -q 'Write does not print a set: x in s tests an element at 6:11' $(BUILDDIR)/setbad_writeset.err; \
	grep -q '/ does not take a set: +, -, \*, =, <>, <= and >= do at 6:8' $(BUILDDIR)/setbad_divide.err; \
	grep -q 'S is a const parameter: the routine may not change it' $(BUILDDIR)/setbad_inclconst.err; \
	grep -q 'a list in brackets holds elements of one kind, not an integer and a Char at 5:12' $(BUILDDIR)/setbad_charint.err; \
	grep -q 'Integer is no element of set of Char at 7:6' $(BUILDDIR)/setbad_inkind.err; \
	echo ok setbad; \
	echo "==== subrange rejects (P135) ===="; \
	for n in mixed reversed twoenums notfit otherenum intenum charin; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/subbad_$$n testdata/subbad/$$n.paslang >$(BUILDDIR)/subbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'a subrange.s bounds are of one type, not Char and Integer at 3:10' $(BUILDDIR)/subbad_mixed.err; \
	grep -q 'bad subrange: 57 is above 48 at 3:11' $(BUILDDIR)/subbad_reversed.err; \
	grep -q 'a subrange.s bounds are of one type, not TColor and TDay at 5:10' $(BUILDDIR)/subbad_twoenums.err; \
	grep -q 'constant #120 does not fit TDigit at 7:8' $(BUILDDIR)/subbad_notfit.err; \
	grep -q 'a list in brackets holds elements of one kind, not TDay and TColor at 9:15' $(BUILDDIR)/subbad_otherenum.err; \
	grep -q 'Integer is no element of a set of TDay at 7:10' $(BUILDDIR)/subbad_intenum.err; \
	grep -q 'Char is no element of set of TDay at 10:6' $(BUILDDIR)/subbad_charin.err; \
	echo ok subbad; \
	echo "==== array index rejects (P161) ===="; \
	for n in idxreal idxbig idxwide idxrev; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/arrbad_$$n testdata/arrbad/$$n.paslang >$(BUILDDIR)/arrbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'an array.s index is an ordinal type or a range, not Real at 5:12' $(BUILDDIR)/arrbad_idxreal.err; \
	grep -q 'an array from -9223372036854775808 to 9223372036854775807 of Byte does not fit in 2147483647 bytes at 5:12' $(BUILDDIR)/arrbad_idxbig.err; \
	grep -q 'an array from 0 to 300000000 of Integer does not fit in 2147483647 bytes at 6:12' $(BUILDDIR)/arrbad_idxwide.err; \
	grep -q 'bad subrange: 3 is above 1 at 6:12' $(BUILDDIR)/arrbad_idxrev.err; \
	echo ok arrbad; \
	echo "==== helper rejects (P127) ===="; \
	for n in typerec recint field virt clsstat lastone strict typecall nodecl clsctor valmeth otherkind nomember; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/helpbad_$$n testdata/helpbad/$$n.paslang >$(BUILDDIR)/helpbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'a type helper is for a simple type: record helper for a record, class helper for a class, not TPoint at 7:5' $(BUILDDIR)/helpbad_typerec.err; \
	grep -q 'a record helper is for a record, not Integer at 4:5' $(BUILDDIR)/helpbad_recint.err; \
	grep -q 'a helper has methods and properties, no fields at 4:5' $(BUILDDIR)/helpbad_field.err; \
	grep -q 'a helper.s method is not virtual: a helper has no method table at 4:30' $(BUILDDIR)/helpbad_virt.err; \
	grep -q 'a helper.s class method is static: class function F: T; static; at 4:20' $(BUILDDIR)/helpbad_clsstat.err; \
	grep -q 'Twice is no member of Integer: the helper in scope, TB, has none at 24:13' $(BUILDDIR)/helpbad_lastone.err; \
	grep -q 'Hidden is strict private to TH at 24:13' $(BUILDDIR)/helpbad_strict.err; \
	grep -q 'TH.Twice is a method of a value, not of the type at 13:19' $(BUILDDIR)/helpbad_typecall.err; \
	grep -q 'TH declares no method Thrice of these parameters at 12:13' $(BUILDDIR)/helpbad_nodecl.err; \
	grep -q 'a helper has no class constructor at 7:11' $(BUILDDIR)/helpbad_clsctor.err; \
	grep -q 'TH.Twice is a method of a value, not of the type at 14:16' $(BUILDDIR)/helpbad_valmeth.err; \
	grep -q 'a helper descends from a helper of its kind at 9:22' $(BUILDDIR)/helpbad_otherkind.err; \
	grep -q 'Integer has no members: Twice needs a record, an object or a helper for Integer at 6:13' $(BUILDDIR)/helpbad_nomember.err; \
	echo ok helpbad; \
	echo "==== every error says where it is and what it met (P383) ===="; \
	for n in fieldkw fieldsym methname paramname ordargs sqrtargs enummember emptyenum unitname unitkw progname forvar readlnvar propname propword inheritedout vardefault ifacevar opsymbol genname breakout; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/placebad_$$n testdata/placebad/$$n.paslang >$(BUILDDIR)/placebad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'tree is a reserved word, not a field.s name at 5:5 \[tree\]' $(BUILDDIR)/placebad_fieldkw.err; \
	grep -q 'a field.s name expected at 5:5 \[5\]' $(BUILDDIR)/placebad_fieldsym.err; \
	grep -q 'a method.s name expected at 4:15 \[1\]' $(BUILDDIR)/placebad_methname.err; \
	grep -q 'a parameter.s name expected at 2:13 \[1\]' $(BUILDDIR)/placebad_paramname.err; \
	grep -q 'Ord takes 1 argument at 6:5' $(BUILDDIR)/placebad_ordargs.err; \
	grep -q 'Sqrt takes 1 argument at 5:8' $(BUILDDIR)/placebad_sqrtargs.err; \
	grep -q 'an enumeration.s member expected at 3:14 \[1\]' $(BUILDDIR)/placebad_enummember.err; \
	grep -q 'an enumeration.s member expected at 3:9 \[)\]' $(BUILDDIR)/placebad_emptyenum.err; \
	grep -q 'a unit.s name expected at 2:6 \[1\]' $(BUILDDIR)/placebad_unitname.err; \
	grep -q 'tree is a reserved word, not a unit.s name at 2:6 \[tree\]' $(BUILDDIR)/placebad_unitkw.err; \
	grep -q 'the program.s name expected at 1:9 \[1\]' $(BUILDDIR)/placebad_progname.err; \
	grep -q 'the for.s variable expected at 5:7 \[1\]' $(BUILDDIR)/placebad_forvar.err; \
	grep -q 'ReadLn needs a variable, not a value at 3:10' $(BUILDDIR)/placebad_readlnvar.err; \
	grep -q 'a property.s name expected at 5:14 \[1\]' $(BUILDDIR)/placebad_propname.err; \
	grep -q 'read, write or json expected in a property, or its semicolon at 5:25 \[reed\]' $(BUILDDIR)/placebad_propword.err; \
	grep -q 'inherited is for a method of a class: it calls the parent.s at 4:3' $(BUILDDIR)/placebad_inheritedout.err; \
	grep -q 'a var parameter takes no default value at 2:28' $(BUILDDIR)/placebad_vardefault.err; \
	grep -q 'procedure or function expected in an interface at 4:5 \[var\]' $(BUILDDIR)/placebad_ifacevar.err; \
	grep -q 'an operator.s symbol expected at 6:10 \[@\]' $(BUILDDIR)/placebad_opsymbol.err; \
	grep -q 'a generic type.s name expected at 3:11 \[1\]' $(BUILDDIR)/placebad_genname.err; \
	grep -q 'break not in loop at line 7' $(BUILDDIR)/placebad_breakout.err; \
	: the emitter on arm64 refuses with the line it emits too, P383; \
	if $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/placebad_breakouta testdata/placebad/breakout.paslang >$(BUILDDIR)/placebad_breakouta.err 2>&1; then \
	  echo "breakout should fail on arm64"; exit 1; \
	fi; \
	grep -q 'break not in loop at line 7' $(BUILDDIR)/placebad_breakouta.err; \
	python3 -I scripts/check_dieplace.py src/compiler/pasparse.paslang src/compiler/pasemit.paslang; \
	echo ok placebad; \
	echo "==== comments that end early, characters by hex codes, names in another case (P647) ===="; \
	for n in nestline nestlines nestdecl nestassign farerror strayclose hexbig; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/cmtbad_$$n testdata/cmtbad/$$n.paslang >$(BUILDDIR)/cmtbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'a } with no comment open at 3:30; the { comment opened at 3:15 ended at its first } (3:23): comments do not nest, so the { at 3:21 inside it opened nothing and what follows that } is read as code' $(BUILDDIR)/cmtbad_nestline.err; \
	grep -q 'unknown identifier more at 5:5; the { comment opened at 3:3 ended at its first } (4:13)' $(BUILDDIR)/cmtbad_nestlines.err; \
	grep -q 'a } with no comment open at 3:37; the { comment opened at 3:15 ended at its first } (3:30)' $(BUILDDIR)/cmtbad_nestdecl.err; \
	grep -q 'statement at 5:17; the { comment opened at 5:3 ended at its first } (5:15)' $(BUILDDIR)/cmtbad_nestassign.err; \
	grep -q 'unknown identifier nosuchname at 12:8 in' $(BUILDDIR)/cmtbad_farerror.err; \
	if grep -q 'comments do not nest' $(BUILDDIR)/cmtbad_farerror.err $(BUILDDIR)/cmtbad_strayclose.err; then echo 'a comment hint where no comment ended early'; exit 1; fi; \
	grep -q 'a } with no comment open at 4:3 in' $(BUILDDIR)/cmtbad_strayclose.err; \
	grep -q 'char code at 3:13' $(BUILDDIR)/cmtbad_hexbig.err; \
	for n in globals params fields samecase; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/casedup_$$n testdata/casedup/$$n.paslang >$(BUILDDIR)/casedup_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'duplicate identifier total (written Total before: the case of letters does not tell names apart) (a variable of the name) at 5:11' $(BUILDDIR)/casedup_globals.err; \
	grep -q 'duplicate identifier count (written Count before: the case of letters does not tell names apart) (it is a parameter) at 5:3' $(BUILDDIR)/casedup_params.err; \
	grep -q 'duplicate identifier width (written Width before: the case of letters does not tell names apart) (it is a field of TBox) at 10:21' $(BUILDDIR)/casedup_fields.err; \
	grep -q 'duplicate identifier Total (a variable of the name) at 5:11 in' $(BUILDDIR)/casedup_samecase.err; \
	$(OUTDIR)/paslangc --lex testdata/hexchar.paslang | grep -q '\[#\$$e2\]'; \
	for a in amd64 arm64; do \
	  p=$(BUILDDIR)/caseshadow-$$a; \
	  if $(OUTDIR)/paslangc -target $$a -cpu base -o $$p-brace testdata/cmtbad/earlylast.paslang >$$p-brace.err 2>&1; then exit 1; fi; \
	  grep -q -x -F 'paslangc: a } with no comment open at 2:26. The preceding brace comment ended at 2:15 in testdata/cmtbad/earlylast.paslang' $$p-brace.err; \
	  $(OUTDIR)/paslangc -target $$a -cpu base -o $$p-quiet testdata/casedup/shadow.paslang 2>$$p-quiet.err; \
	  test ! -s $$p-quiet.err; \
	  $(OUTDIR)/paslangc -target $$a -cpu base -warn-case-shadow -o $$p-warn testdata/casedup/shadow.paslang 2>$$p-warn.err; \
	  diff -u testdata/casedup/shadow.err $$p-warn.err; \
	  cmp $$p-quiet.s $$p-warn.s; \
	  runner=; if [ "$$a" = arm64 ]; then runner=$(QEMU_A64); fi; \
	  timeout 30 $$runner $$p-warn >$$p.got; \
	  diff -u testdata/casedup/shadow.out $$p.got; \
	done; \
	echo ok cmtbad; \
	: a static array goes into a const or value array of T parameter as its whole slice, and a var one refuses it with the reason, P633; \
	for n in varstatic assignstatic; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/openbad_$$n testdata/openbad/$$n.paslang >$(BUILDDIR)/openbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'array\[0..2\] of Integer does not go into array of Integer: its slice a\[0..2\] does at 8:8' $(BUILDDIR)/openbad_assignstatic.err; \
	grep -q 'array\[0..2\] of Integer does not go into a var array of Integer parameter: SetLength through it would have to change a static array; a const or value parameter takes the array, and a slice variable, s := a\[0..2\], goes to a var one at 12:8' $(BUILDDIR)/openbad_varstatic.err; \
	for o in 0 40; do \
	  $(OUTDIR)/paslangc -inline $$o -o $(BUILDDIR)/openarr_$$o testdata/openarr.paslang; \
	  $(BUILDDIR)/openarr_$$o | diff -u testdata/openarr.out -; \
	done; \
	echo ok openarr; \
	echo "==== record operator rejects (P171) ===="; \
	for n in nobody badname notbool norec twice bodytypes cast explicitonly; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/recopbad_$$n testdata/recopbad/$$n.paslang >$(BUILDDIR)/recopbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q "missing body of TR.s operator + on TR and TR at 5:20" $(BUILDDIR)/recopbad_nobody.err; \
	grep -q "a record.s class operator is a symbol of Free Pascal.s or a name of Delphi.s (Free Pascal.s reference, table 9.1), not Power at 5:20" $(BUILDDIR)/recopbad_badname.err; \
	grep -q "class operator = gives a Boolean at 5:20" $(BUILDDIR)/recopbad_notbool.err; \
	grep -q "TR.s class operator + takes a TR at 5:20" $(BUILDDIR)/recopbad_norec.err; \
	grep -q "operator + on TR and TR declared twice at 6:20" $(BUILDDIR)/recopbad_twice.err; \
	grep -q "the body of TR.s operator + on TR and TR is of other types than its head at 7:19" $(BUILDDIR)/recopbad_bodytypes.err; \
	grep -q "Integer does not go into TR: a class operator Explicit or Implicit makes one, x as T sees its bytes at 9:11" $(BUILDDIR)/recopbad_cast.err; \
	grep -q "Integer does not go into TR; x as T sees its bytes at 15:8" $(BUILDDIR)/recopbad_explicitonly.err; \
	echo ok recopbad; \
	echo "==== operator rejects (P381) ===="; \
	for n in notargs incother convsame incstep recinc; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/opunbad_$$n testdata/opunbad/$$n.paslang >$(BUILDDIR)/opunbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q "operator not takes 1 argument at 8:10" $(BUILDDIR)/opunbad_notargs.err; \
	grep -q "operator inc gives a TV at 8:10" $(BUILDDIR)/opunbad_incother.err; \
	grep -q "operator := takes and gives a TV; a conversion goes from one type to another at 8:10" $(BUILDDIR)/opunbad_convsame.err; \
	grep -q "the operator inc of TV takes no step at 17:8" $(BUILDDIR)/opunbad_incstep.err; \
	grep -q "class operator Inc gives a TV at 6:20" $(BUILDDIR)/opunbad_recinc.err; \
	echo ok opunbad; \
	echo "==== json constants the compiler refuses (P209) ===="; \
	for n in place lines joined twice utf8 notext quote control; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/jsonconstbad_$$n testdata/jsonconstbad/$$n.paslang >$(BUILDDIR)/jsonconstbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'json constant: invalid character .}. at start of value within "/a" at 3:19' $(BUILDDIR)/jsonconstbad_place.err; \
	grep -q 'json constant: invalid character .]. at start of value within "/2" at 6:3' $(BUILDDIR)/jsonconstbad_lines.err; \
	grep -q 'json constant: invalid character .{. after top-level value at byte 7 of the text that starts at 3:13' $(BUILDDIR)/jsonconstbad_joined.err; \
	grep -q 'json constant: duplicate object member name "a" within "/y" at 3:32' $(BUILDDIR)/jsonconstbad_twice.err; \
	grep -q 'json constant: invalid UTF-8 within "/0" at 3:20' $(BUILDDIR)/jsonconstbad_utf8.err; \
	grep -q 'a json constant takes the text of its value, a string, or nil at 3:3' $(BUILDDIR)/jsonconstbad_notext.err; \
	grep -q 'json constant: invalid character .... at start of value within "/0" at 3:15' $(BUILDDIR)/jsonconstbad_quote.err; \
	grep -q 'json constant: invalid character ..t. in string (expecting non-control character) within "/a" at 5:29' $(BUILDDIR)/jsonconstbad_control.err; \
	echo ok jsonconstbad; \
	echo "==== record member rejects (P165) ===="; \
	for n in strictf strictm virt prot dtor clsctor nostat fieldafter typecall ctorres selfrec nodecl plainrec; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/recbad_$$n testdata/recbad/$$n.paslang >$(BUILDDIR)/recbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'FN is strict private to TR at 17:5' $(BUILDDIR)/recbad_strictf.err; \
	grep -q 'Hidden is strict private to TR at 17:5' $(BUILDDIR)/recbad_strictm.err; \
	grep -q 'a record.s method is not virtual: a record has no method table at 6:21' $(BUILDDIR)/recbad_virt.err; \
	grep -q 'a record has no descendants: private, strict private or public at 6:3' $(BUILDDIR)/recbad_prot.err; \
	grep -q 'a record has no destructor at 6:5' $(BUILDDIR)/recbad_dtor.err; \
	grep -qF 'missing body of TR.Init at 6:23' $(BUILDDIR)/recbad_clsctor.err; \
	grep -q 'a record.s class method is static: class function F: T; static; at 6:20' $(BUILDDIR)/recbad_nostat.err; \
	grep -q 'a record.s fields come before its methods and properties, or after private or public at 7:5' $(BUILDDIR)/recbad_fieldafter.err; \
	grep -q 'TR.Twice is a method of a value, not of the type at 13:14' $(BUILDDIR)/recbad_typecall.err; \
	grep -q 'unknown identifier Result at 10:3' $(BUILDDIR)/recbad_ctorres.err; \
	grep -q 'a record holds no field of its own type: TR at 6:12' $(BUILDDIR)/recbad_selfrec.err; \
	grep -q 'TR declares no method Thrice of these parameters at 12:13' $(BUILDDIR)/recbad_nodecl.err; \
	grep -q 'TR is a record with no methods at 6:13' $(BUILDDIR)/recbad_plainrec.err; \
	echo ok recbad; \
	echo "==== value kind rejects (P338) ===="; \
	for target in amd64 arm64; do \
	  for n in intproc intmeth intiface callmeth argproc resproc; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/valkindbad_$$n-$$target testdata/valkindbad/$$n.paslang >$(BUILDDIR)/valkindbad_$$n-$$target.err 2>&1; then \
	      echo "$$n should fail"; exit 1; \
	    fi; \
	  done; \
	  grep -qF 'Integer does not go into routine at 11:8' $(BUILDDIR)/valkindbad_intproc-$$target.err; \
	  grep -qF 'Integer does not go into method at 11:8' $(BUILDDIR)/valkindbad_intmeth-$$target.err; \
	  grep -qF 'Integer does not go into IVal at 13:8' $(BUILDDIR)/valkindbad_intiface-$$target.err; \
	  grep -qF 'this calls the method; @ before it gives the method value at 23:8' $(BUILDDIR)/valkindbad_callmeth-$$target.err; \
	  grep -qF 'string does not go into routine at 12:7' $(BUILDDIR)/valkindbad_argproc-$$target.err; \
	  grep -qF 'Integer does not go into routine at 9:13' $(BUILDDIR)/valkindbad_resproc-$$target.err; \
	done; \
	echo ok valkindbad; \
	echo "==== line end rejects (P339) ===="; \
	for target in amd64 arm64; do \
	  for n in bignum strend wordend readvar forvar methname; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/linebad_$$n-$$target testdata/linebad/$$n.paslang >$(BUILDDIR)/linebad_$$n-$$target.err 2>&1; then \
	      echo "$$n should fail"; exit 1; \
	    fi; \
	  done; \
	  grep -qF 'constant 99999999999999999999 does not fit Integer at 10:8' $(BUILDDIR)/linebad_bignum-$$target.err; \
	  grep -qF 'syntax error at 9:5 [abc]' $(BUILDDIR)/linebad_strend-$$target.err; \
	  grep -qF 'syntax error at 9:5 [abc]' $(BUILDDIR)/linebad_wordend-$$target.err; \
	  grep -qF 'unknown identifier Nope at 8:10' $(BUILDDIR)/linebad_readvar-$$target.err; \
	  grep -qF 'unknown identifier Nope at 8:7' $(BUILDDIR)/linebad_forvar-$$target.err; \
	  grep -qF 'unknown identifier Nope at 14:8' $(BUILDDIR)/linebad_methname-$$target.err; \
	done; \
	echo ok linebad
	@set -e; \
	echo "==== var argument rejects (P325) ===="; \
	for target in amd64 arm64; do \
	  for n in constarg exprarg fewargs manyargs; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/varbad_$$n-$$target testdata/varbad/$$n.paslang >$(BUILDDIR)/varbad_$$n-$$target.err 2>&1; then \
	      echo "$$n should fail"; exit 1; \
	    fi; \
	  done; \
	  grep -qF 'a var or out parameter needs a variable, not a value at 10:8' $(BUILDDIR)/varbad_constarg-$$target.err; \
	  grep -qF 'a var or out parameter needs a variable, not a value at 20:5' $(BUILDDIR)/varbad_exprarg-$$target.err; \
	  grep -qF 'wrong number of arguments for the routine value at 18:11' $(BUILDDIR)/varbad_fewargs-$$target.err; \
	  grep -qF 'wrong number of arguments for the routine value at 18:11' $(BUILDDIR)/varbad_manyargs-$$target.err; \
	done; \
	echo ok varbad; \
	echo "==== with rejects (P166, P172) ===="; \
	for target in amd64 arm64; do \
	  if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/withbad_$$target testdata/withbad/constwrite.paslang >$(BUILDDIR)/withbad_$$target.err 2>&1; then \
	    echo "a with must not change a const record"; exit 1; \
	  fi; \
	  grep -qF 'R is a const parameter: a with may not change it at line 11' $(BUILDDIR)/withbad_$$target.err; \
	  for n in constcapture varcapture; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/withbad_$$n-$$target testdata/withbad/$$n.paslang >$(BUILDDIR)/withbad_$$n-$$target.err 2>&1; then \
	      echo "$$n should fail"; exit 1; \
	    fi; \
	  done; \
	  grep -qF 'R is a const parameter: a closure in a with may not change it at line 12' $(BUILDDIR)/withbad_constcapture-$$target.err; \
	  grep -qF 'R is a var parameter of Capture, which has a closure inside' $(BUILDDIR)/withbad_varcapture-$$target.err; \
	  for n in intwith required strictwith unknownwith; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/withbad_$$n-$$target testdata/withbad/$$n.paslang >$(BUILDDIR)/withbad_$$n-$$target.err 2>&1; then \
	      echo "$$n should fail"; exit 1; \
	    fi; \
	  done; \
	  grep -qF 'Integer has no members: with takes a record or an object at 11:8' $(BUILDDIR)/withbad_intwith-$$target.err; \
	  grep -qF 'wrong number of arguments for Need at 11:18' $(BUILDDIR)/withbad_required-$$target.err; \
	  grep -qF 'Hidden is strict private to TSecret at 21:5' $(BUILDDIR)/withbad_strictwith-$$target.err; \
	  grep -qF 'unknown identifier M at 16:5' $(BUILDDIR)/withbad_unknownwith-$$target.err; \
	done; \
	echo ok withbad; \
	echo "==== unresolved method bodies (P167) ===="; \
	for target in amd64 arm64; do \
	  for n in rec cls help ctor static life over unitrec; do \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/methbodybad_$$n-$$target testdata/methbodybad/$$n.paslang >$(BUILDDIR)/methbodybad_$$n-$$target.err 2>&1; then \
	      echo "$$n must require a method body"; exit 1; \
	    fi; \
	    grep -qF 'paslangc: missing body of ' $(BUILDDIR)/methbodybad_$$n-$$target.err; \
	  done; \
	  for f in 'rec:TR.Twice at 5:14' 'cls:TC.Twice at 4:14' 'help:TH.Twice at 5:14' 'ctor:TR.Create at 5:17' 'static:TC.Twice at 4:20' 'life:TC.Start at 4:23' 'over:TR.Twice at 6:14' 'unitrec:TR.Twice at 6:14'; do \
	    n=$${f%%:*}; msg=$${f#*:}; \
	    grep -qF "missing body of $$msg" $(BUILDDIR)/methbodybad_$$n-$$target.err; \
	  done; \
	done; \
	echo ok methbodybad; \
	echo "==== record static rejects (P168) ===="; \
	for target in amd64 arm64; do \
	  for f in 'strictvar:X is strict private to TR at 6:18' 'strictprop:P is strict private to TR at 7:18' 'twoctor:a record has one class constructor at 4:21' 'lifeparams:a class constructor takes no parameters at 3:21' 'fielddup:X is a class variable already at 5:3' 'missing:missing body of TR.Start at 3:21'; do \
	    n=$${f%%:*}; msg=$${f#*:}; \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/recstaticbad_$$n-$$target testdata/recstaticbad/$$n.paslang >$(BUILDDIR)/recstaticbad_$$n-$$target.err 2>&1; then \
	      echo "$$n must fail"; exit 1; \
	    fi; \
	    grep -qF "$$msg" $(BUILDDIR)/recstaticbad_$$n-$$target.err; \
	  done; \
	done; \
	echo ok recstaticbad; \
	for target in amd64 arm64; do \
	  for f in 'gettype:TR.P requires a static getter of Integer' 'setvar:TR.P requires a static setter of Integer' 'varprop:TR.P: class variable Text has type string, not Integer'; do \
	    n=$${f%%:*}; msg=$${f#*:}; \
	    if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/recstaticbad_$$n-$$target testdata/recstaticbad/$$n.paslang >$(BUILDDIR)/recstaticbad_$$n-$$target.err 2>&1; then \
	      echo "$$n must fail"; exit 1; \
	    fi; \
	    grep -qF "$$msg" $(BUILDDIR)/recstaticbad_$$n-$$target.err; \
	  done; \
	done
	@set -e; \
	echo "==== string word rejects (P134) ===="; \
	for n in copyslice insertconst insertslice editcall strstring strdec valchar valcode soc upint posname valname; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/strbad_$$n testdata/strbad/$$n.paslang >$(BUILDDIR)/strbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'Copy takes a string or a slice, not Integer at 6:16' $(BUILDDIR)/strbad_copyslice.err; \
	grep -q 'Insert(src, s, i): s needs a variable at 3:15' $(BUILDDIR)/strbad_insertconst.err; \
	grep -q 'string does not go into Integer; x as T sees its bytes at 5:10' $(BUILDDIR)/strbad_insertslice.err; \
	grep -q 'a slice that a call reaches is edited in a variable: put it in one first at 13:10' $(BUILDDIR)/strbad_editcall.err; \
	grep -q 'Str takes a number or an enumeration.s member, not string at 5:7' $(BUILDDIR)/strbad_strstring.err; \
	grep -q 'decimals are for a real at 5:11' $(BUILDDIR)/strbad_strdec.err; \
	grep -q 'Val reads a number, a real or an enumeration.s member, not Char at 6:12' $(BUILDDIR)/strbad_valchar.err; \
	grep -q 'Val(s, v, code): code is an integer variable, not string at 6:15' $(BUILDDIR)/strbad_valcode.err; \
	grep -q 'StringOfChar takes a Char, not string at 3:24' $(BUILDDIR)/strbad_soc.err; \
	grep -q 'a string or a Char goes here, not Integer at 3:18' $(BUILDDIR)/strbad_upint.err; \
	grep -q 'Pos is a predefined name of the language at 3:3' $(BUILDDIR)/strbad_posname.err; \
	grep -q 'Val is a predefined name of the language at 2:10' $(BUILDDIR)/strbad_valname.err; \
	echo ok strbad; \
	echo "==== scope rejects (P137) ===="; \
	for n in varproc constvar typeconst procparam twoconst outside constout; do \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/scopebad_$$n testdata/scopebad/$$n.paslang >$(BUILDDIR)/scopebad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'duplicate identifier Part (the routine has a variable or a parameter of the name)' $(BUILDDIR)/scopebad_varproc.err; \
	grep -q 'duplicate identifier K (the routine has a constant of the name)' $(BUILDDIR)/scopebad_constvar.err; \
	grep -q 'duplicate identifier TPoint (the routine has a constant of the name)' $(BUILDDIR)/scopebad_typeconst.err; \
	grep -q 'duplicate identifier X (the routine has a variable or a parameter of the name)' $(BUILDDIR)/scopebad_procparam.err; \
	grep -q 'duplicate identifier K at 5:3' $(BUILDDIR)/scopebad_twoconst.err; \
	grep -q 'unknown identifier Q at 13:3' $(BUILDDIR)/scopebad_outside.err; \
	grep -q 'unknown identifier K at 10:11' $(BUILDDIR)/scopebad_constout.err; \
	echo ok scopebad; \
	echo "==== short class forms rejects (P139) ===="; \
	for f in 'unresolved:forward type TA not resolved at 3:3' \
	  'asparent:TA is not declared whole yet: a parent class is declared before the classes that descend from it at 4:14' \
	  'selfparent:TA is not declared whole yet: a parent class is declared before the classes that descend from it at 3:14' \
	  'ifparent:IX is not declared whole yet: a parent interface is declared before the interfaces that descend from it at 4:18' \
	  'implements:IX is not declared whole yet: an interface is declared before the classes that implement it at 4:23' \
	  'mismatch:TA was declared forward as a class at 4:8' 'mismatch2:TA was declared forward as a class at 4:8' \
	  'ifclass:IX was declared forward as an interface at 4:8' 'helper:TA was declared forward as a class at 4:8' \
	  'twice:duplicate type TA at 4:3' 'done:duplicate type TA at 5:3' 'inner:forward type TA not resolved at 4:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/classfwdbad_$$n testdata/classfwdbad/$$n.paslang >$(BUILDDIR)/classfwdbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/classfwdbad_$$n.err || { cat $(BUILDDIR)/classfwdbad_$$n.err; exit 1; }; \
	done; \
	echo ok classfwdbad; \
	echo "==== object into interface rejects (P140) ===="; \
	for f in 'noiface:TPlain does not implement IShape at 18:8' 'parentiface:TA does not implement IBase at 24:8'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/ifacebad_$$n testdata/ifacebad/$$n.paslang >$(BUILDDIR)/ifacebad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/ifacebad_$$n.err || { cat $(BUILDDIR)/ifacebad_$$n.err; exit 1; }; \
	done; \
	echo ok ifacebad; \
	echo "==== overload ambiguities (P141) ===="; \
	for f in 'ambigset:ambiguous call G at 18:11' 'ambigref:ambiguous call H at 24:11' 'ambigptr:ambiguous call F at 30:11'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/overbad_$$n testdata/overbad/$$n.paslang >$(BUILDDIR)/overbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/overbad_$$n.err || { cat $(BUILDDIR)/overbad_$$n.err; exit 1; }; \
	done; \
	echo ok overbad; \
	echo "==== the value of a call is no place to write (P365) ===="; \
	for f in 'callfield:a field or an element of the value a call gives is no place to write at 12:3' 'getterfield:a field or an element of the value a call gives is no place to write at 19:3' 'callelem:a field or an element of the value a call gives is no place to write at 12:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/valplace_$$n testdata/valplace/$$n.paslang >$(BUILDDIR)/valplace_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/valplace_$$n.err || { cat $(BUILDDIR)/valplace_$$n.err; exit 1; }; \
	done; \
	echo ok valplace; \
	echo "==== JsonEncode and JsonOf refuse a list in brackets that is no set (P474) ===="; \
	for f in 'strs:it with JsonArray([...]) at 5:11' 'vars:it with JsonArray([...]) at 9:11' 'reals:it with JsonArray([...]) at 5:11' \
	  'bigint:it with JsonArray([...]) at 5:11' 'jsonof:it with JsonArray([...]) at 7:8'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/jsonlist_$$n testdata/jsonlist/$$n.paslang >$(BUILDDIR)/jsonlist_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/jsonlist_$$n.err || { cat $(BUILDDIR)/jsonlist_$$n.err; exit 1; }; \
	done; \
	echo ok jsonlist; \
	echo "==== HMAC and SHA-3 in pieces refuse a wrong state or wrong arguments (P443) ===="; \
	for f in 'hmacargs:HmacSha256Begin takes a THmacState and the key, a string at 7:3' \
	  'hmacstate:HmacSha256Update is THashState, not THmacState at 8:20' \
	  'sha3args:Sha3_256Update takes a TSha3State and a string at 8:3' \
	  'sha3state:Sha3_256Final is THmacState, not TSha3State at 8:25'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/piecebad_$$n testdata/piecebad/$$n.paslang >$(BUILDDIR)/piecebad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/piecebad_$$n.err || { cat $(BUILDDIR)/piecebad_$$n.err; exit 1; }; \
	done; \
	echo ok piecebad; \
	echo "==== variables with a value and absolute rejects (P144) ===="; \
	for f in 'absnone:unknown variable nothing at 3:21' 'abstwo:absolute names one variable at a time at 4:15' \
	  'abstype:b: Byte absolute x: Integer; absolute is another name for a variable of its own type' \
	  'twoinit:one variable at a time takes a value at 3:15' \
	  'absfieldlocal:absolute names a field of a global record, and p is local to a routine at 12:23' \
	  'absfieldint:absolute names a variable or a field of a record, and n is Integer, no record at 6:23' \
	  'absfieldnone:TPoint has no field Z at 11:23' \
	  'absfieldtype:b: Byte absolute p.Y: Integer; absolute is another name for a variable of its own type'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/varbad_$$n testdata/varbad/$$n.paslang >$(BUILDDIR)/varbad_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/varbad_$$n.err || { cat $(BUILDDIR)/varbad_$$n.err; exit 1; }; \
	done; \
	echo ok varbad; \
	echo "==== forward pointer rejects ===="; \
	for f in fwdopen:TX:4:9 fwdvar:TZ:4:7 fwdlater:TW:4:9; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/fwdbad/$$n.paslang >$(BUILDDIR)/$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -q "unknown type $${w%%:*} at $${w#*:}" $(BUILDDIR)/$$n.err || { cat $(BUILDDIR)/$$n.err; exit 1; }; \
	done; \
	echo ok fwdbad; \
	echo "==== constant expression rejects ===="; \
	for f in 'ovadd:constant out of Integer range at 5:10' 'ovmul:constant out of Integer range at 4:10' \
	  'divzero:division by zero in a constant at 5:7' 'notconst:constant at 7:7 near v' \
	  'chrcode:char code 300 out of range at 4:7' 'realbound:integer constant at 4:15 near 2.5, which is not an integer' \
	  'truncbig:constant out of Integer range at 6:7'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/constbad/$$n.paslang >$(BUILDDIR)/$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n.err || { cat $(BUILDDIR)/$$n.err; exit 1; }; \
	done; \
	echo ok constbad; \
	echo "==== typed constant rejects ===="; \
	for f in 'dynarr:a typed constant cannot be a dynamic array at 3:25' 'fewvals:2 values for 3 at 3:31' \
	  'manyvals:more than 2 values at 3:31' 'nofield:unknown field Z at 7:11' 'charlen:3 characters for 4 at 3:28' \
	  'strint:an ordinal constant at 3:16' 'charcode:char code 300 out of range at 3:13' \
	  'setrange:set element out of 0..63 at 3:21'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/typedbad/$$n.paslang >$(BUILDDIR)/$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n.err || { cat $(BUILDDIR)/$$n.err; exit 1; }; \
	done; \
	echo ok typedbad; \
	echo "==== case label rejects ===="; \
	for f in 'overlap:duplicate case label at 7:5' 'empty:empty case range at 6:5' \
	  'dupstr:duplicate case label at 7:10' 'strlabel:a string label at 6:5'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/casebad/$$n.paslang >$(BUILDDIR)/$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n.err || { cat $(BUILDDIR)/$$n.err; exit 1; }; \
	done; \
	echo ok casebad; \
	echo "==== overload rejects ===="; \
	for f in 'ambig:ambiguous call Two at 15:3' 'nofit:no matching overload for Put at 12:3' \
	  'signed:no matching overload for Put at 15:3' 'varexact:no matching overload for Get at 15:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/overbad/$$n.paslang >$(BUILDDIR)/$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n.err || { cat $(BUILDDIR)/$$n.err; exit 1; }; \
	done; \
	echo ok overbad; \
	echo "==== narrow rejects ===="; \
	for f in 'const300:constant 300 does not fit Byte at 5:8 in testdata/narrowbad/const300.paslang' 'conv300:constant 300 does not fit Byte at 5:13' \
	  'negbyte:constant -1 does not fit Byte at 5:13' 'narrowing:Integer needs a conversion to Byte at 7:8' \
	  'mixed:Integer needs a conversion to Byte at 7:8' 'compare:constant 300 does not fit Byte at 6:10' \
	  'caselabel:case label does not fit Byte at 8:5' 'forlimit:constant 300 does not fit Byte at 5:17' \
	  'argument:constant 300 does not fit Byte at 9:5' 'default:default value 300 does not fit Byte at 3:23' \
	  'typedconst:constant 300 does not fit Byte at 3:13' 'nocontext:constant 300 does not fit Byte at 6:15' \
	  'signtoword:Int8 needs a conversion to Word at 7:8' 'vararg:var parameter of type Integer given a Byte at 11:5' \
	  'atomic:AtomicAdd needs an 8-byte integer, not a Byte at 7:21' \
	  'atomiccas:AtomicCas needs an integer of 4 or 8 bytes, not a Byte at 7:21'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/nb_$$n testdata/narrowbad/$$n.paslang >$(BUILDDIR)/nb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/nb_$$n.err || { cat $(BUILDDIR)/nb_$$n.err; exit 1; }; \
	done; \
	echo ok narrowbad; \
	echo "==== real rejects ===="; \
	for f in 'assign:a real does not go into Integer: Trunc or Round says how at 7:8 in testdata/realbad/assign.paslang' \
	  'argument:a real does not go into Integer: Trunc or Round says how at 12:5' \
	  'exitreal:a real does not go into Integer: Trunc or Round says how at 5:8' \
	  'boolreal:a real does not go into Boolean at 7:8' \
	  'ordreal:Ord of a real: Trunc or Round says how at 6:15'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/rb_$$n testdata/realbad/$$n.paslang >$(BUILDDIR)/rb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/rb_$$n.err || { cat $(BUILDDIR)/rb_$$n.err; exit 1; }; \
	done; \
	echo ok realbad; \
	echo "==== single rejects ===="; \
	for f in 'assign:Double needs Single(x) to become a Single at 7:8 in testdata/singlebad/assign.paslang' \
	  'mixed:Double needs Single(x) to become a Single at 8:8' \
	  'argument:Double needs Single(x) to become a Single at 12:5' \
	  'exitdbl:Double needs Single(x) to become a Single at 5:8' \
	  'bigconst:constant 1e39 does not fit Single at 5:8' \
	  'convbig:constant 4e38 does not fit Single at 5:16' \
	  'default:default value does not fit Single at 3:25' \
	  'typedconst:a constant that does not fit Single at 3:15' \
	  'polysingle:Poly takes an array of Real at 6:11'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/sb_$$n testdata/singlebad/$$n.paslang >$(BUILDDIR)/sb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/sb_$$n.err || { cat $(BUILDDIR)/sb_$$n.err; exit 1; }; \
	done; \
	echo ok singlebad; \
	echo "==== pointer rejects ===="; \
	for f in 'readderef:the target of an untyped Pointer needs a type: T(p^) or PT(p)^ at 7:8 in testdata/ptrbad/readderef.paslang' \
	  'storederef:the target of an untyped Pointer needs a type: T(p^) or PT(p)^ at 7:3' \
	  'writederef:the target of an untyped Pointer needs a type: T(p^) or PT(p)^ at 7:11' \
	  'arithderef:the target of an untyped Pointer needs a type: T(p^) or PT(p)^ at 7:8' \
	  'indexptr:an untyped Pointer is indexed through a view: PByte(p)[i] at 7:8' \
	  'twotypes:pointers of two types: see both through one view, PT(p) - PT(q) at 8:14' \
	  'addptrs:two pointers do not add at 7:8' \
	  'intminusptr:an integer minus a pointer at 7:8' \
	  'caretbad:^T(q) sees a pointer, a class or an address at 7:8' \
	  'reachvar:pointer outside its object: x has 8 bytes and this reaches bytes 8 to 8 at 6:18' \
	  'reachneg:pointer outside its object: x has 8 bytes and this reaches bytes -1 to -1 at 7:18' \
	  'reachwide:pointer outside its object: b has 1 byte and this reaches bytes 0 to 7 at 6:20' \
	  'reachfield:pointer outside its object: r has 12 bytes and this reaches bytes 8 to 15 at 13:20' \
	  'reachindex:pointer outside its object: a has 8 bytes and this reaches bytes 8 to 9 at 6:17' \
	  'reachview:pointer outside its object: x has 8 bytes and this reaches bytes 0 to 11 at 13:17' \
	  'reachuntyped:pointer outside its object: x has 8 bytes and this reaches bytes 0 to 11 at 13:24' \
	  'reachfill:pointer outside its object: r has 12 bytes and this reaches bytes 0 to 99 at 12:12' \
	  'reachmove:pointer outside its object: x has 8 bytes and this reaches bytes 0 to 15 at 7:8'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/pb_$$n testdata/ptrbad/$$n.paslang >$(BUILDDIR)/pb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/pb_$$n.err || { cat $(BUILDDIR)/pb_$$n.err; exit 1; }; \
	done; \
	echo ok ptrbad; \
	echo "==== safe rejects ===="; \
	for f in 'arith:safe code does not do pointer arithmetic at 10:8 in testdata/safebad/arith.paslang' \
	  'incptr:safe code does not step a pointer at 10:7' \
	  'indexptr:safe code does not index a pointer; an array or a slice checks its index at 10:13' \
	  'view:safe code does not see memory as another type at 10:13' \
	  'caret:safe code does not see memory as another type at 7:13' \
	  'untyped:safe code does not reach through an untyped Pointer at 11:8' \
	  'fromint:safe code does not see memory as another type at 5:13' \
	  'nested:safe code does not step a pointer at 12:9' \
	  'method:safe code does not see memory as another type at 11:13' \
	  'wholeprog:safe code does not do pointer arithmetic at 7:8' \
	  'notroutine:safe goes before a routine, a unit or a program at 2:6' \
	  'viewsafe:safe code does not see memory as an array at 9:8'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/sf_$$n testdata/safebad/$$n.paslang >$(BUILDDIR)/sf_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/sf_$$n.err || { cat $(BUILDDIR)/sf_$$n.err; exit 1; }; \
	done; \
	echo ok safebad; \
	echo "==== quad rejects ===="; \
	for f in 'todouble:a Quad becomes a Double only through Double(x) at 19:8 in testdata/quadbad/todouble.paslang' \
	  'tosingle:a Quad becomes a Single only through Single(x) at 19:8' \
	  'toint:a Quad does not go into Integer: Trunc or Round says how at 19:8' \
	  'tobool:a Quad does not go into Boolean at 19:8' \
	  'nosin:sin has no Quad form: write Double(x) for it at 19:8' \
	  'fromstr:a string does not become a Quad at 19:8' \
	  'toobig:constant 1e5000 does not fit Quad at 19:3' \
	  'quaddiv:a Quad takes +, -, *, / and the comparisons at 19:8' \
	  'quadnot:not does not take a real at 19:12'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/qb_$$n testdata/quadbad/$$n.paslang >$(BUILDDIR)/qb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/qb_$$n.err || { cat $(BUILDDIR)/qb_$$n.err; exit 1; }; \
	done; \
	echo ok quadbad; \
	echo "==== 1.0.116 rejects: bits, operands, Booleans, declarations ===="; \
	$(OUTDIR)/paslangc testdata/units/visu.paslang; \
	$(OUTDIR)/paslangc testdata/units/visd.paslang; \
	for f in 'notplace:cannot assign to the result of a call at 22:3' \
	  'narrow:Integer needs a conversion to Byte at 22:3' \
	  'realnand:nand does not take a real at 22:8' \
	  'realrol:rol does not take a real at 22:8' \
	  'realdiv:div does not take a real at 22:3' \
	  'boolrol:rol takes two integers at 22:8' \
	  'strxnor:xnor does not take a string at 22:8' \
	  'strsub:- does not take a string at 22:3' \
	  'strint:+ joins a string with a string or a Char at 22:8' \
	  'strneg:- does not take a string at 22:9' \
	  'strnot:string does not go into Boolean; x as T sees its bytes at 22:8' \
	  'arradd:+ does not take an array at 22:9' \
	  'recand:a record does not go into Integer; x as T sees its bytes at 22:8' \
	  'mixnor:nor of a Boolean and an integer: a comparison binds first, so write (x and 4) = 4, or Ord(b) for the number at 22:8' \
	  'mixand:and of a Boolean and an integer: a comparison binds first, so write (x and 4) = 4, or Ord(b) for the number at 22:6' \
	  'inttobool:Integer does not go into Boolean: Boolean(x) is x <> 0 at 22:8' \
	  'booladd:Integer does not go into Boolean: Boolean(x) is x <> 0 at 22:8' \
	  'boolreal:a real does not go into Boolean: compare it at 22:16' \
	  'boolstr:Boolean() takes an ordinal or a pointer at 22:16' \
	  'quadrol:a Quad takes +, -, *, / and the comparisons at 22:3' \
	  'inexpr:an expression is expected, not = at 22:9' \
	  'laterlocal:unknown identifier n at 8:5' \
	  'bitconst:bit 8 out of range [0..7] at 22:8' \
	  'fieldconst:bits 6..9 out of range [0..7] at 22:8' \
	  'fieldwidth:GetBits takes a constant width at 22:8' \
	  'widthzero:GetBits takes a width of 1 to 8 at 22:8' \
	  'setbitconst:SetBit needs a variable at 22:3' \
	  'recbit:bit 64 out of range [0..63] at 23:8' \
	  'recfield:bits 60..67 out of range [0..63] at 23:8' \
	  'recrev:ReverseBits takes a value of up to 8 bytes at 23:8' \
	  'rawpop:PopCount of raw memory: it has no end; see it through View(p, n) at 23:8' \
	  'stratomic:AtomicSetBit of a string: its characters may be shared; use a slice or an integer at 23:8' \
	  'strcall:IsBitSet of a string or a slice that calls a routine: put it in a variable first at 23:8' \
	  'saferaw:safe code does not reach through an untyped Pointer at 23:10' \
	  'viewbig:a view of 2 bytes on Byte of 1 at 23:8' \
	  'viewrec:a view of 16 bytes on a record of 8 at 23:9' \
	  'viewval:a view of this value as array[0..7] of Byte needs a variable at 23:10' \
	  'viewwrite:cannot assign to an expression at 23:3' \
	  'incexpr:Inc needs a variable, got an expression at 23:7' \
	  'parenplace:cannot assign to an expression at 23:3' \
	  'saferawview:safe code does not reach through an untyped Pointer at 23:8' \
	  'realconv:a real becomes Integer through Trunc or Round; x as Integer sees its bits at 22:15' \
	  'realbyte:a real becomes Byte through Trunc or Round; x as Byte sees its bits at 22:13' \
	  'blkptr:xor of a record, which holds strings, pointers or objects, would make addresses up at 24:8' \
	  'blksize:xor of blocks of 8 and 16 bytes at 24:8' \
	  'blkexpr:logic on a record or an array goes into a variable: r := a xor b at 24:3' \
	  'blkreal:and of array[0..1] of Integer takes a block of its size, or an integer for an array of integers at 24:8' \
	  'recint:TR does not go into Integer; x as T sees its bytes at 16:8' \
	  'strtoint:string does not go into Integer; x as T sees its bytes at 16:8' \
	  'dynelem:array of Byte does not go into array of Integer; x as T sees its bytes at 16:8' \
	  'mulhireal:MulHi takes integers at 22:8' \
	  'carryconst:AddCarry takes a variable whose place calls no routine at 22:8' \
	  'mul128byte:Mul128 takes an Integer variable at 22:3' \
	  'divmodargs:DivMod128 takes 5 arguments at 22:3' \
	  'prefint:Prefetch takes a pointer at 23:12' \
	  'aloadconst:AtomicLoad takes a variable whose place calls no routine at 23:8' \
	  "cpuname:CpuHas does not know 'avx3' at 24:6" \
	  "cpuvar:CpuHas takes the name of a feature in quotes, as CpuHas('avx2') at 25:6" \
	  'cycleargs:CycleCount takes no argument at 24:8' \
	  'vecwidth:VAdd8 takes vectors of one width, not a V128 and a V256 at 16:8' \
	  'vecint:VAdd8 takes a V128 or a V256, not Integer at 16:17' \
	  'vecsplat:VSplat8 takes an integer at 16:8' \
	  'veccount:VShl16 takes a shift count, an integer at 16:8' \
	  'vecargs:VAdd8 takes 2 arguments at 16:8' \
	  'vecdeep:a vector expression this deep needs more than the 14 vector registers: split it into two statements at 16:8' \
	  'vecnarrow:V256 does not go into V128; x as T sees its bytes at 16:8' \
	  'writevec:Write does not print a V128: view its lanes, as (v as array[0..15] of Byte)[i] at 16:11' \
	  'writerec:Write does not print a record: write its fields at 16:11' \
	  'writearr:Write does not print an array: write its elements at 16:14' \
	  'writechars:Write does not print an array: write its elements at 16:9' \
	  'vecsplatf:VSplatF32 takes a number at 10:8' \
	  'vecred:VSumU8 takes a V128 or a V256, not Integer at 10:15' \
	  'vecredint:Integer does not go into V128; x as T sees its bytes at 10:8' \
	  'noescapestmt:noescape requires asm at 5' \
	  'noescapeargs:noescape takes no arguments at 5' \
	  'asmalone:asm arm64 alone: this is compiled for amd64, so write an asm amd64 block beside it at 9:3' \
	  'asmreg:asm does not bind rsp: rsp and rbp hold the frame, r14 the running routine at 9:20' \
	  'asmtype:asm binds V128 to no integer register at 9:20' \
	  'asmxmm:asm amd64 does not bind Integer to xmm0: rax to r15 take integers, xmm a Single, a Double or a V128, ymm a V256 at 9:20' \
	  'asmout:asm out and inout take a variable at 9:21' \
	  'asmline:asm lines start on the line after the bindings at 9:23' \
	  'asmsafe:safe code does not take asm at 10:3' \
	  'asmtwo:two asm blocks for amd64 side by side at 11:7' \
	  'asmmode:an asm binding is in, out or inout at 9:17' \
	  'dupfield:x is a field already at 7:5' \
	  'dupinherit:A is a field already at 9:5' \
	  'storebig:constant 70000 does not fit Word at 23:16' \
	  'safeload:safe code does not see memory as another type at 23:17' \
	  'setbitsbig:constant 20 does not fit 4 bits at 22:3' \
	  'setbitcall:SetBit of a place that calls: assign it at 22:3' \
	  'rotptr:RotateLeftToCarry of TNamed, which holds strings, pointers or objects, would make addresses up at 15:26' \
	  'rotslptr:ShiftLeft of array of string, which holds strings, pointers or objects, would make addresses up at 8:18' \
	  'rotobj:RotateRight takes a value, not an object: turn its fields at 14:8' \
	  'rotraw:the target of an untyped Pointer needs a type: T(p^) or PT(p)^ at 10:26' \
	  'funnelmix:FunnelLeft takes two values of one type, not TPair and Integer at 14:19' \
	  'resop:rol is a reserved word, not a name at 5:3' \
	  'resdecl:override is a reserved word, not a name at 5:6' \
	  'respre:Carry is a predefined name of the language at 6:3' \
	  'resproc:PopCount is a predefined name of the language at 4:10' \
	  'resfield:VAdd8 is a predefined name of the language at 6:5' \
	  'resparam:MulHi is a predefined name of the language at 4:13' \
	  'restype:ShiftLeft is a predefined name of the language at 5:3' \
	  'resconst:LoadFence is a predefined name of the language at 5:3' \
	  'resmeth:Prefetch is a predefined name of the language at 6:15' \
	  'resvar:Length is a predefined name of the language at 5:3' \
	  'resfunc:Sin is a predefined name of the language at 4:10' \
	  'resclear:Clear is a predefined name of the language at 7:15' \
	  'resmax:Max is a predefined name of the language at 4:19' \
	  'rescopy:Copy is a predefined name of the language at 6:5' \
	  'respbyte:PByte is a predefined name of the language at 5:3' \
	  'respi:Pi is a predefined name of the language at 5:3' \
	  'reslow:Low is a predefined name of the language at 9:14' \
	  'resgoid:Goid is a predefined name of the language at 8:3' \
	  'sleepvar:sleep is a reserved word, not a name at 5:3' \
	  'appendnot:Append takes a slice first, not Integer at 8:15' \
	  'capnot:Cap takes a slice, not string at 9:12' \
	  'appendelem:string does not go into Integer; x as T sees its bytes at 8:18' \
	  'slicerange:a slice takes values, not a range at 8:9' \
	  'resappend:Append is a predefined name of the language at 4:11' \
	  'capvar:X is a var parameter of P, which has a closure inside: a closure may outlive the variable it points at; copy it to a local at 13:5' \
	  'capresult:Result of F, which has a closure inside, is not shared with the routines in it: use a local at 12:5' \
	  'capcounter:i is the counter a closure in this loop keeps: no loop inside may count with it at 18:5' \
	  'runechar:for c in a string walks its code points: c is a Rune or an Integer, not Char at 10:3' \
	  'assignednot:Assigned takes a pointer, an object, a routine value or a slice, not Integer at 9:20' \
	  'rotcount:ShiftLeft takes a count, an integer at 22:8' \
	  'carryarg:CarryOn takes no argument at 22:3' \
	  'carryint:Integer does not go into Boolean: Boolean(x) is x <> 0 at 22:12' \
	  'rotargs:RotateLeftToCarry takes 1 or 2 arguments at 22:8' \
	  'rotfit:constant 300 does not fit Byte at 22:26' \
	  'pasvar:pas passes values: parameter 1 of Bump is a var parameter at 13:3' \
	  'pasanonargs:pas runs a routine with no parameters: pas procedure begin ... end at 5:3' \
	  'pasnotcall:pas takes a call: pas F(a, b), pas f, pas obj.M(a) or pas procedure begin ... end at 8:3' \
	  'pasbuiltin:pas takes a routine of the program, not Length at 8:3' \
	  'pasmethvar:pas passes values: parameter 1 is a var parameter at 24:3' \
	  'methvalcount:wrong number of arguments for the method value at 22:3' \
	  'pasnoargs:this routine takes 2 arguments and none are written at 18:7' \
	  'methnoargs:this routine takes 2 arguments and none are written at 20:3' \
	  'setint:a set does not go into Integer at 8:8' \
	  'lengthint:Length takes a string, an array, a slice or a map, not Integer at 8:15' \
	  'makechanneg:MakeChan takes a capacity of 0 or more at 6:8' \
	  'makechanbig:MakeChan takes a capacity of up to 67108864 at 5:8' \
	  'v128int:Integer does not go into V128: VSplat8..64 or a view makes one at 5:13' \
	  'realinc:a real does not go into Integer: Trunc or Round says how at 6:10' \
	  'realidx:a real does not go into Integer: Trunc or Round says how at 6:5' \
	  'realfor:a real does not go into Integer: Trunc or Round says how at 6:17' \
	  'realif:a real does not go into Boolean: compare it at 6:6' \
	  'realwhile:a real does not go into Boolean: compare it at 6:9' \
	  'realsetlen:a real does not go into Integer: Trunc or Round says how at 6:16' \
	  'realcase:a real does not go into a case: Trunc or Round says how at 6:8' \
	  'caseacross:empty case range 9223372036854775807..-9223372036854775808: Integer is signed, so a hex constant from $$8000000000000000 up is negative at 9:6' \
	  'succlast:Succ past the last value of TColor at 4:16' \
	  'predfirst:Pred before the first value of TColor at 4:16' \
	  'subrreal:a real does not go into TSmall: Trunc or Round says how at 7:9' \
	  'dupglobal:duplicate identifier a at 4:5' \
	  'dechuge:constant 9223372036854775809 does not fit Integer at 6:8' \
	  'dec63:constant 9223372036854775808 does not fit Integer: -9223372036854775808 is the lowest at 6:8' \
	  'hexhuge:constant $$10000000000000001 does not fit Integer at 6:9' \
	  'highmap:High takes an array, a slice, a string, an ordinal or a tree, not map[Integer] of Integer at 9:13' \
	  'visprivfield:FPriv is private to TVisBase at 11:5' \
	  'visstrictpriv:FSecret is strict private to TA at 23:13' \
	  'visprot:FProt is protected to TVisBase at 12:13' \
	  'visstrictprot:FSP is strict protected to TA at 16:5' \
	  'visprivmeth:PrivShow is private to TVisBase at 11:5' \
	  'visprivprop:Priv is private to TVisBase at 11:13' \
	  'visselfpriv:FPriv is private to TVisBase at 14:21' \
	  'visselfmeth:PrivShow is private to TVisBase at 15:3' \
	  'visstrictdesc:FSecret is strict private to TA at 17:18' \
	  'visctor:MakeHidden is private to TVisBase at 10:17' \
	  'visinh:Hid is strict private to TA at 21:3' \
	  'visstrictword:strict goes before private or protected at 6:10' \
	  'vismethval:Bump is strict private to TA at 21:10' \
	  'mapkeyreal:Real does not go into Integer, the key of map[Integer] of Integer at 9:5' \
	  'mapkeykind:Integer does not go into string, the key of map[string] of Integer at 10:10' \
	  'mapkeyfit:constant 300 does not fit Byte at 9:5' \
	  'mapforval:for k, v in map[Integer] of Integer: v is Byte, the values are Integer at 11:3' \
	  'mapforkey:for k in map[string] of Integer: k is Integer, the keys are string at 10:3' \
	  'maptryget:TryGet(m, k, v): v is string, the values of map[string] of Integer are Integer at 10:21' \
	  'mapaddr:the address of a map element is not taken: the table moves when the map grows at 10:9' \
	  'mapinto:map[string] of Integer does not go into map[Integer] of string at 10:8' \
	  'incstr:Inc takes a number, an ordinal or a pointer, not string at 9:7' \
	  'vararr:array[0..3] of Byte does not go into a var array of Byte parameter: SetLength through it would have to change a static array; a const or value parameter takes the array, and a slice variable, s := a[0..3], goes to a var one at 13:8' \
	  'varelem:var parameter of type array of TRec given a array of TObj at 21:8' \
	  'outelem:var parameter of type array of Byte given a array of Word at 10:8' \
	  'varreal:var parameter of type Real given a Single at 12:8' \
	  'varclass:var parameter of type TBase given a TDer at 17:11' \
	  'varenum:var parameter of type TColor given a TOther at 15:9' \
	  'varbool:var parameter of type Boolean given a Integer at 11:8' \
	  'varrec:var parameter of type TA given a TB at 19:8' \
	  'atomicval:AtomicAdd takes the address of an Integer, as AtomicAdd(@v, ...), not the Integer itself at 5:13' \
	  'atomiccasval:AtomicCas takes the address of an Integer, as AtomicCas(@v, ...), not the Integer itself at 5:16' \
	  'merklestatic:MerkleRoot takes the leaves as a slice, array of string, not the static array[0..2] of string: SetLength one and fill it at 8:29' \
	  'constwrite:S is a const parameter: the routine may not change it or pass it as var; copy it into a variable first at 4:3' \
	  'constvar:S is a const parameter: the routine may not change it or pass it as var; copy it into a variable first at 8:5'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/bb_$$n testdata/bitbad/$$n.paslang >$(BUILDDIR)/bb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/bb_$$n.err || { cat $(BUILDDIR)/bb_$$n.err; exit 1; }; \
	done; \
	echo ok bitbad; \
	echo "==== condbad ===="; \
	for f in 'unknown:{$$if} NOTHING is not a number (defined(NOTHING) says whether it is defined) at 3: NOTHING > 1' \
	  'paren:{$$if} wants ) at 3: (1 = 1' \
	  'trailing:{$$if} cannot read 2 after the expression at 3: 1 2' \
	  'empty:{$$if} wants an expression at 3' \
	  'plus:{$$if} cannot read '"'+'"' at 3: 1 + 2' \
	  'elseifbad:{$$if} NOWHERE is not a number (defined(NOWHERE) says whether it is defined) at 4: NOWHERE' \
	  'needed:{$$error} needs paslangc 99 or later at 4' \
	  'fatal:{$$fatal} stop here at 3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/cb_$$n testdata/condbad/$$n.paslang >$(BUILDDIR)/cb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/cb_$$n.err || { cat $(BUILDDIR)/cb_$$n.err; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/condver-info testdata/condver.paslang >/dev/null 2>$(BUILDDIR)/condver-info.err; \
	grep -qF 'paslangc: info: compiled by paslangc 1.1.108 or later at 66 in testdata/condver.paslang' $(BUILDDIR)/condver-info.err || { cat $(BUILDDIR)/condver-info.err; exit 1; }; \
	$(OUTDIR)/paslangc testdata/units/condu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/conduse testdata/conduse.paslang; \
	$(BUILDDIR)/conduse > $(BUILDDIR)/conduse.got; \
	diff -u testdata/conduse.out $(BUILDDIR)/conduse.got; \
	echo ok condbad; \
	echo "==== cpubad and cputune ===="; \
	: the processor in the code, P261: the directives refused where they cannot be, the processors the flags do not know; \
	for f in 'unknown:{$$CPU zen9}: zen9 is no processor or feature of amd64 at 3' \
	  'empty:{$$CPU} wants a processor, a feature or DEFAULT at 3' \
	  'featarm:{$$CPU base+atomics}: atomics is no processor or feature of amd64 at 3' \
	  'tunearm:{$$TUNE neoverse-n1}: neoverse-n1 is no processor of the target' \
	  'inbody:{$$CPU} or {$$TUNE} at line 6 is inside the body of P: they stand between routines' \
	  'inmain:{$$CPU} or {$$TUNE} at line 5 is inside the main block' \
	  'ininit:{$$CPU} or {$$TUNE} at line 12 is inside the initialization or the finalization'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/cpb_$$n testdata/cpubad/$$n.paslang >$(BUILDDIR)/cpb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/cpb_$$n.err || { cat $(BUILDDIR)/cpb_$$n.err; exit 1; }; \
	done; \
	for f in '-cpu zen9:zen9 is no processor or feature of amd64' \
	  '-tune foo:-tune foo: no processor of the target' \
	  '-tune neoverse-n1:-tune neoverse-n1: no processor of the target' \
	  '-target arm64 -cpu native:native is the machine compiling, which is not an arm64 one' \
	  '-target arm64 -cpu zen2:zen2 is no processor or feature of arm64'; do \
	  o=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc $$o -o $(BUILDDIR)/cpb_flag testdata/hello.paslang >$(BUILDDIR)/cpb_flag.err 2>&1; then \
	    echo "paslangc $$o should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/cpb_flag.err || { cat $(BUILDDIR)/cpb_flag.err; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -v | grep -q '^processor: ' || { echo "paslangc -v names no processor"; exit 1; }; \
	: the same counts compiled for the base, for a processor named, with the costs of another; \
	for c in base 'native -tune zen5' 'native -tune zen2' 'native -inline 0'; do \
	  $(OUTDIR)/paslangc -cpu $$c -o $(BUILDDIR)/cputune-c testdata/cputune.paslang; \
	  $(BUILDDIR)/cputune-c > $(BUILDDIR)/cputune-c.got; \
	  diff -u testdata/cputune.out $(BUILDDIR)/cputune-c.got; \
	done; \
	python3 -I scripts/cputune_out.py testdata/cputune.paslang | diff -u testdata/cputune.out - ; \
	: under -cpu base, the routines after the CPU haswell directive take lzcnt and tzcnt and say so, the base ones bsr and bsf, and One stays a call from the main block; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/cputune-b testdata/cputune.paslang; \
	awk '/^p_f[.]0_6_lzfast:/,/^\.section/' $(BUILDDIR)/cputune-b.s > $(BUILDDIR)/cputune-lzfast.s; \
	awk '/^p_f[.]0_6_tzfast:/,/^\.section/' $(BUILDDIR)/cputune-b.s > $(BUILDDIR)/cputune-tzfast.s; \
	awk '/^p_f[.]0_6_lzbase:/,/^\.section/' $(BUILDDIR)/cputune-b.s > $(BUILDDIR)/cputune-lzbase.s; \
	awk '/^p_f[.]0_6_tzbase:/,/^\.section/' $(BUILDDIR)/cputune-b.s > $(BUILDDIR)/cputune-tzbase.s; \
	awk '/^pas_main:/,/^\.section/' $(BUILDDIR)/cputune-b.s > $(BUILDDIR)/cputune-main.s; \
	test $$(grep -c 'lzcnt[lq] ' $(BUILDDIR)/cputune-lzfast.s) = 7 || { echo "cputune.s: LzFast has not seven lzcnt"; exit 1; }; \
	test $$(grep -c 'tzcnt[lq] ' $(BUILDDIR)/cputune-tzfast.s) = 7 || { echo "cputune.s: TzFast has not seven tzcnt"; exit 1; }; \
	if grep -q 'bsr\|bsf' $(BUILDDIR)/cputune-lzfast.s $(BUILDDIR)/cputune-tzfast.s; then echo "cputune.s: a haswell routine has bsr or bsf"; exit 1; fi; \
	test $$(grep -c 'bsrq ' $(BUILDDIR)/cputune-lzbase.s) = 7 && test $$(grep -c 'bsfq ' $(BUILDDIR)/cputune-tzbase.s) = 7 || { echo "cputune.s: the base routines are not bsr and bsf"; exit 1; }; \
	if grep -q 'lzcnt\|tzcnt' $(BUILDDIR)/cputune-lzbase.s $(BUILDDIR)/cputune-tzbase.s $(BUILDDIR)/cputune-main.s; then echo "cputune.s: a base routine has lzcnt or tzcnt"; exit 1; fi; \
	grep -qF '/* p_f.0_6_lzfast: cpu ' $(BUILDDIR)/cputune-b.s && grep -F '/* p_f.0_6_lzfast: cpu ' $(BUILDDIR)/cputune-b.s | grep -q 'bmi1.* lzcnt.*; tune haswell \*/' || { echo "cputune.s: LzFast does not say its processor"; exit 1; }; \
	grep -qF '; tune zen1 */' $(BUILDDIR)/cputune-b.s || { echo "cputune.s: Tuned does not say its tune"; exit 1; }; \
	if grep -qF '/* p_f.0_6_lzbase' $(BUILDDIR)/cputune-b.s; then echo "cputune.s: a routine of the command line's processor says one"; exit 1; fi; \
	grep -q 'call p_f[.]0_3_one$$' $(BUILDDIR)/cputune-main.s || { echo "cputune.s: One, of another processor, went into the main block"; exit 1; }; \
	if grep -q 'call p_f[.]0_3_two$$' $(BUILDDIR)/cputune-main.s; then echo "cputune.s: Two, of the main block's processor, stayed a call"; exit 1; fi; \
	: the runtime by -tune: the highest bit of the last word that differs is 63 - lzcnt on zen2, bsr on zen5 and haswell; \
	$(OUTDIR)/paslangc -cpu haswell -tune zen2 -o $(BUILDDIR)/cputune-hz2 testdata/cputune.paslang; \
	$(OUTDIR)/paslangc -cpu haswell -tune zen5 -o $(BUILDDIR)/cputune-hz5 testdata/cputune.paslang; \
	$(OUTDIR)/paslangc -cpu zen2 -tune generic -o $(BUILDDIR)/cputune-z2g testdata/cputune.paslang; \
	grep -A1 'lzcntq %rcx, %rcx' $(BUILDDIR)/cputune-hz2.s | grep -q 'xorq $$63, %rcx' && grep -A1 'lzcntq %rdx, %rcx' $(BUILDDIR)/cputune-hz2.s | grep -q 'xorq $$63, %rcx' || { echo "cputune-hz2.s: the runtime does not take 63 - lzcnt"; exit 1; }; \
	if grep -q 'bsrq %rcx, %rcx\|bsrq %rdx, %rcx' $(BUILDDIR)/cputune-hz2.s; then echo "cputune-hz2.s: the runtime keeps bsr on zen2's costs"; exit 1; fi; \
	for f in hz5 z2g; do \
	  grep -q 'bsrq %rcx, %rcx' $(BUILDDIR)/cputune-$$f.s && grep -q 'bsrq %rdx, %rcx' $(BUILDDIR)/cputune-$$f.s || { echo "cputune-$$f.s: the runtime does not keep bsr"; exit 1; }; \
	  if grep -q 'lzcntq %rcx, %rcx' $(BUILDDIR)/cputune-$$f.s; then echo "cputune-$$f.s: the runtime takes lzcnt"; exit 1; fi; \
	done; \
	: a unit compiled for base whose routine and initialization are for haswell; \
	$(OUTDIR)/paslangc -cpu base testdata/units/cpuu.paslang; \
	grep -qF '/* p_f.4_cpuu5_uhigh: cpu ' $(BUILDDIR)/cpuu.s && grep -qF '/* u_cpuu_init: cpu ' $(BUILDDIR)/cpuu.s || { echo "cpuu.s: the unit's routine or initialization does not say its processor"; exit 1; }; \
	awk '/^p_f[.]4_cpuu5_uhigh:/,/^\.section/' $(BUILDDIR)/cpuu.s | grep -q 'lzcnt' || { echo "cpuu.s: UHigh has no lzcnt"; exit 1; }; \
	$(OUTDIR)/paslangc -cpu base -Fu $(BUILDDIR) -o $(BUILDDIR)/cputuse testdata/cputuse.paslang; \
	$(BUILDDIR)/cputuse > $(BUILDDIR)/cputuse.got; \
	diff -u testdata/cputuse.out $(BUILDDIR)/cputuse.got; \
	echo ok cpubad; \
	echo "==== treebad ===="; \
	for f in 'tryset:TryGet needs a tree with values: k in t says whether k is there at 9:6 in testdata/treebad/tryset.paslang' \
	  'setval:+= of a tree of K: t[k] is True or False, and Include(t, k) puts k in at 8:11' \
	  'jointypes:Join takes two trees of one type at 9:3' \
	  'pushtype:string does not go into Integer, the elements of heap of Integer at 9:11' \
	  'popvar:Pop(h, v): v needs a variable at 8:13' \
	  'poptype:Pop(h, v): v is string, not Integer at 9:13' \
	  'keyatreal:a real does not go into Integer: Trunc or Round says how at 8:20' \
	  'succtree:Succ takes an ordinal, or a tree and a key, not tree[Integer] of Integer at 8:16' \
	  'merkleleaves:MerkleRoot takes the leaves as a slice of strings, not Integer at 4:29' \
	  'storearg:StorePut takes a store, a key and a value, both strings at 4:3' \
	  'forkv:for k, v needs a tree with values; for k in t walks a tree of K at 9:3' \
	  'lowmap:Low takes an array, a slice, a string, an ordinal or a tree, not map[Integer] of Integer at 8:15' \
	  'includeint:Include takes a tree and a key, or a set and an element at 7:3' \
	  'poplowset:PopLow of a tree of K takes the key alone at 9:6' \
	  'rangeval:for k, v in tree[Integer] of Integer: v is string, the values are Integer at 10:3' \
	  'forinheap:for x in does not walk a heap: take its elements with Pop at 10:3' \
	  'heapname:heap is a reserved word, not a name at 4:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/tb_$$n testdata/treebad/$$n.paslang >$(BUILDDIR)/tb_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF -e "$$w" $(BUILDDIR)/tb_$$n.err || { cat $(BUILDDIR)/tb_$$n.err; exit 1; }; \
	done; \
	echo ok treebad; \
	echo "==== checkptr ===="; \
	$(OUTDIR)/paslangc -checkptr -o $(BUILDDIR)/cp_chk testdata/checkptr.paslang; \
	set +e; $(BUILDDIR)/cp_chk > $(BUILDDIR)/cp_chk.got 2> $(BUILDDIR)/cp_chk.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	printf 'inside 3\nviews 0 2 0\nbefore\n' | diff - $(BUILDDIR)/cp_chk.got; \
	grep -q 'paslang: pointer outside its object at line 35' $(BUILDDIR)/cp_chk.err; \
	$(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/cp_chk-arm testdata/checkptr.paslang; \
	set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/cp_chk-arm > $(BUILDDIR)/cp_chk-arm.got 2> $(BUILDDIR)/cp_chk-arm.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	printf 'inside 3\nviews 0 2 0\nbefore\n' | diff - $(BUILDDIR)/cp_chk-arm.got; \
	grep -q 'paslang: pointer outside its object at line 35' $(BUILDDIR)/cp_chk-arm.err; \
	for t in cparith cpderef cpindex; do \
	  $(OUTDIR)/paslangc -checkptr -o $(BUILDDIR)/fatal_$$t testdata/fatal/$$t.paslang; \
	  set +e; $(BUILDDIR)/fatal_$$t > $(BUILDDIR)/fatal_$$t.got 2> $(BUILDDIR)/fatal_$$t.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t.got; \
	  grep -q 'paslang: pointer outside its object at line 17' $(BUILDDIR)/fatal_$$t.err; \
	  $(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/fatal_$$t-arm testdata/fatal/$$t.paslang; \
	  set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/fatal_$$t-arm > $(BUILDDIR)/fatal_$$t-arm.got 2> $(BUILDDIR)/fatal_$$t-arm.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  grep -q 'paslang: pointer outside its object at line 17' $(BUILDDIR)/fatal_$$t-arm.err; \
	done; \
	$(OUTDIR)/paslangc -checkptr -o $(BUILDDIR)/fatal_cpstrview testdata/fatal/cpstrview.paslang; \
	set +e; $(BUILDDIR)/fatal_cpstrview > $(BUILDDIR)/fatal_cpstrview.got 2> $(BUILDDIR)/fatal_cpstrview.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_cpstrview.got; \
	grep -q 'paslang: pointer outside its object at line 21' $(BUILDDIR)/fatal_cpstrview.err; \
	$(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/fatal_cpstrview-arm testdata/fatal/cpstrview.paslang; \
	set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/fatal_cpstrview-arm > $(BUILDDIR)/fatal_cpstrview-arm.got 2> $(BUILDDIR)/fatal_cpstrview-arm.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_cpstrview-arm.got; \
	grep -q 'paslang: pointer outside its object at line 21' $(BUILDDIR)/fatal_cpstrview-arm.err; \
	for t in ptrarith ptrtyped memview ptrsafe gcbasic pchar narrowmem cpwalk ptrreach strview strshrink jsonlang jsonbind1 jsonbind2; do \
	  $(OUTDIR)/paslangc -checkptr -o $(BUILDDIR)/cpok_$$t testdata/$$t.paslang; \
	  $(BUILDDIR)/cpok_$$t > $(BUILDDIR)/cpok_$$t.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/cpok_$$t.got; \
	done; \
	$(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/cpok_jsonlang-arm testdata/jsonlang.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/cpok_jsonlang-arm > $(BUILDDIR)/cpok_jsonlang-arm.got; \
	diff -u testdata/jsonlang.out $(BUILDDIR)/cpok_jsonlang-arm.got; \
	$(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/cpok_cpwalk-arm testdata/cpwalk.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/cpok_cpwalk-arm > $(BUILDDIR)/cpok_cpwalk-arm.got; \
	diff -u testdata/cpwalk.out $(BUILDDIR)/cpok_cpwalk-arm.got; \
	$(OUTDIR)/paslangc -checkptr -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/cpok_strview-arm testdata/strview.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/cpok_strview-arm > $(BUILDDIR)/cpok_strview-arm.got; \
	diff -u testdata/strview.out $(BUILDDIR)/cpok_strview-arm.got; \
	grep -q 'call rt_ptrfrom' $(BUILDDIR)/cp_chk.s; \
	grep -q 'call rt_ptrarith' $(BUILDDIR)/cp_chk.s; \
	grep -qE '^[[:space:]]+bl[[:space:]]+rt_ptrfrom' $(BUILDDIR)/cp_chk-arm.s; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/cp_free testdata/cpwalk.paslang; \
	if grep -qE '^[[:space:]]+(call|bl)[[:space:]]+rt_ptr(chk|arith|from)' $(BUILDDIR)/cp_free.s; then echo "cp_free.s calls a pointer check without -checkptr"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/cp_free-arm testdata/cpwalk.paslang; \
	if grep -qE '^[[:space:]]+(call|bl)[[:space:]]+rt_ptr(chk|arith|from)' $(BUILDDIR)/cp_free-arm.s; then echo "cp_free-arm.s calls a pointer check without -checkptr"; exit 1; fi; \
	$(OUTDIR)/paslangc -checkptr testdata/units/safeu.paslang; \
	grep -q '^CHECKPTR$$' $(BUILDDIR)/safeu.pi; \
	$(OUTDIR)/paslangc testdata/units/safeu.paslang; \
	if grep -q '^CHECKPTR$$' $(BUILDDIR)/safeu.pi; then echo "safeu.pi says CHECKPTR without -checkptr"; exit 1; fi; \
	echo ok checkptr
	@set -e; \
	: SQLite files the C library writes read as it reads them, P403; \
	python3 -I scripts/sqlfixtures.py $(BUILDDIR)/sqlfx; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlread testdata/sqlread.paslang; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/sqlread0 testdata/sqlread.paslang; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/sqlread-base testdata/sqlread.paslang; \
	for d in p512 p1024 p4096 p8192 p65536 big wr u16le u16be nocase free; do \
	  $(BUILDDIR)/sqlread $(BUILDDIR)/sqlfx/$$d.db > $(BUILDDIR)/sqlfx/$$d.got; \
	  cmp $(BUILDDIR)/sqlfx/$$d.exp $(BUILDDIR)/sqlfx/$$d.got; \
	done; \
	for d in p512 p65536 wr u16be nocase free; do \
	  $(BUILDDIR)/sqlread0 $(BUILDDIR)/sqlfx/$$d.db > $(BUILDDIR)/sqlfx/$$d.got0; \
	  cmp $(BUILDDIR)/sqlfx/$$d.exp $(BUILDDIR)/sqlfx/$$d.got0; \
	  $(BUILDDIR)/sqlread-base $(BUILDDIR)/sqlfx/$$d.db > $(BUILDDIR)/sqlfx/$$d.gotb; \
	  cmp $(BUILDDIR)/sqlfx/$$d.exp $(BUILDDIR)/sqlfx/$$d.gotb; \
	done; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 $(BUILDDIR)/sqlread0 $(BUILDDIR)/sqlfx/p1024.db > $(BUILDDIR)/sqlfx/p1024.gotgc; \
	cmp $(BUILDDIR)/sqlfx/p1024.exp $(BUILDDIR)/sqlfx/p1024.gotgc; \
	$(BUILDDIR)/sqlread $(BUILDDIR)/sqlfx/empty.db | grep -qx 'pagesize 4096 encoding 1 userversion 0'; \
	$(BUILDDIR)/sqlread $(BUILDDIR)/sqlfx/notadb.db notadb | grep -qx 'notadb 26 26 file is not a database'; \
	$(BUILDDIR)/sqlread x memory | grep -qx 'memory pages 0 objects 0'; \
	python3 -I scripts/check_sqllock.py $(BUILDDIR)/sqlread $(BUILDDIR)/sqlfx/wr.db; \
	echo ok sqlread
	@set -e; \
	: a unit item nothing reaches leaves the program, P417, and SQLite is the library unit sqlite, P418; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gc_hello testdata/hello.paslang; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gc_sqlnone testdata/sqlnone.paslang; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/gc_sqluses testdata/sqluses.paslang; \
	python3 -I scripts/check_gcsections.py $(BUILDDIR)/gc_hello $(BUILDDIR)/gc_sqlnone $(BUILDDIR)/gc_sqluses; \
	$(BUILDDIR)/gc_sqlnone | grep -qx 'names sqlite, reaches none of it'; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/gc_sqlnouses testdata/sqlnouses.paslang > $(BUILDDIR)/gc_sqlnouses.err 2>&1; then \
	  echo 'sqlnouses: TSqlite with no uses sqlite should not compile'; exit 1; \
	fi; \
	grep -qF 'unknown type TSqlite at 7:7' $(BUILDDIR)/gc_sqlnouses.err; \
	echo ok gcsections
	@set -e; \
	: SQL read as the SQLite parser reads it, P404; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlparse testdata/sqlparse.paslang; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/sqlparse0 testdata/sqlparse.paslang; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/sqlparse-base testdata/sqlparse.paslang; \
	$(BUILDDIR)/sqlparse testdata/sqlparse.sql > $(BUILDDIR)/sqlparse.got; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse.got; \
	$(BUILDDIR)/sqlparse0 testdata/sqlparse.sql > $(BUILDDIR)/sqlparse.got0; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse.got0; \
	$(BUILDDIR)/sqlparse-base testdata/sqlparse.sql > $(BUILDDIR)/sqlparse.gotb; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse.gotb; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 $(BUILDDIR)/sqlparse0 testdata/sqlparse.sql > $(BUILDDIR)/sqlparse.gotgc; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse.gotgc; \
	echo ok sqlparse
	@set -e; \
	: SQLite whole, P405: every script of testdata/sqlite through the C interface as SQLite 3.54.1 answers it, on UTF-8 and UTF-16 databases, and its corpora; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlapi testdata/sqlapi.paslang; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/sqlapi0 testdata/sqlapi.paslang; \
	python3 -I scripts/check_sqlapi.py $(BUILDDIR)/sqlapi $(BUILDDIR)/sqlapi.d --corpus --jobs $(SQLAPI_JOBS); \
	python3 -I scripts/check_sqlapi.py $(BUILDDIR)/sqlapi0 $(BUILDDIR)/sqlapi0.d; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 python3 -I scripts/check_sqlapi.py $(BUILDDIR)/sqlapi0 $(BUILDDIR)/sqlapi0gc.d --only d1,j1,w2,v2,fn1,coll1; \
	: P411: the math functions on 20000 arguments each as SQLite on glibc 2.44 answers them, the FMA instruction and the integer FMA; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlmath testdata/sqlmath.paslang; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/sqlmath0 testdata/sqlmath.paslang; \
	$(BUILDDIR)/sqlmath > $(BUILDDIR)/sqlmath.got; \
	cmp testdata/sqlmath.out $(BUILDDIR)/sqlmath.got; \
	PASLANG_CPU=base $(BUILDDIR)/sqlmath > $(BUILDDIR)/sqlmath.gotb; \
	cmp testdata/sqlmath.out $(BUILDDIR)/sqlmath.gotb; \
	$(BUILDDIR)/sqlmath0 > $(BUILDDIR)/sqlmath.got0; \
	cmp testdata/sqlmath.out $(BUILDDIR)/sqlmath.got0; \
	: the unit beside the system SQLite on the same files, read back, killed in a commit, at once, checkpoints, a million rows; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlcompat testdata/sqlcompat.paslang; \
	python3 -I scripts/check_sqlite.py $(BUILDDIR)/sqlcompat $(BUILDDIR)/sqlcompat.d; \
	: routines on one connection and on one file, Regla 11; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqlroutines testdata/sqlroutines.paslang; \
	rm -f $(BUILDDIR)/sqlroutines.db $(BUILDDIR)/sqlroutines.db-wal $(BUILDDIR)/sqlroutines.db-shm; \
	$(BUILDDIR)/sqlroutines $(BUILDDIR)/sqlroutines.db > $(BUILDDIR)/sqlroutines.got; \
	cmp testdata/sqlroutines.out $(BUILDDIR)/sqlroutines.got; \
	: sqlite transactions on a file of two connections, a second write lock and a COMMIT under a reader, SQLITE_BUSY, P623; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqltx testdata/sqltx.paslang; \
	rm -f $(BUILDDIR)/sqltx.db $(BUILDDIR)/sqltx.db-journal; \
	$(BUILDDIR)/sqltx $(BUILDDIR)/sqltx.db > $(BUILDDIR)/sqltxfile.got; \
	cmp testdata/sqltxfile.out $(BUILDDIR)/sqltxfile.got; \
	echo ok sqlapi
	@set -e; \
	: P498: a constant for a constructor var parameter is refused with its line, on both machines; \
	for target in amd64 arm64; do \
	  if $(OUTDIR)/paslangc -target $$target -o $(BUILDDIR)/ctorconst-$$target testdata/varbad/ctorconst.paslang >$(BUILDDIR)/ctorconst-$$target.err 2>&1; then echo "ctorconst should fail"; exit 1; fi; \
	  grep -qF 'a var or out parameter needs a variable, not a value at 19:23' $(BUILDDIR)/ctorconst-$$target.err; \
	done
	@set -e; \
	: P507: the order of unsigned words written with the sign flipped is one compare and an unsigned condition on both machines, no constant loaded and no xor; \
	python3 -I scripts/gen_ult.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/ult_s testdata/ult.paslang; \
	sed -n '/^p_f[.]0_4_vars:/,/cfi_endproc/p' $(BUILDDIR)/ult_s.s > $(BUILDDIR)/ult_vars.s; \
	grep -q 'cmovbq ' $(BUILDDIR)/ult_vars.s; \
	grep -q 'setb %al' $(BUILDDIR)/ult_vars.s; \
	test $$(grep -c 'movabsq' $(BUILDDIR)/ult_vars.s) -eq 0; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/ult_a testdata/ult.paslang; \
	sed -n '/^p_f[.]0_4_vars:/,/cfi_endproc/p' $(BUILDDIR)/ult_a.s > $(BUILDDIR)/ult_avars.s; \
	grep -q 'csel x[0-9]*, x[0-9]*, x[0-9]*, lo$$' $(BUILDDIR)/ult_avars.s; \
	grep -q 'cset x[0-9]*, hs$$' $(BUILDDIR)/ult_avars.s; \
	test $$(grep -c ' eor ' $(BUILDDIR)/ult_avars.s) -eq 0; \
	echo ok ult
	@set -e; \
	: P508: AddCarry and SubBorrow with operands the registers take are an adc or sbb on the pool with the carry in the flag and no push of an operand on both machines, testdata/carry is what scripts/gen_carry.py writes; \
	python3 -I scripts/gen_carry.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/carry_s testdata/carry.paslang; \
	sed -n '/^p_f[.]0_9_f_local_0:/,/cfi_endproc/p' $(BUILDDIR)/carry_s.s > $(BUILDDIR)/carry_f.s; \
	grep -q 'adcq ' $(BUILDDIR)/carry_f.s; \
	grep -q 'negq ' $(BUILDDIR)/carry_f.s; \
	sed -n '/^p_f[.]0_8_f_word_0:/,/cfi_endproc/p' $(BUILDDIR)/carry_s.s > $(BUILDDIR)/carry_w.s; \
	test $$(grep -c 'setc %cl' $(BUILDDIR)/carry_w.s) -eq $$(grep -c 'movzbl %cl, %ecx' $(BUILDDIR)/carry_w.s); \
	sed -n '/^p_f[.]0_6_m_drop:/,/cfi_endproc/p' $(BUILDDIR)/carry_s.s > $(BUILDDIR)/carry_d.s; \
	grep -q 'adcq ' $(BUILDDIR)/carry_d.s; \
	test $$(grep -c 'pushq %rax' $(BUILDDIR)/carry_d.s) -eq 0; \
	test $$(grep -c 'pushq %rax' $(BUILDDIR)/carry_f.s) -eq 0; \
	test $$(grep -c 'movq %rsi, %rax' $(BUILDDIR)/carry_f.s) -eq 0; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/carry_a testdata/carry.paslang; \
	sed -n '/^p_f[.]0_9_f_local_0:/,/cfi_endproc/p' $(BUILDDIR)/carry_a.s > $(BUILDDIR)/carry_af.s; \
	grep -q 'adcs x' $(BUILDDIR)/carry_af.s; \
	grep -q 'cset x1, cs' $(BUILDDIR)/carry_af.s; \
	sed -n '/^p_f[.]0_6_m_drop:/,/cfi_endproc/p' $(BUILDDIR)/carry_a.s > $(BUILDDIR)/carry_ad.s; \
	grep -q 'adcs x' $(BUILDDIR)/carry_ad.s; \
	test $$(grep -c 'str x0, .sp, #-16' $(BUILDDIR)/carry_ad.s) -eq 0; \
	test $$(grep -c 'str x0, .sp, #-16' $(BUILDDIR)/carry_af.s) -eq 0; \
	echo ok carry
	@set -e; \
	: P509: FunnelLeft and FunnelRight with operands the registers take are worked out without the stack, and a count the compiler proves to lie in 0 to 63 needs no test on both machines, testdata/funnel is what scripts/gen_funnel.py writes; \
	python3 -I scripts/gen_funnel.py --check; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/funnel_s testdata/funnel.paslang; \
	sed -n '/^p_f[.]0_7_s_safel:/,/cfi_endproc/p' $(BUILDDIR)/funnel_s.s > $(BUILDDIR)/funnel_l.s; \
	grep -q 'shldq %cl, %rdx, %rax' $(BUILDDIR)/funnel_l.s; \
	test $$(grep -c 'cmpq $$64, %rcx' $(BUILDDIR)/funnel_l.s) -eq 0; \
	test $$(grep -c 'testq %rcx, %rcx' $(BUILDDIR)/funnel_l.s) -eq 0; \
	test $$(grep -c 'pushq %rax' $(BUILDDIR)/funnel_l.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_safer:/,/cfi_endproc/p' $(BUILDDIR)/funnel_s.s > $(BUILDDIR)/funnel_r.s; \
	grep -q 'shrdq %cl, %rax, %rdx' $(BUILDDIR)/funnel_r.s; \
	test $$(grep -c 'cmpq $$64, %rcx' $(BUILDDIR)/funnel_r.s) -eq 0; \
	test $$(grep -c 'pushq %rax' $(BUILDDIR)/funnel_r.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_widel:/,/cfi_endproc/p' $(BUILDDIR)/funnel_s.s > $(BUILDDIR)/funnel_w.s; \
	grep -q 'cmpq $$64, %rcx' $(BUILDDIR)/funnel_w.s; \
	sed -n '/^p_f[.]0_7_s_byter:/,/cfi_endproc/p' $(BUILDDIR)/funnel_s.s > $(BUILDDIR)/funnel_b.s; \
	test $$(grep -c 'cmpq $$64, %rcx' $(BUILDDIR)/funnel_b.s) -eq 0; \
	test $$(grep -c 'testq %rcx, %rcx' $(BUILDDIR)/funnel_b.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_byteu:/,/cfi_endproc/p' $(BUILDDIR)/funnel_s.s > $(BUILDDIR)/funnel_u.s; \
	grep -q 'cmpq $$64, %rcx' $(BUILDDIR)/funnel_u.s; \
	$(OUTDIR)/paslangc -target arm64 -inline 0 -o $(BUILDDIR)/funnel_x testdata/funnel.paslang; \
	sed -n '/^p_f[.]0_7_s_safel:/,/cfi_endproc/p' $(BUILDDIR)/funnel_x.s > $(BUILDDIR)/funnel_xl.s; \
	grep -q 'mvn x10, x1' $(BUILDDIR)/funnel_xl.s; \
	test $$(grep -c 'cmp x1, #64' $(BUILDDIR)/funnel_xl.s) -eq 0; \
	test $$(grep -c 'str x0, .sp, #-16' $(BUILDDIR)/funnel_xl.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_safer:/,/cfi_endproc/p' $(BUILDDIR)/funnel_x.s > $(BUILDDIR)/funnel_xr.s; \
	grep -q 'mvn x10, x1' $(BUILDDIR)/funnel_xr.s; \
	test $$(grep -c 'cmp x1, #64' $(BUILDDIR)/funnel_xr.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_widel:/,/cfi_endproc/p' $(BUILDDIR)/funnel_x.s > $(BUILDDIR)/funnel_xw.s; \
	grep -q 'cmp x1, #64' $(BUILDDIR)/funnel_xw.s; \
	sed -n '/^p_f[.]0_7_s_byter:/,/cfi_endproc/p' $(BUILDDIR)/funnel_x.s > $(BUILDDIR)/funnel_xb.s; \
	test $$(grep -c 'cmp x1, #64' $(BUILDDIR)/funnel_xb.s) -eq 0; \
	test $$(grep -c 'cmp x1, #0' $(BUILDDIR)/funnel_xb.s) -eq 0; \
	sed -n '/^p_f[.]0_7_s_byteu:/,/cfi_endproc/p' $(BUILDDIR)/funnel_x.s > $(BUILDDIR)/funnel_xu.s; \
	grep -q 'cmp x1, #64' $(BUILDDIR)/funnel_xu.s; \
	echo ok funnel
	@set -e; \
	: P510: the variables of a routine with no call and more than eight of them whose lives do not meet share a slot, and so does a routine that calls or has few keep one each, testdata/slots is what scripts/gen_slots.py writes; \
	python3 -I scripts/gen_slots.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/slots_s testdata/slots.paslang; \
	test $$(sed -n 's/^\.set \.Lfrp_f[.]0_5_rwide, //p' $(BUILDDIR)/slots_s.s) -le 128; \
	test $$(sed -n 's/^\.set \.Lfrp_f[.]0_3_r08, //p' $(BUILDDIR)/slots_s.s) -ge 200; \
	test $$(sed -n 's/^\.set \.Lfrp_f[.]0_3_r11, //p' $(BUILDDIR)/slots_s.s) -ge 96; \
	test $$(sed -n 's/^\.set \.Lfrp_f[.]0_3_r17, //p' $(BUILDDIR)/slots_s.s) -ge 128; \
	echo ok slots
	@set -e; \
	: P230: a loop of integer arithmetic alone whose expressions need the pool one register deep keeps a variable in rdi too, and one whose expressions need two, or that holds a conditional move, keeps the pool it had, testdata/regs is what scripts/gen_regs.py writes; \
	python3 -I scripts/gen_regs.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/regs_s testdata/regs.paslang; \
	sed -n '/^p_f[.]0_5_mixer:/,/cfi_endproc/p' $(BUILDDIR)/regs_s.s > $(BUILDDIR)/regs_m.s; \
	test $$(grep -c '%rdi' $(BUILDDIR)/regs_m.s) -ge 4; \
	sed -n '/^p_f[.]0_8_deeploop:/,/cfi_endproc/p' $(BUILDDIR)/regs_s.s > $(BUILDDIR)/regs_p.s; \
	test $$(grep -c 'movq %rsi, %rax' $(BUILDDIR)/regs_p.s) -eq 0; \
	sed -n '/^p_f[.]0_7_selloop:/,/cfi_endproc/p' $(BUILDDIR)/regs_s.s > $(BUILDDIR)/regs_c.s; \
	: SelLoop selects a3 when a1 exceeds a2. Its limit is 100 and needs no conditional move for a run end; \
	grep -q '^  cmovgq ' $(BUILDDIR)/regs_c.s; \
	grep -A1 -F '  cmpq $$100, %r' $(BUILDDIR)/regs_c.s | grep -q '^  jl '; \
	test $$(grep -c '^  cmovbq ' $(BUILDDIR)/regs_c.s) -eq 0; \
	echo ok regs
	@set -e; \
	: P530: the Huffman codes of the deflater are whole for every table of frequencies, within their limit and with a length for each symbol, testdata/flatelen is what scripts/gen_flatelen.py writes; \
	python3 -I scripts/gen_flatelen.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/flatelen_s testdata/flatelen.paslang; \
	$(BUILDDIR)/flatelen_s | cmp - testdata/flatelen.out; \
	echo ok flatelen
	@set -e; \
	: P531: a small routine with a Double a loop works on has a frame and the Double in an xmm register and no move between it and a general one, one without a loop keeps its frame off, testdata/dloop is what scripts/gen_dloop.py writes; \
	python3 -I scripts/gen_dloop.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/dloop_s testdata/dloop.paslang; \
	for r in hornerplain hornerfma resultloop sumloop doublecount; do \
	  sed -n "/^p_f[.]0_$${#r}_$$r:/,/cfi_endproc/p" $(BUILDDIR)/dloop_s.s > $(BUILDDIR)/dloop_r.s; \
	  test $$(grep -c 'movq %r[a-z0-9]*, %xmm' $(BUILDDIR)/dloop_r.s) -eq 0; \
	  test $$(grep -c 'movq %xmm[0-9]*, %r' $(BUILDDIR)/dloop_r.s) -eq 0; \
	  grep -q 'pushq %rbp' $(BUILDDIR)/dloop_r.s; \
	done; \
	sed -n '/^p_f[.]0_6_noloop:/,/cfi_endproc/p' $(BUILDDIR)/dloop_s.s > $(BUILDDIR)/dloop_n.s; \
	test $$(grep -c 'pushq %rbp' $(BUILDDIR)/dloop_n.s) -eq 0; \
	echo ok dloop
	@set -e; \
	: P532: Adler-32 takes eight bytes a step with the sums of 64 bits and one modulo a mebibyte, testdata/adler is what scripts/gen_adler.py writes and its expected output is zlib.adler32 of the same data, the linked routine holds the multiplication that adds the four lanes; \
	python3 -I scripts/gen_adler.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/adler testdata/adler.paslang; \
	$(BUILDDIR)/adler | diff -u testdata/adler.out -; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/adler | awk '/<p_f[.]7_pashash10_pasadler32>:/,/ret/' | grep -q 'movabs \$$0x1000100010001'; \
	echo ok adler
	@set -e; \
	: P534: dates are split by the 400-year cycle of the Go time package and the ISO forms are written in one string, testdata/civil is what scripts/gen_civil.py writes and its expected output is worked out by Python integers with the days from civil algorithm of Howard Hinnant after a check against datetime; \
	python3 -I scripts/gen_civil.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/civil testdata/civil.paslang; \
	$(BUILDDIR)/civil | diff -u testdata/civil.out -; \
	echo ok civil
	@set -e; \
	: P535: a write to a var or out parameter of a word type goes through the address its slot holds with no push and pop and no move through r11, testdata/outw is what scripts/gen_outw.py writes and its expected output is worked out by Python integers wrapped to each width; \
	python3 -I scripts/gen_outw.py --check; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/outw_s testdata/outw.paslang; \
	$(BUILDDIR)/outw_s | diff -u testdata/outw.out -; \
	for t in byte int16 uint32 integer; do \
	  for r in set inc two; do \
	    sed -n "/^p_f[.]0_$$(( $${#r} + $${#t} ))_$$r$$t:/,/cfi_endproc/p" $(BUILDDIR)/outw_s.s > $(BUILDDIR)/outw_r.s; \
	    test -s $(BUILDDIR)/outw_r.s; \
	    test $$(grep -c 'pushq %rax\|popq %rcx\|r11\|movq %rsi, %rax' $(BUILDDIR)/outw_r.s) -eq 0 || { echo "$$r$$t writes through the stack, r11 or rax"; exit 1; }; \
	  done; \
	  sed -n "/^p_f[.]0_$$(( 4 + $${#t} ))_loop$$t:/,/cfi_endproc/p" $(BUILDDIR)/outw_s.s > $(BUILDDIR)/outw_r.s; \
	  test -s $(BUILDDIR)/outw_r.s; \
	  test $$(grep -c 'pushq %rax\|popq %rcx' $(BUILDDIR)/outw_r.s) -eq 0 || { echo "loop$$t writes through the stack"; exit 1; }; \
	done; \
	echo ok outw
	@set -e; \
	: P536: a division or modulo by a constant of a value that cannot be negative is a shift or a mask or one multiplication and a shift with no sign correction, testdata/divnn is what scripts/gen_divnn.py writes and its expected output is worked out by Python integers; \
	python3 -I scripts/gen_divnn.py --check; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/divnn_s testdata/divnn.paslang; \
	$(BUILDDIR)/divnn_s | diff -u testdata/divnn.out -; \
	for r in dsmall rsmall dpow rpow dwide rwide dbyte; do \
	  sed -n "/^p_f[.]0_$${#r}_$$r:/,/cfi_endproc/p" $(BUILDDIR)/divnn_s.s > $(BUILDDIR)/divnn_r.s; \
	  test -s $(BUILDDIR)/divnn_r.s; \
	  test $$(grep -c 'sarq $$63' $(BUILDDIR)/divnn_r.s) -eq 0 || { echo "$$r keeps the sign correction"; exit 1; }; \
	done; \
	for r in dneg rneg; do \
	  sed -n "/^p_f[.]0_$${#r}_$$r:/,/cfi_endproc/p" $(BUILDDIR)/divnn_s.s > $(BUILDDIR)/divnn_r.s; \
	  test $$(grep -c 'sarq $$63' $(BUILDDIR)/divnn_r.s) -ge 1 || { echo "$$r lost its sign correction"; exit 1; }; \
	done; \
	sed -n '/^p_f[.]0_6_dsmall:/,/cfi_endproc/p' $(BUILDDIR)/divnn_s.s > $(BUILDDIR)/divnn_r.s; \
	test $$(grep -c 'imulq' $(BUILDDIR)/divnn_r.s) -eq 1; \
	test $$(grep -c 'sarq' $(BUILDDIR)/divnn_r.s) -eq 0; \
	sed -n '/^p_f[.]0_4_dpow:/,/cfi_endproc/p' $(BUILDDIR)/divnn_s.s > $(BUILDDIR)/divnn_r.s; \
	test $$(grep -c 'imulq' $(BUILDDIR)/divnn_r.s) -eq 0; \
	echo ok divnn
	@set -e; \
	: P538: Sin Cos Exp Ln and ArcTan are the functions of the Go math package in the core unit pasmath and the runtime entries jump into it, testdata/mathgo is what scripts/gen_mathgo.py writes and its expected output is those algorithms worked out in Python floats operation for operation; \
	python3 -I scripts/gen_mathgo.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/mathgo testdata/mathgo.paslang; \
	$(BUILDDIR)/mathgo | diff -u testdata/mathgo.out -; \
	for f in passin pascos pasexp pasln pasatan; do \
	  grep -qE "(jb|jmp) p_f[.]7_pasmath$${#f}_$$f$$" $(BUILDDIR)/mathgo.s; \
	done; \
	echo ok mathgo
	@set -e; \
	: P540: a function of Doubles that calls nothing and has no loop keeps them in xmm8 and up with no frame, testdata/dflat is what scripts/gen_dflat.py writes and its expected output is worked out in Python floats; \
	python3 -I scripts/gen_dflat.py --check; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/dflat_s testdata/dflat.paslang; \
	$(BUILDDIR)/dflat_s | diff -u testdata/dflat.out -; \
	for r in hu hp he ht hf hz hx hq hy hi hk hc hj hb hl hn hv f0 f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12 f13 f14 f15 f16 f17 f18 f19 f20 f21 f22 f23 f24 f25 f26 f27 f28 f29; do \
	  sed -n "/^p_f[.]0_$${#r}_$$r:/,/cfi_endproc/p" $(BUILDDIR)/dflat_s.s > $(BUILDDIR)/dflat_r.s; \
	  test -s $(BUILDDIR)/dflat_r.s; \
	  test $$(grep -c '(%rbp)' $(BUILDDIR)/dflat_r.s) -eq 0 || { echo "$$r has a frame"; exit 1; }; \
	  grep -q '%xmm8' $(BUILDDIR)/dflat_r.s || { echo "$$r keeps no Double in xmm8"; exit 1; }; \
	done; \
	for r in hv ht hf; do \
	  sed -n "/^p_f[.]0_$${#r}_$$r:/,/cfi_endproc/p" $(BUILDDIR)/dflat_s.s > $(BUILDDIR)/dflat_r.s; \
	  test $$(grep -c 'movq %rax, %xmm0' $(BUILDDIR)/dflat_r.s) -eq 0 || { echo "$$r carries a Double through rax into xmm0"; exit 1; }; \
	  test $$(grep -c 'movq %xmm0, %rax' $(BUILDDIR)/dflat_r.s) -eq 0 || { echo "$$r carries a Double through rax out of xmm0"; exit 1; }; \
	done; \
	sed -n '/^p_f[.]0_2_hb:/,/cfi_endproc/p' $(BUILDDIR)/dflat_s.s > $(BUILDDIR)/dflat_r.s; \
	test $$(grep -c '%xmm' $(BUILDDIR)/dflat_r.s) -eq 2 || { echo "hb takes its result through an xmm register"; exit 1; }; \
	sed -n '/^p_f[.]0_2_hq:/,/cfi_endproc/p' $(BUILDDIR)/dflat_s.s > $(BUILDDIR)/dflat_r.s; \
	grep -q '%xmm15' $(BUILDDIR)/dflat_r.s || { echo "hq with eight Doubles does not use xmm15"; exit 1; }; \
	sed -n '/^p_f[.]0_2_hm:/,/cfi_endproc/p' $(BUILDDIR)/dflat_s.s > $(BUILDDIR)/dflat_r.s; \
	test $$(grep -c '(%rbp)' $(BUILDDIR)/dflat_r.s) -ge 1 || { echo "hm with nine Doubles has no frame"; exit 1; }; \
	python3 -I scripts/check_dflat_loc.py $(BUILDDIR)/dflat_s; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/dflat_a testdata/dflat.paslang; \
	readelf --debug-dump=loc $(BUILDDIR)/dflat_a > $(BUILDDIR)/dflat_aloc.txt 2>&1; \
	grep -q 'DW_OP_regx: 72 (' $(BUILDDIR)/dflat_aloc.txt || { echo "dflat arm64: d8 is not DW_OP_regx 72 in the location lists"; exit 1; }; \
	if grep -q 'end of data' $(BUILDDIR)/dflat_aloc.txt; then echo "dflat arm64: a location list readelf cannot read"; exit 1; fi; \
	echo ok dflat
	@set -e; \
	: P542: Abs and the negation of a Double are one andpd or xorpd on the register and a sum or a product with a constant or a variable on its left takes two registers however deep it is, testdata/signs is what scripts/gen_signs.py writes and its expected output is worked out in Python floats; \
	python3 -I scripts/gen_signs.py --check; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/signs_s testdata/signs.paslang; \
	$(BUILDDIR)/signs_s | diff -u testdata/signs.out -; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/signs_a testdata/signs.paslang; \
	python3 -I scripts/check_signs.py $(BUILDDIR)/signs_s.s $(BUILDDIR)/signs_a.s $(BUILDDIR)/pasmath.s; \
	echo ok signs
	@set -e; \
	: P256: the stacks of routines that finish or move are kept for the next growth, each size in a list of its own with a lock of its own, a routine that finished has its first stack again, and the stacks of two routines are adjusted at the same time with no lock, testdata/stackpool is what scripts/gen_stackpool.py writes and its expected output is worked out in Python; \
	python3 -I scripts/gen_stackpool.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/stackpool_s testdata/stackpool.paslang; \
	$(BUILDDIR)/stackpool_s | diff -u testdata/stackpool.out -; \
	grep -q '^rt_stackfree:' $(BUILDDIR)/stackpool_s.s; \
	if grep -q 'rt_nslock' $(BUILDDIR)/stackpool_s.s; then echo "stackpool: the adjust of a stack is under a lock"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/stackpool_a testdata/stackpool.paslang; \
	grep -q '^rt_stackfree:' $(BUILDDIR)/stackpool_a.s; \
	if grep -q 'rt_nslock' $(BUILDDIR)/stackpool_a.s; then echo "stackpool: the adjust of a stack is under a lock on arm64"; exit 1; fi; \
	echo ok stackpool
	@set -e; \
	: P449: the deflater writes the bytes of the compress/flate package of Go at every level, a text in one write and in pieces with flushes between and cuts at the limits of the windows and the blocks, scripts/flate_gocheck.py compares what testdata/flatec writes with Go when go is there, and a writer fed a few bytes holds a few thousand of memory; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/flatec_go testdata/flatec.paslang; \
	if command -v go > /dev/null 2>&1; then \
	  GOCACHE=$$PWD/$(BUILDDIR)/gocache python3 -I scripts/flate_gocheck.py $(BUILDDIR)/flatec_go; \
	else \
	  echo "no go: the streams are not compared with Go's"; \
	fi; \
	$(BUILDDIR)/flatec_go | tail -1 | grep -qx 'bad 0'; \
	echo ok flatego
	@set -e; \
	: P547: the steps of Md5Blocks are written with what depends on the previous result last and the functions in the fewest operations, testdata/md5lens is what scripts/gen_md5lens.py writes and its expected output is hashlib.md5 of the same data for every length to 140 and some longer, and the linked routine has 32 not instructions where the old form had 48; \
	python3 -I scripts/gen_md5lens.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/md5lens testdata/md5lens.paslang; \
	$(BUILDDIR)/md5lens | diff -u testdata/md5lens.out -; \
	n=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/md5lens | awk '/<p_f[.]7_pashash9_md5blocks>:/,/ret/' | grep -cE '[[:space:]]not[[:space:]]') || true; \
	[ "$$n" -le 32 ] || { echo "md5lens: Md5Blocks has $$n not instructions"; exit 1; }; \
	echo ok md5lens
	@set -e; \
	: P549: Crc32 and Crc32c on the base processor take eight bytes a step with eight tables each, testdata/crclens is what scripts/gen_crclens.py writes and its expected output is zlib.crc32 and the CRC-32C of RFC 3720 bit by bit, and the routine linked into a program for the base processor has the shifts of its eight lookups; \
	python3 -I scripts/gen_crclens.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/crclens testdata/crclens.paslang; \
	$(BUILDDIR)/crclens | diff -u testdata/crclens.out -; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/crclens_b testdata/crclens.paslang; \
	$(BUILDDIR)/crclens_b | diff -u testdata/crclens.out -; \
	n=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/crclens_b | awk '/<p_f[.]7_pashash10_crc32plain>:/,/ret/' | grep -c 'shr') || true; \
	[ "$$n" -ge 14 ] || { echo "crclens: Crc32Plain has $$n shifts"; exit 1; }; \
	echo ok crclens
	@set -e; \
	: P550: Keccak-f runs two rounds a step of its loop with theta taken into rho and pi, a plane of chi at a time and the column parities taken as the lanes are made, testdata/sha3lens is what scripts/gen_sha3lens.py writes and its expected output is hashlib sha3_224 to sha3_512 of the same data, and the linked routine has the rotates of two rounds; \
	python3 -I scripts/gen_sha3lens.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sha3lens testdata/sha3lens.paslang; \
	$(BUILDDIR)/sha3lens | diff -u testdata/sha3lens.out -; \
	n=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/sha3lens | awk '/<p_f[.]7_pashash7_keccakf>:/,/ret/' | grep -cE '[[:space:]]rol[qdl]?[[:space:]]') || true; \
	[ "$$n" -ge 50 ] || { echo "sha3lens: KeccakF has $$n rotates"; exit 1; }; \
	echo ok sha3lens
	@set -e; \
	: P551: SHA-384 and SHA-512 on amd64 with AVX2 and BMI2 run the rounds on RORX with the message schedule in XMM registers spread between them, testdata/sha512lens is what scripts/gen_sha512lens.py writes and its expected output is hashlib sha384 and sha512 and the hmac of both for the same data, and a program for the x86-64-v3 level has the RORX of the 80 rounds where one for the base level has none; \
	python3 -I scripts/gen_sha512lens.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sha512lens testdata/sha512lens.paslang; \
	$(BUILDDIR)/sha512lens | diff -u testdata/sha512lens.out -; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/sha512lens_v testdata/sha512lens.paslang; \
	$(BUILDDIR)/sha512lens_v | diff -u testdata/sha512lens.out -; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/sha512lens_b testdata/sha512lens.paslang; \
	$(BUILDDIR)/sha512lens_b | diff -u testdata/sha512lens.out -; \
	n=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/sha512lens_v | grep -c 'rorx') || true; \
	[ "$$n" -ge 400 ] || { echo "sha512lens: $$n rorx at the v3 level"; exit 1; }; \
	m=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/sha512lens_b | grep -c 'rorx') || true; \
	[ "$$m" -eq 0 ] || { echo "sha512lens: $$m rorx at the base level"; exit 1; }; \
	echo ok sha512lens
	@set -e; \
	: P541: a Double assigned to a variable that lives in an xmm register is worked out in that register or in place, with the three operand VEX forms where the processor has AVX, and the move that copies a register straight back is not written, testdata/realdest is what scripts/gen_realdest.py writes and its expected output is worked out in Python floats, and the routines of it hold fewer moves and instructions than the compiler before wrote; \
	python3 -I scripts/gen_realdest.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/realdest testdata/realdest.paslang; \
	$(BUILDDIR)/realdest | diff -u testdata/realdest.out -; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/realdest_b testdata/realdest.paslang; \
	$(BUILDDIR)/realdest_b | diff -u testdata/realdest.out -; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/realdest_v testdata/realdest.paslang; \
	for b in realdest_b realdest_v; do \
	  objdump -d --no-show-raw-insn $(BUILDDIR)/$$b | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_[0-9]+_f[0-9]+>:$$/) } on' > $(BUILDDIR)/$$b.fn; \
	done; \
	n=$$(grep -c movapd $(BUILDDIR)/realdest_v.fn) || true; \
	[ "$$n" -le 400 ] || { echo "realdest: $$n movapd at the v3 level"; exit 1; }; \
	n=$$(grep -c '^ ' $(BUILDDIR)/realdest_v.fn) || true; \
	[ "$$n" -le 12000 ] || { echo "realdest: $$n instructions at the v3 level"; exit 1; }; \
	n=$$(grep -c movapd $(BUILDDIR)/realdest_b.fn) || true; \
	[ "$$n" -le 540 ] || { echo "realdest: $$n movapd at the base level"; exit 1; }; \
	n=$$(grep -c '^ ' $(BUILDDIR)/realdest_b.fn) || true; \
	[ "$$n" -le 20000 ] || { echo "realdest: $$n instructions at the base level"; exit 1; }; \
	echo ok realdest
	@set -e; \
	: P539: Tan Sinh Cosh Tanh ArcSinh ArcCosh ArcTanh LnXP1 and Power are Go algorithms in the core unit pasmath and the runtime entries jump into it, testdata/mathacc is what scripts/gen_mathacc.py writes and its expected output says that each result is within the units in the last place of the correctly rounded value that Go has and has the bits of the model of Go code; \
	python3 -I scripts/gen_mathacc.py --check; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/mathacc testdata/mathacc.paslang; \
	$(BUILDDIR)/mathacc | diff -u testdata/mathacc.out -; \
	grep -q "jb p_f[.]7_pasmath6_pastan$$" $(BUILDDIR)/mathacc.s; \
	for f in pastanbig passinh pascosh pastanh pasasinh pasacosh pasatanh paslog1p paspow; do \
	  grep -q "jmp p_f[.]7_pasmath$${#f}_$$f$$" $(BUILDDIR)/mathacc.s; \
	done; \
	echo ok mathacc
	@set -e; \
	: P553: the bits of an integer seen as a Double are an operand of Double arithmetic in a register and a movq, where a push and a pop carried it, testdata/bitview works each shape out with the view and with the Double the bytes make and compares the bits, and the functions of it hold no more than four push instructions; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/bitview testdata/bitview.paslang; \
	$(BUILDDIR)/bitview | diff -u testdata/bitview.out -; \
	n=$$(objdump -d --no-show-raw-insn $(BUILDDIR)/bitview | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_[0-9]+_f[0-9]+>:$$/) } on' | grep -c push) || true; \
	[ "$$n" -le 4 ] || { echo "bitview: $$n push in its functions"; exit 1; }; \
	echo ok bitview
	@set -e; \
	: P554: an element of an open array that arrives by reference is reached through the address of its descriptor with nothing pushed and a Double element is loaded by movsd, testdata/arrparam reads and writes the elements of eight types in each form of index and checks them against the same formulas on static arrays, and its routines hold fewer than 100 push and pop instructions and 2000 instructions in the linked program; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/arrparam testdata/arrparam.paslang; \
	$(BUILDDIR)/arrparam | diff -u testdata/arrparam.out -; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/arrparam | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_[0-9]+_(filli|filld|fillb|fillw|filll|fillr|fills|sumi|dotd|maxd|sumb|sumw|suml|sumr|cats|swapd|revd|bubblei)>:$$/) } on' > $(BUILDDIR)/arrparam.fn; \
	n=$$(grep -c 'push\|pop' $(BUILDDIR)/arrparam.fn) || true; \
	[ "$$n" -lt 100 ] || { echo "arrparam: $$n push and pop in its routines"; exit 1; }; \
	n=$$(grep -c '^ ' $(BUILDDIR)/arrparam.fn) || true; \
	[ "$$n" -lt 2400 ] || { echo "arrparam: $$n instructions in its routines"; exit 1; }; \
	echo ok arrparam
	@set -e; \
	: P257: a for loop over a map takes the slots of one group of a table at a time and copies the key and the value of a word or less by registers, testdata/mapiter checks that every key comes once with its value at every size round the limits of the groups and tables, after deletes, when the loop deletes the keys it has not reached or inserts keys until the map splits under it, in nested loops and when a loop is left, for keys and values of every size and sort, and in random operations against a model, also while the collector is made to run at every allocation; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/mapiter testdata/mapiter.paslang; \
	$(BUILDDIR)/mapiter | diff -u testdata/mapiter.out -; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/mapiter | diff -u testdata/mapiter.out -; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/mapiter | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_5_whole>:$$/) } on' > $(BUILDDIR)/mapiter.fn; \
	n=$$(grep -c '^ ' $(BUILDDIR)/mapiter.fn) || true; \
	[ "$$n" -gt 50 ] || { echo "mapiter: Whole has $$n instructions"; exit 1; }; \
	n=$$(grep -c 'rt_memcpy' $(BUILDDIR)/mapiter.fn) || true; \
	[ "$$n" -eq 0 ] || { echo "mapiter: $$n calls of rt_memcpy in the loop of Whole"; exit 1; }; \
	python3 scripts/gen_mapiter.py | diff -u testdata/mapiter.out -; \
	echo ok mapiter
	@set -e; \
	: P555: m[K] := m[K] + E and the forms like it of a map entry of a word-sized integer look the key up once, testdata/maprmw checks what the two lookups gave, a key that is not there made with zero, the swapped sum and the difference with the entry on the right, keys that are expressions fields pointers elements and strings, a call in the key or in E, E that reads the entry, the wrap of the largest number, other sorts of entries, the growth of the map under the statement and random operations against a model, and its routine Upd of five updates holds no call of the read; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/maprmw testdata/maprmw.paslang; \
	$(BUILDDIR)/maprmw | diff -u testdata/maprmw.out -; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/maprmw | diff -u testdata/maprmw.out -; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/maprmw | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_3_upd>:$$/) } on' > $(BUILDDIR)/maprmw.fn; \
	n=$$(grep -c 'call.*pasmapputint' $(BUILDDIR)/maprmw.fn) || true; \
	[ "$$n" -eq 5 ] || { echo "maprmw: $$n puts in Upd"; exit 1; }; \
	n=$$(grep -c 'call.*pasmapgetint' $(BUILDDIR)/maprmw.fn) || true; \
	[ "$$n" -eq 0 ] || { echo "maprmw: $$n reads in Upd"; exit 1; }; \
	python3 scripts/gen_maprmw.py | diff -u testdata/maprmw.out -; \
	echo ok maprmw
	@set -e; \
	: P556: a loop of a routine with a var or const open array parameter keeps the pointer and the length of the array in registers, testdata/descparts checks the loops of each form and element size, a sort, empty arrays and the nil descriptor, and what changes the descriptor under a loop: a call that grows or shrinks the array, an assignment through the parameter or through a global or a second parameter that is the same variable, a record copied over it in line and one moved over it, and the sort Quick in the linked program tests no descriptor in its loops, testdata/descoob checks the messages of an index past the end after the descriptor changed; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/descparts testdata/descparts.paslang; \
	$(BUILDDIR)/descparts | diff -u testdata/descparts.out -; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/descparts | diff -u testdata/descparts.out -; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/descparts | awk '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 ~ /^<p_f[.]0_5_quick>:$$/) } on' > $(BUILDDIR)/descparts.fn; \
	n=$$(grep -c 'xor .*%eax,%eax' $(BUILDDIR)/descparts.fn) || true; \
	[ "$$n" -le 2 ] || { echo "descparts: $$n tests of the descriptor in Quick"; exit 1; }; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/descoob testdata/descoob.paslang; \
	if $(BUILDDIR)/descoob 1 > /dev/null 2> $(BUILDDIR)/descoob.err; then echo "descoob 1 ran past the end of an empty array"; exit 1; fi; \
	grep -q 'index 0 out of range \[0..-1\] at line 30' $(BUILDDIR)/descoob.err; \
	if $(BUILDDIR)/descoob 2 > /dev/null 2> $(BUILDDIR)/descoob.err; then echo "descoob 2 ran past the end of an array shrunk by a call in the loop"; exit 1; fi; \
	grep -q 'index 4 out of range \[0..1\] at line 40' $(BUILDDIR)/descoob.err; \
	if $(BUILDDIR)/descoob 3 > /dev/null 2> $(BUILDDIR)/descoob.err; then echo "descoob 3 ran past the end of an array replaced by an assignment with no call"; exit 1; fi; \
	grep -q 'index 4 out of range \[0..2\] at line 53' $(BUILDDIR)/descoob.err; \
	if $(BUILDDIR)/descoob 4 > /dev/null 2> $(BUILDDIR)/descoob.err; then echo "descoob 4 ran past the end of an array zeroed with its record"; exit 1; fi; \
	grep -q 'index 4 out of range \[0..-1\] at line 100' $(BUILDDIR)/descoob.err; \
	if $(BUILDDIR)/descoob 5 > /dev/null 2> $(BUILDDIR)/descoob.err; then echo "descoob 5 ran past the end of a loop that has one register left"; exit 1; fi; \
	grep -q 'index 10 out of range \[0..9\] at line 81' $(BUILDDIR)/descoob.err; \
	echo ok descparts
	@set -e; \
	: P558 index proofs on open arrays, checked fallbacks and masked AVX2 sum tails; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/descproof testdata/descproof.paslang; \
	$(BUILDDIR)/descproof | diff -u testdata/descproof.out -; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/descproof | diff -u testdata/descproof.out -; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/descproof-base testdata/descproof.paslang; \
	$(BUILDDIR)/descproof-base | diff -u testdata/descproof.out -; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/descproof-v3 testdata/descproof.paslang; \
	python3 -IB scripts/check_descproof.py $(BUILDDIR)/descproof $(BUILDDIR)/descproof-base $(BUILDDIR)/descproof-v3; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/descproofoob testdata/descproofoob.paslang; \
	if $(BUILDDIR)/descproofoob 1 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 1 ran past the end of a first run"; exit 1; fi; \
	grep -q 'index 3000 out of range \[0..2999\] at line 20' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 2 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 2 ran past the end of a second run"; exit 1; fi; \
	grep -q 'index 1500 out of range \[0..1499\] at line 20' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 3 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 3 ran past the end of the counter plus one"; exit 1; fi; \
	grep -q 'index 3000 out of range \[0..2999\] at line 29' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 4 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 4 ran past the end of the counter minus one"; exit 1; fi; \
	grep -q 'index -1 out of range \[0..2999\] at line 38' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 5 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 5 ran past the end of an empty array"; exit 1; fi; \
	grep -q 'index 0 out of range \[0..-1\] at line 20' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 6 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 6 ran past the end of the nil descriptor"; exit 1; fi; \
	grep -q 'index 0 out of range \[0..-1\] at line 20' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 7 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 7 ran past the end of an array shrunk in the loop"; exit 1; fi; \
	grep -q 'index 1501 out of range \[0..1199\] at line 48' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 8 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 8 ran past the end of doubles"; exit 1; fi; \
	grep -q 'index 2000 out of range \[0..1999\] at line 60' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 9 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 9 ran past the end of bytes at the edge of a run"; exit 1; fi; \
	grep -q 'index 1025 out of range \[0..1024\] at line 69' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 10 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 10 ran past the end of the shorter of two arrays"; exit 1; fi; \
	grep -q 'index 2000 out of range \[0..1999\] at line 78' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 11 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 11 ran past the end of a loop that has no register left"; exit 1; fi; \
	grep -q 'index 3000 out of range \[0..2999\] at line 90' $(BUILDDIR)/descproofoob.err; \
	if $(BUILDDIR)/descproofoob 12 > /dev/null 2> $(BUILDDIR)/descproofoob.err; then echo "descproofoob 12 ran past the end of a loop that has one register left"; exit 1; fi; \
	grep -q 'index 3000 out of range \[0..2999\] at line 114' $(BUILDDIR)/descproofoob.err; \
	echo ok descproof
	@set -e; \
	: P557: m[K] := m[K] and E, or, xor and times of a word-sized integer entry and plus, minus and times of a Double entry look the key up once on amd64 and on arm64, testdata/maprmw2 checks what the two lookups gave, a key that is not there made with zero, E that is an integer or a Single, the entry on the right of a difference, keys that are expressions fields pointers elements and strings, a call in the key or in E, the wrap of a product, entries of other sizes and sorts, the growth of the map under the statement and random operations against a model, and its routines Mixi and Mixd of five updates each hold five puts and no read in the linked program of each machine; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/maprmw2 testdata/maprmw2.paslang; \
	$(BUILDDIR)/maprmw2 | diff -u testdata/maprmw2.out -; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/maprmw2 | diff -u testdata/maprmw2.out -; \
	for f in mixi mixd; do \
		objdump -d --no-show-raw-insn $(BUILDDIR)/maprmw2 | awk -v f="<p_f.0_$${#f}_$$f>:" '/^[0-9a-f]+ <[^>]*>:/{ on = ($$2 == f) } on' > $(BUILDDIR)/maprmw2.fn; \
		n=$$(grep -c 'call.*pasmapputint' $(BUILDDIR)/maprmw2.fn) || true; \
		[ "$$n" -eq 5 ] || { echo "maprmw2: $$n puts in $$f"; exit 1; }; \
		n=$$(grep -c 'call.*pasmapgetint' $(BUILDDIR)/maprmw2.fn) || true; \
		[ "$$n" -eq 0 ] || { echo "maprmw2: $$n reads in $$f"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/maprmw2-arm testdata/maprmw2.paslang; \
	for f in mixi mixd; do \
		awk -v f="p_f.0_$${#f}_$$f:" '$$1 == f { on = 1 } on { print } on && /^\.globl/ { on = 0 }' $(BUILDDIR)/maprmw2-arm.s > $(BUILDDIR)/maprmw2-arm.fn; \
		n=$$(grep -c 'bl p_f[.]6_pasmap12_pasmapputint' $(BUILDDIR)/maprmw2-arm.fn) || true; \
		[ "$$n" -eq 5 ] || { echo "maprmw2-arm: $$n puts in $$f"; exit 1; }; \
		n=$$(grep -c 'bl p_f[.]6_pasmap12_pasmapgetint' $(BUILDDIR)/maprmw2-arm.fn) || true; \
		[ "$$n" -eq 0 ] || { echo "maprmw2-arm: $$n reads in $$f"; exit 1; }; \
	done; \
	echo ok maprmw2
	@set -e; \
	: P559: an else, an until or a stray end where the statements of a try, a finally or an except part, of a repeat or of the initialization or finalization part of a unit cannot take it is a syntax error at that word and the compile ends at once under a limit of one gigabyte and twenty seconds, where the parser took it for an empty statement and read on without end until the memory was gone; \
	for n in tryelse tryuntil exceptelse exceptuntil finallyelse finallyuntil repeatelse repeatend; do \
		if ( ulimit -v 1048576; timeout 20 $(OUTDIR)/paslangc -o $(BUILDDIR)/stmtbad_$$n testdata/stmtbad/$$n.paslang ) >$(BUILDDIR)/stmtbad_$$n.err 2>&1; then \
			echo "$$n should fail"; exit 1; \
		fi; \
	done; \
	for n in unitelse unituntil; do \
		if ( ulimit -v 1048576; timeout 20 $(OUTDIR)/paslangc -c -o $(BUILDDIR)/stmtbad_$$n testdata/stmtbad/$$n.paslang ) >$(BUILDDIR)/stmtbad_$$n.err 2>&1; then \
			echo "$$n should fail"; exit 1; \
		fi; \
	done; \
	grep -q -F 'syntax error at 7:3 [else] in testdata/stmtbad/tryelse.paslang' $(BUILDDIR)/stmtbad_tryelse.err; \
	grep -q -F 'syntax error at 7:3 [until] in testdata/stmtbad/tryuntil.paslang' $(BUILDDIR)/stmtbad_tryuntil.err; \
	grep -q -F 'syntax error at 8:3 [else] in testdata/stmtbad/exceptelse.paslang' $(BUILDDIR)/stmtbad_exceptelse.err; \
	grep -q -F 'syntax error at 9:3 [until] in testdata/stmtbad/exceptuntil.paslang' $(BUILDDIR)/stmtbad_exceptuntil.err; \
	grep -q -F 'syntax error at 9:3 [else] in testdata/stmtbad/finallyelse.paslang' $(BUILDDIR)/stmtbad_finallyelse.err; \
	grep -q -F 'syntax error at 9:3 [until] in testdata/stmtbad/finallyuntil.paslang' $(BUILDDIR)/stmtbad_finallyuntil.err; \
	grep -q -F 'syntax error at 11:3 [else] in testdata/stmtbad/repeatelse.paslang' $(BUILDDIR)/stmtbad_repeatelse.err; \
	grep -q -F 'syntax error at 11:3 [end] in testdata/stmtbad/repeatend.paslang' $(BUILDDIR)/stmtbad_repeatend.err; \
	grep -q -F 'syntax error at 17:3 [else] in testdata/stmtbad/unitelse.paslang' $(BUILDDIR)/stmtbad_unitelse.err; \
	grep -q -F 'syntax error at 17:3 [until] in testdata/stmtbad/unituntil.paslang' $(BUILDDIR)/stmtbad_unituntil.err; \
	: P655: a builtin that only gives a value is refused as a statement, Append with its correction; \
	for target in amd64 arm64; do \
		fu="$(BUILDDIR)"; \
		if [ "$$target" = arm64 ]; then fu="$(A64DIR)"; fi; \
		for n in appendstmt capstmt copystmt copystrstmt lengthstmt defaultstmt; do \
			if ( ulimit -v 1048576; timeout 20 $(OUTDIR)/paslangc -target "$$target" -cpu base -Fu "$$fu" -o $(BUILDDIR)/stmtbad_$${n}_$$target testdata/stmtbad/$$n.paslang ) >$(BUILDDIR)/stmtbad_$${n}_$$target.err 2>&1; then \
				echo "$$n ($$target) should fail"; exit 1; \
			else \
				status=$$?; \
				[ "$$status" -eq 1 ] || { echo "$$n ($$target) exited $$status, expected 1"; cat $(BUILDDIR)/stmtbad_$${n}_$$target.err; exit 1; }; \
			fi; \
		done; \
		grep -q -x -F 'paslangc: the value of Append is not used: it gives the longer slice back, write s := Append(s, ...) at 6:3 in testdata/stmtbad/appendstmt.paslang' $(BUILDDIR)/stmtbad_appendstmt_$$target.err; \
		grep -q -x -F 'paslangc: the value of Cap is not used: as a statement it does nothing at 7:3 in testdata/stmtbad/capstmt.paslang' $(BUILDDIR)/stmtbad_capstmt_$$target.err; \
		grep -q -x -F 'paslangc: the value of Copy is not used: as a statement it does nothing at 7:3 in testdata/stmtbad/copystmt.paslang' $(BUILDDIR)/stmtbad_copystmt_$$target.err; \
		grep -q -x -F 'paslangc: the value of Copy is not used: as a statement it does nothing at 7:3 in testdata/stmtbad/copystrstmt.paslang' $(BUILDDIR)/stmtbad_copystrstmt_$$target.err; \
		grep -q -x -F 'paslangc: the value of Length is not used: as a statement it does nothing at 7:3 in testdata/stmtbad/lengthstmt.paslang' $(BUILDDIR)/stmtbad_lengthstmt_$$target.err; \
		grep -q -x -F 'paslangc: the value of Default is not used: as a statement it does nothing at 4:3 in testdata/stmtbad/defaultstmt.paslang' $(BUILDDIR)/stmtbad_defaultstmt_$$target.err; \
	done; \
	echo ok stmtbad
	@python3 -I scripts/check_error_roots.py
	@set -e; \
	: P560: SdNotify and SdWatchdogUsec read NOTIFY_SOCKET and WATCHDOG_USEC and WATCHDOG_PID from the environment and testdata/sdnotify run four times with chosen values on both machines sends its datagram only to a socket it listens at and gives the watchdog time only for this process or for none named; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sdnotify testdata/sdnotify.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/sdnotify-arm testdata/sdnotify.paslang; \
	for run in "$(BUILDDIR)/sdnotify" "$(BUILDDIR)/qemu-aarch64 $(BUILDDIR)/sdnotify-arm"; do \
		r=$$(env -u NOTIFY_SOCKET -u WATCHDOG_USEC -u WATCHDOG_PID $$run env); \
		[ "$$r" = "notify=refused got=[-] watchdog=0" ] || { echo "sdnotify unset: $$r"; exit 1; }; \
		r=$$(env -u WATCHDOG_PID NOTIFY_SOCKET=@paslang-sdenv-$$$$ WATCHDOG_USEC=2500000 $$run env); \
		[ "$$r" = "notify=sent got=[READY=1|STATUS=env] watchdog=2500000" ] || { echo "sdnotify no pid: $$r"; exit 1; }; \
		r=$$(sh -c 'WATCHDOG_USEC=2500000 WATCHDOG_PID=$$$$ NOTIFY_SOCKET=@paslang-sdenv-$$$$ exec "$$@" env' sh $$run); \
		[ "$$r" = "notify=sent got=[READY=1|STATUS=env] watchdog=2500000" ] || { echo "sdnotify own pid: $$r"; exit 1; }; \
		r=$$(env WATCHDOG_USEC=2500000 WATCHDOG_PID=1 NOTIFY_SOCKET=/nonexistent/paslang-sdenv $$run env); \
		[ "$$r" = "notify=refused got=[-] watchdog=0" ] || { echo "sdnotify other pid: $$r"; exit 1; }; \
	done; \
	echo ok sdnotify
	@set -e; \
	: P563: the date a cell holds is read from its serial in the 1900 or the 1904 date system or from the ISO text of a t=d cell and scripts/xlsxdate_check.py works every serial and iso line of testdata/xlsxdate out again with the datetime of Python; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/xlsxdate testdata/xlsxdate.paslang; \
	$(BUILDDIR)/xlsxdate > $(BUILDDIR)/xlsxdate.got; \
	diff -u testdata/xlsxdate.out $(BUILDDIR)/xlsxdate.got; \
	python3 -I scripts/xlsxdate_check.py $(BUILDDIR)/xlsxdate.got; \
	echo ok xlsxdate
	@set -e; \
	: P562: Windows1252ToUtf8 and Utf8ToWindows1252 follow the index of the WHATWG Encoding Standard and Utf8Valid and Utf8BadAt are the kernel of passtr for strings and scripts/cp1252_check.py reads every byte back and utf8 line of testdata/codec1252 again with the codecs of Python; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/codec1252 testdata/codec1252.paslang; \
	$(BUILDDIR)/codec1252 > $(BUILDDIR)/codec1252.got; \
	diff -u testdata/codec1252.out $(BUILDDIR)/codec1252.got; \
	python3 -I scripts/cp1252_check.py $(BUILDDIR)/codec1252.got; \
	echo ok codec1252
	@set -e; \
	: P565: pashtml tokenizes as the HTML Standard says and testdata/htmltok prints the tokens the text and the decoded references of every case of testdata/htmltok.txt and scripts/html_oracle.py works them out again with the html.parser and html.unescape of Python where the two agree by design and scripts/gen_htmlent.py checks the table of named references against the list Python ships; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/htmltok testdata/htmltok.paslang; \
	$(BUILDDIR)/htmltok > $(BUILDDIR)/htmltok.got; \
	diff -u testdata/htmltok.out $(BUILDDIR)/htmltok.got; \
	python3 -I scripts/html_oracle.py $(BUILDDIR)/htmltok.got; \
	python3 -I scripts/gen_htmlent.py --check src/lib/pashtml.paslang; \
	echo ok htmltok
	@set -e; \
	: P566: MailTextOf gives the plain text of a message or its HTML through HtmlToText and testdata/mailtext shows it for a message of every shape the portal receives; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/mailtext testdata/mailtext.paslang; \
	$(BUILDDIR)/mailtext > $(BUILDDIR)/mailtext.got; \
	diff -u testdata/mailtext.out $(BUILDDIR)/mailtext.got; \
	echo ok mailtext
	@set -e; \
	: P564: the cookie jar of httpclient keeps and sends cookies as RFC 6265 and the cookiejar of Go say and testdata/cookiejar runs the script testdata/cookiejar.txt whose get lines the same script through net/http/cookiejar must repeat when go is there and testdata/cookiehttp carries them through a login with a redirect on the loopback; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/cookiejar testdata/cookiejar.paslang; \
	$(BUILDDIR)/cookiejar > $(BUILDDIR)/cookiejar.got; \
	diff -u testdata/cookiejar.out $(BUILDDIR)/cookiejar.got; \
	python3 -I scripts/cookie_date_check.py $(BUILDDIR)/cookiejar.got; \
	if command -v go > /dev/null 2>&1; then \
	  GOCACHE=$$PWD/$(BUILDDIR)/gocache GOFLAGS=-mod=mod go run scripts/cookie_oracle.go testdata/cookiejar.txt > $(BUILDDIR)/cookiejar.go.txt; \
	  grep -a -E '^(get|clear)' $(BUILDDIR)/cookiejar.got > $(BUILDDIR)/cookiejar.gets.txt; \
	  diff -u $(BUILDDIR)/cookiejar.go.txt $(BUILDDIR)/cookiejar.gets.txt; \
	  echo ok cookiejar-go; \
	fi; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/cookiehttp testdata/cookiehttp.paslang; \
	timeout 120 $(BUILDDIR)/cookiehttp > $(BUILDDIR)/cookiehttp.got; \
	diff -u testdata/cookiehttp.out $(BUILDDIR)/cookiehttp.got; \
	echo ok cookiejar
	@set -e; \
	: P561: scripts/unit_audit.py reports what every unit of CORE_UNITS and LIB_UNITS stands on and scripts/mutunit.py lists the mutants of any unit and both must run on this tree and name every unit; \
	python3 -I scripts/unit_audit.py --tree . > $(BUILDDIR)/unit_audit.txt; \
	for u in $(CORE_UNITS) $(LIB_UNITS); do b=$$(basename $$u .paslang); grep -q "^$$b " $(BUILDDIR)/unit_audit.txt || { echo "unit_audit.py says nothing of $$b"; exit 1; }; done; \
	python3 -IB scripts/mutunit.py pascodec --list > $(BUILDDIR)/mutunit_list.txt; \
	n=$$(tail -1 $(BUILDDIR)/mutunit_list.txt | cut -d' ' -f1); [ "$$n" -gt 1000 ] || { echo "mutunit.py lists only $$n mutants of pascodec"; exit 1; }; \
	python3 -IB scripts/mutunit.py pashtml --routine EntityIndex --list > $(BUILDDIR)/mutunit_list2.txt; \
	grep -q 'rel@' $(BUILDDIR)/mutunit_list2.txt; \
	echo ok unitaudit
	@set -e; \
	: P567: with sysutils in the program a checked failure inside a try is an exception whose Message is the line the runtime writes and testdata/faults takes every kind and then dies of each kind three ways with no try and with a finally alone and in a routine started with pas and each time the line on the error output must be the Message it printed and scripts/fuzz_faults.py compares eight random programs of try blocks with its model of what each handler reads and testdata/httpfault has handlers that fail and the server answers 500 and serves the next request; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/faults testdata/faults.paslang; \
	$(BUILDDIR)/faults > $(BUILDDIR)/faults.got; \
	diff -u testdata/faults.out $(BUILDDIR)/faults.got; \
	grep '^paslang: ' $(BUILDDIR)/faults.got > $(BUILDDIR)/faults.lines; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/faults.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17; do \
	    set +e; timeout 60 $(BUILDDIR)/faults $$m $$k > $(BUILDDIR)/faults.$$m.out 2>> $(BUILDDIR)/faults.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/faults.lines $(BUILDDIR)/faults.$$m; \
	done; \
	python3 -I scripts/fuzz_faults.py --paslangc $(OUTDIR)/paslangc --units $(BUILDDIR) --work $(BUILDDIR)/fuzz_faults --variants native,base 100 8; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httpfault testdata/httpfault.paslang; \
	timeout 120 $(BUILDDIR)/httpfault > $(BUILDDIR)/httpfault.got 2> $(BUILDDIR)/httpfault.err; \
	diff -u testdata/httpfault.out $(BUILDDIR)/httpfault.got; \
	grep -q -x -F 'httpserver: GET /index: ERangeError' $(BUILDDIR)/httpfault.err; \
	grep -q -x -F 'httpserver: GET /div: EDivByZero' $(BUILDDIR)/httpfault.err; \
	echo ok faults
	@set -e; \
	: P571: a constant index outside its array beside the value of a call or an operand that waits in a register compiles and fails at run time with its line on both machines and the fuzzer of the failures makes such indexes again where four of these nine seeds made the compiler stop; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/constidx testdata/constidx.paslang; \
	timeout 60 $(BUILDDIR)/constidx > $(BUILDDIR)/constidx.got; \
	diff -u testdata/constidx.out $(BUILDDIR)/constidx.got; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/constidx-arm testdata/constidx.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/constidx-arm > $(BUILDDIR)/constidx-arm.got; \
	diff -u testdata/constidx.out $(BUILDDIR)/constidx-arm.got; \
	python3 -I scripts/fuzz_faults.py --paslangc $(OUTDIR)/paslangc --units $(BUILDDIR) --work $(BUILDDIR)/fuzz_constidx --variants native,base 321 9; \
	echo ok constidx
	@set -e; \
	: P570: inherited of a method that is abstract in the parent is refused by the compiler with its place where the linker refused the program before; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/classbad_inhabstract testdata/classbad/inhabstract.paslang >$(BUILDDIR)/classbad_inhabstract.err 2>&1; then echo 'inherited of an abstract method should fail'; exit 1; fi; \
	grep -q 'inherited Area: TShape.Area is abstract, it has no body to call at 16:' $(BUILDDIR)/classbad_inhabstract.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/classbad_inhabstractmid testdata/classbad/inhabstractmid.paslang >$(BUILDDIR)/classbad_inhabstractmid.err 2>&1; then echo 'inherited of an abstract method through a class in between should fail'; exit 1; fi; \
	grep -q 'inherited Area: TMid.Area is abstract, it has no body to call at 24:' $(BUILDDIR)/classbad_inhabstractmid.err; \
	echo ok inhabstract
	@set -e; \
	: P572: a failure inside a unit names its line and the unit, taken as an exception or ending the program, from a routine, a method, a nested routine, a loop, a routine put in line, a second unit, a pasroutine and a finalization, with and without inlining and on both machines, each routine with a table of its own that goes when the routine does, the tables give the lines of the assembler, and the runtime asked about every address of them answers as they say; \
	for v in "" "-cpu base -inline 0"; do \
	  $(OUTDIR)/paslangc $$v testdata/units/placev.paslang; \
	  $(OUTDIR)/paslangc $$v testdata/units/placeu.paslang; \
	  test $$(grep -c '^[.]section paslines[.]' $(BUILDDIR)/placeu.s) -ge 9; \
	  test $$(grep -c '^[.]section [.]rodata[.]pl[0-9][0-9]*,' $(BUILDDIR)/placeu.s) -eq $$(grep -c '^[.]section paslines[.]' $(BUILDDIR)/placeu.s); \
	  $(OUTDIR)/paslangc $$v -Fu $(BUILDDIR) -o $(BUILDDIR)/placeuse testdata/units/placeuse.paslang; \
	  timeout 60 $(BUILDDIR)/placeuse > $(BUILDDIR)/placeuse.got; \
	  diff -u testdata/units/placeuse.out $(BUILDDIR)/placeuse.got; \
	  for t in placedie placenil placefin placeun; do \
	    $(OUTDIR)/paslangc $$v -Fu $(BUILDDIR) -o $(BUILDDIR)/$$t testdata/units/$$t.paslang; \
	    set +e; timeout 60 $(BUILDDIR)/$$t > $(BUILDDIR)/$$t.got 2> $(BUILDDIR)/$$t.err; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	    if [ $$t = placeun ]; then diff -u testdata/units/placeun.out $(BUILDDIR)/$$t.got; else diff -u testdata/fatal/expected.out $(BUILDDIR)/$$t.got; fi; \
	  done; \
	  grep -q '^paslang: index 9 out of range \[0..2\] at line 29 of unit PlaceV$$' $(BUILDDIR)/placedie.err; \
	  grep -q '^paslang: nil pointer dereference at line 34 of unit PlaceV$$' $(BUILDDIR)/placenil.err; \
	  grep -q '^paslang: integer divide by zero at line 39 of unit PlaceV$$' $(BUILDDIR)/placefin.err; \
	  grep -q '^paslang: index 11 out of range \[0..2\] at line 46 of unit PlaceU$$' $(BUILDDIR)/placeun.err; \
	  python3 -I scripts/check_paslines.py $(BUILDDIR)/placeuse $(BUILDDIR)/placedie $(BUILDDIR)/placenil $(BUILDDIR)/placefin $(BUILDDIR)/placeun; \
	  $(OUTDIR)/paslangc $$v -Fu $(BUILDDIR) -o $(BUILDDIR)/placeask testdata/units/placeask.paslang; \
	  python3 -I scripts/check_paslines.py --ask $(BUILDDIR)/placeask; \
	done; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/placev.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/placeu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/placeuse-arm testdata/units/placeuse.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/placeuse-arm > $(BUILDDIR)/placeuse-arm.got; \
	diff -u testdata/units/placeuse.out $(BUILDDIR)/placeuse-arm.got; \
	for t in placedie placenil placefin placeun; do \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/$$t-arm testdata/units/$$t.paslang; \
	  set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/$$t-arm > $(BUILDDIR)/$$t-arm.got 2> $(BUILDDIR)/$$t-arm.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  if [ $$t = placeun ]; then diff -u testdata/units/placeun.out $(BUILDDIR)/$$t-arm.got; else diff -u testdata/fatal/expected.out $(BUILDDIR)/$$t-arm.got; fi; \
	done; \
	grep -q '^paslang: index 9 out of range \[0..2\] at line 29 of unit PlaceV$$' $(BUILDDIR)/placedie-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 34 of unit PlaceV$$' $(BUILDDIR)/placenil-arm.err; \
	grep -q '^paslang: integer divide by zero at line 39 of unit PlaceV$$' $(BUILDDIR)/placefin-arm.err; \
	grep -q '^paslang: index 11 out of range \[0..2\] at line 46 of unit PlaceU$$' $(BUILDDIR)/placeun-arm.err; \
	python3 -I scripts/check_paslines.py $(BUILDDIR)/placeuse-arm $(BUILDDIR)/placedie-arm $(BUILDDIR)/placenil-arm $(BUILDDIR)/placefin-arm $(BUILDDIR)/placeun-arm; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/placeask-arm testdata/units/placeask.paslang; \
	python3 -I scripts/check_paslines.py --ask $(BUILDDIR)/placeask-arm $(QEMU_A64); \
	echo ok placeuse
	@set -e; \
	: P578: an uncaught raise says where it was raised, in the own code of the program and in a unit, with an object and without, from a method and a nested routine, a raise again in a handler and one through a finally naming the first raise, and a fault of the runtime nobody takes says its line once, with and without inlining and on both machines; \
	for v in "" "-cpu base -inline 0"; do \
	  $(OUTDIR)/paslangc $$v testdata/units/raiseu.paslang; \
	  $(OUTDIR)/paslangc $$v -Fu $(BUILDDIR) -o $(BUILDDIR)/raiseun testdata/units/raiseun.paslang; \
	  printf '' > $(BUILDDIR)/raiseun.got; printf '' > $(BUILDDIR)/raiseun.err; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11; do \
	    set +e; timeout 60 $(BUILDDIR)/raiseun $$k >> $(BUILDDIR)/raiseun.got 2>> $(BUILDDIR)/raiseun.err; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u testdata/units/raiseun.out $(BUILDDIR)/raiseun.got; \
	  diff -u testdata/units/raiseun.err $(BUILDDIR)/raiseun.err; \
	done; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/raiseu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/raiseun-arm testdata/units/raiseun.paslang; \
	printf '' > $(BUILDDIR)/raiseun-arm.got; printf '' > $(BUILDDIR)/raiseun-arm.err; \
	for k in 1 2 3 4 5 6 7 8 9 10 11; do \
	  set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/raiseun-arm $$k >> $(BUILDDIR)/raiseun-arm.got 2>> $(BUILDDIR)/raiseun-arm.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	done; \
	diff -u testdata/units/raiseun.out $(BUILDDIR)/raiseun-arm.got; \
	diff -u testdata/units/raiseun.err $(BUILDDIR)/raiseun-arm.err; \
	echo ok raiseun
	@set -e; \
	: P579: an uncaught raise names the calls still on the stack, a line each, through a second unit, a method, a procedure variable and a nested routine, those above a finally that ran, sixteen of a deeper recursion and then the dots, none for a raise in the main block or a fault of the runtime, and a frame pointer that is none ends the walk, with and without inlining and on both machines; \
	for v in "" "-cpu base -inline 0"; do \
	  $(OUTDIR)/paslangc $$v testdata/units/callv.paslang; \
	  $(OUTDIR)/paslangc $$v testdata/units/callu.paslang; \
	  $(OUTDIR)/paslangc $$v -Fu $(BUILDDIR) -o $(BUILDDIR)/callun testdata/units/callun.paslang; \
	  $(OUTDIR)/paslangc $$v -o $(BUILDDIR)/callbad testdata/units/callbad.paslang; \
	  for t in callun callbad; do \
	    printf '' > $(BUILDDIR)/$$t.got; printf '' > $(BUILDDIR)/$$t.err; \
	    for k in 1 2 3 4 5 6 7 8 9; do \
	      if [ $$t = callbad ] && [ $$k -gt 3 ]; then continue; fi; \
	      set +e; timeout 60 $(BUILDDIR)/$$t $$k >> $(BUILDDIR)/$$t.got 2>> $(BUILDDIR)/$$t.err; rc=$$?; set -e; \
	      test $$rc -eq 1; \
	    done; \
	    diff -u testdata/units/$$t.out $(BUILDDIR)/$$t.got; \
	    diff -u testdata/units/$$t.err $(BUILDDIR)/$$t.err; \
	  done; \
	done; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/callv.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/callu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/callun-arm testdata/units/callun.paslang; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/callbad-arm testdata/units/callbad.paslang; \
	for t in callun callbad; do \
	  printf '' > $(BUILDDIR)/$$t-arm.got; printf '' > $(BUILDDIR)/$$t-arm.err; \
	  for k in 1 2 3 4 5 6 7 8 9; do \
	    if [ $$t = callbad ] && [ $$k -gt 3 ]; then continue; fi; \
	    set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/$$t-arm $$k >> $(BUILDDIR)/$$t-arm.got 2>> $(BUILDDIR)/$$t-arm.err; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u testdata/units/$$t.out $(BUILDDIR)/$$t-arm.got; \
	  diff -u testdata/units/$$t.err $(BUILDDIR)/$$t-arm.err; \
	done; \
	echo ok callun
	@set -e; \
	: P568: with sysutils in the program a nil pointer or another fault of memory inside a try is an exception raised in the routine that made it and testdata/nilfault takes every shape and then dies of each three ways and each time the line on the error output must be the Message, on both machines, testdata/nilnative does the same on amd64 for an address that is not in canonical form and for a call of a page of code whose file was cut short, the fuzzer of the failures has pointers and a handler of httpserver that reads through nil answers 500; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/nilfault testdata/nilfault.paslang; \
	timeout 60 $(BUILDDIR)/nilfault > $(BUILDDIR)/nilfault.got; \
	diff -u testdata/nilfault.out $(BUILDDIR)/nilfault.got; \
	grep '^paslang: ' $(BUILDDIR)/nilfault.got > $(BUILDDIR)/nilfault.lines; \
	test $$(grep -c '' $(BUILDDIR)/nilfault.lines) -eq 16; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/nilfault.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do \
	    set +e; timeout 60 $(BUILDDIR)/nilfault $$m $$k > $(BUILDDIR)/nilfault.$$m.out 2>> $(BUILDDIR)/nilfault.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/nilfault.lines $(BUILDDIR)/nilfault.$$m; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/nilfault-arm testdata/nilfault.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/nilfault-arm > $(BUILDDIR)/nilfault-arm.got; \
	diff -u testdata/nilfault.out $(BUILDDIR)/nilfault-arm.got; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/nilfault-arm.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do \
	    set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/nilfault-arm $$m $$k > $(BUILDDIR)/nilfault-arm.$$m.out 2>> $(BUILDDIR)/nilfault-arm.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/nilfault.lines $(BUILDDIR)/nilfault-arm.$$m; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/nilnative testdata/nilnative.paslang; \
	timeout 60 $(BUILDDIR)/nilnative > $(BUILDDIR)/nilnative.got; \
	diff -u testdata/nilnative.out $(BUILDDIR)/nilnative.got; \
	grep '^paslang: ' $(BUILDDIR)/nilnative.got > $(BUILDDIR)/nilnative.lines; \
	test $$(grep -c '' $(BUILDDIR)/nilnative.lines) -eq 4; \
	rm -f $(BUILDDIR)/nilnative.die; \
	for k in 1 2 3 4; do \
	  set +e; timeout 60 $(BUILDDIR)/nilnative $$k > $(BUILDDIR)/nilnative.die.out 2>> $(BUILDDIR)/nilnative.die; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	done; \
	diff -u $(BUILDDIR)/nilnative.lines $(BUILDDIR)/nilnative.die; \
	python3 -I scripts/fuzz_faults.py --paslangc $(OUTDIR)/paslangc --units $(BUILDDIR) --work $(BUILDDIR)/fuzz_nil --variants native,base 500 8; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httpfault testdata/httpfault.paslang; \
	timeout 120 $(BUILDDIR)/httpfault > $(BUILDDIR)/httpfault.got 2> $(BUILDDIR)/httpfault.err; \
	diff -u testdata/httpfault.out $(BUILDDIR)/httpfault.got; \
	grep -q -x -F 'httpserver: GET /nil: EAccessViolation' $(BUILDDIR)/httpfault.err; \
	echo ok nilfault
	@set -e; \
	: P581: a signal that someone sent ends the program with a line that says the signal, that it was sent, the process that sent it when its code tells one and the place, and scripts/sigsent_check.py sends SIGSEGV, SIGBUS and SIGFPE four ways each on both machines; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sigsent testdata/sigsent.paslang; \
	python3 -I scripts/sigsent_check.py $(BUILDDIR)/sigsent; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/sigsent-arm testdata/sigsent.paslang; \
	python3 -I scripts/sigsent_check.py $(BUILDDIR)/sigsent-arm $(QEMU_A64); \
	echo ok sigsent
	@set -e; \
	: P569: the failures the units of the library report themselves are exceptions where Go panics, raised in the code of the program that called the library, and testdata/libfault takes every one by its class and then dies of each three ways and each time the line on the error output must be the Message, on both machines; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/libfault testdata/libfault.paslang; \
	timeout 60 $(BUILDDIR)/libfault > $(BUILDDIR)/libfault.got; \
	diff -u testdata/libfault.out $(BUILDDIR)/libfault.got; \
	grep '^paslang: ' $(BUILDDIR)/libfault.got > $(BUILDDIR)/libfault.lines; \
	test $$(grep -c '' $(BUILDDIR)/libfault.lines) -eq 28; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/libfault.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28; do \
	    set +e; timeout 60 $(BUILDDIR)/libfault $$m $$k > $(BUILDDIR)/libfault.$$m.out 2>> $(BUILDDIR)/libfault.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/libfault.lines $(BUILDDIR)/libfault.$$m; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/libfault-arm testdata/libfault.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/libfault-arm > $(BUILDDIR)/libfault-arm.got; \
	diff -u testdata/libfault.out $(BUILDDIR)/libfault-arm.got; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/libfault-arm.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28; do \
	    set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/libfault-arm $$m $$k > $(BUILDDIR)/libfault-arm.$$m.out 2>> $(BUILDDIR)/libfault-arm.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/libfault.lines $(BUILDDIR)/libfault-arm.$$m; \
	done; \
	echo ok libfault
	@set -e; \
	: P685: concurrently reporting foreground routines keep each complete stderr record, under GC stress too; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/reportparallel testdata/fatal/reportparallel.paslang; \
	python3 -I scripts/check_uncaught_reports.py $(BUILDDIR)/reportparallel; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -o $(BUILDDIR)/reportparallel-arm testdata/fatal/reportparallel.paslang; \
	python3 -I scripts/check_uncaught_reports.py $(QEMU_A64) $(BUILDDIR)/reportparallel-arm
	@set -e; \
	: P585: a waitgroup used again wakes nobody early, and testdata/wgagain says so on both machines with the unit as it is and against a copy whose call that reaches zero sleeps before its lock, where the unit as it was fails every round; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/wgagain testdata/wgagain.paslang; \
	timeout 60 $(BUILDDIR)/wgagain > $(BUILDDIR)/wgagain.got; \
	diff -u testdata/wgagain.out $(BUILDDIR)/wgagain.got; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/wgagain-arm testdata/wgagain.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/wgagain-arm > $(BUILDDIR)/wgagain-arm.got; \
	diff -u testdata/wgagain.out $(BUILDDIR)/wgagain-arm.got; \
	python3 -I scripts/check_wgreuse.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	python3 -I scripts/check_argon2_barrier.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64); \
	echo ok wgagain
	@set -e; \
	: P583: the failures of a channel are exceptions where Go panics, raised in the routine that made them, and testdata/chanfault takes every one by its class and then dies of each three ways with the same line, on both machines, while testdata/chanshut closes three thousand channels under their senders and loses no value and no sender; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/chanfault testdata/chanfault.paslang; \
	timeout 60 $(BUILDDIR)/chanfault > $(BUILDDIR)/chanfault.got; \
	diff -u testdata/chanfault.out $(BUILDDIR)/chanfault.got; \
	grep '^paslang: ' $(BUILDDIR)/chanfault.got > $(BUILDDIR)/chanfault.lines; \
	test $$(grep -c '' $(BUILDDIR)/chanfault.lines) -eq 11; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/chanfault.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11; do \
	    set +e; timeout 60 $(BUILDDIR)/chanfault $$m $$k > $(BUILDDIR)/chanfault.$$m.out 2>> $(BUILDDIR)/chanfault.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/chanfault.lines $(BUILDDIR)/chanfault.$$m; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/chanfault-arm testdata/chanfault.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/chanfault-arm > $(BUILDDIR)/chanfault-arm.got; \
	diff -u testdata/chanfault.out $(BUILDDIR)/chanfault-arm.got; \
	for m in die fin pas; do \
	  rm -f $(BUILDDIR)/chanfault-arm.$$m; \
	  for k in 1 2 3 4 5 6 7 8 9 10 11; do \
	    set +e; timeout 120 $(QEMU_A64) $(BUILDDIR)/chanfault-arm $$m $$k > $(BUILDDIR)/chanfault-arm.$$m.out 2>> $(BUILDDIR)/chanfault-arm.$$m; rc=$$?; set -e; \
	    test $$rc -eq 1; \
	  done; \
	  diff -u $(BUILDDIR)/chanfault.lines $(BUILDDIR)/chanfault-arm.$$m; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/chanshut testdata/chanshut.paslang; \
	for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do \
	  timeout 60 $(BUILDDIR)/chanshut > $(BUILDDIR)/chanshut.got; \
	  diff -u testdata/chanshut.out $(BUILDDIR)/chanshut.got; \
	done; \
	timeout 120 taskset -c 0 $(BUILDDIR)/chanshut > $(BUILDDIR)/chanshut.got; \
	diff -u testdata/chanshut.out $(BUILDDIR)/chanshut.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/chanshut > $(BUILDDIR)/chanshut.got; \
	diff -u testdata/chanshut.out $(BUILDDIR)/chanshut.got; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/chanshut-arm testdata/chanshut.paslang; \
	for n in 1 2 3 4 5; do \
	  timeout 300 $(QEMU_A64) $(BUILDDIR)/chanshut-arm > $(BUILDDIR)/chanshut-arm.got; \
	  diff -u testdata/chanshut.out $(BUILDDIR)/chanshut-arm.got; \
	done; \
	echo ok chanfault
	@set -e; \
	: P573: Shutdown wakes the acceptors of httpserver through the poller and testdata/httpstop stops servers on a Unix socket with its file there and with it removed and on TCP and on both and by SIGTERM and scripts/httpstop_check.py plays the part of systemd with a socket it keeps which must still listen after the server stops and looks at what an idle server and one out of descriptors cost on both machines; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httpstop testdata/httpstop.paslang; \
	timeout 60 $(BUILDDIR)/httpstop > $(BUILDDIR)/httpstop.got; \
	diff -u testdata/httpstop.out $(BUILDDIR)/httpstop.got; \
	timeout 300 python3 -I scripts/httpstop_check.py $(BUILDDIR)/httpstop; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/httpstop-arm testdata/httpstop.paslang; \
	timeout 600 python3 -I scripts/httpstop_check.py $(BUILDDIR)/httpstop-arm $(QEMU_A64); \
	echo ok httpstop
	@set -e; \
	: the kept scripts of testdata/sqllogic are what scripts/gen_sqllogic.py writes while the system SQLite is the one that made them, P412; \
	python3 -I scripts/gen_sqllogic.py --check
	@set -e; \
	: P439: signals on the base processor with no inlining, its children the program itself; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/signals0 testdata/signals.paslang; \
	timeout 300 $(BUILDDIR)/signals0 > $(BUILDDIR)/signals0.got; \
	diff -u testdata/signals.out $(BUILDDIR)/signals0.got; \
	echo ok signals0
	@set -e; \
	$(OUTDIR)/paslangc -cpu base -debug -o $(BUILDDIR)/bglibexit-debug testdata/bglibexit.paslang; \
	dbgpath="@paslang-bglibexit-$$$$"; \
	PASLANG_DEBUG="$$dbgpath" timeout 30 $(BUILDDIR)/bglibexit-debug "$$dbgpath" > $(BUILDDIR)/bglibexit-debug.got; \
	diff -u testdata/bglibexit.out $(BUILDDIR)/bglibexit-debug.got; \
	echo ok bglibexit-debug
	@set -e; \
	: P434: the HTTP server on the base processor with no inlining, and the sockets systemd passes as sd_listen_fds gives them; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/httpsrv0 testdata/httpsrv.paslang; \
	timeout 300 $(BUILDDIR)/httpsrv0 > $(BUILDDIR)/httpsrv0.got; \
	diff -u testdata/httpsrv.out $(BUILDDIR)/httpsrv0.got; \
	for cpu in base native; do \
	  burst=$(BUILDDIR)/httpburst-amd64-$$cpu; \
	  $(OUTDIR)/paslangc -cpu $$cpu -o $$burst testdata/httpburst.paslang; \
	  timeout 120 $$burst > $$burst.got; \
	  diff -u testdata/httpburst.out $$burst.got; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httplogs-amd64 testdata/httplogs.paslang; \
	timeout 120 $(BUILDDIR)/httplogs-amd64 > $(BUILDDIR)/httplogs-amd64.got 2> $(BUILDDIR)/httplogs-amd64.err; \
	sed -E 's/[0-9]+ms$$/<ms>/' $(BUILDDIR)/httplogs-amd64.got > $(BUILDDIR)/httplogs-amd64.normalized; \
	diff -u testdata/httplogs.out $(BUILDDIR)/httplogs-amd64.normalized; \
	printf "%s\n" "httpserver: GET /:token/items: Exception" | diff -u - $(BUILDDIR)/httplogs-amd64.err; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/httpsrv-sd testdata/httpsrv.paslang; \
	timeout 300 python3 -I scripts/check_httpsystemd.py $(BUILDDIR)/httpsrv-sd; \
	echo ok httpsrv0
	@set -e; \
	echo "==== index checks ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/bce_s testdata/bce.paslang; \
	if sed -n '/^p_f[.]0_5_table:/,/cfi_endproc/p' $(BUILDDIR)/bce_s.s | grep -q 'call rt_boundsfail'; then echo "bce: p_f[.]0_5_table kept a bounds check the loop does not need"; exit 1; fi; \
	sed -n '/^pas_main:/,/cfi_endproc/p' $(BUILDDIR)/bce_s.s | grep -q 'call rt_boundsfail'; \
	echo ok bce; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/inplace_s testdata/inplace.paslang; \
	sed -n '/^pas_main:/,/cfi_endproc/p' $(BUILDDIR)/inplace_s.s | grep -q 'addb $$10, '; \
	sed -n '/^pas_main:/,/cfi_endproc/p' $(BUILDDIR)/inplace_s.s | grep -q 'orw $$5, '; \
	echo ok inplace; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/narrowasm_s testdata/narrowasm.paslang; \
	test $$(sed -n '/^p_f[.]0_7_noclean:/,/cfi_endproc/p' $(BUILDDIR)/narrowasm_s.s | grep -c movzbl) -eq 0; \
	test $$(sed -n '/^p_f[.]0_5_clean:/,/cfi_endproc/p' $(BUILDDIR)/narrowasm_s.s | grep -c movzbl) -eq 1; \
	sed -n '/^p_f[.]0_4_bump:/,/cfi_endproc/p' $(BUILDDIR)/narrowasm_s.s | grep -q 'addb $$1, '; \
	echo ok narrowasm; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/bitops_s testdata/bitops.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/bitops_s.s > $(BUILDDIR)/bitops_pool.s; \
	grep -q 'rolq $$13, %r' $(BUILDDIR)/bitops_pool.s; \
	grep -q 'rolb %cl, %' $(BUILDDIR)/bitops_pool.s; \
	grep -q 'rorw %cl, %' $(BUILDDIR)/bitops_pool.s; \
	test $$(grep -A1 'sarq $$2, %r' $(BUILDDIR)/bitops_pool.s | grep -c movsbq) -eq 0; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/bitops_a testdata/bitops.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/bitops_a.s > $(BUILDDIR)/bitops_apool.s; \
	grep -q 'ror x[0-9]*, x[0-9]*, #51$$' $(BUILDDIR)/bitops_apool.s; \
	grep -q 'ror w[0-9]*, w[0-9]*, w16$$' $(BUILDDIR)/bitops_apool.s; \
	test $$(grep -A1 'asr x[0-9]*, x[0-9]*, #2$$' $(BUILDDIR)/bitops_apool.s | grep -c sxtb) -eq 0; \
	: the bit words on a pool register, P261: popcnt, lzcnt and tzcnt for x86-64-v3, and for the base the SWAR count, bsr and bsf; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/bitwords_s testdata/bitwords.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/bitwords_s.s > $(BUILDDIR)/bitwords_pool.s; \
	for i in 'popcntq %r' 'lzcntq %r' 'tzcntq %r' 'lzcntl %e' 'tzcntl %e' 'bswapq %r' 'rolw $$8, %'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/bitwords_pool.s || { echo "bitwords pool lacks $$i"; exit 1; }; \
	done; \
	if grep -q 'bsf\|bsr' $(BUILDDIR)/bitwords_pool.s; then echo "bitwords pool for v3 has bsf or bsr"; exit 1; fi; \
	test $$(grep -c rt_haspopcnt $(BUILDDIR)/bitwords_s.s) -eq 0; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/bitwords_b testdata/bitwords.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/bitwords_b.s > $(BUILDDIR)/bitwords_bpool.s; \
	test $$(grep -c popcnt $(BUILDDIR)/bitwords_bpool.s) -eq 0; \
	grep -qF -e 'movabsq $$6148914691236517205, %' $(BUILDDIR)/bitwords_bpool.s; \
	for i in 'bsfq %r' 'bsrq %r'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/bitwords_bpool.s || { echo "bitwords base pool lacks $$i"; exit 1; }; \
	done; \
	if grep -q 'lzcnt\|tzcnt' $(BUILDDIR)/bitwords_bpool.s; then echo "bitwords pool for base has lzcnt or tzcnt"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/bitwords_a testdata/bitwords.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/bitwords_a.s > $(BUILDDIR)/bitwords_apool.s; \
	for i in 'cnt v16.8b, v16.8b' 'rbit x' 'clz x' 'rev x' 'rev16 w'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/bitwords_apool.s || { echo "bitwords arm pool lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/bitmem_s testdata/bitmem.paslang; \
	grep -q 'xorw $$32768, v_w(%rip)' $(BUILDDIR)/bitmem_s.s; \
	grep -q 'andl $$-3, v_s32(%rip)' $(BUILDDIR)/bitmem_s.s; \
	grep -q 'subb $$10, v_b(%rip)' $(BUILDDIR)/bitmem_s.s; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/wide_s testdata/wide.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/wide_s.s | grep -q 'mulq %rcx'; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/wide_s.s | grep -q 'imulq %rcx'; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/wide_a testdata/wide.paslang; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/wide_a.s | grep -q 'umulh x'; \
	sed -n '/^p_f[.]0_4_pool:/,/cfi_endproc/p' $(BUILDDIR)/wide_a.s | grep -q 'smulh x'; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/memwords_s testdata/memwords.paslang; \
	for i in mfence lfence sfence prefetcht0 prefetchw 'xchgq' 'lock cmpxchgl' movnti; do \
	  grep -qF -e "$$i" $(BUILDDIR)/memwords_s.s || { echo "memwords lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/memwords_a testdata/memwords.paslang; \
	for i in 'dmb ish' 'dmb ishld' 'dmb ishst' 'prfm pldl1keep' 'prfm pstl1keep' 'ldarb' 'stlrb' 'ldaxr' 'stlxr'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/memwords_a.s || { echo "memwords arm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/cpuwords_s testdata/cpuwords.paslang; \
	for i in 'rdtsc' 'call rt_cyclefreq' 'rt_cpufeat(%rip), %rax' 'xgetbv'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/cpuwords_s.s || { echo "cpuwords lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/cpuwords_a testdata/cpuwords.paslang; \
	for i in 'mrs x0, cntvct_el0' 'mrs x0, cntfrq_el0' 'ubfx x0, x0, #'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/cpuwords_a.s || { echo "cpuwords arm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/cpufold_s testdata/cpufold.paslang; \
	if grep -q 'only on arm64' $(BUILDDIR)/cpufold_s.s; then echo "cpufold amd64 kept the arm64 branch"; exit 1; fi; \
	grep -q 'only on amd64' $(BUILDDIR)/cpufold_s.s; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/cpufold_a testdata/cpufold.paslang; \
	grep -q 'only on arm64' $(BUILDDIR)/cpufold_a.s; \
	if grep -q 'only on amd64' $(BUILDDIR)/cpufold_a.s; then echo "cpufold arm64 kept the amd64 branch"; exit 1; fi; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/vectors_s testdata/vectors.paslang; \
	for i in 'vpaddb %ymm' 'vpmulld %ymm' 'vzeroupper'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vectors_s.s || { echo "vectors lacks $$i"; exit 1; }; \
	done; \
	if grep -q 'btq \$$13, rt_cpufeat' $(BUILDDIR)/vectors_s.s; then echo "vectors tests rt_cpufeat at run time"; exit 1; fi; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/vectors_b testdata/vectors.paslang; \
	for i in 'paddusb %xmm' 'pmuludq %xmm' 'pminub %xmm' 'movdqu %xmm3, 16(%rax)'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vectors_b.s || { echo "vectors base lacks $$i"; exit 1; }; \
	done; \
	test $$(grep -c '%ymm' $(BUILDDIR)/vectors_b.s) -eq 0; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/vectors_a testdata/vectors.paslang; \
	for i in 'uqadd v' 'cmhi v' 'bsl v' 'ushl v' 'sshr v' 'ldr q17, [x9' 'str q17, [x9, #16]'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vectors_a.s || { echo "vectors arm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/vecmore_s testdata/vecmore.paslang; \
	for i in 'vpshufb %ymm' 'pshufb %xmm' 'vpmovmskb %ymm2, %eax' 'vextracti128 $$1' 'vcmpltps %ymm'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vecmore_s.s || { echo "vecmore lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/vecmore_b testdata/vecmore.paslang; \
	for i in '(%rbp,%rdx), %ecx' 'pmovmskb %xmm' 'psadbw %xmm4' 'minps %xmm' 'packuswb %xmm' 'cvtdq2ps %xmm' 'cmpltps %xmm'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vecmore_b.s || { echo "vecmore base lacks $$i"; exit 1; }; \
	done; \
	test $$(grep -c 'pshufb\|%ymm' $(BUILDDIR)/vecmore_b.s) -eq 0; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/vecmore_a testdata/vecmore.paslang; \
	for i in 'tbl v' 'sqxtun v' 'sqxtun2 v' 'sqxtn2 v' 'fcmgt v' 'fcmge v' 'uaddlv h18' 'saddlv d18' 'add v16.2d, v16.2d, v17.2d' 'addp d16, v16.2d' 'fmov x0, d16' 'fsqrt v' 'scvtf v' 'zip1 v' 'zip2 v'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vecmore_a.s || { echo "vecmore arm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/inlineasm_s testdata/inlineasm.paslang; \
	for i in '  pushq %rbx' '  popq %rbx' '  sqrtsd %xmm3, %xmm3' '  vpaddw %ymm4, %ymm4, %ymm4' '  vzeroupper' '  jnz 1b'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/inlineasm_s.s || { echo "inlineasm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/inlineasm_a testdata/inlineasm.paslang; \
	for i in '  str x19, [sp, #-16]!' '  ldr x19, [sp], #16' '  fsqrt d3, d3' '  add v6.16b, v5.16b, v5.16b' '  b.ne 1b'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/inlineasm_a.s || { echo "inlineasm arm lacks $$i"; exit 1; }; \
	done; \
	if grep -qF 'addq %rcx, %rax' $(BUILDDIR)/inlineasm_a.s; then echo "inlineasm arm took the amd64 block"; exit 1; fi; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/vecpool_s testdata/vecpool.paslang; \
	sed -n '/^p_f[.]0_3_dot:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_s.s > $(BUILDDIR)/vecpool_dot.s; \
	for i in '%xmm13' '%xmm14' '%xmm15' 'vpmulld %xmm1'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/vecpool_dot.s || { echo "vecpool Dot lacks $$i"; exit 1; }; \
	done; \
	sed -n '/^p_f.0_6_worker:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_s.s | grep -qF '%ymm14'; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/vecpool_b testdata/vecpool.paslang; \
	sed -n '/^p_f.0_6_worker:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_b.s | grep -qF '%xmm14'; \
	test $$(grep -c '%ymm' $(BUILDDIR)/vecpool_b.s) -eq 0; \
	if sed -n '/^p_f.0_8_declined:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_s.s | grep -qF '%xmm15'; then echo "vecpool Declined kept a viewed vector in a register"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/vecpool_a testdata/vecpool.paslang; \
	sed -n '/^p_f.0_6_worker:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_a.s | grep -qF 'v8.'; \
	sed -n '/^p_f.0_3_dot:/,/cfi_endproc/p' $(BUILDDIR)/vecpool_a.s | grep -qF 'v10.'; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/addrlocal_s testdata/addrlocal.paslang; \
	if sed -n '/^p_f[.]0_3_mix:/,/cfi_endproc/p' $(BUILDDIR)/addrlocal_s.s | grep -q 'movq %rsi, -[0-9]*(%rbp)'; then echo "addrlocal Mix kept n in memory"; exit 1; fi; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/rotwords_s testdata/rotwords.paslang; \
	for i in 'rclb $$1, %r' 'setc %r' 'btl $$0, %r'; do \
	  sed -n '/^p_f.0_5_ring9:/,/cfi_endproc/p' $(BUILDDIR)/rotwords_s.s | grep -qF -e "$$i" || { echo "rotwords Ring9 lacks $$i"; exit 1; }; \
	done; \
	for i in 'rclq $$1, -' 'setc %r'; do \
	  sed -n '/^p_f.0_7_wide256:/,/cfi_endproc/p' $(BUILDDIR)/rotwords_s.s | grep -qF -e "$$i" || { echo "rotwords Wide256 lacks $$i"; exit 1; }; \
	done; \
	for i in 'rclb $$1, -' 'rcrb $$1, -' 'shlb $$1, -' 'testb $$128, -'; do \
	  sed -n '/^p_f.0_5_mbyte:/,/cfi_endproc/p' $(BUILDDIR)/rotwords_s.s | grep -qF -e "$$i" || { echo "rotwords MByte lacks $$i"; exit 1; }; \
	done; \
	for i in 'rcrq $$1, ' 'shldq $$63, %rdx, %rax' 'divq %rsi'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/rotwords_s.s || { echo "rotwords lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/rotwords_a testdata/rotwords.paslang; \
	for i in 'extr x0, x0, x2, #63' 'strb w9, [x28, #256]' 'udiv x10, x1, x9'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/rotwords_a.s || { echo "rotwords arm lacks $$i"; exit 1; }; \
	done; \
	if sed -n '/^p_f.0_5_ring9:/,/cfi_endproc/p' $(BUILDDIR)/rotwords_a.s | grep -qF 'ldrb w9, [x28, #256]'; then echo "rotwords arm Ring9 reads Carry from memory"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/ctxwords_a testdata/ctxwords.paslang; \
	for i in 'bic x' 'eon x' 'orn x'; do \
	  grep -qF -e "$$i" $(BUILDDIR)/ctxwords_a.s || { echo "ctxwords arm lacks $$i"; exit 1; }; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/rotmem_s testdata/rotmem.paslang; \
	grep -qF 'call p_f.7_pasheap9_pasrotmem' $(BUILDDIR)/rotmem_s.s || { echo "rotmem does not call PasRotMem"; exit 1; }; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/rotmem_a testdata/rotmem.paslang; \
	grep -qF 'bl p_f.7_pasheap9_pasrotmem' $(BUILDDIR)/rotmem_a.s || { echo "rotmem arm does not call PasRotMem"; exit 1; }; \
	echo ok bitasm; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/addrform_s testdata/addrform.paslang; \
	grep -q 'v_w5-10(,%' $(BUILDDIR)/addrform_s.s; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/addrform_a testdata/addrform.paslang; \
	grep -q ', lsl #1]' $(BUILDDIR)/addrform_a.s; \
	echo ok addrform; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/bcerun_s testdata/bcerun.paslang; \
	grep -A3 'cmovbq' $(BUILDDIR)/bcerun_s.s | grep -q 'jae'; \
	grep -q '^  .p2align 5$$' $(BUILDDIR)/bcerun_s.s; \
	echo ok bcerun; \
	: the and, or and not of a condition as branches, P265: the same answers with every routine a call, and Digit two compares and two jumps; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/condjump0 testdata/condjump.paslang; \
	$(BUILDDIR)/condjump0 > $(BUILDDIR)/condjump0.got; \
	diff -u testdata/condjump.out $(BUILDDIR)/condjump0.got; \
	awk '/^p_f[.]0_5_digit:/,/ret$$/' $(BUILDDIR)/condjump.s > $(BUILDDIR)/condjump-digit.s; \
	grep -qE 'subq [$$]48, |leaq -48[(]' $(BUILDDIR)/condjump-digit.s && grep -q 'cmpq $$9, ' $(BUILDDIR)/condjump-digit.s && test $$(grep -cE '^  j(l|g|le|ge|a|be) ' $(BUILDDIR)/condjump-digit.s) -eq 1 || { echo "condjump.s: Digit's range is not one subtraction, one compare without sign and one jump (P292)"; exit 1; }; \
	if grep -q '^  set' $(BUILDDIR)/condjump-digit.s; then echo "condjump.s: Digit's condition makes a Boolean"; exit 1; fi; \
	echo ok condjump; \
	: the address of a var or const parameter in a register a run, P282: the sums under the stress of the collector, and every field read and written from that register, none from a pool register loaded from the slot; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/varparts > $(BUILDDIR)/varparts-gc.got; \
	diff -u testdata/varparts.out $(BUILDDIR)/varparts-gc.got; \
	for f in sum sumwhile sumconst bump; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/varparts.s > $(BUILDDIR)/varparts-$$f.s; \
	  grep -qE '[0-9]\(%r(bx|9|1[0-5])\)' $(BUILDDIR)/varparts-$$f.s || { echo "varparts.s: $$f reads no field from a kept register"; exit 1; }; \
	  if grep -qE '[0-9]\(%r(si|di)\)' $(BUILDDIR)/varparts-$$f.s; then echo "varparts.s: $$f reads a field through a pool register"; exit 1; fi; \
	done; \
	echo ok varparts-asm; \
	: a while or a repeat that counts runs in runs, P283: Spin and Spin2 work out a run end of 1023 passes with a cmov, Spin3 and Others, which do not count, work out none and test at every pass, a cmov of theirs being an if made a select by P307; \
	for f in spin spin2; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/whilerun.s | grep -A3 'leaq 1023(' | grep -q 'cmovgq' || { echo "whilerun.s: $$f does not run in runs"; exit 1; }; \
	done; \
	for f in spin3 others; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/whilerun.s | grep -q 'leaq 1023('; then echo "whilerun.s: $$f runs in runs"; exit 1; fi; \
	done; \
	echo ok whilerun-asm; \
	: a local or a Result written first starts as it is, P284: lazyzero under the stress and verify of the collector, and BothArms, CaseArms, ForBody and EarlyExit clear no slot of their frames; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/lazyzero > $(BUILDDIR)/lazyzero-gc.got; \
	diff -u testdata/lazyzero.out $(BUILDDIR)/lazyzero-gc.got; \
	for f in botharms casearms forbody earlyexit; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/^\.set/" $(BUILDDIR)/lazyzero.s | grep -q 'movq \$$0, -'; then echo "lazyzero.s: $$f clears a slot"; exit 1; fi; \
	done; \
	echo ok lazyzero-gc; \
	: a small map under the stress and verify of the collector, P285, its counts of memory left out; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/mapsmall nomem > $(BUILDDIR)/mapsmall-gc.got; \
	grep -v ' keys: ' testdata/mapsmall.out | diff -u - $(BUILDDIR)/mapsmall-gc.got; \
	echo ok mapsmall-gc; \
	: strings of one character under the stress and verify of the collector, P286, the count of memory left out; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/strone nomem > $(BUILDDIR)/strone-gc.got; \
	grep -v 'strings of one character' testdata/strone.out | diff -u - $(BUILDDIR)/strone-gc.got; \
	echo ok strone-gc; \
	: slices grown, cut and copied under the stress and verify of the collector, P287, the count of memory left out; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/slicefront nomem > $(BUILDDIR)/slicefront-gc.got; \
	grep -v '20000 slices' testdata/slicefront.out | diff -u - $(BUILDDIR)/slicefront-gc.got; \
	echo ok slicefront-gc; \
	: a leaf has no stack check and no frame, P288, nor a routine that calls nothing, P296, one that calls keeps both; \
	for f in twice thrice mix rot big three same konst tshape_area tshape_areak tshape_link; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/leafcall.s | grep -q 'cmpq 16(%r14)\|pushq %rbp'; then echo "leafcall.s: $$f has a stack check or a frame"; exit 1; fi; \
	done; \
	if awk '/^p_f[.]0_5_clamp:/,/cfi_endproc/' $(BUILDDIR)/leafcall.s | grep -q 'pushq %rbp'; then echo "leafcall.s: Clamp has a frame"; exit 1; fi; \
	if awk '/^p_f[.]0_5_clamp:/,/cfi_endproc/' $(BUILDDIR)/leafcall.s | grep -q 'cmpq 16(%r14)'; then echo "leafcall.s: Clamp has a stack check"; exit 1; fi; \
	awk '/^p_f[.]0_6_worker:/,/cfi_endproc/' $(BUILDDIR)/leafcall.s | grep -q 'cmpq 16(%r14)' || { echo "leafcall.s: Worker has no stack check"; exit 1; }; \
	echo ok leafcall-asm; \
	: an index its range proves in the array has no check, P289; \
	for f in masked modpos shifted onebased byteidx sumfor callmasked pairat tripleat; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/bceprove.s | grep -q rt_boundsfail; then echo "bceprove.s: $$f checks an index it proved"; exit 1; fi; \
	done; \
	echo ok bceprove-asm; \
	: a field of a record in the frame is its load or store operand from rbp, the record not formed again, P291; \
	test $$(awk '/^p_f[.]0_4_near:/,/cfi_endproc/' $(BUILDDIR)/framefield.s | grep -c 'leaq -[0-9]*(%rbp)') -le 1 || { echo "framefield.s: Near forms its record's address for its fields"; exit 1; }; \
	echo ok framefield-asm; \
	: a test of both ends of a range is one compare without sign, two ranges whose span overflows keep their compares, P292; \
	test $$(awk '/^p_f[.]0_4_bits:/,/cfi_endproc/' $(BUILDDIR)/rangetest.s | grep -cE '^  (ja|jbe|seta|setbe) ') -eq 13 || { echo "rangetest.s: Bits has not 13 ranges in one compare"; exit 1; }; \
	test $$(awk '/^p_f[.]0_6_narrow:/,/cfi_endproc/' $(BUILDDIR)/rangetest.s | grep -cE '^  (ja|jbe) ') -eq 8 || { echo "rangetest.s: Narrow has not 8 ranges in one compare"; exit 1; }; \
	echo ok rangetest-asm; \
	: a loop tests nothing at its passes, one CPU still runs the other routines, the collector stops a loop by a signal and reads its registers, and the pasasync table holds routines only, each past its stack check, P293; \
	test $$(awk '/^p_f[.]0_4_spin:/,/cfi_endproc/' $(BUILDDIR)/asyncspin.s | grep -c 'cmpq 16(%r14)') -le 1 || { echo "asyncspin.s: Spin tests the guard in its loop"; exit 1; }; \
	taskset -c 0 timeout 60 $(BUILDDIR)/asyncspin > $(BUILDDIR)/asyncspin-1.got; \
	diff -u testdata/asyncspin.out $(BUILDDIR)/asyncspin-1.got; \
	for w in "" "taskset -c 0"; do \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $$w timeout 300 $(BUILDDIR)/asyncgc > $(BUILDDIR)/asyncgc-gc.got; \
	  diff -u testdata/asyncgc.out $(BUILDDIR)/asyncgc-gc.got; \
	done; \
	python3 -I scripts/check_pasasync.py $(BUILDDIR)/asyncgc; \
	python3 -I scripts/check_pasasync.py $(BUILDDIR)/sysguid; \
	: PASLANG_ASYNCPREEMPTOFF=1 stops nothing by a signal, so the wait of Walker never ends and the cycle waits for it, as under the asyncpreemptoff of Go; \
	rc=0; PASLANG_ASYNCPREEMPTOFF=1 PASLANG_GCSTRESS=1 timeout 5 $(BUILDDIR)/asyncgc > /dev/null 2>&1 || rc=$$?; \
	test $$rc -eq 124 || { echo "asyncgc: PASLANG_ASYNCPREEMPTOFF=1 still stops Walker (exit $$rc)"; exit 1; }; \
	: a leaf without a check of its own, a frame of 192 bytes or more, is stopped by a signal at every depth with its vector registers in a block of their own, P342; \
	test $$(awk '/^p_f[.]0_4_spin:/,/cfi_endproc/' $(BUILDDIR)/asyncleaf.s | grep -c 'cmpq 16(%r14)') -eq 0 || { echo "asyncleaf.s: Spin checks its stack"; exit 1; }; \
	test $$(sed -n 's/^\.set \.Lfrp_f[.]0_4_spin, //p' $(BUILDDIR)/asyncleaf.s) -ge 192 || { echo "asyncleaf.s: Spin's frame is under 192 bytes"; exit 1; }; \
	for w in "" "taskset -c 0"; do \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $$w timeout 120 $(BUILDDIR)/asyncleaf > $(BUILDDIR)/asyncleaf-gc.got; \
	  diff -u testdata/asyncleaf.out $(BUILDDIR)/asyncleaf-gc.got; \
	done; \
	: a stop loads each vector register no wider than its saved bits ask, a movq for one with nothing from bit 64 on, so Zen still knows its upper bits clear, AMD 56305 2.11.5, P344; \
	test $$(awk '/^rt_asyncpreempt:/,/^rt_sigurg:/' $(BUILDDIR)/asyncgc.s | grep -cE '^  v?movq [0-9]+\(%rdx\), %xmm') -eq 16 || { echo "asyncgc.s: rt_asyncpreempt does not load its registers by movq"; exit 1; }; \
	test $$(awk '/^rt_yieldpoint:/,/^rt_xget:/' $(BUILDDIR)/asyncgc.s | grep -cE '^  v?movq [0-9]+\(%rdx\), %xmm') -eq 16 || { echo "asyncgc.s: rt_yieldpoint does not load its registers by movq"; exit 1; }; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/asyncgc-base testdata/asyncgc.paslang; \
	test $$(awk '/^rt_asyncpreempt:/,/^rt_sigurg:/' $(BUILDDIR)/asyncgc-base.s | grep -cE '^  movq [0-9]+\(%rdx\), %xmm') -eq 16 || { echo "asyncgc-base.s: rt_asyncpreempt does not load its registers by movq"; exit 1; }; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/asyncgc-base > $(BUILDDIR)/asyncgc-base.got; \
	diff -u testdata/asyncgc.out $(BUILDDIR)/asyncgc-base.got; \
	echo ok async-asm; \
	: a word worked out in the pool lands in the register that reads it, an argument, a condition, a WriteLn operand, P328; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/argreg0 testdata/argreg.paslang; \
	$(BUILDDIR)/argreg0 > $(BUILDDIR)/argreg0.got; \
	diff -u testdata/argreg.out $(BUILDDIR)/argreg0.got; \
	python3 -I scripts/check_argreg.py $(BUILDDIR)/argreg0.s; \
	echo ok argreg-asm; \
	: several arguments worked out in the pool push nothing, a direct call, a method and a routine value, P332; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/manyargs0 testdata/manyargs.paslang; \
	$(BUILDDIR)/manyargs0 > $(BUILDDIR)/manyargs0.got; \
	diff -u testdata/manyargs.out $(BUILDDIR)/manyargs0.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/manyargs0.s; \
	echo ok manyargs-asm; \
	: every argument that calls nothing pushes nothing, elements, fields and divisions among them, P355; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/heldargs0 testdata/heldargs.paslang; \
	$(BUILDDIR)/heldargs0 > $(BUILDDIR)/heldargs0.got; \
	diff -u testdata/heldargs.out $(BUILDDIR)/heldargs0.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/heldargs0.s --routines=p_f.0_8_bydirect,p_f.0_9_bydirect5,p_f.0_8_bymethod,p_f.0_9_bymethode,p_f.0_7_byvalue,p_f.0_8_byvalue5,p_f.0_9_bymethval,p_f.0_7_byiface,p_f.0_8_bynested; \
	echo ok heldargs-asm; \
	: the value of a division lands in the register that reads it, its dividend in rax, P356; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/divreg0 testdata/divreg.paslang; \
	$(BUILDDIR)/divreg0 > $(BUILDDIR)/divreg0.got; \
	diff -u testdata/divreg.out $(BUILDDIR)/divreg0.got; \
	python3 -I scripts/check_divmove.py $(BUILDDIR)/divreg0.s --min=10; \
	echo ok divreg-asm; \
	: a nested routine reads and writes the variables of its outer routines in the pool, P357; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/uplevel0 testdata/uplevel.paslang; \
	$(BUILDDIR)/uplevel0 > $(BUILDDIR)/uplevel0.got; \
	diff -u testdata/uplevel.out $(BUILDDIR)/uplevel0.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/uplevel0.s --routines=p_n.25_p_n.13_p_f.0_5_outer3_mid4_deep; \
	echo ok uplevel-asm; \
	: a loop that calls keeps its variables in registers across the calls, P384, at -inline 0 and under the verify and stress modes of the collector; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/isles0 testdata/isles.paslang; \
	$(BUILDDIR)/isles0 > $(BUILDDIR)/isles0.got; \
	diff -u testdata/isles.out $(BUILDDIR)/isles0.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 300 $(BUILDDIR)/isles0 > $(BUILDDIR)/isles0.vgot; \
	diff -u testdata/isles.out $(BUILDDIR)/isles0.vgot; \
	echo ok isles-asm; \
	: the address of a pointer element is one lea from the registers of the pointer and the index, and the loads and stores through it take them, P385; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/ptrelem0 testdata/ptrelem.paslang; \
	$(BUILDDIR)/ptrelem0 > $(BUILDDIR)/ptrelem0.got; \
	diff -u testdata/ptrelem.out $(BUILDDIR)/ptrelem0.got; \
	python3 -I scripts/check_ptrelem.py $(BUILDDIR)/ptrelem0.s; \
	echo ok ptrelem-asm; \
	: a store whose place is registers and a constant alone names it at once and pushes no value, P386; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/storereg0 testdata/storereg.paslang; \
	$(BUILDDIR)/storereg0 > $(BUILDDIR)/storereg0.got; \
	diff -u testdata/storereg.out $(BUILDDIR)/storereg0.got; \
	python3 -I scripts/check_storereg.py $(BUILDDIR)/storereg0.s; \
	echo ok storereg-asm; \
	: a comparison whose sides the pool cannot hold, as a condition, is one compare and one branch, no Boolean made and tested, P390; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/cmpdeep0 testdata/cmpdeep.paslang; \
	$(BUILDDIR)/cmpdeep0 > $(BUILDDIR)/cmpdeep0.got; \
	diff -u testdata/cmpdeep.out $(BUILDDIR)/cmpdeep0.got; \
	python3 -I scripts/check_cmpdeep.py $(BUILDDIR)/cmpdeep.s; \
	python3 -I scripts/check_cmpdeep.py $(BUILDDIR)/cmpdeep0.s; \
	echo ok cmpdeep-asm; \
	: an expression deeper than the pool keeps a left side in rdx while its right side is worked out in the pool, no push, P391; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/parkleft0 testdata/parkleft.paslang; \
	$(BUILDDIR)/parkleft0 > $(BUILDDIR)/parkleft0.got; \
	diff -u testdata/parkleft.out $(BUILDDIR)/parkleft0.got; \
	python3 -I scripts/check_parkleft.py $(BUILDDIR)/parkleft.s; \
	python3 -I scripts/check_parkleft.py $(BUILDDIR)/parkleft0.s; \
	echo ok parkleft-asm; \
	: an element of a slice from its place is worked out from the slice pointer and length alone, its capacity not loaded, P392; \
	python3 -I scripts/check_slicehead.py $(BUILDDIR)/slicehead.s; \
	echo ok slicehead-asm; \
	: a value of 0..255 against a constant set is a bit test of the set word, no push and no range check, P387; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/bytesetin0 testdata/bytesetin.paslang; \
	$(BUILDDIR)/bytesetin0 > $(BUILDDIR)/bytesetin0.got; \
	diff -u testdata/bytesetin.out $(BUILDDIR)/bytesetin0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/bytesetin-base testdata/bytesetin.paslang; \
	$(BUILDDIR)/bytesetin-base > $(BUILDDIR)/bytesetin-base.got; \
	diff -u testdata/bytesetin.out $(BUILDDIR)/bytesetin-base.got; \
	python3 -I scripts/check_bytesetin.py $(BUILDDIR)/bytesetin.s; \
	python3 -I scripts/check_bytesetin.py $(BUILDDIR)/bytesetin0.s; \
	python3 -I scripts/check_bytesetin.py $(BUILDDIR)/bytesetin-base.s; \
	echo ok bytesetin-asm; \
	: a bit count of a value an if proved not zero is bsf or bsr alone under -cpu base, no sentinel, P394; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/bitnz-base testdata/bitnz.paslang; \
	$(BUILDDIR)/bitnz-base > $(BUILDDIR)/bitnz-base.got; \
	diff -u testdata/bitnz.out $(BUILDDIR)/bitnz-base.got; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/bitnz-base0 testdata/bitnz.paslang; \
	$(BUILDDIR)/bitnz-base0 > $(BUILDDIR)/bitnz-base0.got; \
	diff -u testdata/bitnz.out $(BUILDDIR)/bitnz-base0.got; \
	python3 -I scripts/check_bitnz.py $(BUILDDIR)/bitnz-base.s; \
	python3 -I scripts/check_bitnz.py $(BUILDDIR)/bitnz-base0.s; \
	echo ok bitnz-asm; \
	: the straight code of a routine keeps its variables in registers across its calls, Move in a region, a zero only where a read may come first, P396; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/straight0 testdata/straight.paslang; \
	$(BUILDDIR)/straight0 > $(BUILDDIR)/straight0.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/straight-base testdata/straight.paslang; \
	$(BUILDDIR)/straight-base > $(BUILDDIR)/straight-base.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight-base.got; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/straight-base0 testdata/straight.paslang; \
	$(BUILDDIR)/straight-base0 > $(BUILDDIR)/straight-base0.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight-base0.got; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 $(BUILDDIR)/straight0 > $(BUILDDIR)/straight0-gc.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight0-gc.got; \
	python3 -I scripts/check_straight.py $(BUILDDIR)/straight.s; \
	python3 -I scripts/check_straight.py $(BUILDDIR)/straight0.s; \
	python3 -I scripts/check_straight.py $(BUILDDIR)/straight-base.s; \
	echo ok straight-asm; \
	: a word field of an object a register holds is one load where it lies, an operand of add and cmp, P397; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/regleaf0 testdata/regleaf.paslang; \
	$(BUILDDIR)/regleaf0 > $(BUILDDIR)/regleaf0.got; \
	diff -u testdata/regleaf.out $(BUILDDIR)/regleaf0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/regleaf-base testdata/regleaf.paslang; \
	$(BUILDDIR)/regleaf-base > $(BUILDDIR)/regleaf-base.got; \
	diff -u testdata/regleaf.out $(BUILDDIR)/regleaf-base.got; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 $(BUILDDIR)/regleaf0 > $(BUILDDIR)/regleaf0-gc.got; \
	diff -u testdata/regleaf.out $(BUILDDIR)/regleaf0-gc.got; \
	python3 -I scripts/check_regleaf.py $(BUILDDIR)/regleaf.s; \
	python3 -I scripts/check_regleaf.py $(BUILDDIR)/regleaf0.s; \
	python3 -I scripts/check_regleaf.py $(BUILDDIR)/regleaf-base.s; \
	echo ok regleaf-asm; \
	: Inc and Dec of a place in memory by a constant or a register are one add or sub with the place as its operand, P402; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/incplace0 testdata/incplace.paslang; \
	$(BUILDDIR)/incplace0 > $(BUILDDIR)/incplace0.got; \
	diff -u testdata/incplace.out $(BUILDDIR)/incplace0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/incplace-base testdata/incplace.paslang; \
	$(BUILDDIR)/incplace-base > $(BUILDDIR)/incplace-base.got; \
	diff -u testdata/incplace.out $(BUILDDIR)/incplace-base.got; \
	python3 -I scripts/check_incplace.py $(BUILDDIR)/incplace.s; \
	python3 -I scripts/check_incplace.py $(BUILDDIR)/incplace0.s; \
	python3 -I scripts/check_incplace.py $(BUILDDIR)/incplace-base.s; \
	echo ok incplace-asm; \
	: an element of a slice an object field holds takes its pointer and length where they lie, no push, P398; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/sliceat0 testdata/sliceat.paslang; \
	$(BUILDDIR)/sliceat0 > $(BUILDDIR)/sliceat0.got; \
	diff -u testdata/sliceat.out $(BUILDDIR)/sliceat0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/sliceat-base testdata/sliceat.paslang; \
	$(BUILDDIR)/sliceat-base > $(BUILDDIR)/sliceat-base.got; \
	diff -u testdata/sliceat.out $(BUILDDIR)/sliceat-base.got; \
	python3 -I scripts/check_sliceat.py $(BUILDDIR)/sliceat.s; \
	python3 -I scripts/check_sliceat.py $(BUILDDIR)/sliceat0.s; \
	python3 -I scripts/check_sliceat.py $(BUILDDIR)/sliceat-base.s; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sliceoob testdata/sliceoob.paslang; \
	if $(BUILDDIR)/sliceoob > $(BUILDDIR)/sliceoob.got 2> $(BUILDDIR)/sliceoob.err; then echo "sliceoob ran past the end of its slice"; exit 1; fi; \
	diff -u testdata/sliceoob.out $(BUILDDIR)/sliceoob.got; \
	grep -q 'index 2 out of range \[0..1\] at line 13' $(BUILDDIR)/sliceoob.err; \
	echo ok sliceat-asm; \
	: Move whose arguments call nothing sets its three registers with no push, P399; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/moveregs0 testdata/moveregs.paslang; \
	$(BUILDDIR)/moveregs0 > $(BUILDDIR)/moveregs0.got; \
	diff -u testdata/moveregs.out $(BUILDDIR)/moveregs0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/moveregs-base testdata/moveregs.paslang; \
	$(BUILDDIR)/moveregs-base > $(BUILDDIR)/moveregs-base.got; \
	diff -u testdata/moveregs.out $(BUILDDIR)/moveregs-base.got; \
	python3 -I scripts/check_moveregs.py $(BUILDDIR)/moveregs.s; \
	python3 -I scripts/check_moveregs.py $(BUILDDIR)/moveregs0.s; \
	python3 -I scripts/check_moveregs.py $(BUILDDIR)/moveregs-base.s; \
	echo ok moveregs-asm; \
	: a call in a statement goes first into a hidden variable and a call alone takes and leaves registers, P400; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/splitcall0 testdata/splitcall.paslang; \
	$(BUILDDIR)/splitcall0 > $(BUILDDIR)/splitcall0.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall0.got; \
	$(OUTDIR)/paslangc -cpu base -inline 0 -o $(BUILDDIR)/splitcall-base0 testdata/splitcall.paslang; \
	$(BUILDDIR)/splitcall-base0 > $(BUILDDIR)/splitcall-base0.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall-base0.got; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/splitcall-base testdata/splitcall.paslang; \
	$(BUILDDIR)/splitcall-base > $(BUILDDIR)/splitcall-base.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall-base.got; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 $(BUILDDIR)/splitcall0 > $(BUILDDIR)/splitcall0-gc.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall0-gc.got; \
	python3 -I scripts/check_splitcall.py $(BUILDDIR)/splitcall0.s; \
	python3 -I scripts/check_splitcall.py $(BUILDDIR)/splitcall-base0.s; \
	echo ok splitcall-asm; \
	: a routine with nested ones zeroes only the locals a read may reach first, P358; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/nestzero0 testdata/nestzero.paslang; \
	$(BUILDDIR)/nestzero0 > $(BUILDDIR)/nestzero0.got; \
	diff -u testdata/nestzero.out $(BUILDDIR)/nestzero0.got; \
	python3 -I scripts/check_nestzero.py $(BUILDDIR)/nestzero0.s --expect=p_f.0_5_early:2,p_f.0_4_late:0,p_f.0_6_branch:2,p_f.0_9_writeback:1; \
	echo ok nestzero-asm
	@set -e; \
	: the asm checks go on in a recipe of their own, each under 64 KiB, P397; \
	: the left side of a binary operation waits in r11 while a right side that calls nothing is worked out, P360; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/keepleft0 testdata/keepleft.paslang; \
	$(BUILDDIR)/keepleft0 > $(BUILDDIR)/keepleft0.got; \
	diff -u testdata/keepleft.out $(BUILDDIR)/keepleft0.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/keepleft0.s --routines=p_f.0_5_bysum,p_f.0_5_bysub,p_f.0_5_bymul,p_f.0_6_byless,p_f.0_9_byatleast,p_f.0_5_bydiv,p_f.0_5_bymod,p_n.15_p_f.0_7_byouter3_in1; \
	echo ok keepleft-asm; \
	: a closure or nested routine that calls nothing has no frame, its link kept in r10, P334; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/nestflat0 testdata/nestflat.paslang; \
	$(BUILDDIR)/nestflat0 > $(BUILDDIR)/nestflat0.got; \
	diff -u testdata/nestflat.out $(BUILDDIR)/nestflat0.got; \
	python3 -I scripts/check_nestflat.py $(BUILDDIR)/nestflat0.s --flat=p_n.13_p_f.0_5_outer7_flatadd,p_n.13_p_f.0_5_outer9_flatlocal,p_n.13_p_f.0_5_outer8_flatbump,p_n.25_p_n.13_p_f.0_5_outer3_mid8_flatdeep,p_a.13_p_f.0_5_adder1_1 --framed=p_n.13_p_f.0_5_outer3_mid,p_f.0_5_outer; \
	echo ok nestflat-asm; \
	: a routine with no frame works its value out in rax, P361; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/retreg0 testdata/retreg.paslang; \
	$(BUILDDIR)/retreg0 > $(BUILDDIR)/retreg0.got; \
	diff -u testdata/retreg.out $(BUILDDIR)/retreg0.got; \
	python3 -I scripts/check_retreg.py $(BUILDDIR)/retreg0.s --routines=p_f.0_4_sum2,p_f.0_5_scale,p_f.0_4_half,p_f.0_4_addg,p_f.0_5_early,p_a.15_p_f.0_7_makeadd1_1 --short=p_a.15_p_f.0_7_makeadd1_1:2,p_f.0_4_sum2:1,p_f.0_4_addg:2; \
	echo ok retreg-asm; \
	: a routine whose result is a block writes it into the buffer its caller gives in rax, P153; \
	: a global that holds a pointer is no such buffer since P698, the collector copies the result into it; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/recres0 testdata/recres.paslang; \
	$(BUILDDIR)/recres0 > $(BUILDDIR)/recres0.got; \
	diff -u testdata/recres.out $(BUILDDIR)/recres0.got; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/recres0.s --routines=p_f.0_5_mkmid,p_f.0_5_mkbig,p_f.0_5_mkset,p_f.0_5_mkodd,p_m.14_t_u.0_6_tshape5_twice,p_m.14_t_u.0_6_tboxer5_boxed,p_f.0_5_climb,p_f.0_4_wrap,p_a.8_p_f.0_0_1_1 --dest=4; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/recres0.s --regs=p_f.0_6_mkpair,p_f.0_4_swap,p_o.0_0_3_add5_tpair5_tpair,p_m.14_t_u.0_6_tshape3_box,p_m.14_t_u.0_6_tshape5_unit1,p_m.14_t_u.0_6_tshape9_getcorner,p_m.15_t_u.0_7_tsquare3_box,p_f.0_6_climb2,p_f.0_5_outer,p_f.0_5_risky,p_f.0_4_grow,p_n.13_p_f.0_5_outer5_inner --short=p_f.0_6_mkpair:2; \
	echo ok recres-asm; \
	: a block of one to three words comes back in rax, rdx and r8, a Result of whole-word fields kept word by word, P366; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/regres0 testdata/regres.paslang; \
	$(BUILDDIR)/regres0 > $(BUILDDIR)/regres0.got; \
	diff -u testdata/regres.out $(BUILDDIR)/regres0.got; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/regres0.s --regs=p_f.0_5_mkone,p_f.0_6_mkpair,p_f.0_3_rot,p_f.0_4_rot3,p_f.0_4_bump,p_f.0_4_pick,p_f.0_3_sum,p_f.0_5_twice,p_f.0_7_mknamed,p_f.0_8_mkpacked,p_f.0_6_mkreal,p_f.0_6_mkarr3,p_m.16_t_u.0_8_tcounter4_pair,p_m.16_t_u.0_8_tcounter3_tri --short=p_f.0_6_mkpair:2,p_f.0_3_rot:3,p_f.0_5_mkone:1; \
	echo ok regres-asm; \
	: a record written field by field before it is read starts with no zero, P367; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/fieldfirst0 testdata/fieldfirst.paslang; \
	$(BUILDDIR)/fieldfirst0 > $(BUILDDIR)/fieldfirst0.got; \
	diff -u testdata/fieldfirst.out $(BUILDDIR)/fieldfirst0.got; \
	python3 -I scripts/check_fieldfirst.py $(BUILDDIR)/fieldfirst0.s --zeros=p_f.0_4_full:0,p_f.0_4_both:0,p_f.0_4_part:2,p_f.0_9_readfirst:5,p_f.0_6_branch:5,p_f.0_5_early:5,p_f.0_3_gap:2,p_f.0_8_localsum:5; \
	echo ok fieldfirst-asm; \
	: a block assigned is copied as Move copies and zeroed as FillChar zeroes, with no test of a zero address, in line up to 128 bytes, P370; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/blockcopy1 testdata/blockcopy.paslang; \
	if grep -q 'stblob' $(BUILDDIR)/blockcopy1.s; then echo "blockcopy.s: a block store tests a zero address"; exit 1; fi; \
	if awk '/^p_f[.]0_3_t40:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1.s | grep -qE 'call rt_memcpy|rep stosb'; then echo "blockcopy.s: T40 copies or zeroes out of line"; exit 1; fi; \
	if awk '/^p_f[.]0_4_t200:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1.s | grep -q 'rep stosb'; then echo "blockcopy.s: T200 zeroes a variable with rep stosb"; exit 1; fi; \
	awk '/^p_f[.]0_4_t300:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1.s | grep -q 'call rt_memcpy' || { echo "blockcopy.s: T300 copies no block with rt_memcpy"; exit 1; }; \
	echo ok blockcopy-asm; \
	: a routine whose result is a block goes in where it is called, a field of it read where Result came from, P368; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/blockinl1 testdata/blockinl.paslang; \
	grep -q 'movq v_g+120+16(%rip), %r' $(BUILDDIR)/blockinl1.s || { echo "blockinl.s: Get(4).C is not one load of G[4].C"; exit 1; }; \
	if awk '/^p_f[.]0_5_fresh:/,/cfi_endproc/' $(BUILDDIR)/blockinl1.s | grep -q 'call'; then echo "blockinl.s: Fresh calls"; exit 1; fi; \
	test $$(awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/blockinl1.s | grep -c 'call p_f[.]0_3_get$$') -eq 1 || { echo "blockinl.s: the main block does not call Get once"; exit 1; }; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/blockinl1.s | grep -q 'call p_f[.]0_6_mkpair$$'; then echo "blockinl.s: the main block calls MkPair"; exit 1; fi; \
	echo ok blockinl-asm; \
	: a method called with the dispatch the compiler fixes goes in where it is called, its Self the object, a virtual one keeping its dispatch, P369; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/methinl1 testdata/methinl.paslang; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/methinl1.s | grep -qE 'call p_m[.]12_t_u[.]0_4_tbox(4_bump|3_add|5_twice)$$'; then echo "methinl.s: the main block calls Bump, Add or Twice"; exit 1; fi; \
	test $$(awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/methinl1.s | grep -c 'call \*') -eq 4 || { echo "methinl.s: the main block does not make its four virtual calls"; exit 1; }; \
	: the compiler, TypeOf put in place: IsStrTyp reads the Kind of the element of FTypes with no call; \
	isstrtyp=$$(awk '\
	  NR == 1 && $$0 !~ /linux amd64 [*]\/$$/ { exit } \
	  $$0 == "p_m.23_t_u.8_pasparse7_tparser8_isstrtyp:" { found = 1 } \
	  found && /^[.]section/ { exit } \
	  found && /^  [.]cfi_startproc$$/ { started = 1 } \
	  started && /^  ret$$/ { returned = 1 } \
	  found { print } \
	  started && /^  [.]cfi_endproc$$/ { complete = returned; exit } \
	  END { if (!complete) exit 1 }' "$(BUILDDIR)/stage/pasparse.s") || \
	  { echo "pasparse.s: cannot read a complete IsStrTyp body" >&2; exit 1; }; \
	case "$$isstrtyp" in *'call p_m.23_t_u.8_pasparse7_tparser6_typeof'*) echo "pasparse.s: IsStrTyp calls TypeOf"; exit 1;; esac; \
	echo ok methinl-asm; \
	: Result and the main block globals no routine names are operands a call put in place cannot change, so the call to their right goes in, and a global a routine writes or whose address is taken keeps its place, P371; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/aheadres1 testdata/aheadres.paslang; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_f[.]0_3_tri$$'; then echo "aheadres.s: the main block calls Tri"; exit 1; fi; \
	if awk '/^p_f[.]0_6_sumtri:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_'; then echo "aheadres.s: SumTri calls"; exit 1; fi; \
	if awk '/^p_f[.]0_3_acc:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_'; then echo "aheadres.s: Acc calls"; exit 1; fi; \
	awk '/^p_f[.]0_6_nested:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_f[.]0_3_tri$$' || { echo "aheadres.s: Nested, whose Result a nested routine names, put Tri ahead"; exit 1; }; \
	awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_f[.]0_4_bump$$' || { echo "aheadres.s: g + Bump put Bump ahead"; exit 1; }; \
	awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/aheadres1.s | grep -q 'call p_f[.]0_6_incvia$$' || { echo "aheadres.s: w + IncVia put IncVia ahead"; exit 1; }; \
	echo ok aheadres-asm; \
	: the address of an element goes straight into the register that reads it, its index in the pool register that worked it out, P373; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/elemaddr1 testdata/elemaddr.paslang; \
	grep -q 'leaq v_g0(,%rsi,8), %rsi' $(BUILDDIR)/elemaddr1.s || { echo "elemaddr.s: an element of g0 is not worked out in rsi"; exit 1; }; \
	awk '/^p_f[.]0_8_runlocal:/,/cfi_endproc/' $(BUILDDIR)/elemaddr1.s | grep -qE 'leaq -[0-9]+\(%rbp,%rsi,8\), %rsi' || { echo "elemaddr.s: RunLocal works out no element in rsi"; exit 1; }; \
	echo ok elemaddr-asm; \
	: an index tested against both ends of a slice is one compare without sign and one branch, its length the word at 8 alone, P377; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/boundsidiom1 testdata/boundsidiom.paslang; \
	for f in ina outa inr inp zero; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/boundsidiom1.s > $(BUILDDIR)/boundsidiom-$$f.s; \
	  test $$(grep -cE '^  (jb|jae) ' $(BUILDDIR)/boundsidiom-$$f.s) -eq 1 || { echo "boundsidiom.s: $$f is not one branch without sign"; exit 1; }; \
	  if grep -q 'set' $(BUILDDIR)/boundsidiom-$$f.s; then echo "boundsidiom.s: $$f makes a Boolean"; exit 1; fi; \
	done; \
	: the compiler, TypeOf put in place: its check in IsStrTyp makes no Boolean of its index against High, its own result the one setcc; \
	case "$$isstrtyp" in *'setg %al'*) echo "pasparse.s: the check in IsStrTyp makes a Boolean"; exit 1;; esac; \
	echo ok boundsidiom-asm; \
	: the hidden variables of bodies put in place share the frame slots their lives do not meet, a pointer slot with pointers only, P378; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/hidshare1 testdata/hidshare.paslang; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/hidshare1 > $(BUILDDIR)/hidshare1.got; \
	diff -u testdata/hidshare.out $(BUILDDIR)/hidshare1.got; \
	f=$$(grep -o '\.set \.Lfrp_f[.]0_4_many, [0-9]*' $(BUILDDIR)/hidshare1.s | grep -o '[0-9]*$$'); \
	test "$$f" -le 128 || { echo "hidshare.s: Many takes $$f bytes of frame"; exit 1; }; \
	echo ok hidshare-asm; \
	: c + k * x and y + k * x are one lea, x := x + k * y one lea on the register of x, r13 and rbp are never the base of a lea with an index, and a load at p - k takes the offset, P294; \
	awk '/^p_f[.]0_4_off8:/,/cfi_endproc/' $(BUILDDIR)/leaform.s > $(BUILDDIR)/leaform-off8.s; \
	grep -q 'leaq 8(,%r[a-z0-9]*,8), ' $(BUILDDIR)/leaform-off8.s || { echo "leaform.s: Off8 is not one lea"; exit 1; }; \
	if grep -qE 'imulq|shlq|addq' $(BUILDDIR)/leaform-off8.s; then echo "leaform.s: Off8 multiplies, shifts or adds"; exit 1; fi; \
	awk '/^p_f[.]0_4_base:/,/cfi_endproc/' $(BUILDDIR)/leaform.s | grep -qE 'leaq \(%[a-z0-9]+,%[a-z0-9]+,4\)' || { echo "leaform.s: Base is not one lea"; exit 1; }; \
	test $$(awk '/^p_f[.]0_4_loop:/,/cfi_endproc/' $(BUILDDIR)/leaform.s | grep -cE 'leaq \(%[a-z0-9]+,%[a-z0-9]+,[248]\), ') -eq 4 || { echo "leaform.s: the loop of Loop has not four leas"; exit 1; }; \
	if grep -qE 'leaq [-0-9]*\(%(r13|rbp),%' $(BUILDDIR)/leaform.s; then echo "leaform.s: r13 or rbp is the base of a lea with an index"; exit 1; fi; \
	awk '/^p_f[.]0_4_back:/,/cfi_endproc/' $(BUILDDIR)/leaform.s > $(BUILDDIR)/leaform-back.s; \
	test $$(grep -cE 'movq -(8|16)\(%r(si|di|[0-9]+)\), ' $(BUILDDIR)/leaform-back.s) -eq 2 || { echo "leaform.s: Back does not load at p - 8 and p - 16"; exit 1; }; \
	if grep -qE 'subq \$$(8|16), ' $(BUILDDIR)/leaform-back.s; then echo "leaform.s: Back subtracts before it loads"; exit 1; fi; \
	echo ok leaform-asm; \
	: every failure of a check and every slow path that comes back is after the ret of its routine, so the fast path takes no branch, P299 and P300; \
	python3 -I scripts/check_cold.py $(BUILDDIR)/coldfail.s 40 boundsfail,divzero,sqrtneg,realrange,bitfail,setfail,funnelfail,asfail,strappendc,strunique,fillbig; \
	echo ok coldfail-asm; \
	: a loop whose only calls sit on slow paths keeps its variables in registers, P301: coldloop under the stress of the collector, and no loop of it calls or writes its frame; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/coldloop > $(BUILDDIR)/coldloop-gc.got; \
	diff -u testdata/coldloop.out $(BUILDDIR)/coldloop-gc.got; \
	python3 -I scripts/check_coldloop.py $(BUILDDIR)/coldloop.s counted,twocounters,shared,global,walk,deep,wash,wipe,own; \
	echo ok coldloop-asm; \
	: a pointer a region keeps in a register is tested where it lives, P303: ptrwalk under the stress of the collector, and its walks test their pointer with a test of the register, never a compare with 0; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/ptrwalk > $(BUILDDIR)/ptrwalk-gc.got; \
	diff -u testdata/ptrwalk.out $(BUILDDIR)/ptrwalk-gc.got; \
	for f in widths last zeros spell; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/ptrwalk.s > $(BUILDDIR)/ptrwalk-$$f.s; \
	  grep -qE '^  testq %([a-z0-9]+), %\1$$' $(BUILDDIR)/ptrwalk-$$f.s || { echo "ptrwalk.s: $$f does not test its pointer in its register"; exit 1; }; \
	  if grep -qE 'cmpq \$$0, %' $(BUILDDIR)/ptrwalk-$$f.s; then echo "ptrwalk.s: $$f compares a register with 0"; exit 1; fi; \
	done; \
	echo ok ptrwalk-asm; \
	: no jump goes to the next instruction in any golden program, P305: an if without an else, the last arm of a case and an Exit that ends a routine fall through; \
	python3 -I scripts/check_nextjump.py $(foreach t,$(GOLDEN),$(BUILDDIR)/$(t).s); \
	echo ok nextjump; \
	: Move and FillChar of a constant count up to 128 bytes are loads and stores in line, P304: movefill under the stress of the collector, no call and no rep stosb for 1 to 128 bytes, rt_memcpy from 129; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/movefill > $(BUILDDIR)/movefill-gc.got; \
	diff -u testdata/movefill.out $(BUILDDIR)/movefill-gc.got; \
	for f in c1 c3 c8 c16 c17 c100 c128 whole; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/movefill.s | grep -qE 'call rt_memcpy|rep stosb'; then echo "movefill.s: $$f calls rt_memcpy or fills with rep stosb"; exit 1; fi; \
	done; \
	: the processor decides past 128 bytes, P372, for the base one Move of 129 bytes calls rt_memcpy and no ymm register is named, with AVX, v3, up to 256 bytes are 32-byte words in line and vzeroupper, from 257 rt_memcpy; \
	$(OUTDIR)/paslangc -cpu base -o $(BUILDDIR)/movefill-base testdata/movefill.paslang; \
	$(BUILDDIR)/movefill-base > $(BUILDDIR)/movefill-base.got; \
	diff -u testdata/movefill.out $(BUILDDIR)/movefill-base.got; \
	awk '/^p_f[.]0_4_c129:/,/cfi_endproc/' $(BUILDDIR)/movefill-base.s | grep -q 'call rt_memcpy' || { echo "movefill-base.s: c129 does not call rt_memcpy"; exit 1; }; \
	if grep -q 'ymm' $(BUILDDIR)/movefill-base.s; then echo "movefill-base.s: a ymm register on the base processor"; exit 1; fi; \
	$(OUTDIR)/paslangc -cpu v3 -o $(BUILDDIR)/movefill-v3 testdata/movefill.paslang; \
	$(BUILDDIR)/movefill-v3 > $(BUILDDIR)/movefill-v3.got; \
	diff -u testdata/movefill.out $(BUILDDIR)/movefill-v3.got; \
	for f in c129 c200 c256; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/movefill-v3.s | grep -q 'call rt_memcpy'; then echo "movefill-v3.s: $$f calls rt_memcpy"; exit 1; fi; \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/movefill-v3.s | grep -q 'vzeroupper' || { echo "movefill-v3.s: $$f leaves the upper halves dirty"; exit 1; }; \
	done; \
	awk '/^p_f[.]0_4_c257:/,/cfi_endproc/' $(BUILDDIR)/movefill-v3.s | grep -q 'call rt_memcpy' || { echo "movefill-v3.s: c257 does not call rt_memcpy"; exit 1; }; \
	echo ok movefill-asm; \
	: a constant an instruction can take is its immediate, P306: the routines of immconst load no such constant into a register first; \
	python3 -I scripts/check_immediates.py $(BUILDDIR)/immconst.s adds,logic,steps,cmps,chars,kind,arrays; \
	echo ok immconst-asm; \
	: a product by a constant is one or two shifts, adds or leas where that costs less than a multiply, P295: Ten multiplies nothing and Large still does; \
	if awk '/^p_f[.]0_3_ten:/,/cfi_endproc/' $(BUILDDIR)/mulconst.s | grep -q 'imulq'; then echo "mulconst.s: Ten multiplies"; exit 1; fi; \
	awk '/^p_f[.]0_5_large:/,/cfi_endproc/' $(BUILDDIR)/mulconst.s | grep -q 'imulq' || { echo "mulconst.s: Large does not multiply"; exit 1; }; \
	echo ok mulconst-asm; \
	: an if whose arms only assign a word is a compare and a CMOVcc as the branchelim of Go makes it, P307: selectif under the stress of the collector and without inlining, every if it marks select a CMOVcc and no jump, every one it marks branch a jump; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/selectif > $(BUILDDIR)/selectif-gc.got; \
	diff -u testdata/selectif.out $(BUILDDIR)/selectif-gc.got; \
	python3 -I scripts/check_select.py $(BUILDDIR)/selectif.s testdata/selectif.paslang; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/selectif0 testdata/selectif.paslang; \
	$(BUILDDIR)/selectif0 > $(BUILDDIR)/selectif0.got; \
	diff -u testdata/selectif.out $(BUILDDIR)/selectif0.got; \
	python3 -I scripts/check_select.py $(BUILDDIR)/selectif0.s testdata/selectif.paslang; \
	echo ok selectif-asm; \
	: a lea of three components is two where the processor makes it slow, P298: leasplit tuned for skylake and haswell keeps no such lea in its code or its runtime, for icelake and zen3 they stay, the same output for each, and heapspan has no base of r13 beside an unscaled index with no displacement; \
	for c in skylake haswell icelake zen3; do \
	  $(OUTDIR)/paslangc -tune $$c -o $(BUILDDIR)/leasplit-$$c testdata/leasplit.paslang; \
	  $(BUILDDIR)/leasplit-$$c > $(BUILDDIR)/leasplit-$$c.got; \
	  diff -u testdata/leasplit.out $(BUILDDIR)/leasplit-$$c.got; \
	done; \
	python3 -I scripts/check_lea.py $(BUILDDIR)/leasplit-skylake.s slow; \
	python3 -I scripts/check_lea.py $(BUILDDIR)/leasplit-haswell.s slow; \
	: the counts kept whole are those after P311, whose field of an element takes no lea of its address any more, 8 fewer in Locals; \
	python3 -I scripts/check_lea.py $(BUILDDIR)/leasplit-icelake.s whole 15; \
	python3 -I scripts/check_lea.py $(BUILDDIR)/leasplit-zen3.s whole 16; \
	python3 -I scripts/check_lea.py $(BUILDDIR)/heapspan.s whole 1; \
	echo ok leasplit-asm; \
	: an element index is scaled by shifts and leas, never by a multiply by a power of two, P310: idxscale under the stress of the collector and without inlining, its routines Loc, Glob, Dyn, Ptr and Cut multiplying nothing; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/idxscale > $(BUILDDIR)/idxscale-gc.got; \
	diff -u testdata/idxscale.out $(BUILDDIR)/idxscale-gc.got; \
	python3 -I scripts/check_scale.py $(BUILDDIR)/idxscale.s loc,glob,dyn,ptr,cut; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/idxscale0 testdata/idxscale.paslang; \
	$(BUILDDIR)/idxscale0 > $(BUILDDIR)/idxscale0.got; \
	diff -u testdata/idxscale.out $(BUILDDIR)/idxscale0.got; \
	python3 -I scripts/check_scale.py $(BUILDDIR)/idxscale0.s loc,glob,dyn,ptr,cut; \
	echo ok idxscale-asm; \
	: a field of an element is read and written through one address, P311: fieldaddr under the stress of the collector and without inlining, its routines Loc, Glob, Heap2, Ptr and Nest forming no element address before a field; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/fieldaddr > $(BUILDDIR)/fieldaddr-gc.got; \
	diff -u testdata/fieldaddr.out $(BUILDDIR)/fieldaddr-gc.got; \
	python3 -I scripts/check_fieldaddr.py $(BUILDDIR)/fieldaddr.s loc,glob,heap2,ptr,nest; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/fieldaddr0 testdata/fieldaddr.paslang; \
	$(BUILDDIR)/fieldaddr0 > $(BUILDDIR)/fieldaddr0.got; \
	diff -u testdata/fieldaddr.out $(BUILDDIR)/fieldaddr0.got; \
	python3 -I scripts/check_fieldaddr.py $(BUILDDIR)/fieldaddr0.s loc,glob,heap2,ptr,nest; \
	echo ok fieldaddr-asm; \
	: every product by a constant takes its recipe, P312: the routines of modconst multiply by a constant only where no recipe of Go costs less, the remainder and a source in r13 included, with and without inlining; \
	python3 -I scripts/check_modconst.py $(BUILDDIR)/modconst.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/modconst0 testdata/modconst.paslang; \
	$(BUILDDIR)/modconst0 > $(BUILDDIR)/modconst0.got; \
	diff -u testdata/modconst.out $(BUILDDIR)/modconst0.got; \
	python3 -I scripts/check_modconst.py $(BUILDDIR)/modconst0.s; \
	echo ok modconst-asm; \
	: an index that is a sum takes its constant into the displacement, P313: the routines Run of idxsum add nothing to an index before its scale and multiply no index, with and without inlining; \
	python3 -I scripts/check_idxsum.py $(BUILDDIR)/idxsum.s run12,run20,run24,run28,run40,run48,run56; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/idxsum0 testdata/idxsum.paslang; \
	$(BUILDDIR)/idxsum0 > $(BUILDDIR)/idxsum0.got; \
	diff -u testdata/idxsum.out $(BUILDDIR)/idxsum0.got; \
	python3 -I scripts/check_idxsum.py $(BUILDDIR)/idxsum0.s run12,run20,run24,run28,run40,run48,run56; \
	echo ok idxsum-asm; \
	: the scaled index of an element once for its fields, P314: fieldcse under the stress of the collector and without inlining, Same and InHeap scaling once a loop body; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/fieldcse > $(BUILDDIR)/fieldcse-gc.got; \
	diff -u testdata/fieldcse.out $(BUILDDIR)/fieldcse-gc.got; \
	python3 -I scripts/check_fieldcse.py $(BUILDDIR)/fieldcse.s same:2,inheap:4; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/fieldcse0 testdata/fieldcse.paslang; \
	$(BUILDDIR)/fieldcse0 > $(BUILDDIR)/fieldcse0.got; \
	diff -u testdata/fieldcse.out $(BUILDDIR)/fieldcse0.got; \
	python3 -I scripts/check_fieldcse.py $(BUILDDIR)/fieldcse0.s same:2,inheap:4; \
	echo ok fieldcse-asm; \
	: a bounds check an earlier one of the same index and length proves left out, P316: chkcse under the stress of the collector and without inlining, Fields checking once an element; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $(BUILDDIR)/chkcse > $(BUILDDIR)/chkcse-gc.got; \
	diff -u testdata/chkcse.out $(BUILDDIR)/chkcse-gc.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/chkcse.s fields:6,called:1,joined:3,moved:3,grown:3; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/chkcse0 testdata/chkcse.paslang; \
	$(BUILDDIR)/chkcse0 > $(BUILDDIR)/chkcse0.got; \
	diff -u testdata/chkcse.out $(BUILDDIR)/chkcse0.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/chkcse0.s fields:6,joined:3,moved:3,grown:3; \
	echo ok chkcse-asm; \
	: a product by a constant under a narrowing conversion read from the register of the variable, P317: convmul with and without inlining; \
	python3 -I scripts/check_convmul.py $(BUILDDIR)/convmul.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/convmul0 testdata/convmul.paslang; \
	$(BUILDDIR)/convmul0 > $(BUILDDIR)/convmul0.got; \
	diff -u testdata/convmul.out $(BUILDDIR)/convmul0.got; \
	python3 -I scripts/check_convmul.py $(BUILDDIR)/convmul0.s; \
	echo ok convmul-asm; \
	: a variable a register keeps assigned in its register and a narrow one read in place, P318: regassign with and without inlining, no value moved into a variable and none through rax in its loops; \
	python3 -I scripts/check_regassign.py $(BUILDDIR)/regassign.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/regassign0 testdata/regassign.paslang; \
	$(BUILDDIR)/regassign0 > $(BUILDDIR)/regassign0.got; \
	diff -u testdata/regassign.out $(BUILDDIR)/regassign0.got; \
	python3 -I scripts/check_regassign.py $(BUILDDIR)/regassign0.s; \
	echo ok regassign-asm; \
	: a run head proving a slice by its length in a register or at its home, P319: runlen with and without inlining, the free bodies checking none; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/runlen.s sum5:5,mix5:5,back:4,local5:10; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/runlen0 testdata/runlen.paslang; \
	$(BUILDDIR)/runlen0 > $(BUILDDIR)/runlen0.got; \
	diff -u testdata/runlen.out $(BUILDDIR)/runlen0.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/runlen0.s sum5:5,mix5:5,back:4,local5:10; \
	echo ok runlen-asm; \
	: an and with a mask of 8, 16 or 32 bits as a zero extension from its source, P320: andmask with and without inlining, no AND of a mask in its routines; \
	python3 -I scripts/check_andmask.py $(BUILDDIR)/andmask.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/andmask0 testdata/andmask.paslang; \
	$(BUILDDIR)/andmask0 > $(BUILDDIR)/andmask0.got; \
	diff -u testdata/andmask.out $(BUILDDIR)/andmask0.got; \
	python3 -I scripts/check_andmask.py $(BUILDDIR)/andmask0.s; \
	echo ok andmask-asm; \
	: a constant from 0 to 2^32 - 1 into a register by a movl of 32 bits and 0 by an xorl where the flags die, P321: movconst with and without inlining, the runtime included; \
	python3 -I scripts/check_movconst.py $(BUILDDIR)/movconst.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/movconst0 testdata/movconst.paslang; \
	$(BUILDDIR)/movconst0 > $(BUILDDIR)/movconst0.got; \
	diff -u testdata/movconst.out $(BUILDDIR)/movconst0.got; \
	python3 -I scripts/check_movconst.py $(BUILDDIR)/movconst0.s; \
	echo ok movconst-asm; \
	: an and compared with 0 as one TEST or BT of its source, P322: andtest with and without inlining, no AND before a test of it with zero; \
	python3 -I scripts/check_andtest.py $(BUILDDIR)/andtest.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/andtest0 testdata/andtest.paslang; \
	$(BUILDDIR)/andtest0 > $(BUILDDIR)/andtest0.got; \
	diff -u testdata/andtest.out $(BUILDDIR)/andtest0.got; \
	python3 -I scripts/check_andtest.py $(BUILDDIR)/andtest0.s; \
	echo ok andtest-asm; \
	: a routine that calls nothing with its variables in registers and no frame, P296: flatproc with and without inlining; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flatproc.s --clamp=7; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/flatproc0 testdata/flatproc.paslang; \
	$(BUILDDIR)/flatproc0 > $(BUILDDIR)/flatproc0.got; \
	diff -u testdata/flatproc.out $(BUILDDIR)/flatproc0.got; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flatproc0.s --clamp=7; \
	: and one whose last act is a call jumps to it, P821; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/flattail0 testdata/flattail.paslang; \
	$(BUILDDIR)/flattail0 > $(BUILDDIR)/flattail0.got; \
	diff -u testdata/flattail.out $(BUILDDIR)/flattail0.got; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flattail0.s --tails=14; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/tailstop testdata/tailstop.paslang; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/tailstop.s --tails=2; \
	test "$$(PASLANG_MAXPROCS=1 timeout 60 $(BUILDDIR)/tailstop)" = stopped; \
	echo ok flatproc-asm; \
	: a product by a constant no recipe takes as one imulq from the register or the home of its variable, P323: imulconst with and without inlining; \
	python3 -I scripts/check_imulconst.py $(BUILDDIR)/imulconst.s --three=30; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/imulconst0 testdata/imulconst.paslang; \
	$(BUILDDIR)/imulconst0 > $(BUILDDIR)/imulconst0.got; \
	diff -u testdata/imulconst.out $(BUILDDIR)/imulconst0.got; \
	python3 -I scripts/check_imulconst.py $(BUILDDIR)/imulconst0.s --three=30; \
	echo ok imulconst-asm; \
	: a check against a slice length at its home kept as one against a register, eight kept at a time, P324: memlen with and without inlining; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/memlen.s rotate:6,pair:2; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/memlen0 testdata/memlen.paslang; \
	$(BUILDDIR)/memlen0 > $(BUILDDIR)/memlen0.got; \
	diff -u testdata/memlen.out $(BUILDDIR)/memlen0.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/memlen0.s rotate:6,pair:2; \
	echo ok memlen-asm; \
	: calls through values push nothing and operands are read in their order, P297: callexpr with and without inlining; \
	python3 -I scripts/check_callexpr.py $(BUILDDIR)/callexpr.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/callexpr0 testdata/callexpr.paslang; \
	$(BUILDDIR)/callexpr0 > $(BUILDDIR)/callexpr0.got; \
	diff -u testdata/callexpr.out $(BUILDDIR)/callexpr0.got; \
	python3 -I scripts/check_callexpr.py $(BUILDDIR)/callexpr0.s; \
	echo ok callexpr-asm; \
	: a counter at its home read once a pass, P327: forstep with and without inlining; \
	python3 -I scripts/check_forstep.py $(BUILDDIR)/forstep.s --loops=0; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/forstep0 testdata/forstep.paslang; \
	$(BUILDDIR)/forstep0 > $(BUILDDIR)/forstep0.got; \
	diff -u testdata/forstep.out $(BUILDDIR)/forstep0.got; \
	python3 -I scripts/check_forstep.py $(BUILDDIR)/forstep0.s --loops=4; \
	echo ok forstep-asm; \
	: a value stored from registers while its place is worked out, P330: twostore with and without inlining; \
	python3 -I scripts/check_twostore.py $(BUILDDIR)/twostore.s; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/twostore0 testdata/twostore.paslang; \
	$(BUILDDIR)/twostore0 > $(BUILDDIR)/twostore0.got; \
	diff -u testdata/twostore.out $(BUILDDIR)/twostore0.got; \
	python3 -I scripts/check_twostore.py $(BUILDDIR)/twostore0.s; \
	echo ok twostore-asm; \
	: a value of two words loaded and stored at the element itself, P329: elemop with and without inlining; \
	python3 -I scripts/check_elemop.py $(BUILDDIR)/elemop.s --pairs=21 --direct=13; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/elemop0 testdata/elemop.paslang; \
	$(BUILDDIR)/elemop0 > $(BUILDDIR)/elemop0.got; \
	diff -u testdata/elemop.out $(BUILDDIR)/elemop0.got; \
	python3 -I scripts/check_elemop.py $(BUILDDIR)/elemop0.s --pairs=21 --direct=13; \
	echo ok elemop-asm; \
	: the exec lock around a new thread and an execve, clone again on EAGAIN, P333, and around a fork, P893: the runtime in execrace; \
	python3 -I scripts/check_execlock.py $(BUILDDIR)/execrace.s; \
	echo ok execlock-asm; \
	: the same answers at every -inline, operands left to right, P326: inlineorder with -inline 0 and 200; \
	for n in 0 200; do \
	  $(OUTDIR)/paslangc -inline $$n -o $(BUILDDIR)/inlineorder$$n testdata/inlineorder.paslang; \
	  $(BUILDDIR)/inlineorder$$n > $(BUILDDIR)/inlineorder$$n.got; \
	  diff -u testdata/inlineorder.out $(BUILDDIR)/inlineorder$$n.got; \
	done; \
	echo ok inlineorder-inline; \
	: an unrolled loop stores its counter before each copy, P336: unrollctr with -inline 0 and 200; \
	for n in 0 200; do \
	  $(OUTDIR)/paslangc -inline $$n -o $(BUILDDIR)/unrollctr$$n testdata/unrollctr.paslang; \
	  $(BUILDDIR)/unrollctr$$n > $(BUILDDIR)/unrollctr$$n.got; \
	  diff -u testdata/unrollctr.out $(BUILDDIR)/unrollctr$$n.got; \
	done; \
	echo ok unrollctr-inline; \
	: P614: bounded range unrolling, disabled and enabled on both CPU profiles; \
	for cpu in base native; do for n in 0 40; do \
	  p=$(BUILDDIR)/unrollrange-$$cpu-$$n; \
	  $(OUTDIR)/paslangc -cpu $$cpu -inline $$n -o $$p testdata/unrollrange.paslang; \
	  timeout 20 $$p > $$p.got; diff -u testdata/unrollrange.out $$p.got; \
	  range_got=$$(timeout 20 $$p huge-up); test "$$range_got" = "-9223372036854775808"; \
	  range_got=$$(timeout 20 $$p huge-down); test "$$range_got" = "9223372036854775807"; \
	done; done; \
	echo ok unrollrange-inline; \
	: P678 PBKDF2 independent bytes, CPU/inline selection and runtime roots; \
	python3 -I -B scripts/pbkdf2_model.py >$(BUILDDIR)/pbkdf2-oracle.expected 2>$(BUILDDIR)/pbkdf2-oracle.model.err; \
	test ! -s $(BUILDDIR)/pbkdf2-oracle.model.err || { cat $(BUILDDIR)/pbkdf2-oracle.model.err >&2; exit 1; }; \
	for pk_cpu in base native; do for pk_inl in 0 40; do \
	  for pk_case in pbkdf2 pbkdf2bytes pbkdf2routines pbkdf2args pbkdf2oracle; do \
	    pk_bin=$(BUILDDIR)/$$pk_case-$$pk_cpu-$$pk_inl; \
	    $(OUTDIR)/paslangc -cpu $$pk_cpu -inline $$pk_inl -Fu $(BUILDDIR) -o $$pk_bin testdata/$$pk_case.paslang >$$pk_bin.compile.out 2>$$pk_bin.compile.err || { pk_status=$$?; cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.compile.out && test ! -s $$pk_bin.compile.err || { cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit 1; }; \
	    pk_expected=testdata/$$pk_case.out; if [ "$$pk_case" = pbkdf2oracle ]; then pk_expected=$(BUILDDIR)/pbkdf2-oracle.expected; fi; \
	    timeout 600 $$pk_bin >$$pk_bin.got 2>$$pk_bin.err || { pk_status=$$?; cat $$pk_bin.got; cat $$pk_bin.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.err || { cat $$pk_bin.err >&2; exit 1; }; diff -u $$pk_expected $$pk_bin.got; \
	    PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 600 $$pk_bin >$$pk_bin.gc.got 2>$$pk_bin.gc.err || { pk_status=$$?; cat $$pk_bin.gc.got; cat $$pk_bin.gc.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.gc.err || { cat $$pk_bin.gc.err >&2; exit 1; }; diff -u $$pk_expected $$pk_bin.gc.got; \
	  done; \
	done; done; \
	: P678 invalid calls and reserved names are compile-only controls; \
	for pk_inl in 0 40; do for pk_case in missing extra password salt iterations keylen reservedsha1 reservedsha256; do \
	  pk_bin=$(BUILDDIR)/pbkdf2bad-$$pk_case-$$pk_inl; rm -f "$$pk_bin"; pk_status=0; \
	  $(OUTDIR)/paslangc -cpu base -inline $$pk_inl -Fu $(BUILDDIR) -o "$$pk_bin" "$(CURDIR)/testdata/pbkdf2bad/$$pk_case.paslang" >"$$pk_bin.out" 2>"$$pk_bin.err" || pk_status=$$?; \
	  test "$$pk_status" -eq 1 || { cat "$$pk_bin.out"; cat "$$pk_bin.err" >&2; exit 1; }; \
	  test ! -s "$$pk_bin.out" || { cat "$$pk_bin.out"; exit 1; }; \
	  test ! -e "$$pk_bin" && test ! -L "$$pk_bin" || { echo "$$pk_case: rejected source left an executable"; exit 1; }; \
	  printf 'paslangc: %s in %s\n' "$$(cat testdata/pbkdf2bad/$$pk_case.err)" "$(CURDIR)/testdata/pbkdf2bad/$$pk_case.paslang" >"$$pk_bin.expected.err"; \
	  diff -u "$$pk_bin.expected.err" "$$pk_bin.err"; \
	done; done; \
	: RFC 6070 long count once per CPU backend, separate from the short inline/GC matrix; \
	for pk_cpu in base native; do \
	  pk_bin=$(BUILDDIR)/pbkdf2slow-$$pk_cpu; \
	  $(OUTDIR)/paslangc -cpu $$pk_cpu -inline 40 -Fu $(BUILDDIR) -o $$pk_bin testdata/pbkdf2slow.paslang >$$pk_bin.compile.out 2>$$pk_bin.compile.err || { pk_status=$$?; cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit $$pk_status; }; \
	  test ! -s $$pk_bin.compile.out && test ! -s $$pk_bin.compile.err || { cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit 1; }; \
	  timeout 600 $$pk_bin >$$pk_bin.got 2>$$pk_bin.err || { pk_status=$$?; cat $$pk_bin.got; cat $$pk_bin.err >&2; exit $$pk_status; }; \
	  test ! -s $$pk_bin.err || { cat $$pk_bin.err >&2; exit 1; }; diff -u testdata/pbkdf2slow.out $$pk_bin.got; \
	done; \
	: typed FP constants and ordinal conversion boundaries under both inline policies; \
	for fp_cpu in base native; do for fp_inl in 0 40; do \
	  for fp_case in fpbaselinedirectsingle fpbaselinedirectdouble fpbaselinenilarysingle fpbaselinenilarydouble fpconstant constfoldtypes chrboundary chrsideeffects charliteralconst typeargcore typeargdirectives typeargkeywords; do \
	    fp_bin=$(BUILDDIR)/$$fp_case-root-$$fp_cpu-$$fp_inl; \
	    $(OUTDIR)/paslangc -cpu $$fp_cpu -inline $$fp_inl -Fu $(BUILDDIR) -o $$fp_bin testdata/$$fp_case.paslang >$$fp_bin.compile.out 2>$$fp_bin.compile.err || { fp_status=$$?; cat $$fp_bin.compile.out; cat $$fp_bin.compile.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.compile.out || { cat $$fp_bin.compile.out; exit 1; }; \
	    test ! -s $$fp_bin.compile.err || { cat $$fp_bin.compile.err >&2; exit 1; }; \
	    timeout 20 $$fp_bin >$$fp_bin.got 2>$$fp_bin.err || { fp_status=$$?; cat $$fp_bin.got; cat $$fp_bin.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.err || { cat $$fp_bin.err >&2; exit 1; }; \
	    diff -u testdata/$$fp_case.out $$fp_bin.got; \
	  done; \
	  for fp_case in fpbaselinenilarysingle fpbaselinenilarydouble; do \
	    fp_bin=$(BUILDDIR)/$$fp_case-root-$$fp_cpu-$$fp_inl; \
	    timeout 20 $$fp_bin nested >$$fp_bin.nested.got 2>$$fp_bin.nested.err || { fp_status=$$?; cat $$fp_bin.nested.got; cat $$fp_bin.nested.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.nested.err || { cat $$fp_bin.nested.err >&2; exit 1; }; \
	    diff -u testdata/$$fp_case.out $$fp_bin.nested.got; \
	  done; \
	done; done; \
	echo ok typed-fp-constants; \
	: Char constants keep their range refusals before the runtime byte boundary; \
	for chr_inl in 0 40; do \
	  for chr_case in chr256 chrnegative chrexpression char256 integerchr ordchr chrtyped bodywritechr bodynestedchr bodynestedchar bodynegative bodyboolean bodyunreachable bodyordchr bodysucc bodycurrency bodysize bodyhigh bodyassignchr bodymakechan bodybitpos bodystaleord; do \
	    chr_bin=$(BUILDDIR)/$$chr_case-boundary-$$chr_inl; \
	    chr_status=0; \
	    $(OUTDIR)/paslangc -cpu base -inline $$chr_inl -Fu $(BUILDDIR) -o $$chr_bin testdata/chrbad/$$chr_case.paslang >$$chr_bin.out 2>$$chr_bin.err || chr_status=$$?; \
	    test "$$chr_status" -eq 1 || { cat $$chr_bin.out; cat $$chr_bin.err >&2; echo "$$chr_case: expected compiler status 1, got $$chr_status"; exit 1; }; \
	    test ! -s $$chr_bin.out || { cat $$chr_bin.out; exit 1; }; \
	    grep -qF "$$(cat testdata/chrbad/$$chr_case.err)" $$chr_bin.err || { cat $$chr_bin.err >&2; exit 1; }; \
	  done; \
	done; \
	echo ok char-boundary-rejects; \
	: P681 unit ownership and exactly one warning through lookahead; \
	for ta_cpu in base native; do for ta_inl in 0 40; do \
	  ta_dir=$(BUILDDIR)/typearg-unit-amd-$$ta_cpu-$$ta_inl; mkdir -p $$ta_dir; \
	  $(OUTDIR)/paslangc -cpu $$ta_cpu -inline $$ta_inl -Fu $(BUILDDIR) -c -o $$ta_dir/typeargtypes "$(CURDIR)/testdata/units/typeargtypes.paslang" >$$ta_dir/compile.out 2>$$ta_dir/compile.err || { ta_status=$$?; cat $$ta_dir/compile.out; cat $$ta_dir/compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_dir/compile.out && test ! -s $$ta_dir/compile.err || { cat $$ta_dir/compile.out; cat $$ta_dir/compile.err >&2; exit 1; }; \
	  test -s $$ta_dir/typeargtypes.pi && test -s $$ta_dir/typeargtypes.o && test -s $$ta_dir/typeargtypes.s; \
	  ta_bin=$$ta_dir/typearguse; \
	  $(OUTDIR)/paslangc -cpu $$ta_cpu -inline $$ta_inl -Fu $$ta_dir -Fu $(BUILDDIR) -o $$ta_bin "$(CURDIR)/testdata/units/typearguse.paslang" >$$ta_bin.compile.out 2>$$ta_bin.compile.err || { ta_status=$$?; cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.compile.out && test ! -s $$ta_bin.compile.err || { cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit 1; }; \
	  timeout 20 $$ta_bin >$$ta_bin.got 2>$$ta_bin.err || { ta_status=$$?; cat $$ta_bin.got; cat $$ta_bin.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.err || { cat $$ta_bin.err >&2; exit 1; }; \
	  diff -u testdata/units/typearguse.out $$ta_bin.got; \
	  ta_bin=$(BUILDDIR)/typeargwarning-amd-$$ta_cpu-$$ta_inl; \
	  $(OUTDIR)/paslangc -cpu $$ta_cpu -inline $$ta_inl -Fu $(BUILDDIR) -o $$ta_bin "$(CURDIR)/testdata/typeargwarning.paslang" >$$ta_bin.compile.out 2>$$ta_bin.compile.err || { ta_status=$$?; cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.compile.out || { cat $$ta_bin.compile.out; exit 1; }; \
	  printf 'paslangc: warning: type argument lookahead once at 9 in %s\n' "$(CURDIR)/testdata/typeargwarning.paslang" >$$ta_bin.expected.err; \
	  diff -u $$ta_bin.expected.err $$ta_bin.compile.err; \
	  timeout 20 $$ta_bin >$$ta_bin.got 2>$$ta_bin.err || { ta_status=$$?; cat $$ta_bin.got; cat $$ta_bin.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.err || { cat $$ta_bin.err >&2; exit 1; }; \
	  diff -u testdata/typeargwarning.out $$ta_bin.got; \
	done; done; \
	: P681 invalid casts retain their ordinary conversion diagnostics; \
	for ta_inl in 0 40; do for ta_case in sizeofchar sizeofbyte sizeofinteger highchar highbyte highinteger lowchar lowbyte lowinteger highjson lowjson; do \
	  ta_bin=$(BUILDDIR)/typearg-$$ta_case-amd-$$ta_inl; rm -f $$ta_bin; ta_status=0; \
	  $(OUTDIR)/paslangc -cpu base -inline $$ta_inl -Fu $(BUILDDIR) -o $$ta_bin "$(CURDIR)/testdata/typeargbad/$$ta_case.paslang" >$$ta_bin.out 2>$$ta_bin.err || ta_status=$$?; \
	  test "$$ta_status" -eq 1 || { cat $$ta_bin.out; cat $$ta_bin.err >&2; echo "$$ta_case: expected compiler status 1, got $$ta_status"; exit 1; }; \
	  test ! -s $$ta_bin.out || { cat $$ta_bin.out; exit 1; }; \
	  test ! -e $$ta_bin || { echo "$$ta_case: rejected source left an executable"; exit 1; }; \
	  printf 'paslangc: %s in %s\n' "$$(cat testdata/typeargbad/$$ta_case.err)" "$(CURDIR)/testdata/typeargbad/$$ta_case.paslang" >$$ta_bin.expected.err; \
	  diff -u $$ta_bin.expected.err $$ta_bin.err; \
	done; done; \
	echo ok type-arguments-amd; \
	: every loop of an asm kernel of the units starts aligned, as the loops paslangc compiles, P302; \
	python3 -I scripts/check_kernel_align.py src/lib/*.paslang src/rtl/*.paslang; \
	echo ok kernel-align; \
	: every routine within the room its check gives, as the Go linker proves its nosplit chains, and the 144 bytes of a stop wherever a routine of the pasasync table runs, P342: the golden programs and the units; \
	python3 -I scripts/check_stack.py $(foreach t,$(GOLDEN),$(BUILDDIR)/$(t).s) $(foreach u,$(CORE_UNITS) $(LIB_UNITS),$(BUILDDIR)/$(basename $(notdir $(u))).s) --room=rt_yieldpoint,rt_asyncpreempt --async=144 --margin=64; \
	echo ok stack-room; \
	: the stack maps and the table of stops of every golden program and of the compiler in the order of their code as linked, as the Go linker writes its function table, P388; \
	python3 -I scripts/check_maporder.py $(foreach t,$(GOLDEN),$(BUILDDIR)/$(t)) $(OUTDIR)/paslangc; \
	echo ok map-order; \
	: the lines of every golden program and of the compiler, read as the runtime reads them, are those of the line table the assembler wrote, P572; \
	python3 -I scripts/check_paslines.py $(foreach t,$(GOLDEN),$(BUILDDIR)/$(t)) $(OUTDIR)/paslangc; \
	echo ok line-tables; \
	: a sleeping routine takes its record and first stack, P342; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sleepers testdata/sleepers.paslang; \
	: Exercise the host default and measure with the same worker count as arm64. VmHWM includes worker stacks; \
	$(BUILDDIR)/sleepers 20000 > $(BUILDDIR)/sleepers.got; \
	grep -Fxq '20000 slept' $(BUILDDIR)/sleepers.got; \
	PASLANG_MAXPROCS=12 python3 -IB scripts/check_routinemem.py $(BUILDDIR)/sleepers --limit=1440; \
	echo ok routinemem; \
	: a function of one expression goes in as its expression, P266: the output of every routine a call, and Branchy one compare and a select, P307, with no call of Less; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/exprinline0 testdata/exprinline.paslang; \
	$(BUILDDIR)/exprinline0 > $(BUILDDIR)/exprinline0.got; \
	diff -u testdata/exprinline.out $(BUILDDIR)/exprinline0.got; \
	awk '/^p_f[.]0_7_branchy:/,/ret$$/' $(BUILDDIR)/exprinline.s > $(BUILDDIR)/exprinline-branchy.s; \
	grep -q '^  cmovlq ' $(BUILDDIR)/exprinline-branchy.s || { echo "exprinline.s: Branchy is not a select on Less's compare"; exit 1; }; \
	if grep -q 'call p_f[.]0_4_less\|^  set' $(BUILDDIR)/exprinline-branchy.s; then echo "exprinline.s: Branchy calls Less or makes a Boolean"; exit 1; fi; \
	echo ok exprinline; \
	echo "==== narrow Go twin ===="; \
	if command -v go > /dev/null 2>&1; then \
	  rm -rf $(BUILDDIR)/gotwin; mkdir -p $(BUILDDIR)/gotwin; \
	  cp testdata/narrowgo.go $(BUILDDIR)/gotwin/main.go; \
	  (cd $(BUILDDIR)/gotwin && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go mod init narrowgo > /dev/null 2>&1 && \
	    GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go run .) > $(BUILDDIR)/narrowgo.go.got; \
	  diff -u testdata/narrowgo.out $(BUILDDIR)/narrowgo.go.got; \
	  echo ok narrowgo twin; \
	else \
	  echo "no go: the narrow twin is skipped"; \
	fi; \
	echo "==== forward rejects ===="; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/forward_miss testdata/forward_miss.paslang >$(BUILDDIR)/forward_miss.err 2>&1; then \
	  echo 'missing forward body should fail'; exit 1; \
	fi; \
	grep -q 'missing body of Later' $(BUILDDIR)/forward_miss.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/forward_bad testdata/forward_bad.paslang >$(BUILDDIR)/forward_bad.err 2>&1; then \
	  echo 'forward signature mismatch should fail'; exit 1; \
	fi; \
	grep -q 'implementation does not match Later' $(BUILDDIR)/forward_bad.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/forward_dup testdata/forward_dup.paslang >$(BUILDDIR)/forward_dup.err 2>&1; then \
	  echo 'duplicate forward should fail'; exit 1; \
	fi; \
	grep -q 'duplicate forward Later' $(BUILDDIR)/forward_dup.err; \
	if $(OUTDIR)/paslangc -c testdata/units/fwdmiss.paslang >$(BUILDDIR)/fwdmiss.err 2>&1; then \
	  echo 'unit forward without a body should fail'; exit 1; \
	fi; \
	grep -q 'missing body of Bar' $(BUILDDIR)/fwdmiss.err; \
	: an operator declared twice in one program or unit, and an interface operator with no body or with another result, are refused, P157; \
	if $(OUTDIR)/paslangc -c testdata/units/opmissu.paslang >$(BUILDDIR)/opmissu.err 2>&1; then \
	  echo 'an interface operator without a body should fail'; exit 1; \
	fi; \
	grep -q 'missing implementation of operator + on TV and TV' $(BUILDDIR)/opmissu.err; \
	if $(OUTDIR)/paslangc -c testdata/units/opbadu.paslang >$(BUILDDIR)/opbadu.err 2>&1; then \
	  echo 'an interface operator whose body returns another type should fail'; exit 1; \
	fi; \
	grep -q 'implementation does not match operator + on TV and TV at 15:10' $(BUILDDIR)/opbadu.err; \
	if $(OUTDIR)/paslangc -c testdata/units/opdupu.paslang >$(BUILDDIR)/opdupu.err 2>&1; then \
	  echo 'an interface operator declared twice should fail'; exit 1; \
	fi; \
	grep -q 'operator + on TV and TV declared twice at 12:10' $(BUILDDIR)/opdupu.err; \
	if $(OUTDIR)/paslangc -c testdata/units/opdup2u.paslang >$(BUILDDIR)/opdup2u.err 2>&1; then \
	  echo 'an interface operator with two bodies should fail'; exit 1; \
	fi; \
	grep -q 'operator + on TV and TV declared twice at 20:10' $(BUILDDIR)/opdup2u.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/opdup testdata/opdup.paslang >$(BUILDDIR)/opdup.err 2>&1; then \
	  echo 'an operator with two bodies should fail'; exit 1; \
	fi; \
	grep -q 'operator + on TV and TV declared twice at 15:10' $(BUILDDIR)/opdup.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/defaults_order testdata/defaults_order.paslang >$(BUILDDIR)/defaults_order.err 2>&1; then \
	  echo 'default before a required parameter should fail'; exit 1; \
	fi; \
	grep -q 'default parameters must be last' $(BUILDDIR)/defaults_order.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/defaults_var testdata/defaults_var.paslang >$(BUILDDIR)/defaults_var.err 2>&1; then \
	  echo 'default on var should fail'; exit 1; \
	fi; \
	grep -q 'a var parameter takes no default value at ' $(BUILDDIR)/defaults_var.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/defaults_short testdata/defaults_short.paslang >$(BUILDDIR)/defaults_short.err 2>&1; then \
	  echo 'omitted required parameter should fail'; exit 1; \
	fi; \
	grep -q 'wrong number of arguments for Need' $(BUILDDIR)/defaults_short.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/abstract_new testdata/abstract_new.paslang >$(BUILDDIR)/abstract_new.err 2>&1; then \
	  echo 'constructing an abstract class should fail'; exit 1; \
	fi; \
	grep -q 'abstract class TBase' $(BUILDDIR)/abstract_new.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/abstract_mid testdata/abstract_mid.paslang >$(BUILDDIR)/abstract_mid.err 2>&1; then \
	  echo 'constructing a descendant that skipped the override should fail'; exit 1; \
	fi; \
	grep -q 'abstract class TMid' $(BUILDDIR)/abstract_mid.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/abstract_body testdata/abstract_body.paslang >$(BUILDDIR)/abstract_body.err 2>&1; then \
	  echo 'a body on an abstract method should fail'; exit 1; \
	fi; \
	grep -q 'abstract method Draw' $(BUILDDIR)/abstract_body.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/overload_amb testdata/overload_amb.paslang >$(BUILDDIR)/overload_amb.err 2>&1; then \
	  echo 'an ambiguous overload should fail'; exit 1; \
	fi; \
	grep -q 'ambiguous call Show' $(BUILDDIR)/overload_amb.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/overload_dup testdata/overload_dup.paslang >$(BUILDDIR)/overload_dup.err 2>&1; then \
	  echo 'a duplicate overload signature should fail'; exit 1; \
	fi; \
	grep -q 'duplicate identifier Show' $(BUILDDIR)/overload_dup.err; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/methov_dup testdata/methov_dup.paslang >$(BUILDDIR)/methov_dup.err 2>&1; then \
	  echo 'a duplicate method signature should fail'; exit 1; \
	fi; \
	grep -q 'duplicate identifier Hit' $(BUILDDIR)/methov_dup.err; \
	for f in 'trigneg:sqrt' 'sqrtsgl:sqrt' 'lnneg:ln' 'asinneg:arcsin' 'acosneg:arccos' 'powneg:power' \
	  'logneg:log' 'log2neg:log' 'asecneg:arcsec' 'acscneg:arccsc' 'acoshneg:arccosh' 'atanhneg:arctanh' \
	  'lnxp1neg:lnxp1'; do \
	  n=$${f%%:*}; w="paslang: $${f#*:} domain at line 4"; \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/$$n testdata/$$n.paslang; \
	  if $(BUILDDIR)/$$n >$(BUILDDIR)/$$n.got 2>&1; then echo "$$n should stop: $$w"; exit 1; fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n.got || { cat $(BUILDDIR)/$$n.got; exit 1; }; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/$$n-arm testdata/$$n.paslang; \
	  if timeout 60 $(QEMU_A64) $(BUILDDIR)/$$n-arm >$(BUILDDIR)/$$n-arm.got 2>&1; then echo "$$n should stop on arm64: $$w"; exit 1; fi; \
	  grep -qF "$$w" $(BUILDDIR)/$$n-arm.got || { cat $(BUILDDIR)/$$n-arm.got; exit 1; }; \
	done; \
	echo ok forward-rejects; \
	:
	@set -e; \
	echo "==== units ===="; \
	$(OUTDIR)/paslangc testdata/units/adder.paslang; \
	$(OUTDIR)/paslangc testdata/units/dbl.paslang; \
	test -f $(BUILDDIR)/adder.pi; \
	test -f $(BUILDDIR)/dbl.pi; \
	grep -q PASLANGI36 $(BUILDDIR)/adder.pi; \
	$(OUTDIR)/paslangc testdata/units/quadimpl.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/quadimplmain testdata/quadimpl.paslang; \
	$(BUILDDIR)/quadimplmain > $(BUILDDIR)/quadimpl.got; \
	diff -u testdata/quadimpl.out $(BUILDDIR)/quadimpl.got; \
	$(OUTDIR)/paslangc testdata/units/quadcu.paslang; \
	grep -q '^CONST Seventh 4594314991293244562 r 2635249153387078802 4610600329231503945$$' $(BUILDDIR)/quadcu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/quadcumain testdata/quadcu.paslang; \
	$(BUILDDIR)/quadcumain > $(BUILDDIR)/quadcu.got; \
	diff -u testdata/quadcu.out $(BUILDDIR)/quadcu.got; \
	$(OUTDIR)/paslangc testdata/units/quadu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/quadmore testdata/quadmore.paslang; \
	$(BUILDDIR)/quadmore > $(BUILDDIR)/quadmore.got; \
	diff -u testdata/quadmore.out $(BUILDDIR)/quadmore.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/quadu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/quadmore-arm testdata/quadmore.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/quadmore-arm > $(BUILDDIR)/quadmore-arm.got; \
	diff -u testdata/quadmore.out $(BUILDDIR)/quadmore-arm.got; \
	: json through a unit P204: a variable, routines, a record, a class, a generic instance and a helper of the unit that hides TJsonHelper; \
	$(OUTDIR)/paslangc testdata/units/jsonu.paslang; \
	grep -q '^TYPE json [0-9]* 26 8 ' $(BUILDDIR)/jsonu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/jsonuse testdata/units/jsonuse.paslang; \
	$(BUILDDIR)/jsonuse > $(BUILDDIR)/jsonuse.got; \
	diff -u testdata/units/jsonuse.out $(BUILDDIR)/jsonuse.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/jsonuse > $(BUILDDIR)/jsonuse.got; \
	diff -u testdata/units/jsonuse.out $(BUILDDIR)/jsonuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/jsonu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/jsonuse-arm testdata/units/jsonuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/jsonuse-arm > $(BUILDDIR)/jsonuse-arm.got; \
	diff -u testdata/units/jsonuse.out $(BUILDDIR)/jsonuse-arm.got; \
	: a unit types written by the program that uses it, its json directives through the pi P205; \
	$(OUTDIR)/paslangc testdata/units/bindu.paslang; \
	grep -q '^FLD Name 0 3 0 5 s66756c6c206e616d65$$' $(BUILDDIR)/bindu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/bindmain testdata/units/bindmain.paslang; \
	$(BUILDDIR)/bindmain > $(BUILDDIR)/bindmain.got; \
	diff -u testdata/units/bindmain.out $(BUILDDIR)/bindmain.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/bindu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/bindmain-arm testdata/units/bindmain.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/bindmain-arm > $(BUILDDIR)/bindmain-arm.got; \
	diff -u testdata/units/bindmain.out $(BUILDDIR)/bindmain-arm.got; \
	: a unit types read by the program that uses it, private fields too, and the unit reading in its own routines P206; \
	$(OUTDIR)/paslangc testdata/units/jsondec.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/jsondecuse testdata/units/jsondecuse.paslang; \
	$(BUILDDIR)/jsondecuse > $(BUILDDIR)/jsondecuse.got; \
	diff -u testdata/units/jsondecuse.out $(BUILDDIR)/jsondecuse.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/jsondecuse > $(BUILDDIR)/jsondecuse.got; \
	diff -u testdata/units/jsondecuse.out $(BUILDDIR)/jsondecuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/jsondec.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/jsondecuse-arm testdata/units/jsondecuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/jsondecuse-arm > $(BUILDDIR)/jsondecuse-arm.got; \
	diff -u testdata/units/jsondecuse.out $(BUILDDIR)/jsondecuse-arm.got; \
	$(OUTDIR)/paslangc testdata/units/anonrec.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/anonrecmain testdata/anonrec.paslang; \
	PASLANG_GCVERIFY=1 $(BUILDDIR)/anonrecmain > $(BUILDDIR)/anonrec.got; \
	diff -u testdata/anonrec.out $(BUILDDIR)/anonrec.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/anonrec.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/anonrecmain-arm testdata/anonrec.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/anonrecmain-arm > $(BUILDDIR)/anonrec-arm.got; \
	diff -u testdata/anonrec.out $(BUILDDIR)/anonrec-arm.got; \
	$(OUTDIR)/paslangc testdata/units/visu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/visd.paslang; \
	grep -q '^FLD FPriv 16 1 2$$' $(BUILDDIR)/visu.pi; \
	grep -q '^PROP ProtProp 1 FProt FProt 32 32 0 0 1 0$$' $(BUILDDIR)/visu.pi; \
	: TVisBase descends from TObject, type 18 after Currency, and has its 6 slots and 2 of its own: its Destroy is slot 0 P121; \
	grep -q '^CLASS 18 8 ' $(BUILDDIR)/visu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/visuse testdata/units/visuse.paslang; \
	$(BUILDDIR)/visuse > $(BUILDDIR)/visuse.got; \
	diff -u testdata/units/visuse.out $(BUILDDIR)/visuse.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/visuse > $(BUILDDIR)/visuse.got; \
	diff -u testdata/units/visuse.out $(BUILDDIR)/visuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/visu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) testdata/units/visd.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/visuse-arm testdata/units/visuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/visuse-arm > $(BUILDDIR)/visuse-arm.got; \
	diff -u testdata/units/visuse.out $(BUILDDIR)/visuse-arm.got; \
	: class members across a unit, P123: the class variable is a global of the unit, named by the .pi; \
	$(OUTDIR)/paslangc testdata/units/clsu.paslang; \
	grep -q '^CVAR FMade 1 clsu.TNode.FMade 2$$' $(BUILDDIR)/clsu.pi; \
	grep -q '^METH Label p_m[.]17_t_u[.]4_clsu5_tnode5_label 4 0 1 -1 2 3 0 3 4 0 0 0 0 s64666c74 1 58$$' $(BUILDDIR)/clsu.pi; \
	grep -q '^VAR TNode.FMade 1 clsu.TNode.FMade$$' $(BUILDDIR)/clsu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/clsuse testdata/units/clsuse.paslang; \
	$(BUILDDIR)/clsuse > $(BUILDDIR)/clsuse.got; \
	diff -u testdata/units/clsuse.out $(BUILDDIR)/clsuse.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/clsuse > $(BUILDDIR)/clsuse.got; \
	diff -u testdata/units/clsuse.out $(BUILDDIR)/clsuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/clsu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/clsuse-arm testdata/units/clsuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/clsuse-arm > $(BUILDDIR)/clsuse-arm.got; \
	diff -u testdata/units/clsuse.out $(BUILDDIR)/clsuse-arm.got; \
	: sets across a unit, P126: a named set of 32 bytes is its image in hex, one of a word its bits; \
	$(OUTDIR)/paslangc testdata/units/setu.paslang; \
	grep -q '^CONST Digits 0 w [0-9]* s000000000000ff03000000000000000000000000000000000000000000000000$$' $(BUILDDIR)/setu.pi; \
	grep -q '^CONST Odds 170 v [0-9]*$$' $(BUILDDIR)/setu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/setuse testdata/units/setuse.paslang; \
	$(BUILDDIR)/setuse > $(BUILDDIR)/setuse.got; \
	diff -u testdata/units/setuse.out $(BUILDDIR)/setuse.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 $(BUILDDIR)/setuse > $(BUILDDIR)/setuse.got; \
	diff -u testdata/units/setuse.out $(BUILDDIR)/setuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/setu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/setuse-arm testdata/units/setuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/setuse-arm > $(BUILDDIR)/setuse-arm.got; \
	diff -u testdata/units/setuse.out $(BUILDDIR)/setuse-arm.got; \
	: subranges across a unit, P135: an enumeration member says its type, a subrange its host; \
	$(OUTDIR)/paslangc testdata/units/subu.paslang; \
	grep -q '^CONST Thu 3 v [0-9]*$$' $(BUILDDIR)/subu.pi; \
	grep -q '^TYPE TDigit [0-9]* 13 8 4 48 57 ' $(BUILDDIR)/subu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/subuse testdata/units/subuse.paslang; \
	$(BUILDDIR)/subuse > $(BUILDDIR)/subuse.got; \
	diff -u testdata/units/subuse.out $(BUILDDIR)/subuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/subu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/subuse-arm testdata/units/subuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/subuse-arm > $(BUILDDIR)/subuse-arm.got; \
	diff -u testdata/units/subuse.out $(BUILDDIR)/subuse-arm.got; \
	: helpers across a unit, P127: a TYPE of kind 24 with its methods, the parent on a CLASS line; \
	$(OUTDIR)/paslangc testdata/units/helpu.paslang; \
	grep -q '^TYPE TStrTools [0-9]* 24 0 3 0 ' $(BUILDDIR)/helpu.pi; \
	grep -q '^PROP Width 1 GetWidth _ ' $(BUILDDIR)/helpu.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/helpuse testdata/units/helpuse.paslang; \
	$(BUILDDIR)/helpuse > $(BUILDDIR)/helpuse.got; \
	diff -u testdata/units/helpuse.out $(BUILDDIR)/helpuse.got; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/helppriv testdata/units/helppriv.paslang > $(BUILDDIR)/helppriv.err 2>&1; then \
	  echo 'a helper.s private method called from another unit should be refused'; exit 1; \
	fi; \
	grep -q 'Pad is private to TStrTools.s unit at 9:13' $(BUILDDIR)/helppriv.err; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/helpu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/helpuse-arm testdata/units/helpuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/helpuse-arm > $(BUILDDIR)/helpuse-arm.got; \
	diff -u testdata/units/helpuse.out $(BUILDDIR)/helpuse-arm.got; \
	: one name in two units, P138: the last unit in uses hides, the unit name reaches; \
	$(OUTDIR)/paslangc testdata/units/shada.paslang; \
	$(OUTDIR)/paslangc testdata/units/shadb.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/shaduse testdata/units/shaduse.paslang; \
	$(BUILDDIR)/shaduse > $(BUILDDIR)/shaduse.got; \
	diff -u testdata/units/shaduse.out $(BUILDDIR)/shaduse.got; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/shadbad testdata/units/shadbad.paslang > $(BUILDDIR)/shadbad.err 2>&1; then \
	  echo 'a name its unit does not have should be refused'; exit 1; \
	fi; \
	grep -q 'unknown identifier shada.Nope at 4:11' $(BUILDDIR)/shadbad.err; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/shada.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/shadb.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/shaduse-arm testdata/units/shaduse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/shaduse-arm > $(BUILDDIR)/shaduse-arm.got; \
	diff -u testdata/units/shaduse.out $(BUILDDIR)/shaduse-arm.got; \
	: a program hides a unit type with its own, P155: a record, an alias, an enumeration, a class; \
	$(OUTDIR)/paslangc testdata/units/hideu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/hideuse testdata/units/hideuse.paslang; \
	$(BUILDDIR)/hideuse > $(BUILDDIR)/hideuse.got; \
	diff -u testdata/units/hideuse.out $(BUILDDIR)/hideuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/hideu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/hideuse-arm testdata/units/hideuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/hideuse-arm > $(BUILDDIR)/hideuse-arm.got; \
	diff -u testdata/units/hideuse.out $(BUILDDIR)/hideuse-arm.got; \
	: a program hides every kind of a unit name with every kind of its own, P158; \
	$(OUTDIR)/paslangc testdata/units/hidek.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/hidekuse testdata/units/hidekuse.paslang; \
	$(BUILDDIR)/hidekuse > $(BUILDDIR)/hidekuse.got; \
	diff -u testdata/units/hidekuse.out $(BUILDDIR)/hidekuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/hidek.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/hidekuse-arm testdata/units/hidekuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/hidekuse-arm > $(BUILDDIR)/hidekuse-arm.got; \
	diff -u testdata/units/hidekuse.out $(BUILDDIR)/hidekuse-arm.got; \
	: a later unit hides an earlier unit name of another kind, and a unit type is reached in every place, P158; \
	$(OUTDIR)/paslangc testdata/units/hidea.paslang; \
	$(OUTDIR)/paslangc testdata/units/hideb.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/hideab testdata/units/hideab.paslang; \
	$(BUILDDIR)/hideab > $(BUILDDIR)/hideab.got; \
	diff -u testdata/units/hideab.out $(BUILDDIR)/hideab.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/hidea.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/hideb.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/hideab-arm testdata/units/hideab.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/hideab-arm > $(BUILDDIR)/hideab-arm.got; \
	diff -u testdata/units/hideab.out $(BUILDDIR)/hideab-arm.got; \
	: public types and origins occur once in a unit chain and private SysUtils stays excluded, P460 P462; \
	for i in 1 2 3 4 5 6 7 8; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/pichain$$i.paslang; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) testdata/units/pichain$$i.paslang; \
	done; \
	python3 -I scripts/check_pi_chain.py $(BUILDDIR) $(A64DIR); \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/pichainuse testdata/units/pichainuse.paslang; \
	$(BUILDDIR)/pichainuse > $(BUILDDIR)/pichainuse.got; \
	diff -u testdata/units/pichainuse.out $(BUILDDIR)/pichainuse.got; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/pichainuse-arm testdata/units/pichainuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/pichainuse-arm > $(BUILDDIR)/pichainuse-arm.got; \
	diff -u testdata/units/pichainuse.out $(BUILDDIR)/pichainuse-arm.got; \
	: a chain of units gives one type of each record, TSysError and the records with methods of the units, whatever the order the program names them, P458; \
	for u in idchain1 idchain2 idchain3 idchain4 idsys1 idsys2 idsys3; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/$$u.paslang; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) testdata/units/$$u.paslang; \
	done; \
	for p in idchainuse idchainuse2 idsysuse; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/$$p testdata/units/$$p.paslang; \
	  $(BUILDDIR)/$$p > $(BUILDDIR)/$$p.got; \
	  diff -u testdata/units/$$p.out $(BUILDDIR)/$$p.got; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/$$p-arm testdata/units/$$p.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/$$p-arm > $(BUILDDIR)/$$p-arm.got; \
	  diff -u testdata/units/$$p.out $(BUILDDIR)/$$p-arm.got; \
	done; \
	: a unit names hide those of a unit its implementation uses, P158; \
	$(OUTDIR)/paslangc testdata/units/hidelo.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/hidehi.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/hideimpl testdata/units/hideimpl.paslang; \
	$(BUILDDIR)/hideimpl > $(BUILDDIR)/hideimpl.got; \
	diff -u testdata/units/hideimpl.out $(BUILDDIR)/hideimpl.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/hidelo.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) testdata/units/hidehi.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/hideimpl-arm testdata/units/hideimpl.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/hideimpl-arm > $(BUILDDIR)/hideimpl-arm.got; \
	diff -u testdata/units/hideimpl.out $(BUILDDIR)/hideimpl-arm.got; \
	: absolute names a field of a global record, in a program and through a unit, P162; \
	$(OUTDIR)/paslangc testdata/units/absu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/absuse testdata/units/absuse.paslang; \
	$(BUILDDIR)/absuse > $(BUILDDIR)/absuse.got; \
	diff -u testdata/units/absuse.out $(BUILDDIR)/absuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/absu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/absuse-arm testdata/units/absuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/absuse-arm > $(BUILDDIR)/absuse-arm.got; \
	diff -u testdata/units/absuse.out $(BUILDDIR)/absuse-arm.got; \
	: a routine hides the routines around it unless it is declared overload, P160; \
	for u in ovan ovao ovbn ovbo; do \
	  $(OUTDIR)/paslangc testdata/units/$$u.paslang; \
	  $(OUTDIR)/paslangc -target arm64 testdata/units/$$u.paslang; \
	done; \
	for p in ovuse1 ovuse2 ovuse3 ovuse4; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/$$p testdata/units/$$p.paslang; \
	  $(BUILDDIR)/$$p > $(BUILDDIR)/$$p.got; \
	  diff -u testdata/units/$$p.out $(BUILDDIR)/$$p.got; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/$$p-arm testdata/units/$$p.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/$$p-arm > $(BUILDDIR)/$$p-arm.got; \
	  diff -u testdata/units/$$p.out $(BUILDDIR)/$$p-arm.got; \
	done; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ovbad testdata/units/ovbad.paslang > $(BUILDDIR)/ovbad.err 2>&1; then \
	  echo 'ovbad should fail'; exit 1; \
	fi; \
	grep -q 'a real does not go into Integer: Trunc or Round says how at 11:16' $(BUILDDIR)/ovbad.err; \
	: a nested routine hides the names around it, of a unit too, P159; \
	$(OUTDIR)/paslangc testdata/units/nestu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/nestuse testdata/units/nestuse.paslang; \
	$(BUILDDIR)/nestuse > $(BUILDDIR)/nestuse.got; \
	diff -u testdata/units/nestuse.out $(BUILDDIR)/nestuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/nestu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/nestuse-arm testdata/units/nestuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/nestuse-arm > $(BUILDDIR)/nestuse-arm.got; \
	diff -u testdata/units/nestuse.out $(BUILDDIR)/nestuse-arm.got; \
	: records with methods and properties across a unit, and their private members, P165; \
	sh scripts/check_scoped_types.sh "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	python3 scripts/check_syscalls.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a stop asked for while a runtime lock is held leaves no saved register in the routine record, P363, and returns every argument register unchanged, P904; \
	python3 scripts/check_nopre.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a stack move asked for survives a stop written over its request, the guard word alone loses it and a stop alone moves nothing, P817; \
	python3 -IB scripts/check_movestop.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a stop request withdrawn between a check and the read of the guard in rt_morestack grows nothing, one kept is served and a short stack still grows, P723; \
	python3 -IB scripts/check_nogrow.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a stop left in the guard of a routine that yields is gone when it takes a thread again, a pending move comes back in its place, rt_glocksite names the holder of the global lock and only a debug build writes its ring, P913 and P914; \
	python3 -IB scripts/check_resumestop.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a routine made while the other thread is on its way to sleep is run by it, P727; \
	python3 -I scripts/check_runnext.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: two busy workers do not stay on one CPU while another allowed one is free, P910; \
	python3 -IB scripts/check_workerspread.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a stop brings the thread it waits for, and another thread the collector, off a CPU that others use, also with every other worker asleep, in a larger pool and while that thread makes another one, and four busy workers end the early cycles soon, P893 and P918; \
	python3 -IB scripts/check_stuckstop.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: a program that holds little does not grow to the minimum heap, P911; \
	python3 -IB scripts/check_smallheap.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: the standard streams keep the flags the program found, P217; \
	python3 scripts/check_stdstreams.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: an alignment the emitter writes means bytes on both machines, P218; \
	python3 scripts/check_align.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64) $(CORE_UNITS); \
	python3 scripts/check_sysutils.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	python3 scripts/check_currency_language.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	: numbers as text, exact on both machines against the model and Go, P200; \
	python3 scripts/check_pasnum.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64); \
	for level in 0 40; do \
	  for cpu in native base; do \
	    $(OUTDIR)/paslangc -inline $$level -cpu $$cpu -Fu $(BUILDDIR) -o $(BUILDDIR)/currencykernelmodel testdata/currencykernelmodel.paslang; \
	    python3 scripts/check_currency.py $(BUILDDIR)/currencykernelmodel; \
	    $(OUTDIR)/paslangc -inline $$level -cpu $$cpu -Fu $(BUILDDIR) -o $(BUILDDIR)/currencyfrontendmodel testdata/currencyfrontendmodel.paslang; \
	    python3 scripts/check_currency.py --frontend $(BUILDDIR)/currencyfrontendmodel; \
	  done; \
	  for cpu in max base; do \
	    $(OUTDIR)/paslangc -target arm64 -inline $$level -cpu $$cpu -Fu $(A64DIR) -o $(BUILDDIR)/currencykernelmodel-arm testdata/currencykernelmodel.paslang; \
	    python3 scripts/check_currency.py $(QEMU_A64) $(BUILDDIR)/currencykernelmodel-arm; \
	    $(OUTDIR)/paslangc -target arm64 -inline $$level -cpu $$cpu -Fu $(A64DIR) -o $(BUILDDIR)/currencyfrontendmodel-arm testdata/currencyfrontendmodel.paslang; \
	    python3 scripts/check_currency.py --frontend $(QEMU_A64) $(BUILDDIR)/currencyfrontendmodel-arm; \
	  done; \
	done; \
	$(OUTDIR)/paslangc testdata/units/recu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/recuse testdata/units/recuse.paslang; \
	$(BUILDDIR)/recuse > $(BUILDDIR)/recuse.got; \
	diff -u testdata/units/recuse.out $(BUILDDIR)/recuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/recu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/recuse-arm testdata/units/recuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/recuse-arm > $(BUILDDIR)/recuse-arm.got; \
	diff -u testdata/units/recuse.out $(BUILDDIR)/recuse-arm.got; \
	for p in recpriv1 recpriv2 recpriv3; do \
	  if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/$$p testdata/units/$$p.paslang > $(BUILDDIR)/$$p.err 2>&1; then \
	    echo "$$p should fail"; exit 1; \
	  fi; \
	done; \
	grep -q 'FPeak is private to TStack.s unit at 8:13' $(BUILDDIR)/recpriv1.err; \
	grep -q 'GetCount is private to TStack.s unit at 8:13' $(BUILDDIR)/recpriv2.err; \
	grep -q 'FCents is strict private to TMoney at 9:13' $(BUILDDIR)/recpriv3.err; \
	: the local clock under five zones, a TZif file each, against Go, P131; \
	: record class state and lifetime across a unit, P168 and P174; \
	for inl in 0 40; do \
	  for u in initinla initinlb; do $(OUTDIR)/paslangc -inline $$inl testdata/units/$$u.paslang; done; \
	  $(OUTDIR)/paslangc -inline $$inl -Fu $(BUILDDIR) -o $(BUILDDIR)/initinluse testdata/units/initinluse.paslang; \
	  $(BUILDDIR)/initinluse > $(BUILDDIR)/initinluse.got; \
	  diff -u testdata/units/initinluse.out $(BUILDDIR)/initinluse.got; \
	  for u in initinla initinlb; do $(OUTDIR)/paslangc -inline $$inl -target arm64 testdata/units/$$u.paslang; done; \
	  $(OUTDIR)/paslangc -inline $$inl -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/initinluse-arm testdata/units/initinluse.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/initinluse-arm > $(BUILDDIR)/initinluse-arm.got; \
	  diff -u testdata/units/initinluse.out $(BUILDDIR)/initinluse-arm.got; \
	  $(OUTDIR)/paslangc -inline $$inl testdata/units/recsu.paslang; \
	  $(OUTDIR)/paslangc -inline $$inl -Fu $(BUILDDIR) -o $(BUILDDIR)/recsuse testdata/units/recsuse.paslang; \
	  $(BUILDDIR)/recsuse > $(BUILDDIR)/recsuse.got; \
	  diff -u testdata/units/recsuse.out $(BUILDDIR)/recsuse.got; \
	  $(OUTDIR)/paslangc -inline $$inl -target arm64 testdata/units/recsu.paslang; \
	  $(OUTDIR)/paslangc -inline $$inl -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/recsuse-arm testdata/units/recsuse.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/recsuse-arm > $(BUILDDIR)/recsuse-arm.got; \
	  diff -u testdata/units/recsuse.out $(BUILDDIR)/recsuse-arm.got; \
	done; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/recspriv testdata/units/recspriv.paslang >$(BUILDDIR)/recspriv.err 2>&1; then \
	  echo 'a record class variable must remain private across a unit'; exit 1; \
	fi; \
	grep -qF 'FCount is private to TCache at 3:22' $(BUILDDIR)/recspriv.err; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/zone1 testdata/zone1.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/dates3 testdata/dates3.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/dates4 testdata/dates4.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/zone1-arm testdata/zone1.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/dates3-arm testdata/dates3.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/dates4-arm testdata/dates4.paslang; \
	for t in zone1 dates3 dates4; do \
	  : > $(BUILDDIR)/$$t.got; \
	  : > $(BUILDDIR)/$$t-arm.got; \
	  for z in Europe_Madrid America_New_York Asia_Kolkata Australia_Sydney Pacific_Chatham; do \
	    TZ=$(CURDIR)/testdata/zoneinfo/$$z $(BUILDDIR)/$$t >> $(BUILDDIR)/$$t.got; \
	    TZ=$(CURDIR)/testdata/zoneinfo/$$z timeout 60 $(QEMU_A64) $(BUILDDIR)/$$t-arm >> $(BUILDDIR)/$$t-arm.got; \
	  done; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t-arm.got; \
	done; \
	: a pointer type is one type whichever unit brings it, both uses orders, P164; \
	$(OUTDIR)/paslangc testdata/units/ptra.paslang; \
	$(OUTDIR)/paslangc testdata/units/ptrb.paslang; \
	for p in ptrause ptrbuse; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/$$p testdata/units/$$p.paslang; \
	  $(BUILDDIR)/$$p > $(BUILDDIR)/$$p.got; \
	  diff -u testdata/units/ptrause.out $(BUILDDIR)/$$p.got; \
	done; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/ptra.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/ptrb.paslang; \
	for p in ptrause ptrbuse; do \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/$$p-arm testdata/units/$$p.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/$$p-arm > $(BUILDDIR)/$$p-arm.got; \
	  diff -u testdata/units/ptrause.out $(BUILDDIR)/$$p-arm.got; \
	done; \
	: two units that declare the same class, interface, record and helper names, P154; \
	$(OUTDIR)/paslangc testdata/units/twina.paslang; \
	$(OUTDIR)/paslangc testdata/units/twinb.paslang; \
	grep -q '^CSYM t_u[.]5_twina6_tshape$$' $(BUILDDIR)/twina.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/twinuse testdata/units/twinuse.paslang; \
	$(BUILDDIR)/twinuse > $(BUILDDIR)/twinuse.got; \
	diff -u testdata/units/twinuse.out $(BUILDDIR)/twinuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/twina.paslang; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/twinb.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/twinuse-arm testdata/units/twinuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/twinuse-arm > $(BUILDDIR)/twinuse-arm.got; \
	diff -u testdata/units/twinuse.out $(BUILDDIR)/twinuse-arm.got; \
	: classes that name each other in a unit, P139: a forward class, its descendant before its parent; \
	$(OUTDIR)/paslangc testdata/units/clsfwdu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/clsfwduse testdata/units/clsfwduse.paslang; \
	$(BUILDDIR)/clsfwduse > $(BUILDDIR)/clsfwduse.got; \
	diff -u testdata/units/clsfwduse.out $(BUILDDIR)/clsfwduse.got; \
	if $(OUTDIR)/paslangc -o $(BUILDDIR)/clsfwdbadu testdata/units/clsfwdbadu.paslang > $(BUILDDIR)/clsfwdbadu.err 2>&1; then \
	  echo 'a forward class of the interface declared in the implementation should be refused'; exit 1; \
	fi; \
	grep -q 'forward type TLeaf not resolved at 6:3' $(BUILDDIR)/clsfwdbadu.err; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/clsfwdu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/clsfwduse-arm testdata/units/clsfwduse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/clsfwduse-arm > $(BUILDDIR)/clsfwduse-arm.got; \
	diff -u testdata/units/clsfwduse.out $(BUILDDIR)/clsfwduse-arm.got; \
	: the variables of a unit with a value and one absolute over another, exported, P144; \
	$(OUTDIR)/paslangc testdata/units/ivu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ivuse testdata/units/ivuse.paslang; \
	$(BUILDDIR)/ivuse > $(BUILDDIR)/ivuse.got; \
	diff -u testdata/units/ivuse.out $(BUILDDIR)/ivuse.got; \
	$(OUTDIR)/paslangc -target arm64 testdata/units/ivu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/ivuse-arm testdata/units/ivuse.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/ivuse-arm > $(BUILDDIR)/ivuse-arm.got; \
	diff -u testdata/units/ivuse.out $(BUILDDIR)/ivuse-arm.got; \
	: a unit built for a processor level, P143: a program links the build its -cpu allows; \
	$(OUTDIR)/paslangc -cpu base testdata/units/lvlu.paslang; \
	$(OUTDIR)/paslangc -cpu $(LVL_X64_CPU) -c -Fu $(BUILDDIR) -o $(BUILDDIR)/$(LVL_X64)/lvlu testdata/units/lvlu.paslang; \
	for c in base $(LVL_X64_CPU); do \
	  $(OUTDIR)/paslangc -cpu $$c -Fu $(BUILDDIR) -o $(BUILDDIR)/lvluse-$$c testdata/units/lvluse.paslang; \
	  $(BUILDDIR)/lvluse-$$c > $(BUILDDIR)/lvluse-$$c.got; \
	  diff -u testdata/units/lvluse.out $(BUILDDIR)/lvluse-$$c.got; \
	done; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/lvluse-base | awk '/<p_f[.]4_lvlu5_check>:/,/ret/' | grep -q pascrc32cbase; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/lvluse-$(LVL_X64_CPU) | awk '/<p_f[.]4_lvlu5_check>:/,/ret/' | grep -q pascrc32ccpu; \
	: a program for plain v3 lacks the level and links the base build, P465; \
	$(OUTDIR)/paslangc -cpu v3 -Fu $(BUILDDIR) -o $(BUILDDIR)/lvluse-v3plain testdata/units/lvluse.paslang; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/lvluse-v3plain | awk '/<p_f[.]4_lvlu5_check>:/,/ret/' | grep -q pascrc32cbase; \
	: pascipher at the amd64 level seals through AES-NI and PCLMULQDQ, P465; \
	grep -q 'aesenc %xmm1, %xmm0' $(BUILDDIR)/$(LVL_X64)/pascipher.s; \
	grep -q 'pclmulqdq' $(BUILDDIR)/$(LVL_X64)/pascipher.s; \
	grep -qF 'vpclmulqdq $$0x00, 160(%rsi)' $(BUILDDIR)/$(LVL_X64)/pascipher.s; \
	grep -qF 'mulxq %rax, %rax, %rbx' $(BUILDDIR)/$(LVL_X64)/pasnist.s; \
	if grep -qw 'mulxq' $(BUILDDIR)/pasnist.s; then echo "pasnist's base build carries BMI2"; exit 1; fi; \
	for c in base $(LVL_X64_CPU); do \
	  $(OUTDIR)/paslangc -cpu $$c -o $(BUILDDIR)/sysutils1-$$c testdata/sysutils1.paslang; \
	  $(BUILDDIR)/sysutils1-$$c > $(BUILDDIR)/sysutils1-$$c.got; \
	  diff -u testdata/sysutils1.out $(BUILDDIR)/sysutils1-$$c.got; \
	done; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/sysutils1-base | awk '/<p_f[.]8_sysutils9_uppercase>:/,/ret/' | grep -q pasupperbase; \
	objdump -d --no-show-raw-insn $(BUILDDIR)/sysutils1-$(LVL_X64_CPU) | awk '/<p_f[.]8_sysutils9_uppercase>:/,/ret/' | grep -q pasuppercpu; \
	$(OUTDIR)/paslangc -target arm64 -cpu base testdata/units/lvlu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu $(LVL_A64) -c -Fu $(A64DIR) -o '$(A64DIR)/$(LVL_A64)/lvlu' testdata/units/lvlu.paslang; \
	for c in base max; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$c -Fu $(A64DIR) -o $(BUILDDIR)/lvluse-arm-$$c testdata/units/lvluse.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/lvluse-arm-$$c > $(BUILDDIR)/lvluse-arm-$$c.got; \
	  diff -u testdata/units/lvluse.out $(BUILDDIR)/lvluse-arm-$$c.got; \
	done; \
	$(A64_OBJDUMP) -d --no-show-raw-insn $(BUILDDIR)/lvluse-arm-base | awk '/<p_f[.]4_lvlu5_check>:/,/ret/' | grep -q pascrc32cbase; \
	$(A64_OBJDUMP) -d --no-show-raw-insn $(BUILDDIR)/lvluse-arm-max | awk '/<p_f[.]4_lvlu5_check>:/,/ret/' | grep -q pascrc32ccpu; \
	: the ifdef words of -cpu, P148: one CPU_ word for each feature; \
	for c in base $(LVL_X64); do \
	  $(OUTDIR)/paslangc -cpu $$c -o $(BUILDDIR)/cpudefs-$$c testdata/cpudefs.paslang; \
	  $(BUILDDIR)/cpudefs-$$c > $(BUILDDIR)/cpudefs-$$c.got; \
	  diff -u testdata/cpudefs-$$c.out $(BUILDDIR)/cpudefs-$$c.got; \
	done; \
	for c in base max; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$c -o $(BUILDDIR)/cpudefs-arm-$$c testdata/cpudefs.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/cpudefs-arm-$$c > $(BUILDDIR)/cpudefs-arm-$$c.got; \
	  diff -u testdata/cpudefs-arm-$$c.out $(BUILDDIR)/cpudefs-arm-$$c.got; \
	done; \
	$(OUTDIR)/paslangc testdata/units/safeu.paslang; \
	grep -q '^SAFE$$' $(BUILDDIR)/safeu.pi; \
	if grep -q '^SAFE$$' $(BUILDDIR)/adder.pi; then echo "adder.pi says SAFE for a unit that is not safe"; exit 1; fi; \
	grep -q "^DEP pasroutines " $(BUILDDIR)/adder.pi; \
	if grep -qi implementation $(BUILDDIR)/adder.pi; then echo "adder.pi carries the implementation"; exit 1; fi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/umain testdata/units/main.paslang; \
	$(BUILDDIR)/umain > $(BUILDDIR)/umain.got; \
	diff -u testdata/units/main.out $(BUILDDIR)/umain.got; \
	cp $(BUILDDIR)/adder.pi $(BUILDDIR)/adder.pi.saved; \
	$(OUTDIR)/paslangc testdata/units/adder_mul.paslang; \
	diff -u $(BUILDDIR)/adder.pi.saved $(BUILDDIR)/adder.pi; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/twice.paslang; \
	grep -q "^DEP adder " $(BUILDDIR)/twice.pi; \
	$(OUTDIR)/paslangc testdata/units/adder_extra.paslang; \
	if cmp -s $(BUILDDIR)/adder.pi.saved $(BUILDDIR)/adder.pi; then \
	  echo 'interface checksum should change'; exit 1; \
	fi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/twiceuse testdata/units/twiceuse.paslang > $(BUILDDIR)/twiceuse.err 2>&1; then \
	  echo 'a unit compiled against another adder should be refused'; exit 1; \
	fi; \
	grep -q 'twice.pi was compiled against another adder.pi; compile twice again' $(BUILDDIR)/twiceuse.err; \
	$(OUTDIR)/paslangc testdata/units/adder.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/twiceuse testdata/units/twiceuse.paslang; \
	$(BUILDDIR)/twiceuse > $(BUILDDIR)/twiceuse.got; \
	diff -u testdata/units/twiceuse.out $(BUILDDIR)/twiceuse.got; \
	rm -rf $(BUILDDIR)/oldpi; mkdir -p $(BUILDDIR)/oldpi; \
	sed '1s/PASLANGI36/PASLANGI1/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	cp $(BUILDDIR)/dbl.o $(BUILDDIR)/oldpi/; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.49 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.49; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI2/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.55 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.55; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI3/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.58 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.58; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI4/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.87 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.87; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI5/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.91 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.91; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI6/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.104 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.104; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI7/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.108 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.108; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI8/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.110 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.110; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI9/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.114 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.114; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI10/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.125 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.125; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI11/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.133 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.133; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI12/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.0.137 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.0.137; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI13/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.2 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.2; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI14/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.4 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.4; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI15/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.6 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.6; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI16/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.7 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.7; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI17/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.8 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.8; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI18/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.9 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.9; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI19/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.28 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.28; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI20/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from before 1.1.37 should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.37; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI21/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without nested namespaces should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.44; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI22/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without generic instance identity should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.47; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI23/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without all type aliases should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.48; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI24/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without Currency builtin identity should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.79; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI25/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without the json type should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.124; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI26/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface without json directives should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.131; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI27/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface whose routines return blocks without a buffer should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.213; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI28/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface whose small blocks come back through a buffer should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.217; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI29/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface that does not carry its operators should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.230; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI30/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface that does not carry its records conversions should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.233; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI31/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface that does not carry its operators of one operand should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.234; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI32/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface whose object keeps its plain code maps in plain sections should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.244; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI33/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface whose types come again in each unit that reads it should be refused'; exit 1; \
	fi; \
	grep -q 'compiled by a paslang older than 1.1.274; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI37/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'an interface from a later paslang should be refused'; exit 1; \
	fi; \
	grep -q 'was compiled by a newer paslang (PASLANGI37); compile dbl again with this one' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI34/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then echo 'old pi 34 accepted'; exit 1; fi; \
	grep -q 'was compiled by a paslang older than 1.2.400; compile dbl again' $(BUILDDIR)/oldpi.err; \
	sed '1s/PASLANGI36/PASLANGI35/' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then echo 'old pi 35 accepted'; exit 1; fi; \
	grep -q 'was compiled by a paslang older than 1.2.402; compile dbl again' $(BUILDDIR)/oldpi.err; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/pisum testdata/units/pisum.paslang; \
	sed 's/^TYPE Byte 6 1 1 /TYPE Byte 6 1 4 /' $(BUILDDIR)/dbl.pi > $(BUILDDIR)/oldpi/dbl.pi; \
	$(BUILDDIR)/pisum $(BUILDDIR)/oldpi/dbl.pi; \
	grep -q '^TYPE Byte 6 1 4 ' $(BUILDDIR)/oldpi/dbl.pi; \
	if $(OUTDIR)/paslangc -Fu $(BUILDDIR)/oldpi -o $(BUILDDIR)/oldpiuse testdata/units/main.paslang > $(BUILDDIR)/oldpi.err 2>&1; then \
	  echo 'a unit with other builtin types should be refused'; exit 1; \
	fi; \
	grep -q 'a compiled unit has other builtin types (Byte): compile it again' $(BUILDDIR)/oldpi.err; \
	echo ok units; \
	echo "==== a core unit missing ===="; \
	: a core unit whose interface is not found stops the compile with its name P279, and is never left out of the link; \
	rm -rf $(BUILDDIR)/nocore; mkdir -p $(BUILDDIR)/nocore/core; \
	cp $(BUILDDIR)/*.pi $(BUILDDIR)/*.o $(BUILDDIR)/nocore/core/; \
	rm -f $(BUILDDIR)/nocore/core/pashash.pi; \
	if (cd $(BUILDDIR)/nocore && $(CURDIR)/$(OUTDIR)/paslangc -Fu core -o hello $(CURDIR)/testdata/hello.paslang) > $(BUILDDIR)/nocore.err 2>&1; then \
	  echo 'a program without the core unit pashash should be refused'; exit 1; \
	fi; \
	grep -q 'the core unit pashash is missing: no pashash.pi in core, ' $(BUILDDIR)/nocore.err; \
	rm -rf $(BUILDDIR)/nocore; \
	echo ok nocore; \
	echo "==== unit init ===="; \
	$(OUTDIR)/paslangc testdata/units/inita.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/initb.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/initp testdata/units/initp.paslang; \
	$(BUILDDIR)/initp > $(BUILDDIR)/initp.got; \
	diff -u testdata/units/initp.out $(BUILDDIR)/initp.got; \
	echo "==== kconst ===="; \
	$(OUTDIR)/paslangc testdata/units/kconst.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/kconstuse testdata/units/kconstuse.paslang; \
	$(BUILDDIR)/kconstuse > $(BUILDDIR)/kconstuse.got; \
	diff -u testdata/units/kconstuse.out $(BUILDDIR)/kconstuse.got; \
	echo ok kconst; \
	echo ok init; \
	echo "==== unit forward ===="; \
	$(OUTDIR)/paslangc testdata/units/fwda.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/fwduse testdata/units/fwduse.paslang; \
	$(BUILDDIR)/fwduse > $(BUILDDIR)/fwduse.got; \
	diff -u testdata/units/fwduse.out $(BUILDDIR)/fwduse.got; \
	echo ok fwduse; \
	echo "==== unit defaults ===="; \
	$(OUTDIR)/paslangc testdata/units/defu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/defuse testdata/units/defuse.paslang; \
	$(BUILDDIR)/defuse > $(BUILDDIR)/defuse.got; \
	diff -u testdata/units/defuse.out $(BUILDDIR)/defuse.got; \
	echo ok defuse; \
	echo "==== unit variables ===="; \
	$(OUTDIR)/paslangc testdata/units/uvar.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/uvar2.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/uvaruse testdata/units/uvaruse.paslang; \
	$(BUILDDIR)/uvaruse > $(BUILDDIR)/uvaruse.got; \
	diff -u testdata/units/uvaruse.out $(BUILDDIR)/uvaruse.got; \
	PASLANG_GCSTRESS=3 PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 $(BUILDDIR)/uvaruse > $(BUILDDIR)/uvaruse.got; \
	diff -u testdata/units/uvaruse.out $(BUILDDIR)/uvaruse.got; \
	echo ok uvaruse; \
	echo "==== unit string default ===="; \
	$(OUTDIR)/paslangc testdata/units/sdef.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/suse testdata/units/suse.paslang; \
	$(BUILDDIR)/suse > $(BUILDDIR)/suse.got; \
	diff -u testdata/units/suse.out $(BUILDDIR)/suse.got; \
	echo ok suse; \
	echo "==== unit pointer result ===="; \
	$(OUTDIR)/paslangc testdata/units/filler.paslang; \
	$(OUTDIR)/paslangc testdata/units/retbox.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/retuse testdata/units/retuse.paslang; \
	$(BUILDDIR)/retuse > $(BUILDDIR)/retuse.got; \
	diff -u testdata/units/retuse.out $(BUILDDIR)/retuse.got; \
	echo ok retuse; \
	echo "==== unit map ===="; \
	$(OUTDIR)/paslangc testdata/units/mapu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/mapuse testdata/units/mapuse.paslang; \
	$(BUILDDIR)/mapuse > $(BUILDDIR)/mapuse.got; \
	diff -u testdata/units/mapuse.out $(BUILDDIR)/mapuse.got; \
	echo ok mapuse; \
	echo "==== unit globals in registers ===="; \
	$(OUTDIR)/paslangc testdata/units/regu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/reguse testdata/units/reguse.paslang; \
	$(BUILDDIR)/reguse > $(BUILDDIR)/reguse.got; \
	diff -u testdata/units/reguse.out $(BUILDDIR)/reguse.got; \
	echo ok reguse
	@set -e; \
	echo "==== unit block results (P153) ===="; \
	$(OUTDIR)/paslangc testdata/units/blobu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/blobuse testdata/units/blobuse.paslang; \
	$(BUILDDIR)/blobuse > $(BUILDDIR)/blobuse.got; \
	diff -u testdata/units/blobuse.out $(BUILDDIR)/blobuse.got; \
	echo ok blobuse; \
	echo "==== unit operators (P157) ===="; \
	$(OUTDIR)/paslangc testdata/units/opvecu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) testdata/units/opcolu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/opvecuse testdata/units/opvecuse.paslang; \
	$(BUILDDIR)/opvecuse > $(BUILDDIR)/opvecuse.got; \
	diff -u testdata/units/opvecuse.out $(BUILDDIR)/opvecuse.got; \
	test $$(grep -c '^OPER ' $(BUILDDIR)/opvecu.pi) -eq 5 || { echo "opvecu.pi does not carry its five operators"; exit 1; }; \
	if grep -q '^OPER div ' $(BUILDDIR)/opvecu.pi; then echo "opvecu.pi carries the div of its implementation"; exit 1; fi; \
	awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/opvecuse.s | grep -q 'call p_o[.]6_opcolu0_2_lt18_t_u[.]6_opvecu4_tvec18_t_u[.]6_opvecu4_tvec$$' || { echo "opvecuse.s: the main block's < is not opcolu's"; exit 1; }; \
	echo ok opvecuse; \
	echo "==== a unit's class helper constructor (P170) ===="; \
	$(OUTDIR)/paslangc testdata/units/helpctoru.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/helpctoruse testdata/units/helpctoruse.paslang; \
	$(BUILDDIR)/helpctoruse > $(BUILDDIR)/helpctoruse.got; \
	diff -u testdata/units/helpctoruse.out $(BUILDDIR)/helpctoruse.got; \
	echo ok helpctoruse; \
	echo "==== a unit's record operators (P171) ===="; \
	$(OUTDIR)/paslangc testdata/units/recopsu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/recopsuse testdata/units/recopsuse.paslang; \
	$(BUILDDIR)/recopsuse > $(BUILDDIR)/recopsuse.got; \
	diff -u testdata/units/recopsuse.out $(BUILDDIR)/recopsuse.got; \
	test $$(grep -c '^CONV ' $(BUILDDIR)/recopsu.pi) -eq 2 || { echo "recopsu.pi does not carry its two conversions"; exit 1; }; \
	test $$(grep -c '^OPER ' $(BUILDDIR)/recopsu.pi) -eq 2 || { echo "recopsu.pi does not carry its two operators"; exit 1; }; \
	echo ok recopsuse; \
	echo "==== a unit's operators of one operand (P381) ===="; \
	$(OUTDIR)/paslangc testdata/units/opunu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/opunuse testdata/units/opunuse.paslang; \
	$(BUILDDIR)/opunuse > $(BUILDDIR)/opunuse.got; \
	diff -u testdata/units/opunuse.out $(BUILDDIR)/opunuse.got; \
	test $$(grep -c '^UNOP ' $(BUILDDIR)/opunu.pi) -eq 4 || { echo "opunu.pi does not carry its four operators of one operand"; exit 1; }; \
	grep -q '^OPER xor ' $(BUILDDIR)/opunu.pi || { echo "opunu.pi does not carry its xor"; exit 1; }; \
	echo ok opunuse; \
	echo "==== a unit's json constants (P209) ===="; \
	$(OUTDIR)/paslangc testdata/units/jsonconstu.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/jsonconstuse testdata/units/jsonconstuse.paslang; \
	$(BUILDDIR)/jsonconstuse > $(BUILDDIR)/jsonconstuse.got; \
	diff -u testdata/units/jsonconstuse.out $(BUILDDIR)/jsonconstuse.got; \
	echo ok jsonconstuse; \
	echo "==== pkg ===="; \
	$(OUTDIR)/paslangc -install $(BUILDDIR)/pkg testdata/pkg/arithkit.paslang; \
	test -f $(BUILDDIR)/pkg/scale.pi; \
	test -f $(BUILDDIR)/pkg/incn.o; \
	grep -q PASLANGPKG1 $(BUILDDIR)/pkg/arithkit.pkg; \
	grep -q 'UNIT scale' $(BUILDDIR)/pkg/arithkit.pkg; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR)/pkg -o $(BUILDDIR)/pkgmain testdata/pkg/useit.paslang; \
	$(BUILDDIR)/pkgmain > $(BUILDDIR)/pkgmain.got; \
	diff -u testdata/pkg/useit.out $(BUILDDIR)/pkgmain.got; \
	echo ok pkg; \
	echo "==== xcanvas ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/xcanvas testdata/xcanvas.paslang; \
	: the same client on arm64 under qemu against the same server, P278: it made amd64 system calls there; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/xcanvas-arm testdata/xcanvas.paslang; \
	python3 -I scripts/check_xcanvas.py testdata/xcanvas.out "$(BUILDDIR)" -- $(QEMU_A64); \
	echo "==== dirlist ===="; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/dirlist testdata/dirlist.paslang; \
	$(BUILDDIR)/dirlist > $(BUILDDIR)/dirlist.got; \
	diff -u testdata/dirlist.out $(BUILDDIR)/dirlist.got; \
	echo ok dirlist; \
	echo "==== nilmap ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/nilmap testdata/nilmap.paslang; \
	set +e; $(BUILDDIR)/nilmap > $(BUILDDIR)/nilmap.got 2> $(BUILDDIR)/nilmap.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/nilmap.out $(BUILDDIR)/nilmap.got; \
	grep -q 'paslang: nil map' $(BUILDDIR)/nilmap.err; \
	echo ok nilmap; \
	echo "==== dupbad ===="; \
	for t in param twice field meth parammeth; do \
	  set +e; $(OUTDIR)/paslangc -o $(BUILDDIR)/dup_$$t testdata/dupbad/$$t.paslang > $(BUILDDIR)/dup_$$t.err 2>&1; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  grep -q 'duplicate identifier' $(BUILDDIR)/dup_$$t.err; \
	done; \
	grep -q 'it is a parameter' $(BUILDDIR)/dup_param.err; \
	grep -q 'it is a field of TA' $(BUILDDIR)/dup_field.err; \
	grep -q 'it is a method of TA' $(BUILDDIR)/dup_meth.err; \
	grep -q 'duplicate identifier Lab (it is a method of TA)' $(BUILDDIR)/dup_parammeth.err; \
	echo ok dupbad; \
	echo "==== duplicate names say where, P151 ===="; \
	for f in 'constproc:duplicate identifier Area (a constant of the name) at 6:10' \
	  'constvar:duplicate identifier Limit (a constant of the name) at 7:3' \
	  'enumconst:duplicate identifier Red (a constant of the name) at 7:20' \
	  'localtwice:duplicate identifier b (the routine already has one) at 6:3' \
	  'procproc:duplicate identifier Half (a routine with the same parameters) at 8:10' \
	  'typetwice:duplicate type TPoint at 7:3' \
	  'varconst:duplicate identifier Count (a variable of the name) at 7:3' \
	  'varproc:duplicate identifier Show (a routine of the name) at 9:3' \
	  'aliastwice:duplicate type TPoint at 7:3' 'enumtwice:duplicate type TKind at 7:3' \
	  'reftwice:duplicate type TShapeClass at 7:3' \
	  'procvar:duplicate identifier Show (a variable of the name) at 6:11' \
	  'typevar:duplicate identifier TCount (a type of the name) at 7:3' \
	  'vartype:duplicate identifier Count (a variable of the name) at 7:3' \
	  'consttype:duplicate identifier Size (a constant of the name) at 7:3' \
	  'typeproc:duplicate identifier TShow (a type of the name) at 6:11' \
	  'enumvar:duplicate identifier Green (a constant of the name) at 7:3'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  if $(OUTDIR)/paslangc -o $(BUILDDIR)/dupw_$$n testdata/dupwhere/$$n.paslang >$(BUILDDIR)/dupw_$$n.err 2>&1; then \
	    echo "$$n should fail"; exit 1; \
	  fi; \
	  grep -qF "$$w" $(BUILDDIR)/dupw_$$n.err || { cat $(BUILDDIR)/dupw_$$n.err; exit 1; }; \
	done; \
	echo ok dupwhere; \
	echo "==== wgneg ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/wgneg testdata/wgneg.paslang; \
	set +e; $(BUILDDIR)/wgneg > $(BUILDDIR)/wgneg.got 2> $(BUILDDIR)/wgneg.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/wgneg.out $(BUILDDIR)/wgneg.got; \
	grep -q 'paslang: negative waitgroup counter' $(BUILDDIR)/wgneg.err; \
	echo ok wgneg; \
	echo "==== unlockfree ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/unlockfree testdata/unlockfree.paslang; \
	set +e; $(BUILDDIR)/unlockfree > $(BUILDDIR)/unlockfree.got 2> $(BUILDDIR)/unlockfree.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/unlockfree.out $(BUILDDIR)/unlockfree.got; \
	grep -q 'paslang: unlock of an unlocked mutex' $(BUILDDIR)/unlockfree.err; \
	echo ok unlockfree; \
	echo "==== fatal ===="; \
	for t in divzero nilptr deep oom oomlimit closed divloop bstatic bslice bstring bneg bempty bloop bref bnested bconst bstrcall bsame bslicereg bversion bslicehi bviewneg rrtrunc rrround rrfloor rrceil qtrunc qsqrt bitchk bitneg bitpool bitfield bitstr bitempty bitrec bitcall bitslice viewstr blkstr divover divzero128 funnelstr funnelslice mainraise raiseobj setelem setincl svneg svnil svmark svwrap exprarg leafnil bmaskwide bmodneg bmaskone bforpast bvarctr bnestctr bsumstat bsumdyn bsumneg bkeepfirst bkeepmoved bkeepstat bkeepshrunk brunlen brunloc divfirst idxline nilline bflatidx bflatpush nilblk nilbig nilzero nildest nilmeth elemidx jsonbusy jsonrbusy jsonwbusy divcall faultbare faultfin faultpas faultasm faultspin bconstleft nilbare nilasm nilspin nilcall nilasmtop niljump libstay libcut chselect chwaited chtwice chnil chcap chbare; do \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/fatal_$$t testdata/fatal/$$t.paslang; \
	  set +e; \
	  if [ $$t = oomlimit ]; then \
	    (ulimit -v 409600; $(BUILDDIR)/fatal_$$t > $(BUILDDIR)/fatal_$$t.got 2> $(BUILDDIR)/fatal_$$t.err); rc=$$?; \
	  else \
	    $(BUILDDIR)/fatal_$$t > $(BUILDDIR)/fatal_$$t.got 2> $(BUILDDIR)/fatal_$$t.err; rc=$$?; \
	  fi; \
	  set -e; \
	  test $$rc -eq 1; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t.got; \
	done; \
	grep -q 'paslang: integer divide by zero at line 11' $(BUILDDIR)/fatal_divzero.err; \
	grep -q 'paslang: integer divide by zero at line 15' $(BUILDDIR)/fatal_divfirst.err; \
	: P400: a division that stops the program comes before the call after it, put in place or not; \
	grep -q 'paslang: integer divide by zero at line 17' $(BUILDDIR)/fatal_divcall.err; \
	$(OUTDIR)/paslangc -inline 0 -o $(BUILDDIR)/fatal_divcall0 testdata/fatal/divcall.paslang; \
	set +e; $(BUILDDIR)/fatal_divcall0 > $(BUILDDIR)/fatal_divcall0.got 2> $(BUILDDIR)/fatal_divcall0.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_divcall0.got; \
	grep -q 'paslang: integer divide by zero at line 17' $(BUILDDIR)/fatal_divcall0.err; \
	grep -q 'paslang: index 12 out of range \[0..9\] at line 15' $(BUILDDIR)/fatal_idxline.err; \
	grep -q 'paslang: nil pointer dereference at line 20' $(BUILDDIR)/fatal_nilline.err; \
	: P370: a block read or written through nil stops at its line, in line and past rt_memcpy and rt_fill; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nilblk.err; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nilbig.err; \
	grep -q 'paslang: nil pointer dereference at line 17' $(BUILDDIR)/fatal_nilzero.err; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nildest.err; \
	: P577: a method put in place on a nil object stops at the line of its field access; \
	grep -q 'paslang: nil pointer dereference at line 13' $(BUILDDIR)/fatal_nilmeth.err; \
	: P373: an index kept in the pool register that worked it out reports its value; \
	grep -q 'paslang: index 9 out of range \[0..7\] at line 20' $(BUILDDIR)/fatal_elemidx.err; \
	grep -q 'paslang: nil pointer dereference at line 16' $(BUILDDIR)/fatal_nilptr.err; \
	grep -q 'paslang: nil pointer dereference at line 14' $(BUILDDIR)/fatal_leafnil.err; \
	grep -q 'paslang: index 100 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bmaskwide.err; \
	grep -q 'paslang: index -5 out of range \[0..63\] at line 12' $(BUILDDIR)/fatal_bmodneg.err; \
	grep -q 'paslang: index 64 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bmaskone.err; \
	grep -q 'paslang: index 64 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bforpast.err; \
	grep -q 'paslang: index 50 out of range \[0..9\] at line 20' $(BUILDDIR)/fatal_bvarctr.err; \
	grep -q 'paslang: index 50 out of range \[0..9\] at line 21' $(BUILDDIR)/fatal_bnestctr.err; \
	: P313: an index v + c with v in a register reports v + c; \
	grep -q 'paslang: index 65 out of range \[1..64\] at line 15' $(BUILDDIR)/fatal_bsumstat.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 14' $(BUILDDIR)/fatal_bsumdyn.err; \
	grep -q 'paslang: index -4 out of range \[-3..20\] at line 17' $(BUILDDIR)/fatal_bsumneg.err; \
	: P316: the first of the checks of an element reports its index, and one is made again where the index or the length changed; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 17' $(BUILDDIR)/fatal_bkeepfirst.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 20' $(BUILDDIR)/fatal_bkeepmoved.err; \
	grep -q 'paslang: index 9 out of range \[1..8\] at line 20' $(BUILDDIR)/fatal_bkeepstat.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 15' $(BUILDDIR)/fatal_bkeepshrunk.err; \
	: P319: a run that does not fit a slice proved by its length at home runs the checked body, which reports the index; \
	grep -q 'paslang: index 30 out of range \[0..29\] at line 15' $(BUILDDIR)/fatal_brunlen.err; \
	grep -q 'paslang: index 1500 out of range \[0..1499\] at line 17' $(BUILDDIR)/fatal_brunloc.err; \
	: P296: an index past its array in a routine with no frame, nothing pushed or a register pushed, reports it; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 11' $(BUILDDIR)/fatal_bflatidx.err; \
	grep -q 'paslang: index -1 out of range \[0..9\] at line 14' $(BUILDDIR)/fatal_bflatpush.err; \
	grep -q 'paslang: stack overflow at line 12' $(BUILDDIR)/fatal_deep.err; \
	grep -q 'paslang: out of memory: [0-9][0-9]* MiB mapped' $(BUILDDIR)/fatal_oom.err; \
	grep -q 'paslang: out of memory: [0-9][0-9]* MiB mapped' $(BUILDDIR)/fatal_oomlimit.err; \
	grep -q 'paslang: send on closed channel at line 11' $(BUILDDIR)/fatal_closed.err; \
	for t in mainraise raiseobj; do \
	  timeout 60 $(BUILDDIR)/fatal_$$t worker > $(BUILDDIR)/fatal_$$t.worker.got 2> $(BUILDDIR)/fatal_$$t.worker.err; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t.worker.got; \
	done; \
	grep -q '^paslang: uncaught raise in the main routine, raised at line 23$$' $(BUILDDIR)/fatal_mainraise.err; \
	: P580: a pas routine that a raise ends says so on one line, and the program goes on; \
	grep -q '^paslang: uncaught raise in a routine, which ends alone, raised at line 12$$' $(BUILDDIR)/fatal_mainraise.worker.err; \
	grep -q '^paslang: uncaught raise in a routine, which ends alone: EOops, raised at line 18$$' $(BUILDDIR)/fatal_raiseobj.worker.err; \
	grep -q '^paslang: uncaught raise in the main routine: EOops, raised at line 29$$' $(BUILDDIR)/fatal_raiseobj.err; \
	grep -q 'paslang: set element 300 out of range \[0..255\] at line 16' $(BUILDDIR)/fatal_setelem.err; \
	grep -q 'paslang: set element 1 out of range \[2..7\] at line 16' $(BUILDDIR)/fatal_setincl.err; \
	grep -q 'paslang: integer divide by zero at line 13' $(BUILDDIR)/fatal_divloop.err; \
	grep -q 'paslang: index 10 out of range \[0..4\] at line 11' $(BUILDDIR)/fatal_bstatic.err; \
	grep -q 'paslang: index 9 out of range \[0..4\] at line 17' $(BUILDDIR)/fatal_exprarg.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 13' $(BUILDDIR)/fatal_bslice.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 14' $(BUILDDIR)/fatal_bsame.err; \
	grep -q 'paslang: index 5 out of range \[0..4\] at line 15' $(BUILDDIR)/fatal_bslicereg.err; \
	grep -q 'paslang: index 2500 out of range \[0..2499\] at line 15' $(BUILDDIR)/fatal_bversion.err; \
	grep -q 'paslang: index 9 out of range \[0..4\] at line 12' $(BUILDDIR)/fatal_bslicehi.err; \
	grep -q 'paslang: index -2 out of range \[0..9223372036854775807\] at line 12' $(BUILDDIR)/fatal_bviewneg.err; \
	for t in rrtrunc rrround rrfloor rrceil qtrunc; do \
	  grep -q 'paslang: real out of integer range at line 11' $(BUILDDIR)/fatal_$$t.err; \
	done; \
	grep -q 'paslang: sqrt domain at line 10' $(BUILDDIR)/fatal_qsqrt.err; \
	grep -q 'paslang: index 0 out of range \[1..3\] at line 12' $(BUILDDIR)/fatal_bstring.err; \
	grep -q 'paslang: index -5 out of range \[-3..3\] at line 12' $(BUILDDIR)/fatal_bneg.err; \
	grep -q 'paslang: bit 8 out of range \[0..7\] at line 12' $(BUILDDIR)/fatal_bitchk.err; \
	grep -q 'paslang: bit -1 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_bitneg.err; \
	grep -q 'paslang: bit 32 out of range \[0..31\] at line 14' $(BUILDDIR)/fatal_bitpool.err; \
	grep -q 'paslang: bit 25 out of range \[0..24\] at line 13' $(BUILDDIR)/fatal_bitfield.err; \
	grep -q 'paslang: bit 16 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_bitstr.err; \
	grep -q 'paslang: bit 0 out of range \[0..-1\] at line 12' $(BUILDDIR)/fatal_bitempty.err; \
	grep -q 'paslang: bit 64 out of range \[0..63\] at line 12' $(BUILDDIR)/fatal_bitrec.err; \
	grep -q 'paslang: bit 70 out of range \[0..63\] at line 15' $(BUILDDIR)/fatal_bitcall.err; \
	grep -q 'paslang: bit 33 out of range \[0..31\] at line 13' $(BUILDDIR)/fatal_bitslice.err; \
	grep -q 'paslang: bit 31 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_viewstr.err; \
	grep -q 'paslang: logic on 3 and 4 bytes at line 11' $(BUILDDIR)/fatal_blkstr.err; \
	grep -q 'paslang: a funnel of 3 and 4 bytes at line 11' $(BUILDDIR)/fatal_funnelstr.err; \
	grep -q 'paslang: a funnel of 4 and 6 bytes at line 12' $(BUILDDIR)/fatal_funnelslice.err; \
	grep -q 'paslang: 128-bit division overflow at line 10' $(BUILDDIR)/fatal_divover.err; \
	grep -q 'paslang: integer divide by zero at line 10' $(BUILDDIR)/fatal_divzero128.err; \
	grep -q 'paslang: index 0 out of range \[0..-1\] at line 11' $(BUILDDIR)/fatal_bempty.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 15' $(BUILDDIR)/fatal_bloop.err; \
	grep -q 'paslang: index 7 out of range \[1..3\] at line 6' $(BUILDDIR)/fatal_bref.err; \
	grep -q 'paslang: index 5 out of range \[0..1\] at line 13' $(BUILDDIR)/fatal_bnested.err; \
	grep -q 'paslang: index 7 out of range \[0..4\] at line 10' $(BUILDDIR)/fatal_bconst.err; \
	grep -q 'paslang: concurrent json builder use' $(BUILDDIR)/fatal_jsonbusy.err; \
	grep -q 'paslang: concurrent json reader use' $(BUILDDIR)/fatal_jsonrbusy.err; \
	grep -q 'paslang: concurrent json writer use' $(BUILDDIR)/fatal_jsonwbusy.err; \
	grep -q 'paslang: index 4 out of range \[1..3\] at line 16' $(BUILDDIR)/fatal_bstrcall.err; \
	grep -q '^paslang: string view length -2 out of range at line 15$$' $(BUILDDIR)/fatal_svneg.err; \
	grep -q '^paslang: string view of nil with length 3 at line 12$$' $(BUILDDIR)/fatal_svnil.err; \
	grep -q '^paslang: string view over bytes not marked shared at line 14$$' $(BUILDDIR)/fatal_svmark.err; \
	grep -q '^paslang: string view length 16 out of range at line 12$$' $(BUILDDIR)/fatal_svwrap.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 13$$' $(BUILDDIR)/fatal_faultbare.err; \
	grep -q '^finally ran$$' $(BUILDDIR)/fatal_faultfin.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 17$$' $(BUILDDIR)/fatal_faultfin.err; \
	grep -q '^finally ran$$' $(BUILDDIR)/fatal_faultpas.err; \
	grep -q '^paslang: integer divide by zero at line 21$$' $(BUILDDIR)/fatal_faultpas.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 23$$' $(BUILDDIR)/fatal_faultasm.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 21$$' $(BUILDDIR)/fatal_faultspin.err; \
	grep -q '^paslang: index 8 out of range \[0..4\] at line 21$$' $(BUILDDIR)/fatal_bconstleft.err; \
	grep -q '^paslang: nil pointer dereference at line 19$$' $(BUILDDIR)/fatal_nilbare.err; \
	grep -q '^paslang: nil pointer dereference at line 23$$' $(BUILDDIR)/fatal_nilasm.err; \
	grep -q '^paslang: nil pointer dereference at line 25$$' $(BUILDDIR)/fatal_nilspin.err; \
	grep -q '^paslang: nil pointer dereference at line 20$$' $(BUILDDIR)/fatal_nilcall.err; \
	grep -q '^paslang: nil pointer dereference at line 28$$' $(BUILDDIR)/fatal_nilasmtop.err; \
	grep -q '^paslang: nil pointer dereference$$' $(BUILDDIR)/fatal_niljump.err; \
	grep -q '^paslang: unlock of an unlocked mutex at line 18$$' $(BUILDDIR)/fatal_libstay.err; \
	: P583: the failures of a channel with no SysUtils, each with the line of its statement; \
	grep -q '^paslang: send on closed channel at line 14$$' $(BUILDDIR)/fatal_chselect.err; \
	grep -q '^paslang: send on closed channel at line 19$$' $(BUILDDIR)/fatal_chwaited.err; \
	grep -q '^paslang: close of closed channel at line 11$$' $(BUILDDIR)/fatal_chtwice.err; \
	grep -q '^paslang: close of nil channel at line 10$$' $(BUILDDIR)/fatal_chnil.err; \
	grep -q '^paslang: channel capacity -3 out of range at line 12$$' $(BUILDDIR)/fatal_chcap.err; \
	grep -q '^paslang: send on closed channel at line 13$$' $(BUILDDIR)/fatal_chbare.err; \
	grep -q '^paslang: store open /nonexistent-paslang-dir/\(0123456789\)\{21\} at line 24$$' $(BUILDDIR)/fatal_libcut.err; \
	echo ok fatal; \
	: P382 a broken standard output or error ends the program by SIGPIPE, 141, as in Go; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/brokenpipe_die testdata/brokenpipe.paslang; \
	(set +e; $(BUILDDIR)/brokenpipe_die out; echo $$? > $(BUILDDIR)/brokenpipe_out.rc) | head -c 1 > /dev/null; \
	(set +e; $(BUILDDIR)/brokenpipe_die err; echo $$? > $(BUILDDIR)/brokenpipe_err.rc) 2>&1 > /dev/null | head -c 1 > /dev/null; \
	test "`cat $(BUILDDIR)/brokenpipe_out.rc` `cat $(BUILDDIR)/brokenpipe_err.rc`" = "141 141"; \
	echo ok brokenpipe; \
	: P208 a reader parked while 32 routines parse, on one processor, and under the collector stress there; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/jsonpark1 testdata/jsonpark.paslang; \
	taskset -c 0 timeout 120 $(BUILDDIR)/jsonpark1 > $(BUILDDIR)/jsonpark1.got; \
	diff -u testdata/jsonpark.out $(BUILDDIR)/jsonpark1.got; \
	PASLANG_GCSTRESS=5 PASLANG_GCPOISON=1 taskset -c 0 timeout 120 $(BUILDDIR)/jsonpark1 > $(BUILDDIR)/jsonpark1.got; \
	diff -u testdata/jsonpark.out $(BUILDDIR)/jsonpark1.got; \
	echo ok jsonpark; \
	echo "==== deadlock ===="; \
	for t in dlrecv dlsend dlcycle dlmutex dlmain dlselect dlnil dlnilsel dlbg; do \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/fatal_$$t testdata/fatal/$$t.paslang; \
	  set +e; timeout 60 $(BUILDDIR)/fatal_$$t > $(BUILDDIR)/fatal_$$t.got 2> $(BUILDDIR)/fatal_$$t.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t.got; \
	  grep -q '^paslang: all routines are asleep: deadlock$$' $(BUILDDIR)/fatal_$$t.err; \
	done; \
	echo ok deadlock; \
	echo "==== idlecpu ===="; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/idle testdata/idle.paslang; \
	$(BUILDDIR)/idle > $(BUILDDIR)/idle.got & pid=$$!; sleep 1; \
	ticks=$$(awk '{print $$14}' /proc/$$pid/stat); wait $$pid; \
	diff -u testdata/idle.out $(BUILDDIR)/idle.got; \
	test "$$ticks" -lt 20; \
	echo "ok idlecpu ($$ticks user ticks after one second)"; \
	echo "==== examples ===="; \
	for t in hello values control routines varargs records scopedtypes classes registry helpers convert report money signatures systemerrors boundedfiles filemetadata directories paths environments processes temporaryresources systempaths textbuilding textencoding textbuffers valuehelpers identifiers generics errors excobjects bank concurrent blockedio fanin maps sync wordcount strings maths narrow pointers single quad bits rotations carry bigrot bitfields wide atomics views vectors machine assembly hashes blockcheck closures slices properties cleanup pipeline kvstore sorting timeout digest bitmap trees dates jsonread jsonwrite jsonlang jsonbind jsonunbind jsonstream; do \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/ex_$$t examples/$$t.paslang; \
	  $(BUILDDIR)/ex_$$t > $(BUILDDIR)/ex_$$t.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t.got; \
	done; \
	for t in clock shared tickets; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ex_$$t examples/$$t.paslang; \
	  $(BUILDDIR)/ex_$$t > $(BUILDDIR)/ex_$$t.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t.got; \
	done; \
	for t in cond once readwrite who workers squares answers reads; do \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/ex_$$t examples/pasroutines/$$t.paslang; \
	  $(BUILDDIR)/ex_$$t > $(BUILDDIR)/ex_$$t.got; \
	  diff -u examples/pasroutines/$$t.out $(BUILDDIR)/ex_$$t.got; \
	done; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/ex_lines examples/pasroutines/lines.paslang; \
	$(BUILDDIR)/ex_lines | sort > $(BUILDDIR)/ex_lines.got; \
	diff -u examples/pasroutines/lines.out $(BUILDDIR)/ex_lines.got; \
	$(OUTDIR)/paslangc -o $(BUILDDIR)/geometry examples/units/geometry.paslang; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ex_usegeom examples/units/usegeom.paslang; \
	$(BUILDDIR)/ex_usegeom > $(BUILDDIR)/ex_usegeom.got; \
	diff -u examples/units/usegeom.out $(BUILDDIR)/ex_usegeom.got; \
	for t in sqlbasic sqltypes sqltxn sqlfile sqlwal sqlfunc sqlconc; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ex_$$t examples/$$t.paslang; \
	  $(BUILDDIR)/ex_$$t > $(BUILDDIR)/ex_$$t.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t.got; \
	done; \
	python3 scripts/check_examples.py; \
	: every limit and default the help and the manual both state is the same in both, P646; \
	python3 -I scripts/check_helpdoc.py $(OUTDIR)/paslangc docs/MANUAL.md; \
	: a value of sqlite reads as the C interface converts it, which the sqlite3 program gives with CAST, P622; \
	if command -v sqlite3 > /dev/null 2>&1; then \
	  $(OUTDIR)/paslangc -o $(BUILDDIR)/sqlcols testdata/sqlcols.paslang; \
	  $(BUILDDIR)/sqlcols > $(BUILDDIR)/sqlcols.got; \
	  python3 -I scripts/check_sqlcasts.py $(BUILDDIR)/sqlcols.got; \
	fi; \
	for t in httpd dnsd termd ftpd ntpd wsd chat proxy jsonrpc apisrv; do \
	  $(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ex_$$t examples/$$t.paslang; \
	  timeout 120 $(BUILDDIR)/ex_$$t -selftest 2000 > $(BUILDDIR)/ex_$$t.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t.got; \
	  echo ok servers-$$t; \
	done; \
	: a service of two servers, the admin one a background routine, ends on SIGTERM, P639; \
	$(OUTDIR)/paslangc -Fu $(BUILDDIR) -o $(BUILDDIR)/ex_twoservers examples/twoservers.paslang; \
	python3 -I scripts/check_twoservers.py examples/twoservers.out $(BUILDDIR)/ex_twoservers; \
	python3 -I scripts/check_termd.py $(BUILDDIR)/ex_termd; \
	python3 -I scripts/check_maporder.py $$(ls $(BUILDDIR)/ex_* | grep -v '[.][a-z]*$$'); \
	python3 -I scripts/check_paslines.py $$(ls $(BUILDDIR)/ex_* | grep -v '[.][a-z]*$$'); \
	echo ok examples; \
	echo "==== intel64 ===="; \
	$(OUTDIR)/paslangc -target intel64 -o $(BUILDDIR)/hello-i64 testdata/hello.paslang; \
	file $(BUILDDIR)/hello-i64 | grep -q 'x86-64'; \
	$(BUILDDIR)/hello-i64 > $(BUILDDIR)/hello-i64.got; \
	diff -u testdata/hello.out $(BUILDDIR)/hello-i64.got; \
	echo ok intel64; \
	echo "==== compiler help ===="; \
	python3 -I scripts/check_cli_help.py "$(OUTDIR)/paslangc" "$(BUILDDIR)"; \
	python3 -I scripts/check_pasdbg_cli.py "$(OUTDIR)/paslangc" "$(OUTDIR)/pasdbg" "$(BUILDDIR)"; \
	echo ok compiler-help; \
	echo "==== stage ===="; \
	: the installed paslangc builds the sources when it is BOOT_MIN or later, as for bin/paslangc, else the one in bin/ does; \
	host="$(bindir)/paslangc"; v=""; \
	if [ -x "$$host" ]; then v=$$("$$host" -v 2>/dev/null | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | head -1); fi; \
	if [ -z "$$v" ] || ! printf '%s\n%s\n' "$(BOOT_MIN)" "$$v" | sort -V -C; then host="$(OUTDIR)/paslangc"; fi; \
	$(MAKE) stage HOST="$$host" STAGE="$(BUILDDIR)/paslangc-stage"; \
	echo "==== self ===="; \
	$(MAKE) self; \
	$(MAKE) check-arm64
	@set -e; \
	for zip_cpu in base native; do for zip_inl in 0 40; do \
	  zip_bin=$(BUILDDIR)/zippassword-$$zip_cpu-$$zip_inl; \
	  $(OUTDIR)/paslangc -cpu $$zip_cpu -inline $$zip_inl -Fu $(BUILDDIR) -o $$zip_bin testdata/zippassword.paslang; \
	  timeout 240 $$zip_bin > $$zip_bin.got; \
	  diff -u testdata/zippassword.out $$zip_bin.got; \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 600 $$zip_bin > $$zip_bin.vgot; \
	  diff -u testdata/zippassword.out $$zip_bin.vgot; \
	done; done; \
	echo ok zippassword
	@python3 -I scripts/check_environment_work.py --compiler $(OUTDIR)/paslangc --library $(BUILDDIR) --target amd64
	@python3 -I scripts/check_sdk_state.py verify --manifest $(BUILDDIR)/sdk-state-check.json --profile amd64 $(BUILDDIR) $(LVL_X64) --profile arm64 $(A64DIR) $(LVL_A64) --debugger amd64 $(OUTDIR)/pasdbg $(SHA_SDK_ARGS) -- $(CORE_UNITS) $(LIB_UNITS)

# The arm64 tests run under QEMU's user mode built here, from the signed
# 11.1.1 release in docs/ref/qemu (fetched once, checked by its SHA-256)
# with the patches of scripts/qemu: QEMU 11.1.1 deadlocks a program that
# forks while another of its threads makes a system call (P226), fails
# MADV_GUARD_INSTALL, starts a thread with every host signal blocked
# (P302), changes gdb's breakpoints while the other threads walk them
# (P349), and lets threads run, start and end while one of them is
# stopped under gdb, which lost a breakpoint and killed the emulator
# (P582). The tests alone need it.
QEMU_A64 := $(BUILDDIR)/qemu-aarch64

$(BUILDDIR)/qemu-aarch64: scripts/build_qemu.py $(wildcard scripts/qemu/*.patch) | $(BUILDDIR)
	python3 scripts/build_qemu.py $(BUILDDIR) $(or $(wildcard docs/ref/qemu/qemu-11.1.1.tar.xz),$(BUILDDIR)/qemu-11.1.1.tar.xz)

# P231: compare full pages, scalar tails and checked pointer walks on each CPU.
.PHONY: check-pointer-walks
check-pointer-walks: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  case "$$profile" in amd64/base) op=punpckhdq;; amd64/native) op='punpckhdq|v?pmovzxdq';; arm64/*) op=uadalp;; esac; \
	  for mode in plain checked; do \
	    p=$(BUILDDIR)/ptrchunk-$$target-$$cpu-$$mode; flags=; \
	    if [ "$$mode" = checked ]; then flags=-checkptr; fi; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$p testdata/ptrchunk.paslang; \
	    PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 PASLANG_MAXPROCS=2 timeout 180 $$runner $$p > $$p.got; \
	    diff -u testdata/ptrchunk.out $$p.got; \
	    sed -n '/^p_f[.]0_5_words:/,/cfi_endproc/p' $$p.s > $$p.words; \
	    test -s $$p.words; \
	    if grep -Eqw "$$op" $$p.words; then actual=plain; else actual=checked; fi; \
	    test "$$mode" = "$$actual" || { echo "$$profile: expected $$mode pointer reduction in $$p.words"; exit 1; }; \
	    sed -n '/^p_f[.]0_4_walk:/,/cfi_endproc/p' $$p.s > $$p.walk; \
	    test -s $$p.walk; \
	    if grep -Eq '^[[:space:]]+(call|bl) rt_memcpy$$' $$p.walk; then actual=plain; else actual=checked; fi; \
	    test "$$mode" = "$$actual" || { echo "$$profile: expected $$mode byte stores in $$p.walk"; exit 1; }; \
	    echo "ok ptrchunk $$profile $$mode"; \
	  done; \
	done

# P702: multiple spawners allocate both ordinary and background routine IDs.
.PHONY: check-routine-ids
check-routine-ids: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; \
	  p=$(BUILDDIR)/routineids-$$target-$$cpu; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/routineids.paslang; \
	  PASLANG_MAXPROCS=8 timeout 60 $$runner $$p > $$p.got; \
	  diff -u testdata/routineids.out $$p.got; \
	  echo "ok routineids $$profile"; \
	  p=$(BUILDDIR)/spawnburst-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/spawnburst.paslang; \
	  PASLANG_MAXPROCS=1 timeout 60 $$runner $$p > $$p.got; \
	  diff -u testdata/spawnburst.out $$p.got; \
	  echo "ok spawnburst $$profile"; \
	done

# P751: a statement that folds to nothing, in every place a statement
# stands, with each flag that changes the way of a loop.
.PHONY: check-foldaway
check-foldaway: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  for mode in plain inline0 debug checkptr; do \
	    case $$mode in plain) flags=;; inline0) flags='-inline 0';; debug) flags=-debug;; checkptr) flags=-checkptr;; esac; \
	    p=$(BUILDDIR)/foldaway-$$target-$$cpu-$$mode; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$p testdata/foldaway.paslang; \
	    timeout 60 $$runner $$p > $$p.got; \
	    diff -u testdata/foldaway.out $$p.got; \
	  done; \
	  echo "ok foldaway $$profile"; \
	done

# P754: the variable of a for. What the statement refuses, each with its
# words, for both machines; and every kind of counter, of end and of set
# variable it takes, with each flag that changes the way of a loop.
# A -debug compile implicitly uses pasdebug from LIB_UNITS on both targets.
.PHONY: check-forvar
check-forvar: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	for f in \
	  'ctr_double:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a Real; count with an integer and work x out of it at 10:7' \
	  'ctr_single:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a Single; count with an integer and work x out of it at 10:7' \
	  'ctr_quad:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a Quad; count with an integer and work x out of it at 10:7' \
	  'ctr_currency:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a Currency; count with an integer and work x out of it at 10:7' \
	  'ctr_pbyte:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a pointer at 13:7' \
	  'ctr_pint:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: p is a pointer at 13:7' \
	  'ctr_pointer:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a Pointer at 10:7' \
	  'ctr_string:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a string at 10:7' \
	  'ctr_record:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a record at 10:7' \
	  'ctr_array:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is an array[0..1] of Integer at 10:7' \
	  'ctr_slice:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is an array of Integer at 10:7' \
	  'ctr_set:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a set of Byte at 10:7' \
	  'ctr_class:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a TObject at 10:7' \
	  'ctr_routine:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a routine at 10:7' \
	  'ctr_chan:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a channel at 10:7' \
	  'ctr_map:the counter of a for is an integer, a Char, a Boolean, an enumeration or a subrange: x is a map[string] of Integer at 10:7' \
	  'end_strlit:string does not go into Integer; x as T sees its bytes at 10:12' \
	  'end_strvar:string does not go into Integer; x as T sees its bytes at 12:12' \
	  'end_strlimit:string does not go into Integer; x as T sees its bytes at 12:17' \
	  'end_set:a set does not go into Integer at 10:12' \
	  'end_setlimit:a set does not go into Integer at 10:17' \
	  'end_record:a record does not go into Integer; x as T sees its bytes at 11:12' \
	  'end_char2:string does not go into Char; x as T sees its bytes at 10:12' \
	  'end_boolint:Integer does not go into Boolean: Boolean(x) is x <> 0 at 10:12' \
	  'end_runechar:string does not go into Integer; x as T sees its bytes at 10:12' \
	  'end_currency:a Currency does not go into Integer: Trunc or Round says how at 12:17' \
	  'end_real:a real does not go into Integer: Trunc or Round says how at 10:17' \
	  'end_class:TObject does not go into Integer at 12:12' \
	  'end_wide:Integer needs a conversion to Byte at 12:17' \
	  'end_big:constant 300 does not fit Byte at 10:17' \
	  'in_short:for x in set of Byte: x is an Int8, which does not hold its elements 0..255 at 12:12' \
	  'in_shortlist:constant 200 does not fit Int8 at 10:16' \
	  'in_shortrange:constant 130 does not fit Int8 at 10:24' \
	  'in_shortvar:Integer needs a conversion to Int8 at 12:16' \
	  'in_double:for x in set of Byte: x is a Real, not an element of it at 12:12' \
	  'in_record:for x in set of Byte: x is a TR, not an element of it at 14:12' \
	  'in_string:for x in set of Byte: x is a string, not an element of it at 12:12' \
	  'in_pointer:for x in set of Byte: x is a pointer, not an element of it at 12:12' \
	  'in_listdouble:for x in set of 0..255: x is a Real, not an element of it at 10:12' \
	  'in_integerchar:for x in set of Char: x is an Integer, not an element of it at 12:12' \
	  'const_param:k is a const parameter: the routine may not change it or pass it as var; copy it into a variable first at 10:12' \
	  'const_nested:k is a const parameter: a routine nested in this one changes it at 20:4' \
	  'const_down:k is a const parameter: the routine may not change it or pass it as var; copy it into a variable first at 7:12' \
	  'const_limit:k is a const parameter: the routine may not change it or pass it as var; copy it into a variable first at 7:12'; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  for target in amd64 arm64; do \
	    units=$(BUILDDIR); if [ "$$target" = arm64 ]; then units=$(A64DIR); fi; \
	    if $(OUTDIR)/paslangc -target $$target -Fu $$units -o $(BUILDDIR)/forbad_$$n testdata/forbad/$$n.paslang >$(BUILDDIR)/forbad_$$n.err 2>&1; then \
	      echo "forbad $$n should fail for $$target"; exit 1; \
	    fi; \
	    grep -qF -e "paslangc: $$w in testdata/forbad/$$n.paslang" $(BUILDDIR)/forbad_$$n.err || { cat $(BUILDDIR)/forbad_$$n.err; exit 1; }; \
	  done; \
	done; \
	echo "ok forbad"; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  for mode in plain inline0 debug checkptr; do \
	    case $$mode in plain) flags=;; inline0) flags='-inline 0';; debug) flags=-debug;; checkptr) flags=-checkptr;; esac; \
	    p=$(BUILDDIR)/forvar-$$target-$$cpu-$$mode; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$p testdata/forvar.paslang; \
	    timeout 60 $$runner $$p > $$p.got; \
	    diff -u testdata/forvar.out $$p.got; \
	  done; \
	  echo "ok forvar $$profile"; \
	done

# P753: a for whose body is nothing is no loop. What such a for leaves
# in every kind of counter and with every kind of end, on four
# processors of the two machines with each flag that changes the way of
# a loop; the assembly of a routine of such loops alone has no branch
# back, where that of a loop with a body has one; and the loop that
# scripts/bench/emptyfor measures against Go and Rust is gone.
.PHONY: check-forgone
check-forgone: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; arm=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; arm=--arm; \
	  fi; \
	  for mode in plain inline0 debug checkptr; do \
	    case $$mode in plain) flags=;; inline0) flags='-inline 0';; debug) flags=-debug;; checkptr) flags=-checkptr;; esac; \
	    p=$(BUILDDIR)/forgone-$$target-$$cpu-$$mode; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$p testdata/forgone.paslang; \
	    timeout 60 $$runner $$p > $$p.got; \
	    diff -u testdata/forgone.out $$p.got; \
	    python3 -I scripts/check_forgone.py $$p.s $$arm none=gone some=stays > $$p.asm; \
	  done; \
	  p=$(BUILDDIR)/emptyfor-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p scripts/bench/emptyfor/empty.paslang; \
	  python3 -I scripts/check_forgone.py $$p.s $$arm none=main > $$p.asm; \
	  timeout 60 $$runner $$p > $$p.got; \
	  grep -q '^counter 2000000000 ns [0-9]*$$' $$p.got; \
	  echo "ok forgone $$profile"; \
	done

.PHONY: check-reductions
check-reductions: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_reductions.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64) $(BUILDDIR)/reduction-tests

.PHONY: check-stringwalk
check-stringwalk: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_stringwalk.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64) $(BUILDDIR)/stringwalk-tests

.PHONY: check-plainfor
check-plainfor: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -I scripts/check_plainfor.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64) $(BUILDDIR)/plainfor-tests

# P755: the variable a for, a for x in, a ReadLn or the recv of a select
# names. What the four refuse, each with its words, for both machines: a
# field, a member of a with's record or of Self, a part of a variable
# and what is no variable. Then a unit whose variables, of the interface
# and of the implementation, are named by each of them, in a routine, in
# the initialization and from the program, on four processors of the two
# machines with each flag that changes the way of a loop; and the
# programs that found the compiler ending with "unknown identifier".
.PHONY: check-unitvar
check-unitvar: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	while IFS= read -r f; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  for target in amd64 arm64; do \
	    units=$(BUILDDIR); if [ "$$target" = arm64 ]; then units=$(A64DIR); fi; \
	    if $(OUTDIR)/paslangc -target $$target -Fu $$units -o $(BUILDDIR)/unitvarbad_$$n testdata/unitvar/bad/$$n.paslang >$(BUILDDIR)/unitvarbad_$$n.err 2>&1; then \
	      echo "unitvar bad $$n should fail for $$target"; exit 1; \
	    fi; \
	    grep -qF -e "paslangc: $$w in testdata/unitvar/bad/$$n.paslang" $(BUILDDIR)/unitvarbad_$$n.err || { cat $(BUILDDIR)/unitvarbad_$$n.err; exit 1; }; \
	  done; \
	done < testdata/unitvar/bad/words; \
	test $$(grep -c . testdata/unitvar/bad/words) -eq $$(ls testdata/unitvar/bad/*.paslang | wc -l); \
	echo "ok unitvar bad"; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  for mode in plain inline0 debug checkptr; do \
	    case $$mode in plain) flags=;; inline0) flags='-inline 0';; debug) flags=-debug;; checkptr) flags=-checkptr;; esac; \
	    d=$(BUILDDIR)/unitvar-$$target-$$cpu-$$mode; mkdir -p $$d; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -c -o $$d/uvaru testdata/unitvar/uvaru.paslang; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -Fu $$d -o $$d/uvar testdata/unitvar/uvar.paslang; \
	    timeout 60 $$runner $$d/uvar < testdata/unitvar/uvar.in > $$d/uvar.got; \
	    diff -u testdata/unitvar/uvar.out $$d/uvar.got; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$d/places testdata/ioplace/places.paslang; \
	    timeout 60 $$runner $$d/places < testdata/ioplace/input > $$d/places.got; \
	    diff -u testdata/ioplace/places.out $$d/places.got; \
	  done; \
	  d=$(BUILDDIR)/unitvar-$$target-$$cpu-evidence; mkdir -p $$d; : > $$d/got; \
	  for u in u1 u2 u3 u4 u5 u6; do \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -c -o $$d/$$u testdata/unitvar/$$u.paslang; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -Fu $$d -o $$d/m$$u testdata/unitvar/m$$u.paslang; \
	    timeout 60 $$runner $$d/m$$u < testdata/unitvar/evidence.in >> $$d/got; \
	  done; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -Fu $$d -o $$d/mp testdata/unitvar/mp.paslang; \
	  timeout 60 $$runner $$d/mp < testdata/unitvar/evidence.in >> $$d/got; \
	  diff -u testdata/unitvar/evidence.out $$d/got; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$d/selectplace scripts/bench/readplace/select/selectplace.paslang; \
	  timeout 60 $$runner $$d/selectplace > $$d/selectplace.out; \
	  grep -qx '500000 517800264' $$d/selectplace.out; \
	  if grep -Eq '^[[:space:]]+(call|bl)[[:space:]]+p_f\.0_4_slot$$' $$d/selectplace.s; then echo "selectplace: index call remained"; exit 1; fi; \
	  sed -nE '/^  (call|bl) rt_select$$/,/^[[:space:]]*\.loc /p' $$d/selectplace.s > $$d/after-select.s; \
	  test -s $$d/after-select.s; \
	  if grep -Eq 'testq %rax, %rax|cbnz x0,' $$d/after-select.s; then echo "selectplace: redundant winner dispatch"; exit 1; fi; \
	  echo "ok unitvar $$profile"; \
	done

.PHONY: check-exclusivecopy
check-exclusivecopy: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@python3 -I scripts/check_exclusivecopy.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)
	@python3 -I scripts/check_publishedcopy.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64) $(BUILDDIR)/publishedcopy

.PHONY: check-futures check-futures-amd64 check-futures-arm64
check-futures: check-futures-amd64 check-futures-arm64
check-futures-amd64: $(OUTDIR)/paslangc libs
	@python3 -IB scripts/check_futures.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
check-futures-arm64: $(OUTDIR)/paslangc libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_futures.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)

.PHONY: check-alignedio check-alignedio-amd64 check-alignedio-arm64
check-alignedio: check-alignedio-amd64 check-alignedio-arm64
check-alignedio-amd64: $(OUTDIR)/paslangc libs
	@python3 -IB scripts/check_alignedio.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
check-alignedio-arm64: $(OUTDIR)/paslangc libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_alignedio.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)

.PHONY: check-includetext check-includetext-amd64 check-includetext-arm64
check-includetext: check-includetext-amd64 check-includetext-arm64
check-includetext-amd64: $(OUTDIR)/paslangc libs
	@python3 -IB scripts/check_includetext.py $(OUTDIR)/paslangc $(BUILDDIR) amd64
check-includetext-arm64: $(OUTDIR)/paslangc libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_includetext.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)

.PHONY: check-parallelfor
check-parallelfor: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_parallelfor.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-affinefill
check-affinefill: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -I scripts/check_affinefill.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64) $(BUILDDIR)/affinefill-tests

.PHONY: check-pasbind check-pasbind-amd64 check-pasbind-arm64
check-pasbind: check-pasbind-amd64 check-pasbind-arm64
check-pasbind-amd64: $(OUTDIR)/pasbind
	@python3 -IB scripts/check_pasbind.py $(OUTDIR)/pasbind $(OUTDIR)/paslangc $(BUILDDIR) amd64
check-pasbind-arm64: $(BUILDDIR)/bind-arm64/pasbind $(QEMU_A64)
	@python3 -IB scripts/check_pasbind.py $(BUILDDIR)/bind-arm64/pasbind $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)

.PHONY: check-external check-external-amd64 check-external-arm64
check-external: check-external-amd64 check-external-arm64
check-external-amd64: $(OUTDIR)/paslangc libs
	@python3 -I scripts/check_external.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64) amd64
check-external-arm64: $(OUTDIR)/paslangc libs-arm64 $(QEMU_A64)
	@python3 -I scripts/check_external.py $(OUTDIR)/paslangc $(A64DIR) $(QEMU_A64) arm64

.PHONY: check-aggregateidentity
check-aggregateidentity: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@python3 -I scripts/check_aggregateidentity.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-shiftxor
check-shiftxor: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@python3 -I scripts/check_shiftxor.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-orderedsum
check-orderedsum: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -I scripts/check_orderedsum.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-realloops
check-realloops: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@python3 -I scripts/check_realloops.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-quotientrun
check-quotientrun: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -IB scripts/check_quotientrun.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)
	@python3 -IB scripts/check_divrem.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

.PHONY: check-signedtodouble
check-signedtodouble: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@python3 -I scripts/check_signedtodouble.py $(OUTDIR)/paslangc $(BUILDDIR) $(A64DIR) $(QEMU_A64)

# P772: distinct arm effects, observable assignments, the stepped value,
# and the code of the measured receive loop on both architectures.
.PHONY: check-selectjoin
check-selectjoin: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	for target in amd64 arm64; do \
	  units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then units=$(A64DIR); runner="$(QEMU_A64) -cpu cortex-a53"; fi; \
	  d=$(BUILDDIR)/selectjoin-$$target; mkdir -p $$d; \
	  cc="$(OUTDIR)/paslangc -target $$target -cpu base -Fu $$units"; \
	  $$cc -o $$d/join testdata/selectjoin.paslang; \
	  $$cc -debug -o $$d/debug testdata/selectjoin.paslang; \
	  $$cc -o $$d/bench scripts/bench/selectrecv/selectrecv.paslang; \
	  timeout 60 $$runner $$d/join > $$d/join.got; grep -Fxq 'ok selectjoin' $$d/join.got; \
	  timeout 60 $$runner $$d/bench > $$d/bench.got; grep -Fxq 500000500000 $$d/bench.got; \
	  python3 -I scripts/check_nextjump.py $$d/join.s; \
	  python3 -I scripts/check_selectjoin.py $$target $$d/join.s $$d/bench.s $$d/debug $$runner; \
	done

# P762: the operations of a channel check their operands. What Send,
# Recv, Close and the arms of a select refuse, each with its words, for
# both machines: what is no channel, a value a send arm cannot send and
# a variable a recv arm cannot receive into. Then what the arms convert
# and store as the statements do and what was right, on four processors
# of the two machines with each flag that changes the code of a routine;
# and what the collector hears of an arm's store, with young collections
# audited, as testdata/gcboxstore runs.
.PHONY: check-chanops
check-chanops: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	while IFS= read -r f; do \
	  n=$${f%%:*}; w=$${f#*:}; \
	  for target in amd64 arm64; do \
	    units=$(BUILDDIR); if [ "$$target" = arm64 ]; then units=$(A64DIR); fi; \
	    if $(OUTDIR)/paslangc -target $$target -Fu $$units -o $(BUILDDIR)/chanopsbad_$$n testdata/chanops/bad/$$n.paslang >$(BUILDDIR)/chanopsbad_$$n.err 2>&1; then \
	      echo "chanops bad $$n should fail for $$target"; exit 1; \
	    fi; \
	    grep -qF -e "paslangc: $$w in testdata/chanops/bad/$$n.paslang" $(BUILDDIR)/chanopsbad_$$n.err || { cat $(BUILDDIR)/chanopsbad_$$n.err; exit 1; }; \
	  done; \
	done < testdata/chanops/bad/words; \
	test $$(grep -c . testdata/chanops/bad/words) -eq $$(ls testdata/chanops/bad/*.paslang | wc -l); \
	echo "ok chanops bad"; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; units=$(BUILDDIR); runner=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    units=$(A64DIR); runner="$(QEMU_A64) -cpu $$model"; \
	  fi; \
	  for mode in plain inline0 debug checkptr; do \
	    case $$mode in plain) flags=;; inline0) flags='-inline 0';; debug) flags=-debug;; checkptr) flags=-checkptr;; esac; \
	    d=$(BUILDDIR)/chanops-$$target-$$cpu-$$mode; mkdir -p $$d; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu $$flags -Fu $$units -o $$d/chanops testdata/chanops/chanops.paslang; \
	    timeout 60 $$runner $$d/chanops > $$d/chanops.got; \
	    diff -u testdata/chanops/chanops.out $$d/chanops.got; \
	  done; \
	  for inl in 0 40; do \
	    d=$(BUILDDIR)/chanopsgc-$$target-$$cpu-$$inl; mkdir -p $$d; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline $$inl -Fu $$units -o $$d/chanopsgc testdata/chanops/chanopsgc.paslang; \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$d/chanopsgc > $$d/chanopsgc.got || { head -n 5 $$d/chanopsgc.got; echo "chanopsgc $$profile inline $$inl"; exit 1; }; \
	    diff -u testdata/chanops/chanopsgc.out $$d/chanopsgc.got; \
	  done; \
	  echo "ok chanops $$profile"; \
	done

# P698: runtime policy, completed-cycle statistics and concurrent readers.
check-gc-policy: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@python3 -I scripts/check_gc_unit_abi.py $(OUTDIR)/paslangc $(BUILDDIR) $(QEMU_A64)
	@: a word is looked up, and sent away when it points to an old span, where it is read, P726
	@python3 -I scripts/check_gc_mark_inplace.py $(BUILDDIR)/pasheap.s $(A64DIR)/pasheap.s
	@: the walk of a stack keeps the descriptors it looked up and asks ahead for the frames of a recursion, P734
	@python3 -I scripts/check_gc_walk.py $(BUILDDIR)/pasheap.s $(A64DIR)/pasheap.s
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; \
	  p=$(BUILDDIR)/gcpolicy-$$target-$$cpu; \
	  runner=; units=$(BUILDDIR); \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    runner="$(QEMU_A64) -cpu $$model"; units=$(A64DIR); \
	  fi; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcpolicy.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY PASLANG_MAXPROCS=1 timeout 60 $$runner $$p; \
	  for percent in 50 off; do \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY PASLANG_MAXPROCS=4 PASLANG_GC=$$percent timeout 60 $$runner $$p $$percent; \
	  done; \
	  p=$(BUILDDIR)/gcnoquery-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/hello.paslang; \
	  nm $$p > $$p.nm; \
	  if grep -Eq '( rt_heapstat|_pasheapstat|_pausequantile)$$' $$p.nm; then echo "$$profile links unused HeapStat code"; exit 1; fi; \
	  p=$(BUILDDIR)/gcpauses-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcpauses.paslang; \
	  nm $$p | grep -q ' rt_heapstat$$' || { echo "$$profile lost HeapStat"; exit 1; }; \
	  for procs in 1 4; do \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=$$procs timeout 60 $$runner $$p; \
	  done; \
	  p=$(BUILDDIR)/gclaststop-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gclaststop.paslang; \
	  env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=4 timeout 60 $$runner $$p; \
	  p=$(BUILDDIR)/gcheapcheck-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcheapcheck.paslang; \
	  env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=4 timeout 60 $$runner $$p; \
	  env -u PASLANG_GCSTRESS PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_MAXPROCS=4 timeout 60 $$runner $$p diagnostics; \
	  : P895, small read turnover with live replies and an explicit policy control; \
	  p=$(BUILDDIR)/gcshortread-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcshortread.paslang; \
	  for procs in 1 4; do \
	    for mode in '' manual; do \
	      env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON -u PASLANG_GCAUDIT \
	        -u PASLANG_GC_BACKGROUND -u PASLANG_GC_ADAPTIVE -u PASLANG_GC_PROBE_FORCE_SWEEP_STOP \
	        PASLANG_MAXPROCS=$$procs timeout 60 $$runner $$p $$mode; \
	    done; \
	  done; \
	  : P912, an idle reader of a socket stays on its first stack; \
	  p=$(BUILDDIR)/iofirststack-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/iofirststack.paslang; \
	  case $$target in arm64) room=320;; *) room=392;; esac; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON -u PASLANG_GCAUDIT PASLANG_MAXPROCS=1 timeout 60 $$runner $$p $$room; \
	  : P896, verify every reply and the journal without a speed threshold; \
	  p=$(BUILDDIR)/mailbox-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p scripts/bench/mailbox/mailbox.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=3 timeout 180 $$runner $$p > $$p.got; \
	  awk 'NR == 1 { if ($$0 != "50063706") exit 1 } NR > 1 { if ($$0 !~ /^[0-9]+$$/ || $$1 <= 0) exit 1 } END { if (NR != 2049) exit 1 }' $$p.got; \
	  echo "ok mailbox $$profile, 268288 replies and 2048 deposits"; \
	  p=$(BUILDDIR)/mailboxservice-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p scripts/bench/mailbox/service/service.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=3 timeout 180 python3 -IB scripts/check_mailbox_service.py $$runner $$p; \
	  : P894, the allocator must be free to release an automatic young sweep; \
	  p=$(BUILDDIR)/gcyoungservice-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcyoungservice.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON -u PASLANG_GCAUDIT \
	    -u PASLANG_GC_BACKGROUND -u PASLANG_GC_ADAPTIVE -u PASLANG_GC_PROBE_FORCE_SWEEP_STOP \
	    PASLANG_MAXPROCS=4 timeout 60 $$runner $$p; \
	  env -u PASLANG_GCWORKERS -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON -u PASLANG_GCAUDIT \
	    -u PASLANG_GC_BACKGROUND -u PASLANG_GC_ADAPTIVE -u PASLANG_GC_PROBE_FORCE_SWEEP_STOP \
	    PASLANG_MAXPROCS=4 timeout 60 $$runner $$p service; \
	  p=$(BUILDDIR)/gcyoungtrigger-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcyoungtrigger.paslang; \
	  for procs in 1 4; do \
	    env -u PASLANG_GCSTRESS PASLANG_MAXPROCS=$$procs timeout 90 $$runner $$p; \
	  done; \
	  : a full collection that is due has ended at the ceiling, whoever runs it, P767; \
	  p=$(BUILDDIR)/gcmajorbound-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcmajorbound.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=4 timeout 120 $$runner $$p; \
	  : bound the retained cache through a replacement and check private buffers, P768; \
	  p=$(BUILDDIR)/gccache-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gccache.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=1 timeout 90 $$runner $$p; \
	  for mode in low high; do \
	    if PASLANG_MAXPROCS=1 timeout 15 $$runner $$p $$mode > /dev/null 2> $$p.err; then exit 1; fi; \
	    idx=-1; if [ "$$mode" = high ]; then idx=16384; fi; \
	    grep -Fq "index $$idx out of range [0..16383]" $$p.err; \
	  done; \
	  : GcCollect beside others ends after a full one that began later and leaves no request, P767; \
	  p=$(BUILDDIR)/gcforced-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcforced.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=4 timeout 120 $$runner $$p; \
	  p=$(BUILDDIR)/jsonwindow-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/jsonwindow.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON PASLANG_MAXPROCS=1 timeout 60 $$runner $$p; \
	  p=$(BUILDDIR)/gcslotmaps-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcslotmaps.paslang; \
	  for procs in 1 4; do \
	    env -u PASLANG_GCSTRESS PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_MAXPROCS=$$procs timeout 90 $$runner $$p; \
	  done; \
	  p=$(BUILDDIR)/gcoldwords-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcoldwords.paslang; \
	  for modes in "" "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1"; do \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON $$modes PASLANG_MAXPROCS=1 timeout 90 $$runner $$p; \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON $$modes PASLANG_MAXPROCS=4 timeout 90 $$runner $$p beside; \
	  done; \
	  : sixteen routines deep in recursion run while young marks end, P733; \
	  p=$(BUILDDIR)/gcdeepstacks-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcdeepstacks.paslang; \
	  for modes in "" "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1"; do \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON $$modes PASLANG_MAXPROCS=18 timeout 300 $$runner $$p; \
	  done; \
	  : rings of functions deep in recursion, their maps kept by the walks, P734; \
	  p=$(BUILDDIR)/gcframemaps-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcframemaps.paslang; \
	  for modes in "" "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1"; do \
	    env -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCPOISON $$modes PASLANG_MAXPROCS=4 timeout 300 $$runner $$p; \
	  done; \
	  p=$(BUILDDIR)/gcspanreuse-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcspanreuse.paslang; \
	  for modes in "" PASLANG_GCPOISON=1; do \
	    env $$modes PASLANG_MAXPROCS=4 timeout 60 $$runner $$p; \
	  done; \
	  p=$(BUILDDIR)/gcyoungmark-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcyoungmark.paslang; \
	  env PASLANG_MAXPROCS=4 timeout 90 $$runner $$p > $$p.got; \
	  diff -u testdata/gcyoungmark.out $$p.got; \
	  p=$(BUILDDIR)/gccardwork-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gccardwork.paslang; \
	  for workers in 1 4; do \
	    env -u PASLANG_GCSTRESS PASLANG_MAXPROCS=4 PASLANG_GCWORKERS=$$workers timeout 90 $$runner $$p; \
	  done; \
	done

# P698: a tracked store lands where it was aimed when the stack moves
# inside its barrier; an integer store through a pointer is one machine
# store, Move and FillChar of memory without pointers one copy, and a
# managed pointer the compiler sees in either is followed; the quick
# path of a tracked store calls no Pascal routine; a store into the
# routine's own frame is not tracked at all; a full collection that
# marks beside the program is given every pointer a store erases; and a
# store into a closure's box or of a record from any source is tracked.
# P718: a read of the runtime gives the kernel a buffer in the stack its
# routine has then, wherever that stack moved before the system call.
# P745: what a pas statement gives a new routine while a full collection
# marks beside the program is marked, though that mark never reads the
# routine.
# P869: a word that names the dead part of a stack that moves, under its
# stack pointer, stays as it is: a pointer in a frame its map describes
# and an integer in a frame that calls the runtime.
.PHONY: check-gc-stores
check-gc-stores: $(OUTDIR)/paslangc libs libs-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/native arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; \
	  runner=; units=$(BUILDDIR); arm=; \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    runner="$(QEMU_A64) -cpu $$model"; units=$(A64DIR); arm=--arm; \
	  fi; \
	  : P903, keep the destination barrier on both inlined paths and prove that both calls went away; \
	  p=$(BUILDDIR)/gcinlinestore-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcinlinestore.paslang; \
	  if grep -Eq '^  (bl|call) p_f[.]0_(4_pick|8_pickdata)$$' $$p.s; then echo "expected inline stores in $$p.s"; exit 1; fi; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p-0 testdata/gcinlinestore.paslang; \
	  for exe in $$p $$p-0; do \
	    for procs in 1 4; do \
	      env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=$$procs timeout 60 $$runner $$exe > $$exe.got; \
	      grep -Fxq 'inline stores ok' $$exe.got; \
	    done; \
	  done; \
	  echo "ok inline stores $$profile"; \
	  : P904, prove local storage and exercise the heap fallbacks under promotion; \
	  p=$(BUILDDIR)/gcprivateslots-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcprivateslots.paslang; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p-0 testdata/gcprivateslots.paslang; \
	  python3 -I scripts/check_privateslots.py $$p.s $$p-0.s; \
	  for exe in $$p $$p-0; do \
	    for procs in 1 4; do \
	      env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=$$procs timeout 60 $$runner $$exe > $$exe.got; \
	      grep -Fxq 'private slots ok' $$exe.got; \
	    done; \
	  done; \
	  echo "ok private slots $$profile"; \
	  p=$(BUILDDIR)/gcstackmove-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p testdata/gcstackmove.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got; \
	  diff -u testdata/gcstackmove.out $$p.got; \
	  p=$(BUILDDIR)/gcclosureslots-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcclosureslots.paslang; \
	  python3 -I scripts/check_closureslots.py $$p.s; \
	  for modes in "" PASLANG_GCPOISON=1 PASLANG_GCSTRESS=50 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_GCSTRESS=3"; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT $$modes PASLANG_MAXPROCS=4 timeout 120 $$runner $$p > $$p.got; \
	    grep -Fxq ok $$p.got; \
	  done; \
	  p=$(BUILDDIR)/gccapturedlines-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gccapturedlines.paslang; \
	  python3 -I scripts/check_capturedlines.py $$runner $$p; \
	  echo "ok private closures $$profile"; \
	  p=$(BUILDDIR)/gcstackedge-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p testdata/gcstackedge.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got; \
	  diff -u testdata/gcstackedge.out $$p.got; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCAUDIT PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_MAXPROCS=1 timeout 300 $$runner $$p > $$p.vgot; \
	  diff -u testdata/gcstackedge.out $$p.vgot; \
	  p=$(BUILDDIR)/gcgrants-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcgrants.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_GCPOISON=1 PASLANG_MAXPROCS=8 timeout 180 $$runner $$p > $$p.got; \
	  diff -u testdata/gcgrants.out $$p.got; \
	  p=$(BUILDDIR)/gcrawstore-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p testdata/gcrawstore.paslang; \
	  python3 -I scripts/check_rawstore.py $$p.s $$arm; \
	  for mode in view number; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 60 $$runner $$p $$mode > $$p.$$mode.got; \
	    diff -u testdata/gcrawstore-$$mode.out $$p.$$mode.got; \
	  done; \
	  : the Ms with nothing to run help a full mark beside the program and leave it when a routine wants them P698; \
	  p=$(BUILDDIR)/gchelp-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gchelp.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS PASLANG_MAXPROCS=4 timeout 600 $$runner $$p > $$p.got; \
	  diff -u testdata/gchelp.out $$p.got; \
	  : a store into the own frame of a routine calls no collector and the same statement keeps its call where the place may be in the heap P698; \
	  p=$(BUILDDIR)/gcframestore-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p-0 testdata/gcframestore.paslang; \
	  python3 -I scripts/check_framestore.py $$p-0.s $$arm; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcframestore.paslang; \
	  for q in $$p-0 $$p; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$q > $$q.got; \
	    diff -u testdata/gcframestore.out $$q.got; \
	  done; \
	  p=$(BUILDDIR)/gcstackindex-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcstackindex.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 60 $$runner $$p > $$p.got; \
	  diff -u testdata/gcstackindex.out $$p.got; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=1 PASLANG_GC_BACKGROUND=0 timeout 60 $$runner $$p reset > $$p.reset.got; \
	  diff -u testdata/gcstackindex.out $$p.reset.got; \
	  : P705 keep partially occupied promoted spans within the original gcbasic memory bounds under parallel churn; \
	  p=$(BUILDDIR)/gcbasic-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcbasic.paslang; \
	  env -u PASLANG_GC -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS PASLANG_GCPOISON=1 PASLANG_GCSTRESS=3 PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got; \
	  diff -u testdata/gcbasic.out $$p.got; \
	  : P705 test writes from old objects to young ones and audit the concurrent full mark in each diagnostic mode; \
	  for check in gcquietstore/300 gcsnapshot/600; do \
	    name=$${check%/*}; limit=$${check#*/}; p=$(BUILDDIR)/$$name-$$target-$$cpu; \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/$$name.paslang; \
	    extra=; if [ "$$name" = gcsnapshot ]; then extra=repark; fi; \
	    for modes in "" PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_GCSTRESS=50 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_GCSTRESS=3"; do \
	      for arg in "" $$extra; do \
	        env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS $$modes PASLANG_MAXPROCS=4 timeout $$limit $$runner $$p $$arg > $$p.got || { cat $$p.got; echo "$$name $$arg $$profile $$modes"; exit 1; }; \
	        diff -u testdata/$$name.out $$p.got; \
	      done; \
	    done; \
	  done; \
	  : a thread that ran the collection before and helps with this one does not take itself for its own P918; \
	  env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS PASLANG_GCVERIFY=1 PASLANG_MAXPROCS=4 timeout 600 $$runner $$p turns > $$p.got || { cat $$p.got; echo "gcsnapshot turns $$profile"; exit 1; }; \
	  diff -u testdata/gcsnapshot.out $$p.got; \
	  : what a routine is made with while a full collection marks beside the program is marked whichever word carries it P745; \
	  p=$(BUILDDIR)/gcnewroutine-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcnewroutine.paslang; \
	  for modes in "" PASLANG_GCPOISON=1 PASLANG_GCSTRESS=50 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_GCSTRESS=3"; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS $$modes PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got || { cat $$p.got; echo "gcnewroutine $$profile $$modes"; exit 1; }; \
	    diff -u testdata/gcnewroutine.out $$p.got; \
	  done; \
	  : the box of a routine takes its link and its parameters as an assignment does while a full collection marks beside the program P746; \
	  p=$(BUILDDIR)/gcboxparam-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcboxparam.paslang; \
	  python3 -I scripts/check_boxparam.py $$p.s $$arm; \
	  for modes in "" PASLANG_GCPOISON=1 PASLANG_GCSTRESS=50 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 PASLANG_GCSTRESS=3"; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS $$modes PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got || { cat $$p.got; echo "gcboxparam $$profile $$modes"; exit 1; }; \
	    diff -u testdata/gcboxparam.out $$p.got; \
	  done; \
	  : a pointer a string and a slice stored into a variable a closure took go through the collector P698; \
	  p=$(BUILDDIR)/gcboxstore-$$target-$$cpu; \
	  for inl in 0 40; do \
	    $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline $$inl -Fu $$units -o $$p-$$inl testdata/gcboxstore.paslang; \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$p-$$inl > $$p-$$inl.got; \
	    diff -u testdata/gcboxstore.out $$p-$$inl.got; \
	  done; \
	  : a record stored into the heap whatever gives it goes through the collector P698; \
	  p=$(BUILDDIR)/gcblockstore-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p-0 testdata/gcblockstore.paslang; \
	  python3 -I scripts/check_blockstore.py $$p-0.s $$arm; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcblockstore.paslang; \
	  for q in $$p-0 $$p; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT PASLANG_MAXPROCS=4 timeout 300 $$runner $$q > $$q.got; \
	    diff -u testdata/gcblockstore.out $$q.got; \
	  done; \
	  : four routines find the sums of the arrays they dropped beside the reads of the background collections P718; \
	  p=$(BUILDDIR)/gcstackread-$$target-$$cpu; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -Fu $$units -o $$p testdata/gcstackread.paslang; \
	  for modes in "" PASLANG_GCVERIFY=1 "PASLANG_GCVERIFY=1 PASLANG_ASYNCPREEMPTOFF=1"; do \
	    env -u PASLANG_GC -u PASLANG_GCSTRESS -u PASLANG_GCPOISON -u PASLANG_GCVERIFY -u PASLANG_GCAUDIT -u PASLANG_GCWORKERS -u PASLANG_ASYNCPREEMPTOFF $$modes PASLANG_MAXPROCS=4 timeout 300 $$runner $$p > $$p.got || { cat $$p.got; echo "gcstackread $$profile $$modes"; exit 1; }; \
	    diff -u testdata/gcstackread.out $$p.got; \
	  done; \
	  echo "ok gcstores $$profile"; \
	done
	@python3 -I scripts/check_stackread.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@: each worker counts once across consecutive stops, including after a syscall or idle release, P886
	@python3 -I scripts/check_burst_order.py
	@python3 -I scripts/check_gc_stop.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@python3 -I scripts/check_gc_new.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@: the collector waits for a place of its list of routines that a thread it does not stop took and has not written, P747
	@python3 -I scripts/check_rootnote.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@: and the count of that list changes only by an atomic add or a compare-and-swap, P747
	@python3 -I scripts/check_rootlog.py $(BUILDDIR)/pasheap.s
	@python3 -I scripts/check_rootlog.py $(A64DIR)/pasheap.s --arm
	@: every statement that writes a named variable tells the collector where the variable is in the heap, P764
	@python3 -I scripts/check_namedstore.py "$(OUTDIR)/paslangc" "$(BUILDDIR)" $(QEMU_A64)
	@python3 -I scripts/check_quietstore.py $(BUILDDIR)/pasheap.s
	@python3 -I scripts/check_quietstore.py $(A64DIR)/pasheap.s --arm
	@python3 -I scripts/check_quietstore.py $(BUILDDIR)/gcquietstore-amd64-base.s --runtime
	@python3 -I scripts/check_quietstore.py $(BUILDDIR)/gcquietstore-arm64-base.s --runtime --arm

# P699 verifies CPU feature selection and the results on both targets.
.PHONY: check-bmi1
check-bmi1: $(OUTDIR)/paslangc core core-arm64 $(QEMU_A64)
	@set -e; \
	for profile in amd64/base amd64/v3 arm64/base arm64/max; do \
	  target=$${profile%/*}; cpu=$${profile#*/}; \
	  p=$(BUILDDIR)/lowestbit-$$target-$$cpu; \
	  runner=; units=$(BUILDDIR); \
	  if [ "$$target" = arm64 ]; then \
	    model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	    runner="$(QEMU_A64) -cpu $$model"; units=$(A64DIR); \
	  fi; \
	  $(OUTDIR)/paslangc -target $$target -cpu $$cpu -inline 0 -Fu $$units -o $$p testdata/lowestbit.paslang; \
	  timeout 30 $$runner $$p > $$p.got; \
	  diff -u testdata/lowestbit.out $$p.got; \
	  test -s $$p.s; \
	  if [ "$$profile" = amd64/v3 ]; then \
	    sed -n '/^p_f[.]0_7_clear64:/,/cfi_endproc/p' $$p.s | grep -q 'blsrq %rdi, %rax'; \
	    sed -n '/^p_f[.]0_7_clear32:/,/cfi_endproc/p' $$p.s | grep -q 'blsrl %edi, '; \
	    sed -n '/^p_f[.]0_13_clearsigned32:/,/cfi_endproc/p' $$p.s | grep -q 'blsrl %edi, '; \
	    sed -n '/^p_f[.]0_7_count64:/,/cfi_endproc/p' $$p.s | grep -q 'tzcntq %rdi, %rax'; \
	    sed -n '/^p_f[.]0_7_count32:/,/cfi_endproc/p' $$p.s | grep -q 'tzcntl %edi, %eax'; \
	    sed -n '/^p_f[.]0_4_walk:/,/cfi_endproc/p' $$p.s | grep -q 'blsrq %rdi, %rdi'; \
	  elif grep -qE '^  (blsr|tzcnt)' $$p.s; then \
	    echo "$$profile unexpectedly uses BMI1"; exit 1; \
	  fi; \
	  echo "ok lowestbit $$profile"; \
	done

check-arm64: check-po check-pasbind-arm64 check-external-arm64 check-futures-arm64 check-alignedio-arm64 check-includetext-arm64 $(OUTDIR)/paslangc core-arm64 $(OUTDIR)/paslangc-arm64 $(BUILDDIR)/qemu-aarch64 libs-arm64 $(BUILDDIR)/dbg-arm64/pasdbg
	@python3 -IB scripts/manual_texi.py --verify
	@python3 -IB scripts/check_manual.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_messages.py $(OUTDIR)/paslangc-arm64 $(BUILDDIR)/dbg-arm64/pasdbg $(BUILDDIR) $(QEMU_A64)
	@python3 -IB scripts/check_build_tree.py arm64 $(QEMU_A64)
	@python3 -IB scripts/check_hashrange.py $(OUTDIR)/paslangc $(A64DIR) arm64
	@python3 -IB scripts/check_streamcopy.py $(OUTDIR)/paslangc $(A64DIR) arm64
	@python3 -IB scripts/check_noinit.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_rotbounds.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_vfma.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_static_tail.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_regexpr.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_recframe.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -IB scripts/check_service_units.py $(OUTDIR)/paslangc $(A64DIR) arm64 $(QEMU_A64)
	@python3 -I scripts/check_notices.py --units $(CORE_UNITS) $(LIB_UNITS)
	@python3 -I scripts/check_sdk_state.py capture --manifest $(BUILDDIR)/sdk-state-check-arm64.json --profile arm64 $(A64DIR) $(LVL_A64) --debugger arm64 $(BUILDDIR)/dbg-arm64/pasdbg -- $(CORE_UNITS) $(LIB_UNITS)
	@python3 -IB scripts/check_write_place.py "$(OUTDIR)/paslangc" "$(A64DIR)" arm64 $(QEMU_A64)
	@set -e; \
	for cpu in base max; do \
	  model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	  p=$(BUILDDIR)/typedidentity-$$cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -checkptr -Fu $(A64DIR) -o $$p testdata/typedidentity.paslang; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=0 timeout 45 $(QEMU_A64) -cpu $$model $$p; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=0 timeout 45 $(QEMU_A64) -cpu $$model $$p grow; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=1 timeout 45 $(QEMU_A64) -cpu $$model $$p move; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -checkptr -Fu $(A64DIR) -o $(A64DIR)/typedrefs testdata/units/typedrefs.paslang; \
	  p=$(BUILDDIR)/typedrefsuse-arm64-$$cpu; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -checkptr -Fu $(A64DIR) -o $$p testdata/units/typedrefsuse.paslang; \
	  PASLANG_MAXPROCS=1 PASLANG_GC=off PASLANG_GCVERIFY=1 timeout 45 $(QEMU_A64) -cpu $$model $$p; \
	  p=$(BUILDDIR)/tlsdeadline-$$cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -Fu $(A64DIR) -o $$p testdata/tlsdeadline.paslang; \
	  python3 -I scripts/check_tls_deadlines.py $(QEMU_A64) -cpu $$model $$p; \
	  p=$(BUILDDIR)/http2linger-$$cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -Fu $(A64DIR) -o $$p testdata/http2linger.paslang; \
	  python3 -I scripts/check_http2_linger.py $(QEMU_A64) -cpu $$model $$p; \
	  p=$(BUILDDIR)/tlsservermany-$$cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -Fu $(A64DIR) -o $$p testdata/tlsservermany.paslang; \
	  python3 -I scripts/check_tls_concurrency.py $(QEMU_A64) -cpu $$model $$p; \
	  p=$(BUILDDIR)/httphooks-$$cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -Fu $(A64DIR) -o $$p testdata/httphooks.paslang; \
	  timeout 120 python3 -I scripts/check_http_hooks.py $(QEMU_A64) -cpu $$model $$p; \
	done
	@python3 -I -B scripts/select_walkers.py --self-test
	@python3 -I -B scripts/check_select_diagnostics.py "$(OUTDIR)/paslangc-arm64" "$(BUILDDIR)" "$(QEMU_A64)" --host-arm64
	@python3 -I scripts/check_helpdoc.py "$(OUTDIR)/paslangc-arm64" docs/MANUAL.md "$(QEMU_A64)" -cpu max
	@set -e; \
	python3 -I scripts/check_cli_help.py "$(OUTDIR)/paslangc-arm64" "$(BUILDDIR)" "$(QEMU_A64)"; \
	python3 -I scripts/check_pasdbg_cli.py "$(OUTDIR)/paslangc-arm64" "$(BUILDDIR)/dbg-arm64/pasdbg" "$(BUILDDIR)" "$(QEMU_A64)"; \
	python3 -I scripts/check_import_diagnostics.py "$(OUTDIR)/paslangc-arm64" "$(BUILDDIR)" "$(QEMU_A64)" --host-arm64; \
	: flatec takes 70 s of qemu on a machine half loaded and 240 lets a loaded one finish it, P449; \
	for t in $(GOLDEN_A64); do \
	  echo "==== $$t arm64 ===="; \
	  $(OUTDIR)/paslangc -target arm64 -cpu max -o $(BUILDDIR)/$$t-arm testdata/$$t.paslang; \
	  timeout 240 $(QEMU_A64) $(BUILDDIR)/$$t-arm > $(BUILDDIR)/$$t-arm.got; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t-arm.got; \
	  echo ok $$t-arm; \
	done; \
	grep -q 'bl rt_strappendc$$' $(BUILDDIR)/strappend-arm.s || { echo "strappend-arm.s does not append a character through rt_strappendc"; exit 1; }; \
	grep -q 'bl rt_strappend$$' $(BUILDDIR)/strappend-arm.s || { echo "strappend-arm.s does not append a string through rt_strappend"; exit 1; }; \
	$(OUTDIR)/paslangc -target arm64 -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/condjump0-arm testdata/condjump.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/condjump0-arm > $(BUILDDIR)/condjump0-arm.got; \
	diff -u testdata/condjump.out $(BUILDDIR)/condjump0-arm.got; \
	awk '/^p_f[.]0_5_digit:/,/ret$$/' $(BUILDDIR)/condjump-arm.s > $(BUILDDIR)/condjump-digit-arm.s; \
	grep -qE 'sub x[0-9]+, x[0-9]+, #48' $(BUILDDIR)/condjump-digit-arm.s && grep -qE 'cmp x[0-9]+, #9$$' $(BUILDDIR)/condjump-digit-arm.s && test $$(grep -cE 'b[.](lt|gt|le|ge|hi|ls) ' $(BUILDDIR)/condjump-digit-arm.s) -eq 1 || { echo "condjump-arm.s: Digit's range is not one subtraction, one compare without sign and one branch (P292)"; exit 1; }; \
	if grep -q 'cset' $(BUILDDIR)/condjump-digit-arm.s; then echo "condjump-arm.s: Digit's condition makes a Boolean"; exit 1; fi; \
	for f in sum sumwhile sumconst bump; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/varparts-arm.s > $(BUILDDIR)/varparts-$$f-arm.s; \
	  grep -qE '\[x(19|2[0-8])(, #[0-9]+)?\]' $(BUILDDIR)/varparts-$$f-arm.s || { echo "varparts-arm.s: $$f reads no field from a kept register"; exit 1; }; \
	  if grep -qE '\[x(9|1[0-7])(, #[0-9]+)?\]' $(BUILDDIR)/varparts-$$f-arm.s; then echo "varparts-arm.s: $$f reads a field through a pool register"; exit 1; fi; \
	done; \
	echo ok varparts-arm-asm; \
	for f in spin spin2; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/whilerun-arm.s | grep -q 'csel x26' || { echo "whilerun-arm.s: $$f does not run in runs"; exit 1; }; \
	done; \
	for f in spin3 others; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/ret\$$/" $(BUILDDIR)/whilerun-arm.s | grep -qE '^  add x26, x[0-9]+, #1023$$'; then echo "whilerun-arm.s: $$f runs in runs"; exit 1; fi; \
	done; \
	echo ok whilerun-arm-asm; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/lazyzero-arm > $(BUILDDIR)/lazyzero-arm-gc.got; \
	diff -u testdata/lazyzero.out $(BUILDDIR)/lazyzero-arm-gc.got; \
	for f in botharms casearms forbody earlyexit; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/lazyzero-arm.s | grep -q 'xzr, \[x29'; then echo "lazyzero-arm.s: $$f clears a slot"; exit 1; fi; \
	done; \
	echo ok lazyzero-arm-gc; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/mapsmall-arm nomem > $(BUILDDIR)/mapsmall-arm-gc.got; \
	grep -v ' keys: ' testdata/mapsmall.out | diff -u - $(BUILDDIR)/mapsmall-arm-gc.got; \
	echo ok mapsmall-arm-gc; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/strone-arm nomem > $(BUILDDIR)/strone-arm-gc.got; \
	grep -v 'strings of one character' testdata/strone.out | diff -u - $(BUILDDIR)/strone-arm-gc.got; \
	echo ok strone-arm-gc; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/slicefront-arm nomem > $(BUILDDIR)/slicefront-arm-gc.got; \
	grep -v '20000 slices' testdata/slicefront.out | diff -u - $(BUILDDIR)/slicefront-arm-gc.got; \
	echo ok slicefront-arm-gc; \
	for f in twice thrice mix rot big three same konst tshape_area tshape_areak tshape_link; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/leafcall-arm.s | grep -q 'x28, #16\|stp x29, x30'; then echo "leafcall-arm.s: $$f has a stack check or a frame"; exit 1; fi; \
	done; \
	if awk '/^p_f[.]0_5_clamp:/,/cfi_endproc/' $(BUILDDIR)/leafcall-arm.s | grep -q 'stp x29, x30'; then echo "leafcall-arm.s: Clamp has a frame"; exit 1; fi; \
	if awk '/^p_f[.]0_5_clamp:/,/cfi_endproc/' $(BUILDDIR)/leafcall-arm.s | grep -q 'x28, #16'; then echo "leafcall-arm.s: Clamp has a stack check"; exit 1; fi; \
	awk '/^p_f[.]0_6_worker:/,/cfi_endproc/' $(BUILDDIR)/leafcall-arm.s | grep -q 'x28, #16' || { echo "leafcall-arm.s: Worker has no stack check"; exit 1; }; \
	echo ok leafcall-arm-asm; \
	for f in masked modpos shifted onebased byteidx sumfor callmasked pairat tripleat; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/bceprove-arm.s | grep -q rt_boundsfail; then echo "bceprove-arm.s: $$f checks an index it proved"; exit 1; fi; \
	done; \
	echo ok bceprove-arm-asm; \
	: a variable a register keeps is loaded, compared, stepped and masked where it lives, with the immediates arm64 takes, P290; \
	awk '/^p_f[.]0_6_digits:/,/cfi_endproc/' $(BUILDDIR)/armregs-arm.s > $(BUILDDIR)/armregs-digits-arm.s; \
	grep -qE 'ldrb w(19|2[0-8]), \[x(19|2[0-8]), x(19|2[0-8])' $(BUILDDIR)/armregs-digits-arm.s || { echo "armregs-arm.s: Digits does not load into its variable"; exit 1; }; \
	grep -qE 'sub x[0-9]+, x(19|2[0-8]), #48$$' $(BUILDDIR)/armregs-digits-arm.s || { echo "armregs-arm.s: Digits copies b before its range test (P290, P292)"; exit 1; }; \
	grep -qE 'add (x[0-9]+), \1, #1$$' $(BUILDDIR)/armregs-digits-arm.s || { echo "armregs-arm.s: Digits does not step k in place"; exit 1; }; \
	if awk '/p2align 5/{l=1} l{print} l&&/csel x26/{exit}' $(BUILDDIR)/armregs-digits-arm.s | grep -qE 'mov x[01], x(19|2[0-8])$$'; then echo "armregs-arm.s: the loop of Digits copies a kept register into x0 or x1"; exit 1; fi; \
	if awk '/p2align 5/{l=1} l{print} l&&/csel x26/{exit}' $(BUILDDIR)/armregs-digits-arm.s | grep -q 'x28, #16'; then echo "armregs-arm.s: the loop of Digits tests the guard (P293)"; exit 1; fi; \
	awk '/^p_f[.]0_4_imms:/,/cfi_endproc/' $(BUILDDIR)/armregs-arm.s | grep -qE 'sub x[0-9]+, x[0-9]+, #1, lsl #12' || { echo "armregs-arm.s: Imms does not take 4096 as an immediate"; exit 1; }; \
	awk '/^p_f[.]0_4_cmps:/,/cfi_endproc/' $(BUILDDIR)/armregs-arm.s | grep -qE 'cmn x[0-9]+, #4095' || { echo "armregs-arm.s: Cmps does not compare -4095 with cmn"; exit 1; }; \
	awk '/^p_f[.]0_5_loads:/,/cfi_endproc/' $(BUILDDIR)/armregs-arm.s | grep -qE 'and x[0-9]+, x[0-9]+, #0x0*3f' || { echo "armregs-arm.s: Loads does not mask i where it lives"; exit 1; }; \
	echo ok armregs-arm-asm; \
	if awk '/^p_f[.]0_4_near:/,/cfi_endproc/' $(BUILDDIR)/framefield-arm.s | grep -qE 'sub x(9|1[0-7]), x29'; then echo "framefield-arm.s: Near forms its record's address for its fields"; exit 1; fi; \
	echo ok framefield-arm-asm; \
	test $$(awk '/^p_f[.]0_4_bits:/,/cfi_endproc/' $(BUILDDIR)/rangetest-arm.s | grep -cE 'b[.](hi|ls) |cset x0, (hi|ls)') -eq 13 || { echo "rangetest-arm.s: Bits has not 13 ranges in one compare"; exit 1; }; \
	test $$(awk '/^p_f[.]0_6_narrow:/,/cfi_endproc/' $(BUILDDIR)/rangetest-arm.s | grep -cE 'b[.](hi|ls) ') -eq 8 || { echo "rangetest-arm.s: Narrow has not 8 ranges in one compare"; exit 1; }; \
	echo ok rangetest-arm-asm; \
	test $$(awk '/^p_f[.]0_4_spin:/,/cfi_endproc/' $(BUILDDIR)/asyncspin-arm.s | grep -c 'x28, #16') -le 1 || { echo "asyncspin-arm.s: Spin tests the guard in its loop"; exit 1; }; \
	taskset -c 0 timeout 120 $(QEMU_A64) $(BUILDDIR)/asyncspin-arm > $(BUILDDIR)/asyncspin-arm-1.got; \
	diff -u testdata/asyncspin.out $(BUILDDIR)/asyncspin-arm-1.got; \
	for w in "" "taskset -c 0"; do \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $$w timeout 600 $(QEMU_A64) $(BUILDDIR)/asyncgc-arm > $(BUILDDIR)/asyncgc-arm-gc.got; \
	  diff -u testdata/asyncgc.out $(BUILDDIR)/asyncgc-arm-gc.got; \
	done; \
	python3 -I scripts/check_pasasync.py $(BUILDDIR)/asyncgc-arm; \
	rc=0; PASLANG_ASYNCPREEMPTOFF=1 PASLANG_GCSTRESS=1 timeout 15 $(QEMU_A64) $(BUILDDIR)/asyncgc-arm > /dev/null 2>&1 || rc=$$?; \
	test $$rc -eq 124 || { echo "asyncgc-arm: PASLANG_ASYNCPREEMPTOFF=1 still stops Walker (exit $$rc)"; exit 1; }; \
	test $$(awk '/^p_f[.]0_4_spin:/,/cfi_endproc/' $(BUILDDIR)/asyncleaf-arm.s | grep -c 'x28, #16') -eq 0 || { echo "asyncleaf-arm.s: Spin checks its stack"; exit 1; }; \
	test $$(awk '/^p_f[.]0_4_spin:/,/cfi_endproc/' $(BUILDDIR)/asyncleaf-arm.s | sed -n 's/^  sub sp, sp, #//p' | head -1) -ge 192 || { echo "asyncleaf-arm.s: Spin's frame is under 192 bytes"; exit 1; }; \
	for w in "" "taskset -c 0"; do \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 $$w timeout 300 $(QEMU_A64) $(BUILDDIR)/asyncleaf-arm > $(BUILDDIR)/asyncleaf-arm-gc.got; \
	  diff -u testdata/asyncleaf.out $(BUILDDIR)/asyncleaf-arm-gc.got; \
	done; \
	echo ok async-arm-asm; \
	: P328 on arm64: a word worked out in the pool lands in the register that reads it, WriteLn operands at the offset of sp; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/argreg0-arm testdata/argreg.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/argreg0-arm > $(BUILDDIR)/argreg0-arm.got; \
	diff -u testdata/argreg.out $(BUILDDIR)/argreg0-arm.got; \
	python3 -I scripts/check_argreg.py $(BUILDDIR)/argreg0-arm.s --arm; \
	echo ok argreg-arm-asm; \
	: P332 on arm64: several arguments worked out in the pool push nothing; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/manyargs0-arm testdata/manyargs.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/manyargs0-arm > $(BUILDDIR)/manyargs0-arm.got; \
	diff -u testdata/manyargs.out $(BUILDDIR)/manyargs0-arm.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/manyargs0-arm.s --arm; \
	echo ok manyargs-arm-asm; \
	: P355 on arm64: every argument that calls nothing pushes nothing; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/heldargs0-arm testdata/heldargs.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/heldargs0-arm > $(BUILDDIR)/heldargs0-arm.got; \
	diff -u testdata/heldargs.out $(BUILDDIR)/heldargs0-arm.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/heldargs0-arm.s --arm --routines=p_f.0_8_bydirect,p_f.0_9_bydirect5,p_f.0_8_bymethod,p_f.0_9_bymethode,p_f.0_7_byvalue,p_f.0_8_byvalue5,p_f.0_9_bymethval,p_f.0_7_byiface,p_f.0_8_bynested; \
	echo ok heldargs-arm-asm; \
	: P356 on arm64: a division on the registers of its operands, its value where it is read; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/divreg0-arm testdata/divreg.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/divreg0-arm > $(BUILDDIR)/divreg0-arm.got; \
	diff -u testdata/divreg.out $(BUILDDIR)/divreg0-arm.got; \
	python3 -I scripts/check_divmove.py $(BUILDDIR)/divreg0-arm.s --arm --min=10; \
	echo ok divreg-arm-asm; \
	: P357 on arm64: the variables of outer routines in the pool; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/uplevel0-arm testdata/uplevel.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/uplevel0-arm > $(BUILDDIR)/uplevel0-arm.got; \
	diff -u testdata/uplevel.out $(BUILDDIR)/uplevel0-arm.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/uplevel0-arm.s --arm --routines=p_n.25_p_n.13_p_f.0_5_outer3_mid4_deep; \
	echo ok uplevel-arm-asm; \
	: P384 on arm64: a loop that calls keeps its variables in x19 to x26, a try keeps them for its handler, and the runtime keeps them on both machines; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/isles0-arm testdata/isles.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/isles0-arm > $(BUILDDIR)/isles0-arm.got; \
	diff -u testdata/isles.out $(BUILDDIR)/isles0-arm.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/isles0-arm > $(BUILDDIR)/isles0-arm.vgot; \
	diff -u testdata/isles.out $(BUILDDIR)/isles0-arm.vgot; \
	python3 -I scripts/check_isles.py $(BUILDDIR)/isles0.s $(BUILDDIR)/isles0-arm.s; \
	python3 -I scripts/check_calleesaved.py $(BUILDDIR)/isles0.s $(BUILDDIR)/isles0-arm.s; \
	echo ok isles-arm-asm; \
	: P385 on arm64: the address of a pointer element is one add of the shifted register, and the loads and stores through it take the register offset; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/ptrelem0-arm testdata/ptrelem.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/ptrelem0-arm > $(BUILDDIR)/ptrelem0-arm.got; \
	diff -u testdata/ptrelem.out $(BUILDDIR)/ptrelem0-arm.got; \
	python3 -I scripts/check_ptrelem.py $(BUILDDIR)/ptrelem0-arm.s --arm; \
	echo ok ptrelem-arm-asm; \
	: P386 on arm64: a store whose place is registers and a constant alone names it at once and pushes no value; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/storereg0-arm testdata/storereg.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/storereg0-arm > $(BUILDDIR)/storereg0-arm.got; \
	diff -u testdata/storereg.out $(BUILDDIR)/storereg0-arm.got; \
	python3 -I scripts/check_storereg.py $(BUILDDIR)/storereg0-arm.s --arm; \
	echo ok storereg-arm-asm; \
	: P390 on arm64: a comparison deeper than the pool, as a condition, is one compare and one branch; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/cmpdeep0-arm testdata/cmpdeep.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/cmpdeep0-arm > $(BUILDDIR)/cmpdeep0-arm.got; \
	diff -u testdata/cmpdeep.out $(BUILDDIR)/cmpdeep0-arm.got; \
	python3 -I scripts/check_cmpdeep.py $(BUILDDIR)/cmpdeep-arm.s --arm; \
	python3 -I scripts/check_cmpdeep.py $(BUILDDIR)/cmpdeep0-arm.s --arm; \
	echo ok cmpdeep-arm-asm; \
	: P391 on arm64: an expression deeper than the pool keeps a left side in the pool top register, no push; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/parkleft0-arm testdata/parkleft.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/parkleft0-arm > $(BUILDDIR)/parkleft0-arm.got; \
	diff -u testdata/parkleft.out $(BUILDDIR)/parkleft0-arm.got; \
	python3 -I scripts/check_parkleft.py $(BUILDDIR)/parkleft-arm.s --arm; \
	python3 -I scripts/check_parkleft.py $(BUILDDIR)/parkleft0-arm.s --arm; \
	echo ok parkleft-arm-asm; \
	: P392 on arm64: one LDP of a slice pointer and length for its element, no load of its capacity; \
	python3 -I scripts/check_slicehead.py $(BUILDDIR)/slicehead-arm.s --arm; \
	echo ok slicehead-arm-asm; \
	: P387 on arm64: a value of 0..255 against a constant set is an lsr of the set word, no push; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/bytesetin0-arm testdata/bytesetin.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/bytesetin0-arm > $(BUILDDIR)/bytesetin0-arm.got; \
	diff -u testdata/bytesetin.out $(BUILDDIR)/bytesetin0-arm.got; \
	python3 -I scripts/check_bytesetin.py $(BUILDDIR)/bytesetin-arm.s --arm; \
	python3 -I scripts/check_bytesetin.py $(BUILDDIR)/bytesetin0-arm.s --arm; \
	echo ok bytesetin-arm-asm; \
	: P394 on arm64: the narrow trailing count of a value an if proved not zero takes no sentinel bit; \
	python3 -I scripts/check_bitnz.py $(BUILDDIR)/bitnz-arm.s --arm; \
	echo ok bitnz-arm-asm; \
	: P396 on arm64: the straight code of a routine keeps its variables in x19 to x26 across its calls; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/straight0-arm testdata/straight.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/straight0-arm > $(BUILDDIR)/straight0-arm.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/straight-base-arm testdata/straight.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/straight-base-arm > $(BUILDDIR)/straight-base-arm.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight-base-arm.got; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 timeout 600 $(QEMU_A64) $(BUILDDIR)/straight0-arm > $(BUILDDIR)/straight0-arm-gc.got; \
	diff -u testdata/straight.out $(BUILDDIR)/straight0-arm-gc.got; \
	python3 -I scripts/check_straight.py $(BUILDDIR)/straight-arm.s --arm; \
	python3 -I scripts/check_straight.py $(BUILDDIR)/straight0-arm.s --arm; \
	echo ok straight-arm-asm; \
	: P397 on arm64: a word field of an object a register holds is one ldr at an offset from that register; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/regleaf0-arm testdata/regleaf.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/regleaf0-arm > $(BUILDDIR)/regleaf0-arm.got; \
	diff -u testdata/regleaf.out $(BUILDDIR)/regleaf0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/regleaf-base-arm testdata/regleaf.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/regleaf-base-arm > $(BUILDDIR)/regleaf-base-arm.got; \
	diff -u testdata/regleaf.out $(BUILDDIR)/regleaf-base-arm.got; \
	python3 -I scripts/check_regleaf.py $(BUILDDIR)/regleaf-arm.s --arm; \
	python3 -I scripts/check_regleaf.py $(BUILDDIR)/regleaf0-arm.s --arm; \
	echo ok regleaf-arm-asm; \
	: P402 on arm64: Inc and Dec of a place in memory load, add and store at the place, nothing pushed; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/incplace0-arm testdata/incplace.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/incplace0-arm > $(BUILDDIR)/incplace0-arm.got; \
	diff -u testdata/incplace.out $(BUILDDIR)/incplace0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/incplace-base-arm testdata/incplace.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/incplace-base-arm > $(BUILDDIR)/incplace-base-arm.got; \
	diff -u testdata/incplace.out $(BUILDDIR)/incplace-base-arm.got; \
	python3 -I scripts/check_incplace.py $(BUILDDIR)/incplace-arm.s --arm; \
	python3 -I scripts/check_incplace.py $(BUILDDIR)/incplace0-arm.s --arm; \
	echo ok incplace-arm-asm; \
	: P398 on arm64: an element of a slice an object field holds loads its pointer and length at an offset, no push; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/sliceat0-arm testdata/sliceat.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/sliceat0-arm > $(BUILDDIR)/sliceat0-arm.got; \
	diff -u testdata/sliceat.out $(BUILDDIR)/sliceat0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/sliceat-base-arm testdata/sliceat.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/sliceat-base-arm > $(BUILDDIR)/sliceat-base-arm.got; \
	diff -u testdata/sliceat.out $(BUILDDIR)/sliceat-base-arm.got; \
	python3 -I scripts/check_sliceat.py $(BUILDDIR)/sliceat-arm.s --arm; \
	python3 -I scripts/check_sliceat.py $(BUILDDIR)/sliceat0-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sliceoob-arm testdata/sliceoob.paslang; \
	if timeout 300 $(QEMU_A64) $(BUILDDIR)/sliceoob-arm > $(BUILDDIR)/sliceoob-arm.got 2> $(BUILDDIR)/sliceoob-arm.err; then echo "sliceoob-arm ran past the end of its slice"; exit 1; fi; \
	diff -u testdata/sliceoob.out $(BUILDDIR)/sliceoob-arm.got; \
	grep -q 'index 2 out of range \[0..1\] at line 13' $(BUILDDIR)/sliceoob-arm.err; \
	echo ok sliceat-arm-asm; \
	: P399 on arm64: Move sets x1, x0 and x2 with no push; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/moveregs0-arm testdata/moveregs.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/moveregs0-arm > $(BUILDDIR)/moveregs0-arm.got; \
	diff -u testdata/moveregs.out $(BUILDDIR)/moveregs0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/moveregs-base-arm testdata/moveregs.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/moveregs-base-arm > $(BUILDDIR)/moveregs-base-arm.got; \
	diff -u testdata/moveregs.out $(BUILDDIR)/moveregs-base-arm.got; \
	python3 -I scripts/check_moveregs.py $(BUILDDIR)/moveregs-arm.s --arm; \
	python3 -I scripts/check_moveregs.py $(BUILDDIR)/moveregs0-arm.s --arm; \
	echo ok moveregs-arm-asm; \
	: P400 on arm64: a call alone takes its arguments from x19 to x26 and leaves its value in one; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/splitcall0-arm testdata/splitcall.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/splitcall0-arm > $(BUILDDIR)/splitcall0-arm.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall0-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/splitcall-base-arm testdata/splitcall.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/splitcall-base-arm > $(BUILDDIR)/splitcall-base-arm.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall-base-arm.got; \
	PASLANG_GCSTRESS=1 PASLANG_GCVERIFY=1 timeout 600 $(QEMU_A64) $(BUILDDIR)/splitcall0-arm > $(BUILDDIR)/splitcall0-arm-gc.got; \
	diff -u testdata/splitcall.out $(BUILDDIR)/splitcall0-arm-gc.got; \
	python3 -I scripts/check_splitcall.py $(BUILDDIR)/splitcall0-arm.s --arm; \
	echo ok splitcall-arm-asm; \
	: P358 on arm64: the locals a read may reach first, zeroed alone; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/nestzero0-arm testdata/nestzero.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/nestzero0-arm > $(BUILDDIR)/nestzero0-arm.got; \
	diff -u testdata/nestzero.out $(BUILDDIR)/nestzero0-arm.got; \
	python3 -I scripts/check_nestzero.py $(BUILDDIR)/nestzero0-arm.s --arm --expect=p_f.0_5_early:2,p_f.0_4_late:0,p_f.0_6_branch:2,p_f.0_9_writeback:1; \
	echo ok nestzero-arm-asm; \
	: P360 on arm64: the left side waits in x8; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/keepleft0-arm testdata/keepleft.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/keepleft0-arm > $(BUILDDIR)/keepleft0-arm.got; \
	diff -u testdata/keepleft.out $(BUILDDIR)/keepleft0-arm.got; \
	python3 -I scripts/check_argpush.py $(BUILDDIR)/keepleft0-arm.s --arm --routines=p_f.0_5_bysum,p_f.0_5_bysub,p_f.0_5_bymul,p_f.0_6_byless,p_f.0_9_byatleast,p_f.0_5_bydiv,p_f.0_5_bymod,p_n.15_p_f.0_7_byouter3_in1; \
	echo ok keepleft-arm-asm; \
	: P334 on arm64: no frame, the link kept in x27; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/nestflat0-arm testdata/nestflat.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/nestflat0-arm > $(BUILDDIR)/nestflat0-arm.got; \
	diff -u testdata/nestflat.out $(BUILDDIR)/nestflat0-arm.got; \
	python3 -I scripts/check_nestflat.py $(BUILDDIR)/nestflat0-arm.s --arm --flat=p_n.13_p_f.0_5_outer7_flatadd,p_n.13_p_f.0_5_outer9_flatlocal,p_n.13_p_f.0_5_outer8_flatbump,p_n.25_p_n.13_p_f.0_5_outer3_mid8_flatdeep,p_a.13_p_f.0_5_adder1_1 --framed=p_n.13_p_f.0_5_outer3_mid,p_f.0_5_outer; \
	echo ok nestflat-arm-asm; \
	: P361 on arm64: the value worked out in x0; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/retreg0-arm testdata/retreg.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/retreg0-arm > $(BUILDDIR)/retreg0-arm.got; \
	diff -u testdata/retreg.out $(BUILDDIR)/retreg0-arm.got; \
	python3 -I scripts/check_retreg.py $(BUILDDIR)/retreg0-arm.s --arm --routines=p_f.0_4_sum2,p_f.0_5_scale,p_f.0_4_half,p_f.0_4_addg,p_f.0_5_early,p_a.15_p_f.0_7_makeadd1_1 --short=p_a.15_p_f.0_7_makeadd1_1:2,p_f.0_4_sum2:1,p_f.0_4_addg:4; \
	echo ok retreg-arm-asm; \
	: P362 on arm64: the add of a global read last before a return goes into the load, past a label no jump reaches; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/adrplast0-arm testdata/adrplast.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/adrplast0-arm > $(BUILDDIR)/adrplast0-arm.got; \
	diff -u testdata/adrplast.out $(BUILDDIR)/adrplast0-arm.got; \
	python3 -I scripts/check_adrpfold.py $(BUILDDIR)/adrplast0-arm.s --folds=6; \
	echo ok adrplast-arm-asm; \
	: P153 on arm64: the buffer comes in x8; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/recres0-arm testdata/recres.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/recres0-arm > $(BUILDDIR)/recres0-arm.got; \
	diff -u testdata/recres.out $(BUILDDIR)/recres0-arm.got; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/recres0-arm.s --arm --routines=p_f.0_5_mkmid,p_f.0_5_mkbig,p_f.0_5_mkset,p_f.0_5_mkodd,p_m.14_t_u.0_6_tshape5_twice,p_m.14_t_u.0_6_tboxer5_boxed,p_f.0_5_climb,p_f.0_4_wrap,p_a.8_p_f.0_0_1_1 --dest=4; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/recres0-arm.s --arm --regs=p_f.0_6_mkpair,p_f.0_4_swap,p_o.0_0_3_add5_tpair5_tpair,p_m.14_t_u.0_6_tshape3_box,p_m.14_t_u.0_6_tshape5_unit1,p_m.14_t_u.0_6_tshape9_getcorner,p_m.15_t_u.0_7_tsquare3_box,p_f.0_6_climb2,p_f.0_5_outer,p_f.0_5_risky,p_f.0_4_grow,p_n.13_p_f.0_5_outer5_inner --short=p_f.0_6_mkpair:1; \
	echo ok recres-arm-asm; \
	: P366 on arm64: in x0, x2 and x3; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/regres0-arm testdata/regres.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/regres0-arm > $(BUILDDIR)/regres0-arm.got; \
	diff -u testdata/regres.out $(BUILDDIR)/regres0-arm.got; \
	python3 -I scripts/check_resbuf.py $(BUILDDIR)/regres0-arm.s --arm --regs=p_f.0_5_mkone,p_f.0_6_mkpair,p_f.0_3_rot,p_f.0_4_rot3,p_f.0_4_bump,p_f.0_4_pick,p_f.0_3_sum,p_f.0_5_twice,p_f.0_7_mknamed,p_f.0_8_mkpacked,p_f.0_6_mkreal,p_f.0_6_mkarr3,p_m.16_t_u.0_8_tcounter4_pair,p_m.16_t_u.0_8_tcounter3_tri --short=p_f.0_6_mkpair:1,p_f.0_3_rot:4; \
	echo ok regres-arm-asm; \
	: P367 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/fieldfirst0-arm testdata/fieldfirst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/fieldfirst0-arm > $(BUILDDIR)/fieldfirst0-arm.got; \
	diff -u testdata/fieldfirst.out $(BUILDDIR)/fieldfirst0-arm.got; \
	python3 -I scripts/check_fieldfirst.py $(BUILDDIR)/fieldfirst0-arm.s --arm --zeros=p_f.0_4_full:0,p_f.0_4_both:0,p_f.0_4_part:2,p_f.0_9_readfirst:5,p_f.0_6_branch:5,p_f.0_5_early:5,p_f.0_3_gap:2,p_f.0_8_localsum:5; \
	echo ok fieldfirst-arm-asm; \
	: P370 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/blockcopy1-arm testdata/blockcopy.paslang; \
	if grep -q 'azero' $(BUILDDIR)/blockcopy1-arm.s; then echo "blockcopy-arm.s: a block store tests a zero address"; exit 1; fi; \
	if awk '/^p_f[.]0_3_t40:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1-arm.s | grep -qE 'bl rt_memcpy|bl rt_fill'; then echo "blockcopy-arm.s: T40 copies or zeroes out of line"; exit 1; fi; \
	if awk '/^p_f[.]0_4_t200:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1-arm.s | grep -q 'bl rt_fill'; then echo "blockcopy-arm.s: T200 zeroes a variable with rt_fill"; exit 1; fi; \
	awk '/^p_f[.]0_4_t300:/,/cfi_endproc/' $(BUILDDIR)/blockcopy1-arm.s | grep -q 'bl rt_memcpy' || { echo "blockcopy-arm.s: T300 copies no block with rt_memcpy"; exit 1; }; \
	echo ok blockcopy-arm-asm; \
	: P368 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/blockinl1-arm testdata/blockinl.paslang; \
	if awk '/^p_f[.]0_5_fresh:/,/cfi_endproc/' $(BUILDDIR)/blockinl1-arm.s | grep -q 'bl '; then echo "blockinl-arm.s: Fresh calls"; exit 1; fi; \
	test $$(awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/blockinl1-arm.s | grep -c 'bl p_f[.]0_3_get$$') -eq 1 || { echo "blockinl-arm.s: the main block does not call Get once"; exit 1; }; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/blockinl1-arm.s | grep -q 'bl p_f[.]0_6_mkpair$$'; then echo "blockinl-arm.s: the main block calls MkPair"; exit 1; fi; \
	echo ok blockinl-arm-asm; \
	: P369 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/methinl1-arm testdata/methinl.paslang; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/methinl1-arm.s | grep -qE 'bl p_m[.]12_t_u[.]0_4_tbox(4_bump|3_add|5_twice)$$'; then echo "methinl-arm.s: the main block calls Bump, Add or Twice"; exit 1; fi; \
	test $$(awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/methinl1-arm.s | grep -c 'blr ') -eq 4 || { echo "methinl-arm.s: the main block does not make its four virtual calls"; exit 1; }; \
	echo ok methinl-arm-asm; \
	: P371 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/aheadres1-arm testdata/aheadres.paslang; \
	if awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/aheadres1-arm.s | grep -q 'bl p_f[.]0_3_tri$$'; then echo "aheadres-arm.s: the main block calls Tri"; exit 1; fi; \
	if awk '/^p_f[.]0_6_sumtri:/,/cfi_endproc/' $(BUILDDIR)/aheadres1-arm.s | grep -q 'bl p_'; then echo "aheadres-arm.s: SumTri calls"; exit 1; fi; \
	awk '/^p_f[.]0_6_nested:/,/cfi_endproc/' $(BUILDDIR)/aheadres1-arm.s | grep -q 'bl p_f[.]0_3_tri$$' || { echo "aheadres-arm.s: Nested put Tri ahead"; exit 1; }; \
	awk '/^pas_main:/,/cfi_endproc/' $(BUILDDIR)/aheadres1-arm.s | grep -q 'bl p_f[.]0_4_bump$$' || { echo "aheadres-arm.s: g + Bump put Bump ahead"; exit 1; }; \
	echo ok aheadres-arm-asm; \
	: P373 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/elemaddr1-arm testdata/elemaddr.paslang; \
	awk '/^p_f[.]0_8_runlocal:/,/cfi_endproc/' $(BUILDDIR)/elemaddr1-arm.s | grep -qE '^  (madd|add) x10, ' || { echo "elemaddr-arm.s: RunLocal works out no element in x10"; exit 1; }; \
	echo ok elemaddr-arm-asm; \
	: P377 on arm64; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/boundsidiom1-arm testdata/boundsidiom.paslang; \
	for f in ina outa inr inp zero; do \
	  test $$(awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/boundsidiom1-arm.s | grep -cE '^  b\.(lo|hs) ') -eq 1 || { echo "boundsidiom-arm.s: $$f is not one branch without sign"; exit 1; }; \
	done; \
	echo ok boundsidiom-arm-asm; \
	: a global field or element at a constant offset is one adrp and one access with the offset in its lo12, a field of a record in an element of an array as well, P374; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/globoff1-arm testdata/globoff.paslang; \
	grep -qE '^  ldrb w[0-9]+, \[x[0-9]+, :lo12:v_o\+8\]' $(BUILDDIR)/globoff1-arm.s || { echo "globoff-arm.s: o.Inner.B is not one adrp and one ldrb"; exit 1; }; \
	grep -qE '^  ldr x[0-9]+, \[x[0-9]+, :lo12:v_g\+240\]' $(BUILDDIR)/globoff1-arm.s || { echo "globoff-arm.s: g[3].Arr[2].Q is not one adrp and one ldr"; exit 1; }; \
	echo ok globoff-arm-asm; \
	: P378 on arm64, under the collector verify mode; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/hidshare1-arm testdata/hidshare.paslang; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/hidshare1-arm > $(BUILDDIR)/hidshare1-arm.got; \
	diff -u testdata/hidshare.out $(BUILDDIR)/hidshare1-arm.got; \
	echo ok hidshare-arm-asm; \
	: every call of a routine that takes a buffer gives one, in every program and unit of both machines, P153; \
	python3 -I scripts/check_resbuf.py --all $(BUILDDIR) $(BUILDDIR)/$(LVL_X64) $(A64DIR) '$(A64DIR)/$(LVL_A64)'; \
	echo ok resbuf-all; \
	: P294 on arm64: c + k * x a move and one add with the shift, y + k * x and x := x + k * y one add, and loads at p - k, p + k and p + i shl s in the load, within the offsets of LDUR and LDR; \
	awk '/^p_f[.]0_4_off8:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s > $(BUILDDIR)/leaform-off8-arm.s; \
	grep -qE 'add x[0-9]+, x17, x[0-9]+, lsl #3' $(BUILDDIR)/leaform-off8-arm.s || { echo "leaform-arm.s: Off8 is not a move and one add"; exit 1; }; \
	if grep -q 'mul ' $(BUILDDIR)/leaform-off8-arm.s; then echo "leaform-arm.s: Off8 multiplies"; exit 1; fi; \
	awk '/^p_f[.]0_4_base:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s | grep -qE 'add x[0-9]+, x[0-9]+, x[0-9]+, lsl #2' || { echo "leaform-arm.s: Base is not one add"; exit 1; }; \
	: Loop keeps its sums in registers, including caller-saved registers in a frameless routine. Check all four shifts in order; \
	awk '/^p_f[.]0_4_loop:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s > $(BUILDDIR)/leaform-loop-arm.s; \
	shifts=$$(sed -nE 's/^  add (x([0-8]|19|2[0-6])), \1, x([0-8]|19|2[0-6]), lsl #([123])$$/\4/p' $(BUILDDIR)/leaform-loop-arm.s | tr -d '\n'); \
	test "$$shifts" = 3213 || { echo "leaform-arm.s: expected four in-place adds with shifts 3, 2, 1, 3 in Loop"; exit 1; }; \
	if grep -q 'mul ' $(BUILDDIR)/leaform-loop-arm.s; then echo "leaform-arm.s: Loop multiplies"; exit 1; fi; \
	awk '/^p_f[.]0_4_back:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s > $(BUILDDIR)/leaform-back-arm.s; \
	test $$(grep -cE 'ldr x[0-9]+, \[x[0-9]+, #-(8|16)\]' $(BUILDDIR)/leaform-back-arm.s) -eq 2 || { echo "leaform-arm.s: Back does not load at p - 8 and p - 16"; exit 1; }; \
	if grep -qE 'sub x[0-9]+, x[0-9]+, #(8|16)$$' $(BUILDDIR)/leaform-back-arm.s; then echo "leaform-arm.s: Back subtracts before it loads"; exit 1; fi; \
	awk '/^p_f[.]0_3_far:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s > $(BUILDDIR)/leaform-far-arm.s; \
	grep -qE '\[x[0-9]+, #-256\]' $(BUILDDIR)/leaform-far-arm.s || { echo "leaform-arm.s: Far does not load at p - 256"; exit 1; }; \
	grep -qE 'sub x[0-9]+, x[0-9]+, #264$$' $(BUILDDIR)/leaform-far-arm.s || { echo "leaform-arm.s: Far folds p - 264, past LDUR"; exit 1; }; \
	awk '/^p_f[.]0_3_idx:/,/cfi_endproc/' $(BUILDDIR)/leaform-arm.s | grep -qE 'ldr x[0-9]+, \[x[0-9]+, x[0-9]+, lsl #3\]' || { echo "leaform-arm.s: Idx does not index the load"; exit 1; }; \
	echo ok leaform-arm-asm; \
	python3 -I scripts/check_cold.py $(BUILDDIR)/coldfail-arm.s 40 boundsfail,divzero,sqrtneg,realrange,bitfail,setfail,funnelfail,asfail,strappendc,strunique,fillbig; \
	echo ok coldfail-arm-asm; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/coldloop-arm > $(BUILDDIR)/coldloop-arm-gc.got; \
	diff -u testdata/coldloop.out $(BUILDDIR)/coldloop-arm-gc.got; \
	python3 -I scripts/check_coldloop.py $(BUILDDIR)/coldloop-arm.s counted,twocounters,shared,global,walk,deep,wash,wipe,own; \
	echo ok coldloop-arm-asm; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/ptrwalk-arm > $(BUILDDIR)/ptrwalk-arm-gc.got; \
	diff -u testdata/ptrwalk.out $(BUILDDIR)/ptrwalk-arm-gc.got; \
	for f in widths last zeros spell; do \
	  awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/ptrwalk-arm.s > $(BUILDDIR)/ptrwalk-$$f-arm.s; \
	  grep -qE '^  cbnz x[0-9]+, ' $(BUILDDIR)/ptrwalk-$$f-arm.s || { echo "ptrwalk-arm.s: $$f does not test its pointer with cbnz"; exit 1; }; \
	  if grep -qE '^  mov x(9|1[0-5]), x(19|2[0-6])$$' $(BUILDDIR)/ptrwalk-$$f-arm.s; then echo "ptrwalk-arm.s: $$f copies a register variable into the pool"; exit 1; fi; \
	  if grep -q 'mov x17, #0$$' $(BUILDDIR)/ptrwalk-$$f-arm.s; then echo "ptrwalk-arm.s: $$f compares with a register of zero"; exit 1; fi; \
	done; \
	echo ok ptrwalk-arm-asm; \
	python3 -I scripts/check_nextjump.py $(foreach t,$(GOLDEN_A64),$(BUILDDIR)/$(t)-arm.s); \
	echo ok nextjump-arm; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/movefill-arm > $(BUILDDIR)/movefill-arm-gc.got; \
	diff -u testdata/movefill.out $(BUILDDIR)/movefill-arm-gc.got; \
	for f in c1 c3 c8 c16 c17 c100 c128 whole; do \
	  if awk "/^p_f[.]0_$${#f}_$$f:/,/cfi_endproc/" $(BUILDDIR)/movefill-arm.s | grep -qE 'bl rt_memcpy|bl rt_fill$$'; then echo "movefill-arm.s: $$f calls rt_memcpy or rt_fill"; exit 1; fi; \
	done; \
	awk '/^p_f[.]0_4_c129:/,/cfi_endproc/' $(BUILDDIR)/movefill-arm.s | grep -q 'bl rt_memcpy' || { echo "movefill-arm.s: c129 does not call rt_memcpy"; exit 1; }; \
	: two 16-byte words side by side are one LDP or STP of Q registers, P372; \
	awk '/^p_f[.]0_4_c128:/,/cfi_endproc/' $(BUILDDIR)/movefill-arm.s | grep -q 'ldp q' || { echo "movefill-arm.s: c128 loads no pair of Q registers"; exit 1; }; \
	awk '/^p_f[.]0_4_c128:/,/cfi_endproc/' $(BUILDDIR)/movefill-arm.s | grep -q 'stp q' || { echo "movefill-arm.s: c128 stores no pair of Q registers"; exit 1; }; \
	echo ok movefill-arm-asm; \
	python3 -I scripts/check_immediates.py $(BUILDDIR)/immconst-arm.s adds,logic,steps,cmps,chars,kind,arrays; \
	echo ok immconst-arm-asm; \
	: P295 on arm64: Ten multiplies nothing, SixFortyOne multiplies only where the multiply is fast and not tuned for Neoverse N1, whose takes 4 cycles; \
	if awk '/^p_f[.]0_3_ten:/,/cfi_endproc/' $(BUILDDIR)/mulconst-arm.s | grep -q '^  mul '; then echo "mulconst-arm.s: Ten multiplies"; exit 1; fi; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -tune neoverse-n1 -Fu $(A64DIR) -o $(BUILDDIR)/mulconst-n1-arm testdata/mulconst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/mulconst-n1-arm > $(BUILDDIR)/mulconst-n1-arm.got; \
	diff -u testdata/mulconst.out $(BUILDDIR)/mulconst-n1-arm.got; \
	if awk '/^p_f[.]0_11_sixfortyone:/,/cfi_endproc/' $(BUILDDIR)/mulconst-n1-arm.s | grep -q '^  mul '; then echo "mulconst-n1-arm.s: SixFortyOne multiplies on Neoverse N1"; exit 1; fi; \
	awk '/^p_f[.]0_5_large:/,/cfi_endproc/' $(BUILDDIR)/mulconst-n1-arm.s | grep -q '^  mul ' || { echo "mulconst-n1-arm.s: Large does not multiply"; exit 1; }; \
	echo ok mulconst-arm-asm; \
	: an arm64 prologue and stack check take the frame size as SUB immediates with no load of a word after the body, P308: one SUB for Small, two for Big, the literal past 16 MiB for Huge, no mark left; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/framesize-arm > $(BUILDDIR)/framesize-arm-gc.got; \
	diff -u testdata/framesize.out $(BUILDDIR)/framesize-arm-gc.got; \
	if grep -qE 'ldr x(9|16), \.Lf|/\* (frame|check) ' $(BUILDDIR)/framesize-arm.s; then echo "framesize-arm.s: a frame size loaded from a word, or a mark left"; exit 1; fi; \
	awk '/^p_f[.]0_5_small:/,/cfi_endproc/' $(BUILDDIR)/framesize-arm.s | grep -qE '^  sub sp, sp, #[0-9]+$$' || { echo "framesize-arm.s: Small's frame is not one SUB"; exit 1; }; \
	awk '/^p_f[.]0_3_big:/,/cfi_endproc/' $(BUILDDIR)/framesize-arm.s | grep -qE '^  sub sp, sp, #[0-9]+, lsl #12$$' || { echo "framesize-arm.s: Big's frame is not two SUBs"; exit 1; }; \
	awk '/^p_f[.]0_4_huge:/,/cfi_endproc/' $(BUILDDIR)/framesize-arm.s | grep -q '^  sub sp, sp, x16$$' || { echo "framesize-arm.s: Huge's frame past 16 MiB is not through x16"; exit 1; }; \
	echo ok framesize-arm-asm; \
	: P307 on arm64: selectif under the stress of the collector and without inlining, every if it marks select a CSEL, CSINC or CINC and no branch, every one it marks branch a branch; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/selectif-arm > $(BUILDDIR)/selectif-arm-gc.got; \
	diff -u testdata/selectif.out $(BUILDDIR)/selectif-arm-gc.got; \
	python3 -I scripts/check_select.py $(BUILDDIR)/selectif-arm.s testdata/selectif.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/selectif0-arm testdata/selectif.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/selectif0-arm > $(BUILDDIR)/selectif0-arm.got; \
	diff -u testdata/selectif.out $(BUILDDIR)/selectif0-arm.got; \
	python3 -I scripts/check_select.py $(BUILDDIR)/selectif0-arm.s testdata/selectif.paslang; \
	echo ok selectif-arm-asm; \
	: P310 on arm64: idxscale under the stress of the collector, and tuned for Neoverse N1 and N2, whose shifted adds cost less than a MADD, Loc, Glob, Dyn, Ptr and Cut multiply nothing; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/idxscale-arm > $(BUILDDIR)/idxscale-arm-gc.got; \
	diff -u testdata/idxscale.out $(BUILDDIR)/idxscale-arm-gc.got; \
	for c in neoverse-n1 neoverse-n2; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu max -tune $$c -Fu $(A64DIR) -o $(BUILDDIR)/idxscale-$$c-arm testdata/idxscale.paslang; \
	  timeout 300 $(QEMU_A64) $(BUILDDIR)/idxscale-$$c-arm > $(BUILDDIR)/idxscale-$$c-arm.got; \
	  diff -u testdata/idxscale.out $(BUILDDIR)/idxscale-$$c-arm.got; \
	  python3 -I scripts/check_scale.py $(BUILDDIR)/idxscale-$$c-arm.s loc,glob,dyn,ptr,cut --arm; \
	done; \
	echo ok idxscale-arm-asm; \
	: P311 on arm64: fieldaddr under the stress of the collector and without inlining, a field offset in its load or store with no add of it first; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/fieldaddr-arm > $(BUILDDIR)/fieldaddr-arm-gc.got; \
	diff -u testdata/fieldaddr.out $(BUILDDIR)/fieldaddr-arm-gc.got; \
	python3 -I scripts/check_fieldaddr.py $(BUILDDIR)/fieldaddr-arm.s loc,glob,heap2,ptr,nest --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/fieldaddr0-arm testdata/fieldaddr.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/fieldaddr0-arm > $(BUILDDIR)/fieldaddr0-arm.got; \
	diff -u testdata/fieldaddr.out $(BUILDDIR)/fieldaddr0-arm.got; \
	python3 -I scripts/check_fieldaddr.py $(BUILDDIR)/fieldaddr0-arm.s loc,glob,heap2,ptr,nest --arm; \
	echo ok fieldaddr-arm-asm; \
	: P312 on arm64: modconst multiplies and multiplies back only where no recipe or form of ScaleSubArm costs less, with no tune and tuned for Neoverse N1, and without inlining, every shift read by the next add or sub folded into it; \
	python3 -I scripts/check_modconst.py $(BUILDDIR)/modconst-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -tune neoverse-n1 -Fu $(A64DIR) -o $(BUILDDIR)/modconst-n1-arm testdata/modconst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/modconst-n1-arm > $(BUILDDIR)/modconst-n1-arm.got; \
	diff -u testdata/modconst.out $(BUILDDIR)/modconst-n1-arm.got; \
	python3 -I scripts/check_modconst.py $(BUILDDIR)/modconst-n1-arm.s --arm --tune=n1; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/modconst0-arm testdata/modconst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/modconst0-arm > $(BUILDDIR)/modconst0-arm.got; \
	diff -u testdata/modconst.out $(BUILDDIR)/modconst0-arm.got; \
	python3 -I scripts/check_modconst.py $(BUILDDIR)/modconst0-arm.s --arm; \
	echo ok modconst-arm-asm; \
	: P313 on arm64: the routines Run of idxsum add no constant to an index before its scale and none to the address of an element where the offset of the load or store takes it, with and without inlining; \
	python3 -I scripts/check_idxsum.py $(BUILDDIR)/idxsum-arm.s run12,run20,run24,run28,run40,run48,run56 --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/idxsum0-arm testdata/idxsum.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/idxsum0-arm > $(BUILDDIR)/idxsum0-arm.got; \
	diff -u testdata/idxsum.out $(BUILDDIR)/idxsum0-arm.got; \
	python3 -I scripts/check_idxsum.py $(BUILDDIR)/idxsum0-arm.s run12,run20,run24,run28,run40,run48,run56 --arm; \
	echo ok idxsum-arm-asm; \
	: P314 on arm64: fieldcse under the stress of the collector and without inlining, one element address a loop body; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/fieldcse-arm > $(BUILDDIR)/fieldcse-arm-gc.got; \
	diff -u testdata/fieldcse.out $(BUILDDIR)/fieldcse-arm-gc.got; \
	python3 -I scripts/check_fieldcse.py $(BUILDDIR)/fieldcse-arm.s same:4,inheap:4 --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/fieldcse0-arm testdata/fieldcse.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/fieldcse0-arm > $(BUILDDIR)/fieldcse0-arm.got; \
	diff -u testdata/fieldcse.out $(BUILDDIR)/fieldcse0-arm.got; \
	python3 -I scripts/check_fieldcse.py $(BUILDDIR)/fieldcse0-arm.s same:4,inheap:4 --arm; \
	echo ok fieldcse-arm-asm; \
	: P315 on arm64: no literal load in armconst, the runtime included, each constant in as many instructions as Go writes it, with no tune, tuned for Neoverse N1 and without inlining; \
	python3 -I scripts/check_armconst.py $(BUILDDIR)/armconst-arm.s --source=testdata/armconst.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -tune neoverse-n1 -Fu $(A64DIR) -o $(BUILDDIR)/armconst-n1-arm testdata/armconst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/armconst-n1-arm > $(BUILDDIR)/armconst-n1-arm.got; \
	diff -u testdata/armconst.out $(BUILDDIR)/armconst-n1-arm.got; \
	python3 -I scripts/check_armconst.py $(BUILDDIR)/armconst-n1-arm.s --source=testdata/armconst.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/armconst0-arm testdata/armconst.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/armconst0-arm > $(BUILDDIR)/armconst0-arm.got; \
	diff -u testdata/armconst.out $(BUILDDIR)/armconst0-arm.got; \
	python3 -I scripts/check_armconst.py $(BUILDDIR)/armconst0-arm.s --source=testdata/armconst.paslang; \
	echo ok armconst-arm-asm; \
	: P316 on arm64: chkcse under the stress of the collector and without inlining, Fields checking once an element; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/chkcse-arm > $(BUILDDIR)/chkcse-arm-gc.got; \
	diff -u testdata/chkcse.out $(BUILDDIR)/chkcse-arm-gc.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/chkcse-arm.s fields:6,called:1,joined:3,moved:3,grown:3; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/chkcse0-arm testdata/chkcse.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/chkcse0-arm > $(BUILDDIR)/chkcse0-arm.got; \
	diff -u testdata/chkcse.out $(BUILDDIR)/chkcse0-arm.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/chkcse0-arm.s fields:6,joined:3,moved:3,grown:3; \
	echo ok chkcse-arm-asm; \
	: P317 on arm64: convmul with and without inlining, the recipe from the register of the variable; \
	python3 -I scripts/check_convmul.py $(BUILDDIR)/convmul-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/convmul0-arm testdata/convmul.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/convmul0-arm > $(BUILDDIR)/convmul0-arm.got; \
	diff -u testdata/convmul.out $(BUILDDIR)/convmul0-arm.got; \
	python3 -I scripts/check_convmul.py $(BUILDDIR)/convmul0-arm.s --arm; \
	echo ok convmul-arm-asm; \
	: P318 on arm64: regassign with and without inlining, no value moved into a variable and none through x17 in its loops; \
	python3 -I scripts/check_regassign.py $(BUILDDIR)/regassign-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/regassign0-arm testdata/regassign.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/regassign0-arm > $(BUILDDIR)/regassign0-arm.got; \
	diff -u testdata/regassign.out $(BUILDDIR)/regassign0-arm.got; \
	python3 -I scripts/check_regassign.py $(BUILDDIR)/regassign0-arm.s --arm; \
	echo ok regassign-arm-asm; \
	: P319 on arm64: runlen with and without inlining, the free bodies checking none; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/runlen-arm.s sum5:5,mix5:5,back:4,local5:10; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/runlen0-arm testdata/runlen.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/runlen0-arm > $(BUILDDIR)/runlen0-arm.got; \
	diff -u testdata/runlen.out $(BUILDDIR)/runlen0-arm.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/runlen0-arm.s sum5:5,mix5:5,back:4,local5:10; \
	echo ok runlen-arm-asm; \
	: P320 on arm64: andmask with and without inlining, no AND of a mask in its routines; \
	python3 -I scripts/check_andmask.py $(BUILDDIR)/andmask-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/andmask0-arm testdata/andmask.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/andmask0-arm > $(BUILDDIR)/andmask0-arm.got; \
	diff -u testdata/andmask.out $(BUILDDIR)/andmask0-arm.got; \
	python3 -I scripts/check_andmask.py $(BUILDDIR)/andmask0-arm.s --arm; \
	echo ok andmask-arm-asm; \
	: P322 on arm64: andtest with and without inlining, one TST and the tests of one bit TBZ or TBNZ; \
	python3 -I scripts/check_andtest.py $(BUILDDIR)/andtest-arm.s --arm --tbz=38; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/andtest0-arm testdata/andtest.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/andtest0-arm > $(BUILDDIR)/andtest0-arm.got; \
	diff -u testdata/andtest.out $(BUILDDIR)/andtest0-arm.got; \
	python3 -I scripts/check_andtest.py $(BUILDDIR)/andtest0-arm.s --arm --tbz=38; \
	echo ok andtest-arm-asm; \
	: P296 on arm64: flatproc with and without inlining, no frame and no saved link register; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flatproc-arm.s --arm --clamp=8; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/flatproc0-arm testdata/flatproc.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/flatproc0-arm > $(BUILDDIR)/flatproc0-arm.got; \
	diff -u testdata/flatproc.out $(BUILDDIR)/flatproc0-arm.got; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flatproc0-arm.s --arm --clamp=8; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/flattail0-arm testdata/flattail.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/flattail0-arm > $(BUILDDIR)/flattail0-arm.got; \
	diff -u testdata/flattail.out $(BUILDDIR)/flattail0-arm.got; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/flattail0-arm.s --arm --tails=14; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/tailstop-arm testdata/tailstop.paslang; \
	python3 -I scripts/check_flatproc.py $(BUILDDIR)/tailstop-arm.s --arm --tails=2; \
	test "$$(PASLANG_MAXPROCS=1 timeout 300 $(QEMU_A64) $(BUILDDIR)/tailstop-arm)" = stopped; \
	echo ok flatproc-arm-asm; \
	: P324 on arm64: memlen with and without inlining, the length loaded only where a compare reads it; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/memlen-arm.s rotate:6,pair:2; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/memlen0-arm testdata/memlen.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/memlen0-arm > $(BUILDDIR)/memlen0-arm.got; \
	diff -u testdata/memlen.out $(BUILDDIR)/memlen0-arm.got; \
	python3 -I scripts/check_chkcse.py $(BUILDDIR)/memlen0-arm.s rotate:6,pair:2; \
	echo ok memlen-arm-asm; \
	: P297 on arm64: callexpr with and without inlining, the code and second word of a call in x8 and x27; \
	python3 -I scripts/check_callexpr.py $(BUILDDIR)/callexpr-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/callexpr0-arm testdata/callexpr.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/callexpr0-arm > $(BUILDDIR)/callexpr0-arm.got; \
	diff -u testdata/callexpr.out $(BUILDDIR)/callexpr0-arm.got; \
	python3 -I scripts/check_callexpr.py $(BUILDDIR)/callexpr0-arm.s --arm; \
	echo ok callexpr-arm-asm; \
	: P327 on arm64: forstep with and without inlining; \
	python3 -I scripts/check_forstep.py $(BUILDDIR)/forstep-arm.s --arm --loops=0; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/forstep0-arm testdata/forstep.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/forstep0-arm > $(BUILDDIR)/forstep0-arm.got; \
	diff -u testdata/forstep.out $(BUILDDIR)/forstep0-arm.got; \
	python3 -I scripts/check_forstep.py $(BUILDDIR)/forstep0-arm.s --arm --loops=3; \
	echo ok forstep-arm-asm; \
	: P330 on arm64: twostore with and without inlining, one stp of x8 and x27; \
	python3 -I scripts/check_twostore.py $(BUILDDIR)/twostore-arm.s --arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/twostore0-arm testdata/twostore.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/twostore0-arm > $(BUILDDIR)/twostore0-arm.got; \
	diff -u testdata/twostore.out $(BUILDDIR)/twostore0-arm.got; \
	python3 -I scripts/check_twostore.py $(BUILDDIR)/twostore0-arm.s --arm; \
	echo ok twostore-arm-asm; \
	: P329 on arm64: elemop with and without inlining, one ldp or stp a pair, the add before it in its offset; \
	python3 -I scripts/check_elemop.py $(BUILDDIR)/elemop-arm.s --arm --pairs=12 --direct=7; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/elemop0-arm testdata/elemop.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/elemop0-arm > $(BUILDDIR)/elemop0-arm.got; \
	diff -u testdata/elemop.out $(BUILDDIR)/elemop0-arm.got; \
	python3 -I scripts/check_elemop.py $(BUILDDIR)/elemop0-arm.s --arm --pairs=12 --direct=7; \
	echo ok elemop-arm-asm; \
	: P331 on arm64: globfold with and without inlining, a global by adrp and the low twelve bits, two reads fewer since gp goes to nil after its last use and they come from a register, P345; \
	python3 -I scripts/check_adrpfold.py $(BUILDDIR)/globfold-arm.s --folds=30; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/globfold0-arm testdata/globfold.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/globfold0-arm > $(BUILDDIR)/globfold0-arm.got; \
	diff -u testdata/globfold.out $(BUILDDIR)/globfold0-arm.got; \
	python3 -I scripts/check_adrpfold.py $(BUILDDIR)/globfold0-arm.s --folds=21; \
	echo ok globfold-arm-asm; \
	: P346 on arm64: exc with and without inlining, a line label in no global fold of P331; \
	python3 -I scripts/check_adrpfold.py $(BUILDDIR)/exc-arm.s --folds=1; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/exc0-arm testdata/exc.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/exc0-arm > $(BUILDDIR)/exc0-arm.got; \
	diff -u testdata/exc.out $(BUILDDIR)/exc0-arm.got; \
	python3 -I scripts/check_adrpfold.py $(BUILDDIR)/exc0-arm.s --folds=1; \
	echo ok linefold-arm-asm; \
	: P342 on arm64: every routine within the room its check gives, and the 368 bytes of a stop, the golden programs and the units; \
	python3 -I scripts/check_stack.py $(foreach t,$(GOLDEN_A64),$(BUILDDIR)/$(t)-arm.s) $(foreach u,$(CORE_UNITS) $(LIB_UNITS),$(A64DIR)/$(basename $(notdir $(u))).s) --arm --room=rt_yieldpoint:16,rt_asyncpreempt --async=368 --margin=64; \
	echo ok stack-room-arm; \
	: the same order in every golden program of arm64, P388; \
	python3 -I scripts/check_maporder.py $(foreach t,$(GOLDEN_A64),$(BUILDDIR)/$(t)-arm); \
	echo ok map-order-arm; \
	: and their lines, P572; \
	python3 -I scripts/check_paslines.py $(foreach t,$(GOLDEN_A64),$(BUILDDIR)/$(t)-arm); \
	echo ok line-tables-arm; \
	: P342 on arm64: a sleeping routine takes its record and first stack; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sleepers-arm testdata/sleepers.paslang; \
	: VmHWM includes the emulator threads. Exercise the host default and measure with a fixed processor count; \
	$(QEMU_A64) $(BUILDDIR)/sleepers-arm 20000 > $(BUILDDIR)/sleepers-arm.got; \
	grep -Fxq '20000 slept' $(BUILDDIR)/sleepers-arm.got; \
	PASLANG_MAXPROCS=12 python3 -IB scripts/check_routinemem.py $(BUILDDIR)/sleepers-arm --limit=2560 --qemu=$(QEMU_A64); \
	echo ok routinemem-arm; \
	: P333 and P893 on arm64: the runtime of execrace, the exec lock around a new thread, an execve and a fork; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/execrace-arm testdata/execrace.paslang; \
	python3 -I scripts/check_execlock.py $(BUILDDIR)/execrace-arm.s --arm; \
	echo ok execlock-arm-asm; \
	: P326 on arm64: inlineorder with -inline 0 and 200; \
	for n in 0 200; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu max -inline $$n -Fu $(A64DIR) -o $(BUILDDIR)/inlineorder$$n-arm testdata/inlineorder.paslang; \
	  timeout 300 $(QEMU_A64) $(BUILDDIR)/inlineorder$$n-arm > $(BUILDDIR)/inlineorder$$n-arm.got; \
	  diff -u testdata/inlineorder.out $(BUILDDIR)/inlineorder$$n-arm.got; \
	done; \
	echo ok inlineorder-arm-inline; \
	: P336 on arm64: unrollctr with -inline 0 and 200; \
	for n in 0 200; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu max -inline $$n -Fu $(A64DIR) -o $(BUILDDIR)/unrollctr$$n-arm testdata/unrollctr.paslang; \
	  timeout 300 $(QEMU_A64) $(BUILDDIR)/unrollctr$$n-arm > $(BUILDDIR)/unrollctr$$n-arm.got; \
	  diff -u testdata/unrollctr.out $(BUILDDIR)/unrollctr$$n-arm.got; \
	done; \
	echo ok unrollctr-arm-inline; \
	: P614 on arm64: baseline and optimized ranges under both inline policies; \
	for cpu in base max; do for n in 0 40; do \
	  p=$(BUILDDIR)/unrollrange-$$cpu-$$n-arm; \
	  model=max; if [ "$$cpu" = base ]; then model=cortex-a53; fi; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -inline $$n -Fu $(A64DIR) -o $$p testdata/unrollrange.paslang; \
	  timeout 20 $(QEMU_A64) -cpu $$model $$p > $$p.got; diff -u testdata/unrollrange.out $$p.got; \
	  range_got=$$(timeout 20 $(QEMU_A64) -cpu $$model $$p huge-up); test "$$range_got" = "-9223372036854775808"; \
	  range_got=$$(timeout 20 $(QEMU_A64) -cpu $$model $$p huge-down); test "$$range_got" = "9223372036854775807"; \
	done; done; \
	echo ok unrollrange-arm-inline
	@set -e; \
	: P678 PBKDF2 independent bytes, CPU/inline selection and runtime roots; \
	python3 -I -B scripts/pbkdf2_model.py >$(BUILDDIR)/pbkdf2-oracle-arm.expected 2>$(BUILDDIR)/pbkdf2-oracle-arm.model.err; \
	test ! -s $(BUILDDIR)/pbkdf2-oracle-arm.model.err || { cat $(BUILDDIR)/pbkdf2-oracle-arm.model.err >&2; exit 1; }; \
	for pk_cpu in base max; do for pk_inl in 0 40; do \
	  pk_model=max; if [ "$$pk_cpu" = base ]; then pk_model=cortex-a53; fi; \
	  for pk_case in pbkdf2 pbkdf2bytes pbkdf2routines pbkdf2args pbkdf2oracle; do \
	    pk_bin=$(BUILDDIR)/$$pk_case-$$pk_cpu-$$pk_inl-arm; \
	    $(OUTDIR)/paslangc -target arm64 -cpu $$pk_cpu -inline $$pk_inl -Fu $(A64DIR) -o $$pk_bin testdata/$$pk_case.paslang >$$pk_bin.compile.out 2>$$pk_bin.compile.err || { pk_status=$$?; cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.compile.out && test ! -s $$pk_bin.compile.err || { cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit 1; }; \
	    pk_expected=testdata/$$pk_case.out; if [ "$$pk_case" = pbkdf2oracle ]; then pk_expected=$(BUILDDIR)/pbkdf2-oracle-arm.expected; fi; \
	    timeout 1800 $(QEMU_A64) -cpu $$pk_model $$pk_bin >$$pk_bin.got 2>$$pk_bin.err || { pk_status=$$?; cat $$pk_bin.got; cat $$pk_bin.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.err || { cat $$pk_bin.err >&2; exit 1; }; diff -u $$pk_expected $$pk_bin.got; \
	    PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 1800 $(QEMU_A64) -cpu $$pk_model $$pk_bin >$$pk_bin.gc.got 2>$$pk_bin.gc.err || { pk_status=$$?; cat $$pk_bin.gc.got; cat $$pk_bin.gc.err >&2; exit $$pk_status; }; \
	    test ! -s $$pk_bin.gc.err || { cat $$pk_bin.gc.err >&2; exit 1; }; diff -u $$pk_expected $$pk_bin.gc.got; \
	  done; \
	done; done; \
	: P678 invalid calls and reserved names are compile-only controls; \
	for pk_inl in 0 40; do for pk_case in missing extra password salt iterations keylen reservedsha1 reservedsha256; do \
	  pk_bin=$(BUILDDIR)/pbkdf2bad-$$pk_case-$$pk_inl-arm; rm -f "$$pk_bin"; pk_status=0; \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -inline $$pk_inl -Fu $(A64DIR) -o "$$pk_bin" "$(CURDIR)/testdata/pbkdf2bad/$$pk_case.paslang" >"$$pk_bin.out" 2>"$$pk_bin.err" || pk_status=$$?; \
	  test "$$pk_status" -eq 1 || { cat "$$pk_bin.out"; cat "$$pk_bin.err" >&2; exit 1; }; \
	  test ! -s "$$pk_bin.out" || { cat "$$pk_bin.out"; exit 1; }; \
	  test ! -e "$$pk_bin" && test ! -L "$$pk_bin" || { echo "$$pk_case: rejected source left an executable"; exit 1; }; \
	  printf 'paslangc: %s in %s\n' "$$(cat testdata/pbkdf2bad/$$pk_case.err)" "$(CURDIR)/testdata/pbkdf2bad/$$pk_case.paslang" >"$$pk_bin.expected.err"; \
	  diff -u "$$pk_bin.expected.err" "$$pk_bin.err"; \
	done; done; \
	: RFC 6070 long count once per CPU backend, separate from the short inline/GC matrix; \
	for pk_cpu in base max; do \
	  pk_model=max; if [ "$$pk_cpu" = base ]; then pk_model=cortex-a53; fi; \
	  pk_bin=$(BUILDDIR)/pbkdf2slow-$$pk_cpu-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$pk_cpu -inline 40 -Fu $(A64DIR) -o $$pk_bin testdata/pbkdf2slow.paslang >$$pk_bin.compile.out 2>$$pk_bin.compile.err || { pk_status=$$?; cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit $$pk_status; }; \
	  test ! -s $$pk_bin.compile.out && test ! -s $$pk_bin.compile.err || { cat $$pk_bin.compile.out; cat $$pk_bin.compile.err >&2; exit 1; }; \
	  timeout 1800 $(QEMU_A64) -cpu $$pk_model $$pk_bin >$$pk_bin.got 2>$$pk_bin.err || { pk_status=$$?; cat $$pk_bin.got; cat $$pk_bin.err >&2; exit $$pk_status; }; \
	  test ! -s $$pk_bin.err || { cat $$pk_bin.err >&2; exit 1; }; diff -u testdata/pbkdf2slow.out $$pk_bin.got; \
	done; \
	: typed FP constants and ordinal conversion boundaries under both inline policies; \
	for fp_cpu in base max; do for fp_inl in 0 40; do \
	  fp_model=max; if [ "$$fp_cpu" = base ]; then fp_model=cortex-a53; fi; \
	  for fp_case in fpbaselinedirectsingle fpbaselinedirectdouble fpbaselinenilarysingle fpbaselinenilarydouble fpconstant constfoldtypes chrboundary chrsideeffects charliteralconst typeargcore typeargdirectives typeargkeywords; do \
	    fp_bin=$(BUILDDIR)/$$fp_case-root-$$fp_cpu-$$fp_inl-arm; \
	    $(OUTDIR)/paslangc -target arm64 -cpu $$fp_cpu -inline $$fp_inl -Fu $(A64DIR) -o $$fp_bin testdata/$$fp_case.paslang >$$fp_bin.compile.out 2>$$fp_bin.compile.err || { fp_status=$$?; cat $$fp_bin.compile.out; cat $$fp_bin.compile.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.compile.out || { cat $$fp_bin.compile.out; exit 1; }; \
	    test ! -s $$fp_bin.compile.err || { cat $$fp_bin.compile.err >&2; exit 1; }; \
	    timeout 20 $(QEMU_A64) -cpu $$fp_model $$fp_bin >$$fp_bin.got 2>$$fp_bin.err || { fp_status=$$?; cat $$fp_bin.got; cat $$fp_bin.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.err || { cat $$fp_bin.err >&2; exit 1; }; \
	    diff -u testdata/$$fp_case.out $$fp_bin.got; \
	  done; \
	  for fp_case in fpbaselinenilarysingle fpbaselinenilarydouble; do \
	    fp_bin=$(BUILDDIR)/$$fp_case-root-$$fp_cpu-$$fp_inl-arm; \
	    timeout 20 $(QEMU_A64) -cpu $$fp_model $$fp_bin nested >$$fp_bin.nested.got 2>$$fp_bin.nested.err || { fp_status=$$?; cat $$fp_bin.nested.got; cat $$fp_bin.nested.err >&2; exit $$fp_status; }; \
	    test ! -s $$fp_bin.nested.err || { cat $$fp_bin.nested.err >&2; exit 1; }; \
	    diff -u testdata/$$fp_case.out $$fp_bin.nested.got; \
	  done; \
	done; done; \
	echo ok typed-fp-constants-arm; \
	: Char constants keep their range refusals before the runtime byte boundary; \
	for chr_inl in 0 40; do \
	  for chr_case in chr256 chrnegative chrexpression char256 integerchr ordchr chrtyped bodywritechr bodynestedchr bodynestedchar bodynegative bodyboolean bodyunreachable bodyordchr bodysucc bodycurrency bodysize bodyhigh bodyassignchr bodymakechan bodybitpos bodystaleord; do \
	    chr_bin=$(BUILDDIR)/$$chr_case-boundary-$$chr_inl-arm; \
	    chr_status=0; \
	    $(OUTDIR)/paslangc -target arm64 -cpu base -inline $$chr_inl -Fu $(A64DIR) -o $$chr_bin testdata/chrbad/$$chr_case.paslang >$$chr_bin.out 2>$$chr_bin.err || chr_status=$$?; \
	    test "$$chr_status" -eq 1 || { cat $$chr_bin.out; cat $$chr_bin.err >&2; echo "$$chr_case: expected compiler status 1, got $$chr_status"; exit 1; }; \
	    test ! -s $$chr_bin.out || { cat $$chr_bin.out; exit 1; }; \
	    grep -qF "$$(cat testdata/chrbad/$$chr_case.err)" $$chr_bin.err || { cat $$chr_bin.err >&2; exit 1; }; \
	  done; \
	done; \
	echo ok char-boundary-rejects-arm; \
	: P681 unit ownership and exactly one warning through lookahead; \
	for ta_cpu in base max; do for ta_inl in 0 40; do \
	  ta_model=max; if [ "$$ta_cpu" = base ]; then ta_model=cortex-a53; fi; \
	  ta_dir=$(BUILDDIR)/typearg-unit-arm-$$ta_cpu-$$ta_inl; mkdir -p $$ta_dir; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$ta_cpu -inline $$ta_inl -Fu $(A64DIR) -c -o $$ta_dir/typeargtypes "$(CURDIR)/testdata/units/typeargtypes.paslang" >$$ta_dir/compile.out 2>$$ta_dir/compile.err || { ta_status=$$?; cat $$ta_dir/compile.out; cat $$ta_dir/compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_dir/compile.out && test ! -s $$ta_dir/compile.err || { cat $$ta_dir/compile.out; cat $$ta_dir/compile.err >&2; exit 1; }; \
	  test -s $$ta_dir/typeargtypes.pi && test -s $$ta_dir/typeargtypes.o && test -s $$ta_dir/typeargtypes.s; \
	  ta_bin=$$ta_dir/typearguse; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$ta_cpu -inline $$ta_inl -Fu $$ta_dir -Fu $(A64DIR) -o $$ta_bin "$(CURDIR)/testdata/units/typearguse.paslang" >$$ta_bin.compile.out 2>$$ta_bin.compile.err || { ta_status=$$?; cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.compile.out && test ! -s $$ta_bin.compile.err || { cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit 1; }; \
	  timeout 20 $(QEMU_A64) -cpu $$ta_model $$ta_bin >$$ta_bin.got 2>$$ta_bin.err || { ta_status=$$?; cat $$ta_bin.got; cat $$ta_bin.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.err || { cat $$ta_bin.err >&2; exit 1; }; \
	  diff -u testdata/units/typearguse.out $$ta_bin.got; \
	  ta_bin=$(BUILDDIR)/typeargwarning-arm-$$ta_cpu-$$ta_inl; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$ta_cpu -inline $$ta_inl -Fu $(A64DIR) -o $$ta_bin "$(CURDIR)/testdata/typeargwarning.paslang" >$$ta_bin.compile.out 2>$$ta_bin.compile.err || { ta_status=$$?; cat $$ta_bin.compile.out; cat $$ta_bin.compile.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.compile.out || { cat $$ta_bin.compile.out; exit 1; }; \
	  printf 'paslangc: warning: type argument lookahead once at 9 in %s\n' "$(CURDIR)/testdata/typeargwarning.paslang" >$$ta_bin.expected.err; \
	  diff -u $$ta_bin.expected.err $$ta_bin.compile.err; \
	  timeout 20 $(QEMU_A64) -cpu $$ta_model $$ta_bin >$$ta_bin.got 2>$$ta_bin.err || { ta_status=$$?; cat $$ta_bin.got; cat $$ta_bin.err >&2; exit $$ta_status; }; \
	  test ! -s $$ta_bin.err || { cat $$ta_bin.err >&2; exit 1; }; \
	  diff -u testdata/typeargwarning.out $$ta_bin.got; \
	done; done; \
	: P681 invalid casts retain their ordinary conversion diagnostics; \
	for ta_inl in 0 40; do for ta_case in sizeofchar sizeofbyte sizeofinteger highchar highbyte highinteger lowchar lowbyte lowinteger highjson lowjson; do \
	  ta_bin=$(BUILDDIR)/typearg-$$ta_case-arm-$$ta_inl; rm -f $$ta_bin; ta_status=0; \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -inline $$ta_inl -Fu $(A64DIR) -o $$ta_bin "$(CURDIR)/testdata/typeargbad/$$ta_case.paslang" >$$ta_bin.out 2>$$ta_bin.err || ta_status=$$?; \
	  test "$$ta_status" -eq 1 || { cat $$ta_bin.out; cat $$ta_bin.err >&2; echo "$$ta_case: expected compiler status 1, got $$ta_status"; exit 1; }; \
	  test ! -s $$ta_bin.out || { cat $$ta_bin.out; exit 1; }; \
	  test ! -e $$ta_bin || { echo "$$ta_case: rejected source left an executable"; exit 1; }; \
	  printf 'paslangc: %s in %s\n' "$$(cat testdata/typeargbad/$$ta_case.err)" "$(CURDIR)/testdata/typeargbad/$$ta_case.paslang" >$$ta_bin.expected.err; \
	  diff -u $$ta_bin.expected.err $$ta_bin.err; \
	done; done; \
	echo ok type-arguments-arm; \
	$(OUTDIR)/paslangc -target arm64 -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/exprinline0-arm testdata/exprinline.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/exprinline0-arm > $(BUILDDIR)/exprinline0-arm.got; \
	diff -u testdata/exprinline.out $(BUILDDIR)/exprinline0-arm.got; \
	awk '/^p_f[.]0_7_branchy:/,/ret$$/' $(BUILDDIR)/exprinline-arm.s > $(BUILDDIR)/exprinline-branchy-arm.s; \
	grep -qE '^  csel x[0-9]+, x[0-9]+, x[0-9]+, lt$$' $(BUILDDIR)/exprinline-branchy-arm.s || { echo "exprinline-arm.s: Branchy is not a select on Less's compare"; exit 1; }; \
	if grep -q 'bl p_f[.]0_4_less\|cset' $(BUILDDIR)/exprinline-branchy-arm.s; then echo "exprinline-arm.s: Branchy calls Less or makes a Boolean"; exit 1; fi; \
	: the processor in the code on arm64, P261: the routines after the CPU neoverse-n1 directive say it, LSE is on for them, and the unit runs; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/cputune-ab testdata/cputune.paslang; \
	grep -q '^.arch_extension lse$$' $(BUILDDIR)/cputune-ab.s || { echo "cputune-ab.s: no LSE for the neoverse-n1 routines"; exit 1; }; \
	grep -F '/* p_f.0_6_lzfast: cpu ' $(BUILDDIR)/cputune-ab.s | grep -q 'atomics.*; tune neoverse-n1 \*/' || { echo "cputune-ab.s: LzFast does not say its processor"; exit 1; }; \
	grep -qF '; tune neoverse-v1 */' $(BUILDDIR)/cputune-ab.s || { echo "cputune-ab.s: Tuned does not say its tune"; exit 1; }; \
	awk '/^pas_main:/,/^\.section/' $(BUILDDIR)/cputune-ab.s | grep -q 'bl p_f[.]0_3_one$$' || { echo "cputune-ab.s: One, of another processor, went into the main block"; exit 1; }; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/cputune-ab > $(BUILDDIR)/cputune-ab.got; \
	diff -u testdata/cputune.out $(BUILDDIR)/cputune-ab.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base testdata/units/cpuu.paslang; \
	grep -qF '/* u_cpuu_init: cpu ' $(A64DIR)/cpuu.s || { echo "cpuu-arm.s: the initialization does not say its processor"; exit 1; }; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/cputuse-arm testdata/cputuse.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/cputuse-arm > $(BUILDDIR)/cputuse-arm.got; \
	diff -u testdata/cputuse.out $(BUILDDIR)/cputuse-arm.got
	@set -e; \
	echo "==== the base processor arm64 ===="; \
	for t in inotifylimits inotifyerrors selchannelindex selwalkerflow selvaluecapture selboundedwrite hashrange streamcopy hash1 tree1 store1 vectors bitwords set256 strwords strkern strcmpk cmpwords sysutils1 utf8kern jsonkern longslice rtlong memmove fillkern json1 jsoncanon hmacstream hashpieces hashpieces2 cipherkat cipherwyche x25519kat ed25519kat nistwyche nistsign rsawyche rsasign rsasigwyche; do \
	  $(OUTDIR)/paslangc -target arm64 -cpu base -o $(BUILDDIR)/$$t-arm-base testdata/$$t.paslang; \
	  timeout 120 $(QEMU_A64) $(BUILDDIR)/$$t-arm-base > $(BUILDDIR)/$$t-arm.bgot; \
	  diff -u testdata/$$t.out $(BUILDDIR)/$$t-arm.bgot; \
	done; \
	grep -q 'p_f[.]7_pashash12_passha256cpu' $(BUILDDIR)/hash1-arm.s; \
	grep -q 'p_f[.]7_pashash12_passha512cpu' $(BUILDDIR)/hash1-arm.s; \
	grep -q 'p_f[.]7_pashash18_passha256updatecpu' $(BUILDDIR)/hashpieces-arm.s; \
	if grep -q 'p_f[.]7_pashash18_passha256updatecpu' $(BUILDDIR)/hashpieces-arm-base.s; then echo "hashpieces-arm-base.s calls the SHA-256 body"; exit 1; fi; \
	grep -q 'p_f[.]7_pashash16_pashmacupdatecpu' $(BUILDDIR)/hashpieces2-arm.s; \
	if grep -q 'p_f[.]7_pashash16_pashmacupdatecpu' $(BUILDDIR)/hashpieces2-arm-base.s; then echo "hashpieces2-arm-base.s calls the SHA-256 body"; exit 1; fi; \
	if grep -q 'p_f[.]7_pashash12_passha256cpu' $(BUILDDIR)/hash1-arm-base.s; then echo "hash1-arm-base.s calls the SHA-256 body"; exit 1; fi; \
	: pastls for the base arm64 on qemu against Go crypto/tls and openssl s_server on the host, ChaCha20 first, P431; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/tlsinterop-arm testdata/tlsinterop.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/tlsdoc-arm testdata/tlsdoc.paslang; \
	if command -v go > /dev/null 2>&1; then \
	  (cd scripts/tlsoracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/tlsoracle .); \
	  sh scripts/tls_interop.sh go $(BUILDDIR)/tlsoracle $(BUILDDIR)/tlsinterop-arm $(QEMU_A64) $(BUILDDIR)/tlsdoc-arm > $(BUILDDIR)/tlsinterop-go-arm.got; \
	  diff -u testdata/tlsinterop-go-base.out $(BUILDDIR)/tlsinterop-go-arm.got; \
	fi; \
	if command -v openssl > /dev/null 2>&1; then \
	  sh scripts/tls_interop.sh openssl - $(BUILDDIR)/tlsinterop-arm $(QEMU_A64) > $(BUILDDIR)/tlsinterop-openssl-arm.got; \
	  diff -u testdata/tlsinterop-openssl-base.out $(BUILDDIR)/tlsinterop-openssl-arm.got; \
	fi; \
	: pashttp2 for the base arm64 on qemu against Go net/http on the host, P617; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/http2go-arm testdata/http2go.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -Fu $(A64DIR) -o $(BUILDDIR)/http2doc-arm testdata/http2doc.paslang; \
	if command -v go > /dev/null 2>&1; then \
	  (cd scripts/h2oracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/h2oracle .); \
	  sh scripts/http2_interop.sh $(BUILDDIR)/h2oracle $(BUILDDIR)/http2go-arm $(QEMU_A64) $(BUILDDIR)/http2doc-arm > $(BUILDDIR)/http2go-arm.got; \
	  diff -u testdata/http2go.out $(BUILDDIR)/http2go-arm.got; \
	fi; \
	if command -v nginx > /dev/null 2>&1; then \
	  sh scripts/http2_interop.sh nginx $(BUILDDIR)/http2go-arm $(QEMU_A64) > $(BUILDDIR)/http2nginx-arm.got; \
	  diff -u testdata/http2nginx.out $(BUILDDIR)/http2nginx-arm.got; \
	fi; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/httpflush-arm testdata/httpflush.paslang; \
	if command -v go > /dev/null 2>&1 && command -v curl > /dev/null 2>&1; then \
	  (cd scripts/flushoracle && GOCACHE=$(abspath $(BUILDDIR))/gocache GOFLAGS=-mod=mod go build -o $(abspath $(BUILDDIR))/flushoracle .); \
	  sh scripts/flush_interop.sh $(BUILDDIR)/httpflush-arm $(BUILDDIR)/flushoracle $(QEMU_A64) > $(BUILDDIR)/httpflushgo-arm.got; \
	  diff -u testdata/httpflushgo.out $(BUILDDIR)/httpflushgo-arm.got; \
	fi; \
	: pascipher at the arm64 level seals through aese and pmull, its base build through neither, P428; \
	grep -q 'aese v0.16b, v1.16b' '$(A64DIR)/$(LVL_A64)/pascipher.s'; \
	grep -qF 'aese v7.16b, v16.16b' '$(A64DIR)/$(LVL_A64)/pascipher.s'; \
	grep -q 'pmull2 v28.1q' '$(A64DIR)/$(LVL_A64)/pascipher.s'; \
	if grep -q 'aese v0\|pmull' $(A64DIR)/pascipher.s; then echo "pascipher's arm64 base build carries the crypto extension"; exit 1; fi; \
	echo ok cpu-base-arm; \
	: the json type on arm64, P203: every document of the oracle test as expect.txt holds it, the index and a byte at a time alike; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/jsoncheck-arm testdata/jsoncheck.paslang; \
	python3 -I scripts/check_json.py --qemu=$(QEMU_A64) $(BUILDDIR)/jsoncheck-arm -; \
	echo ok json-arm; \
	grep -q 'gctype TNode size 32 words 1 mask 0x0000000000000009' $(BUILDDIR)/gctypes-arm.s; \
	grep -q 'gctype TBox instance size 48 words 1 mask 0x000000000000000a' $(BUILDDIR)/gctypes-arm.s; \
	grep -A1 -x '  .quad v_pl' $(BUILDDIR)/gctypes-arm.s | grep -qx '  .quad 8'; \
	if grep -qx '  .quad v_total' $(BUILDDIR)/gctypes-arm.s; then echo "gctypes-arm.s lists v_total, which holds no pointer, as a root"; exit 1; fi; \
	echo ok gctypes-descriptors-arm; \
	echo "==== stdin arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/readlines-arm testdata/readlines.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/readlines-arm < testdata/readlines.in > $(BUILDDIR)/readlines-arm.got; \
	diff -u testdata/readlines.out $(BUILDDIR)/readlines-arm.got; \
	(sleep 0.05; head -c 3000 testdata/readlines.in; sleep 0.05; tail -c +3001 testdata/readlines.in) | timeout 60 python3 scripts/nonblocking.py $(QEMU_A64) $(BUILDDIR)/readlines-arm > $(BUILDDIR)/readlines-arm.got; \
	diff -u testdata/readlines.out $(BUILDDIR)/readlines-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/spurwake-arm testdata/spurwake.paslang; \
	(sleep 0.5; printf 'x\n'; head -c 100000 /dev/zero | tr '\0' y) | timeout 60 $(QEMU_A64) $(BUILDDIR)/spurwake-arm > $(BUILDDIR)/spurwake-arm.got; \
	diff -u testdata/spurwake.out $(BUILDDIR)/spurwake-arm.got; \
	(sleep 0.5; printf 'x\n'; head -c 100000 /dev/zero | tr '\0' y) | timeout 60 python3 scripts/nonblocking.py $(QEMU_A64) $(BUILDDIR)/spurwake-arm > $(BUILDDIR)/spurwake-arm.got; \
	diff -u testdata/spurwake.out $(BUILDDIR)/spurwake-arm.got; \
	mkdir -p $(BUILDDIR)/p665; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/p665/eofcopy-arm testdata/eofcopy.paslang; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/p665/eofpark-arm testdata/eofpark.paslang; \
	sh scripts/eofinputs.sh $(BUILDDIR)/p665 $(QEMU_A64) -arm; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/p665/readchunks-arm testdata/readchunks.paslang; \
	python3 -I scripts/check_readchunks.py $(QEMU_A64) $(BUILDDIR)/p665/readchunks-arm; \
	echo ok stdin-arm; \
	echo "==== collector arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/gcoff-arm testdata/gcoff.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/gcoff-arm > $(BUILDDIR)/gcoff-arm.got; \
	diff -u testdata/gcoff.out $(BUILDDIR)/gcoff-arm.got; \
	PASLANG_GC=off timeout 300 $(QEMU_A64) $(BUILDDIR)/gcoff-arm > $(BUILDDIR)/gcoff-arm.got; \
	diff -u testdata/gcoff-off.out $(BUILDDIR)/gcoff-arm.got; \
	PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 600 $(QEMU_A64) $(BUILDDIR)/gcbasic-arm > $(BUILDDIR)/gcbasic-arm.got; \
	diff -u testdata/gcbasic.out $(BUILDDIR)/gcbasic-arm.got; \
	PASLANG_GCSTRESS=5 PASLANG_GCPOISON=1 timeout 600 $(QEMU_A64) $(BUILDDIR)/mapsplit-arm > $(BUILDDIR)/mapsplit-arm.got; \
	diff -u testdata/mapsplit.out $(BUILDDIR)/mapsplit-arm.got; \
	echo ok collector-arm; \
	echo "==== stack maps arm64 ===="; \
	python3 -I scripts/check_gc_golden.py --arch arm64 --build "$(BUILDDIR)" --qemu "$(QEMU_A64)" $(GOLDEN_A64); \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/gcwatchhang-arm testdata/gcwatchhang.paslang; \
	if timeout 15 python3 -I scripts/check_gc_golden.py --arch arm64 --build "$(BUILDDIR)" --qemu "$(QEMU_A64)" --limit 3 gcwatchhang > $(BUILDDIR)/gcwatchhang-arm.log 2>&1; then \
	  echo "the arm64 GC watchdog accepted its hanging fixture"; exit 1; \
	else status=$$?; if [ "$$status" -ne 124 ]; then cat $(BUILDDIR)/gcwatchhang-arm.log >&2; exit 1; fi; fi; \
	grep -q -x -F "arm64/gcwatchhang timed out after 3 seconds" $(BUILDDIR)/gcwatchhang-arm.log; \
	grep -q -E "^thread [0-9]+: state .*wchan " $(BUILDDIR)/gcwatchhang-arm.log; \
	grep -q -x -F "GC watchdog fixture is waiting" $(BUILDDIR)/gcwatchhang-arm.log; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=1 PASLANG_GCPOISON=1 timeout 600 $(QEMU_A64) $(BUILDDIR)/stackmap-arm > $(BUILDDIR)/stackmap-arm.vgot; \
	diff -u testdata/stackmap.out $(BUILDDIR)/stackmap-arm.vgot; \
	echo ok stackmaps-arm; \
	echo "==== parallel mark arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/parmark-arm testdata/parmark.paslang; \
	for w in "" "" PASLANG_GCWORKERS=1 PASLANG_GCWORKERS=2 "PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1" "PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1"; do \
	  env $$w timeout 600 $(QEMU_A64) $(BUILDDIR)/parmark-arm > $(BUILDDIR)/parmark-arm.got; \
	  diff -u testdata/parmark.out $(BUILDDIR)/parmark-arm.got; \
	done; \
	echo ok parmark-arm; \
	: P337 on arm64: every M a capped cycle may mark with marks; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/gcwake-arm testdata/gcwake.paslang; \
	for w in PASLANG_GCWORKERS=2 PASLANG_GCWORKERS=4; do \
	  env $$w timeout 600 $(QEMU_A64) $(BUILDDIR)/gcwake-arm > $(BUILDDIR)/gcwake-arm.got; \
	  diff -u testdata/gcwake.out $(BUILDDIR)/gcwake-arm.got; \
	done; \
	echo ok gcwake-arm; \
	echo "==== dirlist arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/dirlist-arm testdata/dirlist.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/dirlist-arm > $(BUILDDIR)/dirlist-arm.got; \
	diff -u testdata/dirlist.out $(BUILDDIR)/dirlist-arm.got; \
	echo ok dirlist-arm; \
	echo "==== lazy Ms arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/lazym-arm testdata/lazym.paslang; \
	for w in "" PASLANG_GCWORKERS=1; do \
	  env $$w timeout 300 $(QEMU_A64) $(BUILDDIR)/lazym-arm > $(BUILDDIR)/lazym-arm.got; \
	  diff -u testdata/lazym.out $(BUILDDIR)/lazym-arm.got; \
	done; \
	echo ok lazym-arm; \
	echo "==== idle mark workers arm64 (P219) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/markidle-arm testdata/markidle.paslang; \
	for w in "" PASLANG_GC=off PASLANG_GCWORKERS=1; do \
	  env $$w timeout 600 $(QEMU_A64) $(BUILDDIR)/markidle-arm > $(BUILDDIR)/markidle-arm.got; \
	  diff -u testdata/markidle.out $(BUILDDIR)/markidle-arm.got; \
	done; \
	taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/markidle-arm > $(BUILDDIR)/markidle-arm.got; \
	diff -u testdata/markidle.out $(BUILDDIR)/markidle-arm.got; \
	echo ok markidle-arm; \
	echo "==== a kernel's calls give way arm64 (P269) ===="; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -o $(BUILDDIR)/utf8slice-arm testdata/utf8slice.paslang; \
	taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/utf8slice-arm > $(BUILDDIR)/utf8slice-arm.got; \
	diff -u testdata/utf8slice.out $(BUILDDIR)/utf8slice-arm.got; \
	echo ok utf8slice-arm; \
	echo "==== the core units' kernels give way arm64 (P270) ===="; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -o $(BUILDDIR)/kernslice-arm testdata/kernslice.paslang; \
	taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/kernslice-arm all > $(BUILDDIR)/kernslice-arm.got; \
	diff -u testdata/kernslice.out $(BUILDDIR)/kernslice-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -o $(BUILDDIR)/kernslice-armb testdata/kernslice.paslang; \
	taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/kernslice-armb str > $(BUILDDIR)/kernslice-armb.got; \
	head -n 7 testdata/kernslice.out | diff -u - $(BUILDDIR)/kernslice-armb.got; \
	echo ok kernslice-arm; \
	echo "==== the runtime's copies, clears, comparisons and hashes give way arm64 (P271) ===="; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -o $(BUILDDIR)/rtslice-arm testdata/rtslice.paslang; \
	PASLANG_GC=20000 taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/rtslice-arm > $(BUILDDIR)/rtslice-arm.got; \
	diff -u testdata/rtslice.out $(BUILDDIR)/rtslice-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -o $(BUILDDIR)/rtslice-armb testdata/rtslice.paslang; \
	PASLANG_GC=20000 taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/rtslice-armb > $(BUILDDIR)/rtslice-armb.got; \
	diff -u testdata/rtslice.out $(BUILDDIR)/rtslice-armb.got; \
	echo ok rtslice-arm; \
	echo "==== DC ZVA on a processor -cpu names (P273) ===="; \
	$(OUTDIR)/paslangc -target arm64 -cpu neoverse-n1 -o $(BUILDDIR)/fillkern-n1 testdata/fillkern.paslang; \
	grep -q 'dc zva' $(BUILDDIR)/fillkern-n1.s || { echo "fillkern-n1.s has no dc zva"; exit 1; }; \
	if grep -q 'dc zva' $(BUILDDIR)/fillkern-arm.s; then echo "fillkern-arm.s, compiled for max, has dc zva"; exit 1; fi; \
	timeout 300 $(QEMU_A64) -cpu neoverse-n1 $(BUILDDIR)/fillkern-n1 > $(BUILDDIR)/fillkern-n1.got; \
	diff -u testdata/fillkern.out $(BUILDDIR)/fillkern-n1.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 600 $(QEMU_A64) -cpu neoverse-v1 $(BUILDDIR)/fillkern-n1 > $(BUILDDIR)/fillkern-n1.got; \
	diff -u testdata/fillkern.out $(BUILDDIR)/fillkern-n1.got; \
	if timeout 60 $(QEMU_A64) -cpu a64fx $(BUILDDIR)/fillkern-n1 > $(BUILDDIR)/fillkern-a64fx.got 2>&1; then echo "fillkern-n1 ran on a64fx"; exit 1; fi; \
	grep -qx 'paslang: compiled for neoverse-n1, whose DC ZVA zeroes 64 bytes; this processor reads DCZID_EL0 6' $(BUILDDIR)/fillkern-a64fx.got || { cat $(BUILDDIR)/fillkern-a64fx.got; exit 1; }; \
	echo ok zva-arm; \
	echo "==== alloc bits arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/allocbits-arm testdata/allocbits.paslang; \
	for w in "" PASLANG_GCPOISON=1 "PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1" "PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=50 PASLANG_GCPOISON=1" PASLANG_GC=off; do \
	  env $$w timeout 600 $(QEMU_A64) $(BUILDDIR)/allocbits-arm > $(BUILDDIR)/allocbits-arm.got; \
	  diff -u testdata/allocbits.out $(BUILDDIR)/allocbits-arm.got; \
	done; \
	echo ok allocbits-arm; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/ownedcopy-arm testdata/ownedcopy.paslang; \
	PASLANG_MAXPROCS=1 PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 timeout 90 $(QEMU_A64) $(BUILDDIR)/ownedcopy-arm > $(BUILDDIR)/ownedcopy-arm.got; \
	diff -u testdata/ownedcopy.out $(BUILDDIR)/ownedcopy-arm.got; \
	echo ok ownedcopy-arm; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/stringalloc-arm testdata/stringalloc.paslang; \
	PASLANG_MAXPROCS=1 PASLANG_GCVERIFY=1 PASLANG_GCPOISON=1 timeout 90 $(QEMU_A64) $(BUILDDIR)/stringalloc-arm > $(BUILDDIR)/stringalloc-arm.got; \
	diff -u testdata/stringalloc.out $(BUILDDIR)/stringalloc-arm.got; \
	echo ok stringalloc-arm; \
	rm -f $(BUILDDIR)/fh.txt; \
	echo "==== busy arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/busy-arm testdata/busy.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/busy-arm > $(BUILDDIR)/busy-arm.got; \
	diff -u testdata/busy.out $(BUILDDIR)/busy-arm.got; \
	echo ok busy-arm; \
	echo "==== spawnrace arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/spawnrace-arm testdata/spawnrace.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/spawnrace-arm > $(BUILDDIR)/spawnrace-arm.got; \
	diff -u testdata/spawnrace.out $(BUILDDIR)/spawnrace-arm.got; \
	echo ok spawnrace-arm; \
	echo "==== idlerace arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/idlerace-arm testdata/idlerace.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/idlerace-arm > $(BUILDDIR)/idlerace-arm.got; \
	diff -u testdata/idlerace.out $(BUILDDIR)/idlerace-arm.got; \
	echo ok idlerace-arm; \
	echo "==== mutexfair arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/mutexfair-arm testdata/mutexfair.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/mutexfair-arm > $(BUILDDIR)/mutexfair-arm.got; \
	diff -u testdata/mutexfair.out $(BUILDDIR)/mutexfair-arm.got; \
	echo ok mutexfair-arm; \
	echo "==== lockpreempt arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/lockpreempt-arm testdata/lockpreempt.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/lockpreempt-arm > $(BUILDDIR)/lockpreempt-arm.got; \
	diff -u testdata/lockpreempt.out $(BUILDDIR)/lockpreempt-arm.got; \
	echo ok lockpreempt-arm; \
	echo "==== parkrace arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/parkrace-arm testdata/parkrace.paslang; \
	timeout 180 $(QEMU_A64) $(BUILDDIR)/parkrace-arm > $(BUILDDIR)/parkrace-arm.got; \
	diff -u testdata/parkrace.out $(BUILDDIR)/parkrace-arm.got; \
	echo ok parkrace-arm; \
	echo "==== sortunit arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/sortunit-arm testdata/sortunit.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/sortunit-arm > $(BUILDDIR)/sortunit-arm.got; \
	diff -u testdata/sortunit.out $(BUILDDIR)/sortunit-arm.got; \
	echo ok sortunit-arm; \
	echo "==== randunit arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/randunit-arm testdata/randunit.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/randunit-arm > $(BUILDDIR)/randunit-arm.got; \
	diff -u testdata/randunit.out $(BUILDDIR)/randunit-arm.got; \
	echo ok randunit-arm; \
	echo "==== filehandle arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/filehandle-arm testdata/filehandle.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/filehandle-arm > $(BUILDDIR)/filehandle-arm.got; \
	diff -u testdata/filehandle.out $(BUILDDIR)/filehandle-arm.got; \
	echo ok filehandle-arm; \
	echo "==== timeunit arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/timeunit-arm testdata/timeunit.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/timeunit-arm > $(BUILDDIR)/timeunit-arm.got; \
	diff -u testdata/timeunit.out $(BUILDDIR)/timeunit-arm.got; \
	echo ok timeunit-arm; \
	echo "==== nilmap arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/nilmap-arm testdata/nilmap.paslang; \
	set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/nilmap-arm > $(BUILDDIR)/nilmap-arm.got 2> $(BUILDDIR)/nilmap-arm.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/nilmap.out $(BUILDDIR)/nilmap-arm.got; \
	grep -q 'paslang: nil map' $(BUILDDIR)/nilmap-arm.err; \
	echo ok nilmap-arm; \
	echo "==== wgneg arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/wgneg-arm testdata/wgneg.paslang; \
	set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/wgneg-arm > $(BUILDDIR)/wgneg-arm.got 2> $(BUILDDIR)/wgneg-arm.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/wgneg.out $(BUILDDIR)/wgneg-arm.got; \
	grep -q 'paslang: negative waitgroup counter' $(BUILDDIR)/wgneg-arm.err; \
	echo ok wgneg-arm; \
	echo "==== unlockfree arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/unlockfree-arm testdata/unlockfree.paslang; \
	set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/unlockfree-arm > $(BUILDDIR)/unlockfree-arm.got 2> $(BUILDDIR)/unlockfree-arm.err; rc=$$?; set -e; \
	test $$rc -eq 1; \
	diff -u testdata/unlockfree.out $(BUILDDIR)/unlockfree-arm.got; \
	grep -q 'paslang: unlock of an unlocked mutex' $(BUILDDIR)/unlockfree-arm.err; \
	echo ok unlockfree-arm; \
	echo "==== fatal arm64 ===="; \
	for t in divzero nilptr deep oom closed divloop bstatic bslice bstring bneg bempty bloop bref bnested bconst bstrcall bsame bslicereg bversion bslicehi bviewneg rrtrunc rrround rrfloor rrceil qtrunc qsqrt bitchk bitneg bitpool bitfield bitstr bitempty bitrec bitcall bitslice viewstr blkstr divover divzero128 funnelstr funnelslice mainraise raiseobj setelem setincl svneg svnil svmark svwrap exprarg leafnil bmaskwide bmodneg bmaskone bforpast bvarctr bnestctr bsumstat bsumdyn bsumneg bkeepfirst bkeepmoved bkeepstat bkeepshrunk brunlen brunloc divfirst idxline nilline bflatidx bflatpush nilblk nilbig nilzero nildest nilmeth elemidx jsonbusy jsonrbusy jsonwbusy divcall faultbare faultfin faultpas faultasm faultspin bconstleft nilbare nilasm nilspin nilcall nilasmtop niljump libstay libcut chselect chwaited chtwice chnil chcap chbare; do \
	  $(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/fatal_$$t-arm testdata/fatal/$$t.paslang; \
	  set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/fatal_$$t-arm > $(BUILDDIR)/fatal_$$t-arm.got 2> $(BUILDDIR)/fatal_$$t-arm.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t-arm.got; \
	done; \
	grep -q 'paslang: integer divide by zero at line 11' $(BUILDDIR)/fatal_divzero-arm.err; \
	grep -q 'paslang: integer divide by zero at line 15' $(BUILDDIR)/fatal_divfirst-arm.err; \
	grep -q 'paslang: integer divide by zero at line 17' $(BUILDDIR)/fatal_divcall-arm.err; \
	grep -q 'paslang: index 12 out of range \[0..9\] at line 15' $(BUILDDIR)/fatal_idxline-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 20' $(BUILDDIR)/fatal_nilline-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nilblk-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nilbig-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 17' $(BUILDDIR)/fatal_nilzero-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 19' $(BUILDDIR)/fatal_nildest-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 13' $(BUILDDIR)/fatal_nilmeth-arm.err; \
	grep -q 'paslang: index 9 out of range \[0..7\] at line 20' $(BUILDDIR)/fatal_elemidx-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 16' $(BUILDDIR)/fatal_nilptr-arm.err; \
	grep -q 'paslang: nil pointer dereference at line 14' $(BUILDDIR)/fatal_leafnil-arm.err; \
	grep -q 'paslang: index 100 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bmaskwide-arm.err; \
	grep -q 'paslang: index -5 out of range \[0..63\] at line 12' $(BUILDDIR)/fatal_bmodneg-arm.err; \
	grep -q 'paslang: index 64 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bmaskone-arm.err; \
	grep -q 'paslang: index 64 out of range \[0..63\] at line 11' $(BUILDDIR)/fatal_bforpast-arm.err; \
	grep -q 'paslang: index 50 out of range \[0..9\] at line 20' $(BUILDDIR)/fatal_bvarctr-arm.err; \
	grep -q 'paslang: index 50 out of range \[0..9\] at line 21' $(BUILDDIR)/fatal_bnestctr-arm.err; \
	grep -q 'paslang: index 65 out of range \[1..64\] at line 15' $(BUILDDIR)/fatal_bsumstat-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 14' $(BUILDDIR)/fatal_bsumdyn-arm.err; \
	grep -q 'paslang: index -4 out of range \[-3..20\] at line 17' $(BUILDDIR)/fatal_bsumneg-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 17' $(BUILDDIR)/fatal_bkeepfirst-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 20' $(BUILDDIR)/fatal_bkeepmoved-arm.err; \
	grep -q 'paslang: index 9 out of range \[1..8\] at line 20' $(BUILDDIR)/fatal_bkeepstat-arm.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 15' $(BUILDDIR)/fatal_bkeepshrunk-arm.err; \
	grep -q 'paslang: index 30 out of range \[0..29\] at line 15' $(BUILDDIR)/fatal_brunlen-arm.err; \
	grep -q 'paslang: index 1500 out of range \[0..1499\] at line 17' $(BUILDDIR)/fatal_brunloc-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 11' $(BUILDDIR)/fatal_bflatidx-arm.err; \
	grep -q 'paslang: index -1 out of range \[0..9\] at line 14' $(BUILDDIR)/fatal_bflatpush-arm.err; \
	grep -q 'paslang: stack overflow at line 12' $(BUILDDIR)/fatal_deep-arm.err; \
	grep -q 'paslang: out of memory: [0-9][0-9]* MiB mapped' $(BUILDDIR)/fatal_oom-arm.err; \
	grep -q 'paslang: send on closed channel at line 11' $(BUILDDIR)/fatal_closed-arm.err; \
	for t in mainraise raiseobj; do \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/fatal_$$t-arm worker > $(BUILDDIR)/fatal_$$t-arm.worker.got 2> $(BUILDDIR)/fatal_$$t-arm.worker.err; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t-arm.worker.got; \
	done; \
	grep -q '^paslang: uncaught raise in the main routine, raised at line 23$$' $(BUILDDIR)/fatal_mainraise-arm.err; \
	grep -q '^paslang: uncaught raise in a routine, which ends alone, raised at line 12$$' $(BUILDDIR)/fatal_mainraise-arm.worker.err; \
	grep -q '^paslang: uncaught raise in a routine, which ends alone: EOops, raised at line 18$$' $(BUILDDIR)/fatal_raiseobj-arm.worker.err; \
	grep -q '^paslang: uncaught raise in the main routine: EOops, raised at line 29$$' $(BUILDDIR)/fatal_raiseobj-arm.err; \
	grep -q 'paslang: set element 300 out of range \[0..255\] at line 16' $(BUILDDIR)/fatal_setelem-arm.err; \
	grep -q 'paslang: set element 1 out of range \[2..7\] at line 16' $(BUILDDIR)/fatal_setincl-arm.err; \
	grep -q 'paslang: integer divide by zero at line 13' $(BUILDDIR)/fatal_divloop-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..4\] at line 11' $(BUILDDIR)/fatal_bstatic-arm.err; \
	grep -q 'paslang: index 9 out of range \[0..4\] at line 17' $(BUILDDIR)/fatal_exprarg-arm.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 13' $(BUILDDIR)/fatal_bslice-arm.err; \
	grep -q 'paslang: index 3 out of range \[0..2\] at line 14' $(BUILDDIR)/fatal_bsame-arm.err; \
	grep -q 'paslang: index 5 out of range \[0..4\] at line 15' $(BUILDDIR)/fatal_bslicereg-arm.err; \
	grep -q 'paslang: index 2500 out of range \[0..2499\] at line 15' $(BUILDDIR)/fatal_bversion-arm.err; \
	grep -q 'paslang: index 9 out of range \[0..4\] at line 12' $(BUILDDIR)/fatal_bslicehi-arm.err; \
	grep -q 'paslang: index -2 out of range \[0..9223372036854775807\] at line 12' $(BUILDDIR)/fatal_bviewneg-arm.err; \
	for t in rrtrunc rrround rrfloor rrceil qtrunc; do \
	  grep -q 'paslang: real out of integer range at line 11' $(BUILDDIR)/fatal_$$t-arm.err; \
	done; \
	grep -q 'paslang: sqrt domain at line 10' $(BUILDDIR)/fatal_qsqrt-arm.err; \
	grep -q 'paslang: index 0 out of range \[1..3\] at line 12' $(BUILDDIR)/fatal_bstring-arm.err; \
	grep -q 'paslang: index -5 out of range \[-3..3\] at line 12' $(BUILDDIR)/fatal_bneg-arm.err; \
	grep -q 'paslang: bit 8 out of range \[0..7\] at line 12' $(BUILDDIR)/fatal_bitchk-arm.err; \
	grep -q 'paslang: bit -1 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_bitneg-arm.err; \
	grep -q 'paslang: bit 32 out of range \[0..31\] at line 14' $(BUILDDIR)/fatal_bitpool-arm.err; \
	grep -q 'paslang: bit 25 out of range \[0..24\] at line 13' $(BUILDDIR)/fatal_bitfield-arm.err; \
	grep -q 'paslang: bit 16 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_bitstr-arm.err; \
	grep -q 'paslang: bit 0 out of range \[0..-1\] at line 12' $(BUILDDIR)/fatal_bitempty-arm.err; \
	grep -q 'paslang: bit 64 out of range \[0..63\] at line 12' $(BUILDDIR)/fatal_bitrec-arm.err; \
	grep -q 'paslang: bit 70 out of range \[0..63\] at line 15' $(BUILDDIR)/fatal_bitcall-arm.err; \
	grep -q 'paslang: bit 33 out of range \[0..31\] at line 13' $(BUILDDIR)/fatal_bitslice-arm.err; \
	grep -q 'paslang: bit 31 out of range \[0..15\] at line 12' $(BUILDDIR)/fatal_viewstr-arm.err; \
	grep -q 'paslang: logic on 3 and 4 bytes at line 11' $(BUILDDIR)/fatal_blkstr-arm.err; \
	grep -q 'paslang: a funnel of 3 and 4 bytes at line 11' $(BUILDDIR)/fatal_funnelstr-arm.err; \
	grep -q 'paslang: a funnel of 4 and 6 bytes at line 12' $(BUILDDIR)/fatal_funnelslice-arm.err; \
	grep -q 'paslang: 128-bit division overflow at line 10' $(BUILDDIR)/fatal_divover-arm.err; \
	grep -q 'paslang: integer divide by zero at line 10' $(BUILDDIR)/fatal_divzero128-arm.err; \
	grep -q 'paslang: index 0 out of range \[0..-1\] at line 11' $(BUILDDIR)/fatal_bempty-arm.err; \
	grep -q 'paslang: index 10 out of range \[0..9\] at line 15' $(BUILDDIR)/fatal_bloop-arm.err; \
	grep -q 'paslang: index 7 out of range \[1..3\] at line 6' $(BUILDDIR)/fatal_bref-arm.err; \
	grep -q 'paslang: index 5 out of range \[0..1\] at line 13' $(BUILDDIR)/fatal_bnested-arm.err; \
	grep -q 'paslang: index 7 out of range \[0..4\] at line 10' $(BUILDDIR)/fatal_bconst-arm.err; \
	grep -q 'paslang: concurrent json builder use' $(BUILDDIR)/fatal_jsonbusy-arm.err; \
	grep -q 'paslang: concurrent json reader use' $(BUILDDIR)/fatal_jsonrbusy-arm.err; \
	grep -q 'paslang: concurrent json writer use' $(BUILDDIR)/fatal_jsonwbusy-arm.err; \
	grep -q 'paslang: index 4 out of range \[1..3\] at line 16' $(BUILDDIR)/fatal_bstrcall-arm.err; \
	grep -q '^paslang: string view length -2 out of range at line 15$$' $(BUILDDIR)/fatal_svneg-arm.err; \
	grep -q '^paslang: string view of nil with length 3 at line 12$$' $(BUILDDIR)/fatal_svnil-arm.err; \
	grep -q '^paslang: string view over bytes not marked shared at line 14$$' $(BUILDDIR)/fatal_svmark-arm.err; \
	grep -q '^paslang: string view length 16 out of range at line 12$$' $(BUILDDIR)/fatal_svwrap-arm.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 13$$' $(BUILDDIR)/fatal_faultbare-arm.err; \
	grep -q '^finally ran$$' $(BUILDDIR)/fatal_faultfin-arm.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 17$$' $(BUILDDIR)/fatal_faultfin-arm.err; \
	grep -q '^finally ran$$' $(BUILDDIR)/fatal_faultpas-arm.err; \
	grep -q '^paslang: integer divide by zero at line 21$$' $(BUILDDIR)/fatal_faultpas-arm.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 23$$' $(BUILDDIR)/fatal_faultasm-arm.err; \
	grep -q '^paslang: index 5 out of range \[0..4\] at line 21$$' $(BUILDDIR)/fatal_faultspin-arm.err; \
	grep -q '^paslang: index 8 out of range \[0..4\] at line 21$$' $(BUILDDIR)/fatal_bconstleft-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 19$$' $(BUILDDIR)/fatal_nilbare-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 23$$' $(BUILDDIR)/fatal_nilasm-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 25$$' $(BUILDDIR)/fatal_nilspin-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 20$$' $(BUILDDIR)/fatal_nilcall-arm.err; \
	grep -q '^paslang: nil pointer dereference at line 28$$' $(BUILDDIR)/fatal_nilasmtop-arm.err; \
	grep -q '^paslang: nil pointer dereference$$' $(BUILDDIR)/fatal_niljump-arm.err; \
	grep -q '^paslang: unlock of an unlocked mutex at line 18$$' $(BUILDDIR)/fatal_libstay-arm.err; \
	: P583: the failures of a channel with no SysUtils, each with the line of its statement; \
	grep -q '^paslang: send on closed channel at line 14$$' $(BUILDDIR)/fatal_chselect-arm.err; \
	grep -q '^paslang: send on closed channel at line 19$$' $(BUILDDIR)/fatal_chwaited-arm.err; \
	grep -q '^paslang: close of closed channel at line 11$$' $(BUILDDIR)/fatal_chtwice-arm.err; \
	grep -q '^paslang: close of nil channel at line 10$$' $(BUILDDIR)/fatal_chnil-arm.err; \
	grep -q '^paslang: channel capacity -3 out of range at line 12$$' $(BUILDDIR)/fatal_chcap-arm.err; \
	grep -q '^paslang: send on closed channel at line 13$$' $(BUILDDIR)/fatal_chbare-arm.err; \
	grep -q '^paslang: store open /nonexistent-paslang-dir/\(0123456789\)\{21\} at line 24$$' $(BUILDDIR)/fatal_libcut-arm.err; \
	echo ok fatal-arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/brokenpipe_die-arm testdata/brokenpipe.paslang; \
	(set +e; $(QEMU_A64) $(BUILDDIR)/brokenpipe_die-arm out; echo $$? > $(BUILDDIR)/brokenpipe_out-arm.rc) | head -c 1 > /dev/null; \
	(set +e; $(QEMU_A64) $(BUILDDIR)/brokenpipe_die-arm err; echo $$? > $(BUILDDIR)/brokenpipe_err-arm.rc) 2>&1 > /dev/null | head -c 1 > /dev/null; \
	test "`cat $(BUILDDIR)/brokenpipe_out-arm.rc` `cat $(BUILDDIR)/brokenpipe_err-arm.rc`" = "141 141"; \
	echo ok brokenpipe-arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/jsonpark1-arm testdata/jsonpark.paslang; \
	taskset -c 0 timeout 600 $(QEMU_A64) $(BUILDDIR)/jsonpark1-arm > $(BUILDDIR)/jsonpark1-arm.got; \
	diff -u testdata/jsonpark.out $(BUILDDIR)/jsonpark1-arm.got; \
	echo ok jsonpark-arm; \
	echo "==== deadlock arm64 ===="; \
	for t in dlrecv dlsend dlcycle dlmutex dlmain dlselect dlnil dlnilsel dlbg; do \
	  $(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/fatal_$$t-arm testdata/fatal/$$t.paslang; \
	  set +e; timeout 60 $(QEMU_A64) $(BUILDDIR)/fatal_$$t-arm > $(BUILDDIR)/fatal_$$t-arm.got 2> $(BUILDDIR)/fatal_$$t-arm.err; rc=$$?; set -e; \
	  test $$rc -eq 1; \
	  diff -u testdata/fatal/expected.out $(BUILDDIR)/fatal_$$t-arm.got; \
	  grep -q '^paslang: all routines are asleep: deadlock$$' $(BUILDDIR)/fatal_$$t-arm.err; \
	done; \
	echo ok deadlock-arm; \
	echo "==== examples arm64 ===="; \
	for t in hello values control routines varargs records scopedtypes classes registry helpers convert report money signatures systemerrors boundedfiles filemetadata directories paths environments processes temporaryresources systempaths textbuilding textencoding textbuffers valuehelpers identifiers generics errors excobjects bank concurrent blockedio fanin maps sync wordcount strings maths narrow pointers single quad bits rotations carry bigrot bitfields wide atomics views vectors machine assembly hashes blockcheck closures slices properties cleanup pipeline kvstore sorting timeout digest bitmap trees dates jsonread jsonwrite jsonlang jsonbind jsonunbind jsonstream; do \
	  $(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/ex_$$t-arm examples/$$t.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/ex_$$t-arm > $(BUILDDIR)/ex_$$t-arm.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t-arm.got; \
	done; \
	for t in clock shared tickets; do \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/ex_$$t-arm examples/$$t.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/ex_$$t-arm > $(BUILDDIR)/ex_$$t-arm.got; \
	  diff -u examples/$$t.out $(BUILDDIR)/ex_$$t-arm.got; \
	done; \
	for t in cond once readwrite who workers squares answers reads; do \
	  $(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/ex_$$t-arm examples/pasroutines/$$t.paslang; \
	  timeout 60 $(QEMU_A64) $(BUILDDIR)/ex_$$t-arm > $(BUILDDIR)/ex_$$t-arm.got; \
	  diff -u examples/pasroutines/$$t.out $(BUILDDIR)/ex_$$t-arm.got; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/ex_lines-arm examples/pasroutines/lines.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/ex_lines-arm | sort > $(BUILDDIR)/ex_lines-arm.got; \
	diff -u examples/pasroutines/lines.out $(BUILDDIR)/ex_lines-arm.got; \
	$(OUTDIR)/paslangc -target arm64 examples/units/geometry.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/ex_usegeom-arm examples/units/usegeom.paslang; \
	timeout 60 $(QEMU_A64) $(BUILDDIR)/ex_usegeom-arm > $(BUILDDIR)/ex_usegeom-arm.got; \
	diff -u examples/units/usegeom.out $(BUILDDIR)/ex_usegeom-arm.got; \
	python3 -I scripts/check_maporder.py $$(ls $(BUILDDIR)/ex_*-arm); \
	python3 -I scripts/check_paslines.py $$(ls $(BUILDDIR)/ex_*-arm); \
	echo ok examples-arm; \
	echo "==== compiler arch ===="; \
	file $(OUTDIR)/paslangc | grep -q 'x86-64'; \
	file $(OUTDIR)/paslangc-arm64 | grep -q 'ARM aarch64'; \
	$(QEMU_A64) $(OUTDIR)/paslangc-arm64 -h > $(BUILDDIR)/paslangc-arm.help; \
	grep -q intel64 $(BUILDDIR)/paslangc-arm.help; \
	grep -q '^Default target: linux/arm64$$' $(BUILDDIR)/paslangc-arm.help; \
	echo ok compiler-help; \
	echo "==== compiler lex arm64 ===="; \
	$(QEMU_A64) $(OUTDIR)/paslangc-arm64 --lex testdata/hello.paslang > $(BUILDDIR)/hello-lex-arm.got; \
	grep -q 'hello world' $(BUILDDIR)/hello-lex-arm.got; \
	echo ok compiler-lex-arm; \
	echo "==== compiler emit arm64 ===="; \
	: native and cross defaults intentionally differ, so compare identical explicit CPU profiles; \
	for cpu in base max; do \
	  model=max; if [ $$cpu = base ]; then model=cortex-a53; fi; \
	  timeout 60 $(QEMU_A64) -cpu $$model $(OUTDIR)/paslangc-arm64 -cpu $$cpu -o $(BUILDDIR)/hello-byarm-$$cpu testdata/hello.paslang > $(BUILDDIR)/hello-byarm-$$cpu.log 2>&1; \
	  test -s $(BUILDDIR)/hello-byarm-$$cpu.s; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$cpu -o $(BUILDDIR)/hello-bycross-$$cpu testdata/hello.paslang; \
	  diff -u $(BUILDDIR)/hello-byarm-$$cpu.s $(BUILDDIR)/hello-bycross-$$cpu.s; \
	  timeout 20 $(QEMU_A64) -cpu $$model $(BUILDDIR)/hello-byarm-$$cpu > $(BUILDDIR)/hello-byarm-$$cpu.got; \
	  diff -u testdata/hello.out $(BUILDDIR)/hello-byarm-$$cpu.got; \
	done; \
	echo ok compiler-emit-arm; \
	echo "==== sysid arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/sysid-arm testdata/sysid.paslang; \
	$(QEMU_A64) $(BUILDDIR)/sysid-arm > $(BUILDDIR)/sysid-arm.got; \
	diff -u testdata/sysid.out $(BUILDDIR)/sysid-arm.got; \
	echo ok sysid-arm; \
	echo "==== hello arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/hello-arm testdata/hello.paslang; \
	$(QEMU_A64) $(BUILDDIR)/hello-arm > $(BUILDDIR)/hello-arm.got; \
	diff -u testdata/hello.out $(BUILDDIR)/hello-arm.got; \
	: every routine of an arm64 program starts on 32 bytes, P267; \
	bad=$$(nm -n $(BUILDDIR)/hello-arm | grep -E ' [Tt] (p_|rt_)' | while read a t n; do if [ $$((0x$$a % 32)) -ne 0 ]; then echo $$n; fi; done | wc -l); \
	test "$$bad" -eq 0 || { echo "hello-arm: $$bad routines do not start on 32 bytes"; exit 1; }; \
	if nm $(BUILDDIR)/hello-arm | grep -q "_waitcardworkers$$"; then echo "hello-arm links the card worker probe"; exit 1; fi; \
	echo ok hello-arm; \
	echo "==== slice arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/slice-arm testdata/slice.paslang; \
	$(QEMU_A64) $(BUILDDIR)/slice-arm > $(BUILDDIR)/slice-arm.got; \
	diff -u testdata/slice.out $(BUILDDIR)/slice-arm.got; \
	echo ok slice-arm; \
	echo "==== paswork arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/paswork-arm testdata/paswork.paslang; \
	$(QEMU_A64) $(BUILDDIR)/paswork-arm > $(BUILDDIR)/paswork-arm.got; \
	diff -u testdata/paswork.out $(BUILDDIR)/paswork-arm.got; \
	echo ok paswork-arm; \
	echo "==== armargs arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/armargs-arm testdata/armargs.paslang; \
	$(QEMU_A64) $(BUILDDIR)/armargs-arm > $(BUILDDIR)/armargs-arm.got; \
	diff -u testdata/armargs.out $(BUILDDIR)/armargs-arm.got; \
	echo ok armargs-arm; \
	echo "==== armmeth arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/armmeth-arm testdata/armmeth.paslang; \
	$(QEMU_A64) $(BUILDDIR)/armmeth-arm > $(BUILDDIR)/armmeth-arm.got; \
	diff -u testdata/armmeth.out $(BUILDDIR)/armmeth-arm.got; \
	echo ok armmeth-arm; \
	echo "==== propacc arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/propacc-arm testdata/propacc.paslang; \
	$(QEMU_A64) $(BUILDDIR)/propacc-arm > $(BUILDDIR)/propacc-arm.got; \
	diff -u testdata/propacc.out $(BUILDDIR)/propacc-arm.got; \
	echo ok propacc-arm; \
	echo "==== runes arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/runes-arm testdata/runes.paslang; \
	$(QEMU_A64) $(BUILDDIR)/runes-arm > $(BUILDDIR)/runes-arm.got; \
	diff -u testdata/runes.out $(BUILDDIR)/runes-arm.got; \
	echo ok runes-arm; \
	echo "==== args20 arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/args20-arm testdata/args20.paslang; \
	$(QEMU_A64) $(BUILDDIR)/args20-arm > $(BUILDDIR)/args20-arm.got; \
	diff -u testdata/args20.out $(BUILDDIR)/args20-arm.got; \
	echo ok args20-arm; \
	echo "==== variant arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/variant-arm testdata/variant.paslang; \
	$(QEMU_A64) $(BUILDDIR)/variant-arm > $(BUILDDIR)/variant-arm.got; \
	diff -u testdata/variant.out $(BUILDDIR)/variant-arm.got; \
	echo ok variant-arm; \
	echo "==== opadd arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/opadd-arm testdata/opadd.paslang; \
	$(QEMU_A64) $(BUILDDIR)/opadd-arm > $(BUILDDIR)/opadd-arm.got; \
	diff -u testdata/opadd.out $(BUILDDIR)/opadd-arm.got; \
	echo ok opadd-arm; \
	echo "==== iface arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/iface-arm testdata/iface.paslang; \
	$(QEMU_A64) $(BUILDDIR)/iface-arm > $(BUILDDIR)/iface-arm.got; \
	diff -u testdata/iface.out $(BUILDDIR)/iface-arm.got; \
	echo ok iface-arm; \
	echo "==== opmore arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/opmore-arm testdata/opmore.paslang; \
	$(QEMU_A64) $(BUILDDIR)/opmore-arm > $(BUILDDIR)/opmore-arm.got; \
	diff -u testdata/opmore.out $(BUILDDIR)/opmore-arm.got; \
	echo ok opmore-arm; \
	echo "==== shift arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/shift-arm testdata/shift.paslang; \
	$(QEMU_A64) $(BUILDDIR)/shift-arm > $(BUILDDIR)/shift-arm.got; \
	diff -u testdata/shift.out $(BUILDDIR)/shift-arm.got; \
	echo ok shift-arm; \
	echo "==== dynnil arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/dynnil-arm testdata/dynnil.paslang; \
	$(QEMU_A64) $(BUILDDIR)/dynnil-arm > $(BUILDDIR)/dynnil-arm.got; \
	diff -u testdata/dynnil.out $(BUILDDIR)/dynnil-arm.got; \
	echo ok dynnil-arm; \
	echo "==== xor arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/xor-arm testdata/xor.paslang; \
	$(QEMU_A64) $(BUILDDIR)/xor-arm > $(BUILDDIR)/xor-arm.got; \
	diff -u testdata/xor.out $(BUILDDIR)/xor-arm.got; \
	echo ok xor-arm; \
	echo "==== inhcall arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/inhcall-arm testdata/inhcall.paslang; \
	$(QEMU_A64) $(BUILDDIR)/inhcall-arm > $(BUILDDIR)/inhcall-arm.got; \
	diff -u testdata/inhcall.out $(BUILDDIR)/inhcall-arm.got; \
	echo ok inhcall-arm; \
	echo "==== isas arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/isas-arm testdata/isas.paslang; \
	$(QEMU_A64) $(BUILDDIR)/isas-arm > $(BUILDDIR)/isas-arm.got; \
	diff -u testdata/isas.out $(BUILDDIR)/isas-arm.got; \
	echo ok isas-arm; \
	echo "==== unit globals in registers arm64 ===="; \
	mkdir -p $(BUILDDIR)/a64; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/regu testdata/units/regu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/reguse-arm testdata/units/reguse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/reguse-arm > $(BUILDDIR)/reguse-arm.got; \
	diff -u testdata/units/reguse.out $(BUILDDIR)/reguse-arm.got; \
	echo ok reguse-arm; \
	echo "==== unit block results arm64 (P153) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/blobu testdata/units/blobu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/blobuse-arm testdata/units/blobuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/blobuse-arm > $(BUILDDIR)/blobuse-arm.got; \
	diff -u testdata/units/blobuse.out $(BUILDDIR)/blobuse-arm.got; \
	echo ok blobuse-arm; \
	echo "==== unit operators arm64 (P157) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/opvecu testdata/units/opvecu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/a64/opcolu testdata/units/opcolu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/opvecuse-arm testdata/units/opvecuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/opvecuse-arm > $(BUILDDIR)/opvecuse-arm.got; \
	diff -u testdata/units/opvecuse.out $(BUILDDIR)/opvecuse-arm.got; \
	echo ok opvecuse-arm; \
	echo "==== a unit's class helper constructor arm64 (P170) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/helpctoru testdata/units/helpctoru.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/helpctoruse-arm testdata/units/helpctoruse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/helpctoruse-arm > $(BUILDDIR)/helpctoruse-arm.got; \
	diff -u testdata/units/helpctoruse.out $(BUILDDIR)/helpctoruse-arm.got; \
	echo ok helpctoruse-arm; \
	echo "==== a unit's record operators arm64 (P171) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/recopsu testdata/units/recopsu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/recopsuse-arm testdata/units/recopsuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/recopsuse-arm > $(BUILDDIR)/recopsuse-arm.got; \
	diff -u testdata/units/recopsuse.out $(BUILDDIR)/recopsuse-arm.got; \
	echo ok recopsuse-arm; \
	echo "==== a unit's operators of one operand arm64 (P381) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/opunu testdata/units/opunu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/opunuse-arm testdata/units/opunuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/opunuse-arm > $(BUILDDIR)/opunuse-arm.got; \
	diff -u testdata/units/opunuse.out $(BUILDDIR)/opunuse-arm.got; \
	echo ok opunuse-arm; \
	echo "==== a unit's json constants arm64 (P209) ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/jsonconstu testdata/units/jsonconstu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/jsonconstuse-arm testdata/units/jsonconstuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/jsonconstuse-arm > $(BUILDDIR)/jsonconstuse-arm.got; \
	diff -u testdata/units/jsonconstuse.out $(BUILDDIR)/jsonconstuse-arm.got; \
	echo ok jsonconstuse-arm; \
	echo "==== unit init arm64 ===="; \
	mkdir -p $(BUILDDIR)/a64; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/inita testdata/units/inita.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/a64/initb testdata/units/initb.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/initp-arm testdata/units/initp.paslang; \
	$(QEMU_A64) $(BUILDDIR)/initp-arm > $(BUILDDIR)/initp-arm.got; \
	diff -u testdata/units/initp.out $(BUILDDIR)/initp-arm.got; \
	echo ok init-arm; \
	echo "==== stale unit arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/adder testdata/units/adder.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/a64/twice testdata/units/twice.paslang; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/adder testdata/units/adder_extra.paslang; \
	if $(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/twiceuse-arm testdata/units/twiceuse.paslang > $(BUILDDIR)/twiceuse-arm.err 2>&1; then \
	  echo 'a unit compiled against another adder should be refused (arm64)'; exit 1; \
	fi; \
	grep -q 'twice.pi was compiled against another adder.pi' $(BUILDDIR)/twiceuse-arm.err; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/adder testdata/units/adder.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/twiceuse-arm testdata/units/twiceuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/twiceuse-arm > $(BUILDDIR)/twiceuse-arm.got; \
	diff -u testdata/units/twiceuse.out $(BUILDDIR)/twiceuse-arm.got; \
	echo ok stale-arm; \
	echo "==== kconst arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/kconst testdata/units/kconst.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/kconstuse-arm testdata/units/kconstuse.paslang; \
	$(QEMU_A64) $(BUILDDIR)/kconstuse-arm > $(BUILDDIR)/kconstuse-arm.got; \
	diff -u testdata/units/kconstuse.out $(BUILDDIR)/kconstuse-arm.got; \
	echo ok kconst-arm; \
	echo "==== unit forward arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/fwda testdata/units/fwda.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/fwduse-arm testdata/units/fwduse.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/fwduse-arm > $(BUILDDIR)/fwduse-arm.got; \
	diff -u testdata/units/fwduse.out $(BUILDDIR)/fwduse-arm.got; \
	echo ok fwduse-arm; \
	echo "==== unit defaults arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/defu testdata/units/defu.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/defuse-arm testdata/units/defuse.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/defuse-arm > $(BUILDDIR)/defuse-arm.got; \
	diff -u testdata/units/defuse.out $(BUILDDIR)/defuse-arm.got; \
	echo ok defuse-arm; \
	echo "==== unit variables arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/uvar testdata/units/uvar.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/a64/uvar2 testdata/units/uvar2.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/uvaruse-arm testdata/units/uvaruse.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/uvaruse-arm > $(BUILDDIR)/uvaruse-arm.got; \
	diff -u testdata/units/uvaruse.out $(BUILDDIR)/uvaruse-arm.got; \
	echo ok uvaruse-arm; \
	echo "==== props arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/props-arm testdata/props.paslang; \
	$(QEMU_A64) $(BUILDDIR)/props-arm > $(BUILDDIR)/props-arm.got; \
	diff -u testdata/props.out $(BUILDDIR)/props-arm.got; \
	echo ok props-arm; \
	echo "==== pindex arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/pindex-arm testdata/pindex.paslang; \
	$(QEMU_A64) $(BUILDDIR)/pindex-arm > $(BUILDDIR)/pindex-arm.got; \
	diff -u testdata/pindex.out $(BUILDDIR)/pindex-arm.got; \
	echo ok pindex-arm; \
	echo "==== dwarfloc arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/dwarfloc-arm testdata/dwarfloc.paslang; \
	$(QEMU_A64) $(BUILDDIR)/dwarfloc-arm > $(BUILDDIR)/dwarfloc-arm.got; \
	diff -u testdata/dwarfloc.out $(BUILDDIR)/dwarfloc-arm.got; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc-arm | grep -q 'DW_OP_reg29'; \
	readelf --debug-dump=info $(BUILDDIR)/dwarfloc-arm | grep -q 'DW_OP_fbreg: -16'; \
	echo ok dwarfloc-arm; \
	echo "==== pasrut arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/pasrut-arm testdata/pasrut.paslang; \
	$(QEMU_A64) $(BUILDDIR)/pasrut-arm > $(BUILDDIR)/pasrut-arm.got; \
	diff -u testdata/pasrut.out $(BUILDDIR)/pasrut-arm.got; \
	echo ok pasrut-arm; \
	echo "==== wrout arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/wrout-arm testdata/wrout.paslang; \
	$(QEMU_A64) $(BUILDDIR)/wrout-arm > $(BUILDDIR)/wrout-arm.got; \
	test $$(wc -l < $(BUILDDIR)/wrout-arm.got) -eq 5; \
	test $$(grep -c '^aaaa$$' $(BUILDDIR)/wrout-arm.got) -eq 1; \
	test $$(grep -c '^bbbb$$' $(BUILDDIR)/wrout-arm.got) -eq 1; \
	test $$(grep -c '^cccc$$' $(BUILDDIR)/wrout-arm.got) -eq 1; \
	test $$(grep -c '^dddd$$' $(BUILDDIR)/wrout-arm.got) -eq 1; \
	tail -n 1 $(BUILDDIR)/wrout-arm.got | grep -q '^done$$'; \
	echo ok wrout-arm; \
	echo "==== tcppark arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/tcppark-arm testdata/tcppark.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/tcppark-arm > $(BUILDDIR)/tcppark-arm.got; \
	diff -u testdata/tcppark.out $(BUILDDIR)/tcppark-arm.got; \
	echo ok tcppark-arm; \
	echo "==== udppark arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/udppark-arm testdata/udppark.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/udppark-arm > $(BUILDDIR)/udppark-arm.got; \
	diff -u testdata/udppark.out $(BUILDDIR)/udppark-arm.got; \
	echo ok udppark-arm; \
	echo "==== debug arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -debug -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/debug1-arm testdata/debug1.paslang; \
	PASLANG_DEBUG=@paslang-debug1-arm-$$$$ timeout 120 $(QEMU_A64) $(BUILDDIR)/debug1-arm @paslang-debug1-arm-$$$$ > $(BUILDDIR)/debug1-arm.got; \
	diff -u testdata/debug1.out $(BUILDDIR)/debug1-arm.got; \
	echo ok debug-arm; \
	echo "==== debug console arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -debug -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/debug2-arm testdata/debug2.paslang; \
	python3 -IB scripts/check_debug_attach.py $(QEMU_A64) $(BUILDDIR)/debug2-arm --debug-attach; \
	DEBUG2_ENV=yes timeout 120 $(QEMU_A64) $(BUILDDIR)/debug2-arm --debug-mode one two < testdata/debug2.in > $(BUILDDIR)/debug2-arm.got 2>&1; \
	diff -u testdata/debug2.out $(BUILDDIR)/debug2-arm.got; \
	s=@paslang-debug2attach-arm-$$$$; \
	DEBUG2_ENV=yes timeout 120 $(QEMU_A64) $(BUILDDIR)/debug2-arm --debug-listen $$s x y > $(BUILDDIR)/debug2attach-arm.prog 2>&1 & p=$$!; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/debug2-arm --debug-attach $$s < testdata/debug2attach.in > $(BUILDDIR)/debug2attach-arm.got 2>&1; \
	wait $$p; \
	echo '--- the program' >> $(BUILDDIR)/debug2attach-arm.got; \
	cat $(BUILDDIR)/debug2attach-arm.prog >> $(BUILDDIR)/debug2attach-arm.got; \
	diff -u testdata/debug2attach.out $(BUILDDIR)/debug2attach-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -debug -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/jsondbg-arm testdata/jsondbg.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/jsondbg-arm --debug-mode < testdata/jsondbg.in > $(BUILDDIR)/jsondbg-arm.got 2>&1; \
	diff -u testdata/jsondbg.out $(BUILDDIR)/jsondbg-arm.got; \
	echo ok debug-console-arm; \
	echo "==== network servers arm64 ===="; \
	for t in httpd dnsd termd ftpd ntpd wsd chat proxy apisrv; do \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/ex_$$t-arm examples/$$t.paslang; \
	  timeout 120 $(QEMU_A64) $(BUILDDIR)/ex_$$t-arm -selftest 300 > $(BUILDDIR)/ex_$$t-arm.got; \
	done; \
	printf '300 clients, 900 requests, 900 served, 0 bad\nstats.json: 301 connections, 901 requests, 0 bad\n' | diff -u - $(BUILDDIR)/ex_httpd-arm.got; \
	echo "300 clients, 300 answered, 0 missed, 0 bad" | diff -u - $(BUILDDIR)/ex_dnsd-arm.got; \
	echo "300 sessions, 300 quit, 0 bad" | diff -u - $(BUILDDIR)/ex_termd-arm.got; \
	echo "300 sessions, 300 stored, 300 fetched, 0 bad" | diff -u - $(BUILDDIR)/ex_ftpd-arm.got; \
	echo "300 queries, 300 answered, 0 missed, 0 bad" | diff -u - $(BUILDDIR)/ex_ntpd-arm.got; \
	echo "300 clients, 900 frames, 900 echoed, 0 bad" | diff -u - $(BUILDDIR)/ex_wsd-arm.got; \
	echo "300 clients, 300 said, 2700 delivered of 2700, 0 bad" | diff -u - $(BUILDDIR)/ex_chat-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/ex_twoservers-arm examples/twoservers.paslang; \
	python3 -I scripts/check_twoservers.py examples/twoservers.out $(BUILDDIR)/ex_twoservers-arm $(QEMU_A64); \
	python3 -I scripts/check_termd.py $(BUILDDIR)/ex_termd-arm $(QEMU_A64); \
	echo "300 clients, 300 forwarded, 900 requests, 900 served, 0 bad" | diff -u - $(BUILDDIR)/ex_proxy-arm.got; \
	echo "300 clients, 900 requests, 900 served, 0 bad" | diff -u - $(BUILDDIR)/ex_apisrv-arm.got; \
	: P210 JSON-RPC over NDJSON, its 2000 clients under qemu too; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/ex_jsonrpc-arm examples/jsonrpc.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/ex_jsonrpc-arm -selftest 2000 > $(BUILDDIR)/ex_jsonrpc-arm.got; \
	diff -u examples/jsonrpc.out $(BUILDDIR)/ex_jsonrpc-arm.got; \
	echo ok network-servers-arm; \
	echo "==== ip6park arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/ip6park-arm testdata/ip6park.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/ip6park-arm > $(BUILDDIR)/ip6park-arm.got; \
	diff -u testdata/ip6park.out $(BUILDDIR)/ip6park-arm.got; \
	echo ok ip6park-arm; \
	echo "==== deadln arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/deadln-arm testdata/deadln.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/deadln-arm > $(BUILDDIR)/deadln-arm.got; \
	diff -u testdata/deadln.out $(BUILDDIR)/deadln-arm.got; \
	echo ok deadln-arm; \
	echo "==== edgeacc arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/edgeacc-arm testdata/edgeacc.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/edgeacc-arm > $(BUILDDIR)/edgeacc-arm.got; \
	diff -u testdata/edgeacc.out $(BUILDDIR)/edgeacc-arm.got; \
	echo ok edgeacc-arm; \
	echo "==== reals arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/reals-arm testdata/reals.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/reals-arm > $(BUILDDIR)/reals-arm.got; \
	diff -u testdata/reals.out $(BUILDDIR)/reals-arm.got; \
	echo ok reals-arm; \
	echo "==== fastmath arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/fastmath-arm testdata/fastmath.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/fastmath-arm > $(BUILDDIR)/fastmath-arm.got; \
	diff -u testdata/fastmath.out $(BUILDDIR)/fastmath-arm.got; \
	echo ok fastmath-arm; \
	echo "==== forward arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/forward-arm testdata/forward.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/forward-arm > $(BUILDDIR)/forward-arm.got; \
	diff -u testdata/forward.out $(BUILDDIR)/forward-arm.got; \
	echo ok forward-arm; \
	echo "==== defaults arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/defaults-arm testdata/defaults.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/defaults-arm > $(BUILDDIR)/defaults-arm.got; \
	diff -u testdata/defaults.out $(BUILDDIR)/defaults-arm.got; \
	echo ok defaults-arm; \
	echo "==== abstract arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/abstract-arm testdata/abstract.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/abstract-arm > $(BUILDDIR)/abstract-arm.got; \
	diff -u testdata/abstract.out $(BUILDDIR)/abstract-arm.got; \
	echo ok abstract-arm; \
	echo "==== overload arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/overload-arm testdata/overload.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/overload-arm > $(BUILDDIR)/overload-arm.got; \
	diff -u testdata/overload.out $(BUILDDIR)/overload-arm.got; \
	echo ok overload-arm; \
	echo "==== methov arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/methov-arm testdata/methov.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/methov-arm > $(BUILDDIR)/methov-arm.got; \
	diff -u testdata/methov.out $(BUILDDIR)/methov-arm.got; \
	echo ok methov-arm; \
	echo "==== strdef arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/strdef-arm testdata/strdef.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/strdef-arm > $(BUILDDIR)/strdef-arm.got; \
	diff -u testdata/strdef.out $(BUILDDIR)/strdef-arm.got; \
	echo ok strdef-arm; \
	echo "==== unit string default arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/a64/sdef testdata/units/sdef.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(BUILDDIR)/a64 -o $(BUILDDIR)/suse-arm testdata/units/suse.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/suse-arm > $(BUILDDIR)/suse-arm.got; \
	diff -u testdata/units/suse.out $(BUILDDIR)/suse-arm.got; \
	echo ok suse-arm; \
	echo "==== trig arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/trig-arm testdata/trig.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/trig-arm > $(BUILDDIR)/trig-arm.got; \
	diff -u testdata/trig.out $(BUILDDIR)/trig-arm.got; \
	echo ok trig-arm; \
	echo "==== logexp arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/logexp-arm testdata/logexp.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/logexp-arm > $(BUILDDIR)/logexp-arm.got; \
	diff -u testdata/logexp.out $(BUILDDIR)/logexp-arm.got; \
	echo ok logexp-arm; \
	echo "==== arctan arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/arctan-arm testdata/arctan.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/arctan-arm > $(BUILDDIR)/arctan-arm.got; \
	diff -u testdata/arctan.out $(BUILDDIR)/arctan-arm.got; \
	echo ok arctan-arm; \
	echo "==== invpow arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/invpow-arm testdata/invpow.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/invpow-arm > $(BUILDDIR)/invpow-arm.got; \
	diff -u testdata/invpow.out $(BUILDDIR)/invpow-arm.got; \
	echo ok invpow-arm; \
	echo "==== logx arm64 ===="; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/logx-arm testdata/logx.paslang; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/logx-arm > $(BUILDDIR)/logx-arm.got; \
	diff -u testdata/logx.out $(BUILDDIR)/logx-arm.got; \
	echo ok logx-arm
	@set -e; \
	: P403 on arm64: SQLite files the C library writes read under qemu, its locks kept; \
	python3 -I scripts/sqlfixtures.py $(BUILDDIR)/sqlfx-arm; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlread-arm testdata/sqlread.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/sqlread0-arm testdata/sqlread.paslang; \
	for d in p512 p65536 big wr u16le u16be nocase free; do \
	  timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlread-arm $(BUILDDIR)/sqlfx-arm/$$d.db > $(BUILDDIR)/sqlfx-arm/$$d.got; \
	  cmp $(BUILDDIR)/sqlfx-arm/$$d.exp $(BUILDDIR)/sqlfx-arm/$$d.got; \
	done; \
	for d in p1024 wr u16be; do \
	  timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlread0-arm $(BUILDDIR)/sqlfx-arm/$$d.db > $(BUILDDIR)/sqlfx-arm/$$d.got0; \
	  cmp $(BUILDDIR)/sqlfx-arm/$$d.exp $(BUILDDIR)/sqlfx-arm/$$d.got0; \
	done; \
	python3 -I scripts/check_sqllock.py $(BUILDDIR)/sqlread-arm $(BUILDDIR)/sqlfx-arm/wr.db $(QEMU_A64); \
	echo ok sqlread-arm
	@set -e; \
	: P417 and P418 on arm64: a unit item nothing reaches leaves the program, SQLite is the library unit sqlite; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/gc_hello-arm testdata/hello.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/gc_sqlnone-arm testdata/sqlnone.paslang; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/gc_sqluses-arm testdata/sqluses.paslang; \
	python3 -I scripts/check_gcsections.py $(BUILDDIR)/gc_hello-arm $(BUILDDIR)/gc_sqlnone-arm $(BUILDDIR)/gc_sqluses-arm --arm; \
	timeout 25 $(QEMU_A64) $(BUILDDIR)/gc_sqlnone-arm | grep -qx 'names sqlite, reaches none of it'; \
	if $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -o $(BUILDDIR)/gc_sqlnouses-arm testdata/sqlnouses.paslang > $(BUILDDIR)/gc_sqlnouses-arm.err 2>&1; then \
	  echo 'sqlnouses: TSqlite with no uses sqlite should not compile'; exit 1; \
	fi; \
	grep -qF 'unknown type TSqlite at 7:7' $(BUILDDIR)/gc_sqlnouses-arm.err; \
	echo ok gcsections-arm
	@set -e; \
	: P404 on arm64: SQL read as the SQLite parser reads it under qemu; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlparse-arm testdata/sqlparse.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/sqlparse0-arm testdata/sqlparse.paslang; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlparse-arm testdata/sqlparse.sql > $(BUILDDIR)/sqlparse-arm.got; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse-arm.got; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlparse0-arm testdata/sqlparse.sql > $(BUILDDIR)/sqlparse0-arm.got; \
	cmp testdata/sqlparse.out $(BUILDDIR)/sqlparse0-arm.got; \
	echo ok sqlparse-arm
	@set -e; \
	: P405 on arm64: every script of testdata/sqlite as SQLite answers it, the unit beside the system SQLite, routines; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlapi-arm testdata/sqlapi.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/sqlapi0-arm testdata/sqlapi.paslang; \
	python3 -I scripts/check_sqlapi.py $(BUILDDIR)/sqlapi-arm $(BUILDDIR)/sqlapi-arm.d $(QEMU_A64) --corpus --jobs $(SQLAPI_JOBS); \
	python3 -I scripts/check_sqlapi.py $(BUILDDIR)/sqlapi0-arm $(BUILDDIR)/sqlapi0-arm.d $(QEMU_A64); \
	: P411 on arm64: the math functions with FMADD, as on amd64; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlmath-arm testdata/sqlmath.paslang; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlmath-arm > $(BUILDDIR)/sqlmath-arm.got; \
	cmp testdata/sqlmath.out $(BUILDDIR)/sqlmath-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlcompat-arm testdata/sqlcompat.paslang; \
	python3 -I scripts/check_sqlite.py $(BUILDDIR)/sqlcompat-arm $(BUILDDIR)/sqlcompat-arm.d $(QEMU_A64); \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqlroutines-arm testdata/sqlroutines.paslang; \
	rm -f $(BUILDDIR)/sqlroutines-arm.db $(BUILDDIR)/sqlroutines-arm.db-wal $(BUILDDIR)/sqlroutines-arm.db-shm; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/sqlroutines-arm $(BUILDDIR)/sqlroutines-arm.db > $(BUILDDIR)/sqlroutines-arm.got; \
	cmp testdata/sqlroutines.out $(BUILDDIR)/sqlroutines-arm.got; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/sqltx-arm testdata/sqltx.paslang; \
	rm -f $(BUILDDIR)/sqltx-arm.db $(BUILDDIR)/sqltx-arm.db-journal; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/sqltx-arm $(BUILDDIR)/sqltx-arm.db > $(BUILDDIR)/sqltxfile-arm.got; \
	cmp testdata/sqltxfile.out $(BUILDDIR)/sqltxfile-arm.got; \
	echo ok sqlapi-arm
	@set -e; \
	: P439 on arm64: signals, each child the program again under qemu, given as the first argument, and under the collector stress; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/signals-arm testdata/signals.paslang; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/signals0-arm testdata/signals.paslang; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/signals-arm $(QEMU_A64) > $(BUILDDIR)/signals-arm.got; \
	diff -u testdata/signals.out $(BUILDDIR)/signals-arm.got; \
	timeout 300 $(QEMU_A64) $(BUILDDIR)/signals0-arm $(QEMU_A64) > $(BUILDDIR)/signals0-arm.got; \
	diff -u testdata/signals.out $(BUILDDIR)/signals0-arm.got; \
	PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 1800 $(QEMU_A64) $(BUILDDIR)/signals0-arm $(QEMU_A64) > $(BUILDDIR)/signals0-arm.vgot; \
	diff -u testdata/signals.out $(BUILDDIR)/signals0-arm.vgot; \
	echo ok signals-arm
	@set -e; \
	$(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -cpu base -debug -o $(BUILDDIR)/bglibexit-debug-arm testdata/bglibexit.paslang; \
	dbgpath="@paslang-bglibexit-arm-$$$$"; \
	PASLANG_DEBUG="$$dbgpath" timeout 30 $(QEMU_A64) $(BUILDDIR)/bglibexit-debug-arm "$$dbgpath" > $(BUILDDIR)/bglibexit-debug-arm.got; \
	diff -u testdata/bglibexit.out $(BUILDDIR)/bglibexit-debug-arm.got; \
	echo ok bglibexit-debug-arm
	@set -e; \
	: P434 on arm64: the HTTP server with no inlining under qemu, and the sockets systemd passes through it; \
	$(OUTDIR)/paslangc -target arm64 -cpu base -inline 0 -Fu $(A64DIR) -o $(BUILDDIR)/httpsrv0-arm testdata/httpsrv.paslang; \
	timeout 600 $(QEMU_A64) $(BUILDDIR)/httpsrv0-arm > $(BUILDDIR)/httpsrv0-arm.got; \
	diff -u testdata/httpsrv.out $(BUILDDIR)/httpsrv0-arm.got; \
	for cpu in base max; do \
	  burst=$(BUILDDIR)/httpburst-arm64-$$cpu; \
	  $(OUTDIR)/paslangc -target arm64 -Fu $(A64DIR) -cpu $$cpu -o $$burst testdata/httpburst.paslang; \
	  timeout 120 $(QEMU_A64) $$burst > $$burst.got; \
	  diff -u testdata/httpburst.out $$burst.got; \
	done; \
	$(OUTDIR)/paslangc -target arm64 -o $(BUILDDIR)/httplogs-arm64 testdata/httplogs.paslang; \
	timeout 120 $(QEMU_A64) $(BUILDDIR)/httplogs-arm64 > $(BUILDDIR)/httplogs-arm64.got 2> $(BUILDDIR)/httplogs-arm64.err; \
	sed -E 's/[0-9]+ms$$/<ms>/' $(BUILDDIR)/httplogs-arm64.got > $(BUILDDIR)/httplogs-arm64.normalized; \
	diff -u testdata/httplogs.out $(BUILDDIR)/httplogs-arm64.normalized; \
	printf "%s\n" "httpserver: GET /:token/items: Exception" | diff -u - $(BUILDDIR)/httplogs-arm64.err; \
	$(OUTDIR)/paslangc -target arm64 -cpu max -Fu $(A64DIR) -o $(BUILDDIR)/httpsrv-sd-arm testdata/httpsrv.paslang; \
	timeout 600 python3 -I scripts/check_httpsystemd.py $(BUILDDIR)/httpsrv-sd-arm $(QEMU_A64); \
	echo ok httpsrv-arm
	@set -e; \
	for zip_cpu in base max; do for zip_inl in 0 40; do \
	  zip_model=max; if [ "$$zip_cpu" = base ]; then zip_model=cortex-a53; fi; \
	  zip_bin=$(BUILDDIR)/zippassword-$$zip_cpu-$$zip_inl-arm; \
	  $(OUTDIR)/paslangc -target arm64 -cpu $$zip_cpu -inline $$zip_inl -Fu $(A64DIR) -o $$zip_bin testdata/zippassword.paslang; \
	  timeout 240 $(QEMU_A64) -cpu $$zip_model $$zip_bin > $$zip_bin.got; \
	  diff -u testdata/zippassword.out $$zip_bin.got; \
	  PASLANG_GCVERIFY=1 PASLANG_GCSTRESS=3 PASLANG_GCPOISON=1 timeout 1800 $(QEMU_A64) -cpu $$zip_model $$zip_bin > $$zip_bin.vgot; \
	  diff -u testdata/zippassword.out $$zip_bin.vgot; \
	done; done; \
	echo ok zippassword-arm
	@python3 -I scripts/check_environment_work.py --compiler $(OUTDIR)/paslangc --library $(A64DIR) --target arm64 --qemu $(QEMU_A64)
	@python3 -I scripts/check_sdk_state.py verify --manifest $(BUILDDIR)/sdk-state-check-arm64.json --profile arm64 $(A64DIR) $(LVL_A64) --debugger arm64 $(BUILDDIR)/dbg-arm64/pasdbg -- $(CORE_UNITS) $(LIB_UNITS)

NOTICES := AUTHORS COPYING COPYING.DOC COPYING.LESSER COPYING.RUNTIME LICENSE-GO LICENSE-UNICODE NOTICE

# Standard installations must work by discovery alone. A split SDK
# needs the same explicit unit path that clients pass with -Fu.
SDK_LIB = $(DESTDIR)$(libdir)/paslang
ifeq ($(abspath $(bindir)/../lib),$(abspath $(libdir)))
SDK_DISCOVERY := --installed
else
SDK_FU = -Fu "$(SDK_LIB)$(if $(AMD64),,/aarch64)"
SDK_FU_ARM = -Fu "$(SDK_LIB)/aarch64"
endif

# The distributed Info file makes an ordinary install independent of TeX
# and makeinfo. Prefer a local edition after make info or make manual.
INFO_FILE = $(if $(wildcard $(BUILDDIR)/doc/paslang.info),$(BUILDDIR)/doc/paslang.info,$(srcdir)/doc/paslang.info)
INFO_DEST = $(DESTDIR)$(infodir)
install-info:
	$(NORMAL_INSTALL)
	mkdir -p "$(INFO_DEST)"
	$(INSTALL_DATA) "$(INFO_FILE)" "$(INFO_DEST)/paslang.info"
	$(POST_INSTALL)
	@if command -v "$(INSTALL_INFO)" >/dev/null 2>&1; then \
	  "$(INSTALL_INFO)" --dir-file="$(INFO_DEST)/dir" "$(INFO_DEST)/paslang.info"; \
	fi

install-html: html
install-pdf: pdf
install-dvi: dvi
install-ps: ps
install-html install-pdf install-dvi install-ps: format = $(patsubst install-%,%,$@)
install-html install-pdf install-dvi install-ps:
	$(NORMAL_INSTALL)
	mkdir -p "$(DESTDIR)$($(format)dir)"
	$(INSTALL_DATA) $(BUILDDIR)/doc/paslang.$(format) "$(DESTDIR)$($(format)dir)/paslang.$(format)"

uninstall-manual:
	$(PRE_INSTALL)
	@if test -f "$(INFO_DEST)/paslang.info" && test -f "$(INFO_DEST)/dir" && \
	    command -v "$(INSTALL_INFO)" >/dev/null 2>&1; then \
	  "$(INSTALL_INFO)" --delete --dir-file="$(INFO_DEST)/dir" "$(INFO_DEST)/paslang.info"; \
	fi
	$(NORMAL_INSTALL)
	rm -f "$(INFO_DEST)/paslang.info" "$(DESTDIR)$(htmldir)/paslang.html" \
	  "$(DESTDIR)$(pdfdir)/paslang.pdf" "$(DESTDIR)$(dvidir)/paslang.dvi" "$(DESTDIR)$(psdir)/paslang.ps"

install: all installdirs install-info $(MOFILES)
	$(NORMAL_INSTALL)
	@set -e; for l in $(LINGUAS); do \
	  $(INSTALL_DATA) "$(BUILDDIR)/locale/$$l/LC_MESSAGES/paslang.mo" "$(DESTDIR)$(localedir)/$$l/LC_MESSAGES/paslang.mo"; \
	done
	$(INSTALL_DATA) $(NOTICES) "$(DESTDIR)$(docdir)/"
	$(INSTALL_PROGRAM) $(OUTDIR)/paslangc "$(DESTDIR)$(bindir)/paslangc"
	$(INSTALL_PROGRAM) $(OUTDIR)/pasdbg "$(DESTDIR)$(bindir)/pasdbg"
	$(INSTALL_PROGRAM) $(OUTDIR)/pasbind "$(DESTDIR)$(bindir)/pasbind"
	if [ -x $(OUTDIR)/paslangc-arm64 ]; then \
	  $(INSTALL_PROGRAM) $(OUTDIR)/paslangc-arm64 "$(DESTDIR)$(bindir)/paslangc-arm64"; \
	fi
	$(PRE_INSTALL)
	: P418, passqlite was a unit of the core up to 1.1.246 and is the library unit sqlite now, its old files go so that uses passqlite finds none; \
	rm -f "$(SDK_LIB)/passqlite.pi" "$(SDK_LIB)/passqlite.o" \
	  "$(SDK_LIB)/$(LVL_X64)/passqlite.o" \
	  "$(SDK_LIB)/aarch64/passqlite.pi" "$(SDK_LIB)/aarch64/passqlite.o" \
	  "$(SDK_LIB)/aarch64/$(LVL_A64)/passqlite.o"
	set -e; : the amd64 units, built on amd64, AMD64: every core unit, passtr too, P143: a list written out left it behind; \
	if [ -n '$(AMD64)' ]; then \
	  for u in $(CORE_UNITS) $(LIB_UNITS); do \
	    b=$$(basename $$u .paslang); \
	    $(INSTALL_DATA) $(BUILDDIR)/$$b.pi $(BUILDDIR)/$$b.o "$(SDK_LIB)/"; \
	  done; \
	fi
	set -e; : the level builds, P143; \
	if [ -n '$(AMD64)' ]; then \
	  mkdir -p "$(SDK_LIB)/$(LVL_X64)"; \
	  for u in $(CORE_UNITS) $(LIB_UNITS); do \
	    b=$$(basename $$u .paslang); \
	    $(INSTALL_DATA) $(BUILDDIR)/$(LVL_X64)/$$b.o "$(SDK_LIB)/$(LVL_X64)/"; \
	  done; \
	  mkdir -p "$(SDK_LIB)/$(LVL_X64_SHA)"; \
	  for u in $(SHA_UNITS); do \
	    b=$$(basename $$u .paslang); \
	    $(INSTALL_DATA) $(BUILDDIR)/$(LVL_X64_SHA)/$$b.o "$(SDK_LIB)/$(LVL_X64_SHA)/"; \
	  done; \
	fi
	set -e; : the arm64 units when make built them, ARM64; \
	if [ -n '$(ARM64)' ]; then \
	  for u in $(CORE_UNITS) $(LIB_UNITS); do \
	    b=$$(basename $$u .paslang); \
	    $(INSTALL_DATA) $(A64DIR)/$$b.pi $(A64DIR)/$$b.o "$(SDK_LIB)/aarch64/"; \
	  done; \
	  mkdir -p "$(SDK_LIB)/aarch64/$(LVL_A64)"; \
	  for u in $(CORE_UNITS) $(LIB_UNITS); do \
	    b=$$(basename $$u .paslang); \
	    $(INSTALL_DATA) '$(A64DIR)/$(LVL_A64)'/$$b.o "$(SDK_LIB)/aarch64/$(LVL_A64)/"; \
	  done; \
	fi
	$(POST_INSTALL)
	env -u PASLANG_LIB "$(DESTDIR)$(bindir)/paslangc" $(SDK_FU) -o $(BUILDDIR)/paslang-install-hello testdata/hello.paslang
	$(BUILDDIR)/paslang-install-hello
	: the program and what the compile wrote beside it, so a root install leaves nothing of root in build/
	rm -f $(BUILDDIR)/paslang-install-hello $(BUILDDIR)/paslang-install-hello.s $(BUILDDIR)/paslang-install-hello.o $(BUILDDIR)/paslang-install-hello.ld $(BUILDDIR)/paslang-install-hello.link
	set -e; : an arm64 program from amd64 when the arm64 units were asked for, since on arm64 hello was one; \
	if [ -n '$(AMD64)' ] && [ -n '$(ARM64)' ]; then \
	  env -u PASLANG_LIB "$(DESTDIR)$(bindir)/paslangc" -target arm64 $(SDK_FU_ARM) -o $(BUILDDIR)/paslang-install-a64 testdata/heapspan.paslang; \
	  rm -f $(BUILDDIR)/paslang-install-a64 $(BUILDDIR)/paslang-install-a64.s $(BUILDDIR)/paslang-install-a64.o $(BUILDDIR)/paslang-install-a64.ld $(BUILDDIR)/paslang-install-a64.link; \
	fi

install-strip:
	$(MAKE) INSTALL_PROGRAM='$(INSTALL_PROGRAM) -s' install

# The release archives: one for each machine, laid out as an
# installation (bin, lib/paslang, share/doc/paslang, share/paslang), that
# works wherever it is unpacked: the compiler finds lib/paslang beside its
# bin (lib/paslang/aarch64 for the arm64 target). The amd64 archive also
# carries the arm64 units, so its compiler can compile for arm64 with the
# cross binutils. build/pkg/paslang-<version>-linux-<machine>.tar.gz.
BOOKDIR = $(if $(filter $(BUILDDIR)/doc,$(TEXIDIR)),$(BUILDDIR)/docs,docs)
PKGDOCS = README.md $(NOTICES) $(BOOKDIR)/MANUAL.md docs/HELP.md docs/TYPES.md \
	docs/GC.md docs/QUAD.md docs/KERNELS.md docs/VISION.md docs/CONSTRAINTS.md docs/SQLITE_GUIDE.md
package: all $(MOFILES) compilers $(OUTDIR)/pasdbg $(BUILDDIR)/dbg-arm64/pasdbg $(BUILDDIR)/bind-arm64/pasbind
	@set -e; \
	v=$$($(OUTDIR)/paslangc -v | grep -o 'paslangc  *[0-9][0-9.]*' | head -1 | awk '{print $$2}'); \
	test -n "$$v"; \
	for m in amd64 arm64; do \
	  n=paslang-$$v-linux-$$m; d=$(BUILDDIR)/pkg/$$n; \
	  rm -rf $$d $$d.tar.gz; \
	  mkdir -p $$d/bin $$d/lib/paslang/aarch64 $$d/lib/paslang/$(LVL_X64) "$$d/lib/paslang/aarch64/$(LVL_A64)" \
	    $$d/share/doc/paslang/manual $$d/share/paslang; \
	  if [ $$m = amd64 ]; then \
	    cp $(OUTDIR)/paslangc-base $$d/bin/paslangc; \
	    cp $(OUTDIR)/pasdbg $(OUTDIR)/pasbind $$d/bin/; \
	    for u in $(CORE_UNITS) $(LIB_UNITS); do \
	      b=$$(basename $$u .paslang); cp $(BUILDDIR)/$$b.pi $(BUILDDIR)/$$b.o $$d/lib/paslang/; \
	      cp $(BUILDDIR)/$(LVL_X64)/$$b.o $$d/lib/paslang/$(LVL_X64)/; \
	    done; \
	    mkdir -p $$d/lib/paslang/$(LVL_X64_SHA); \
	    for u in $(SHA_UNITS); do \
	      b=$$(basename $$u .paslang); \
	      cp $(BUILDDIR)/$(LVL_X64_SHA)/$$b.o $$d/lib/paslang/$(LVL_X64_SHA)/; \
	    done; \
	  else \
	    cp $(OUTDIR)/paslangc-arm64 $$d/bin/paslangc; \
	    cp $(BUILDDIR)/dbg-arm64/pasdbg $(BUILDDIR)/bind-arm64/pasbind $$d/bin/; \
	  fi; \
	  for u in $(CORE_UNITS) $(LIB_UNITS); do \
	    b=$$(basename $$u .paslang); cp $(A64DIR)/$$b.pi $(A64DIR)/$$b.o $$d/lib/paslang/aarch64/; \
	    cp '$(A64DIR)/$(LVL_A64)'/$$b.o "$$d/lib/paslang/aarch64/$(LVL_A64)/"; \
	  done; \
	  for l in $(LINGUAS); do \
	    mkdir -p "$$d/share/locale/$$l/LC_MESSAGES"; \
	    cp "$(BUILDDIR)/locale/$$l/LC_MESSAGES/paslang.mo" "$$d/share/locale/$$l/LC_MESSAGES/"; \
	  done; \
	  cp $(PKGDOCS) $$d/share/doc/paslang/; \
	  cp $(addprefix $(TEXIDIR)/,paslang.texi paslang.info paslang.txt) "$(srcdir)/doc/texinfo.tex" scripts/manual_texi.py $$d/share/doc/paslang/; \
	  cp $(BOOKDIR)/manual/index.html $$d/share/doc/paslang/manual/; \
	  cp -rH --no-preserve=mode examples $$d/share/paslang/examples; \
	  rm -rf $$d/share/paslang/examples/build; \
	  tar -C $(BUILDDIR)/pkg --owner=0 --group=0 --numeric-owner -czf $$d.tar.gz $$n; \
	  echo "$$d.tar.gz"; \
	done

# The packages of the distributions, for amd64 and arm64
# (scripts/distpkg.py): .deb, .rpm, Arch's .pkg.tar.zst and Slackware's
# .tgz, each installing under /usr, into build/pkg/dist.
distpkg: package
	python3 scripts/distpkg.py

# Validate all archive formats and execute both relocated package compilers.
check-release: release-assets
	python3 scripts/check_release.py

# Everything a release carries, in build/pkg/release: the two archives
# of make package for this version (an older version's, left in
# build/pkg, stays out), the packages of make distpkg, and SHA256SUMS of
# them all. Every release uploads the whole directory.
release-assets: distpkg
	@set -e; \
	v=$$($(OUTDIR)/paslangc -v | grep -o 'paslangc  *[0-9][0-9.]*' | head -1 | awk '{print $$2}'); \
	test -n "$$v"; \
	rm -rf $(BUILDDIR)/pkg/release; mkdir -p $(BUILDDIR)/pkg/release; \
	cp $(BUILDDIR)/pkg/paslang-$$v-linux-*.tar.gz $(BUILDDIR)/pkg/dist/* $(BUILDDIR)/pkg/release/; \
	cd $(BUILDDIR)/pkg/release && sha256sum * > SHA256SUMS && cat SHA256SUMS

# Use the same unit sets as install. A local library or an extra CPU
# profile in the SDK directory belongs to its owner.
SDK_UNITS := $(basename $(notdir $(CORE_UNITS) $(LIB_UNITS)))
SDK_SHA_UNITS := $(basename $(notdir $(SHA_UNITS)))
uninstall: uninstall-manual
	@set -e; for l in $(LINGUAS); do \
	  d="$(DESTDIR)$(localedir)/$$l"; rm -f "$$d/LC_MESSAGES/paslang.mo"; \
	  rmdir "$$d/LC_MESSAGES" "$$d" 2>/dev/null || :; \
	done
	for f in $(NOTICES); do rm -f "$(DESTDIR)$(docdir)/$$f"; done
	@rmdir "$(DESTDIR)$(docdir)" 2>/dev/null || :
	rm -f "$(DESTDIR)$(bindir)/paslangc" "$(DESTDIR)$(bindir)/pasdbg" "$(DESTDIR)$(bindir)/pasbind"
	if [ -x $(OUTDIR)/paslangc-arm64 ]; then rm -f "$(DESTDIR)$(bindir)/paslangc-arm64"; fi
	@set -e; d="$(SDK_LIB)"; \
	if [ -n '$(AMD64)' ]; then \
	  for u in $(SDK_UNITS); do rm -f "$$d/$$u.pi" "$$d/$$u.o" "$$d/$(LVL_X64)/$$u.o"; done; \
	  for u in $(SDK_SHA_UNITS); do rm -f "$$d/$(LVL_X64_SHA)/$$u.o"; done; \
	  rmdir "$$d/$(LVL_X64)" "$$d/$(LVL_X64_SHA)" 2>/dev/null || :; \
	fi; \
	if [ -n '$(ARM64)' ]; then \
	  for u in $(SDK_UNITS); do rm -f "$$d/aarch64/$$u.pi" "$$d/aarch64/$$u.o" "$$d/aarch64/$(LVL_A64)/$$u.o"; done; \
	  rmdir "$$d/aarch64/$(LVL_A64)" "$$d/aarch64" 2>/dev/null || :; \
	fi; \
	rmdir "$$d" 2>/dev/null || :

installdirs:
	@set -e; for l in $(LINGUAS); do mkdir -p "$(DESTDIR)$(localedir)/$$l/LC_MESSAGES"; done
	mkdir -p "$(INFO_DEST)" "$(DESTDIR)$(docdir)" "$(DESTDIR)$(bindir)" "$(SDK_LIB)"
	if [ -n '$(AMD64)' ]; then \
	  mkdir -p "$(SDK_LIB)/$(LVL_X64)"; \
	fi
	if [ -n '$(ARM64)' ]; then \
	  mkdir -p "$(SDK_LIB)/aarch64" "$(SDK_LIB)/aarch64/$(LVL_A64)"; \
	fi

# The normal installation test can run after removal of the build products.
# Check every installed level even on hosts that cannot execute it.
level_objects = $(foreach u,$(2),"$(SDK_LIB)/$(1)/$(notdir $(basename $(u))).o")
installcheck: | $(BUILDDIR)
	cmp "$(INFO_FILE)" "$(INFO_DEST)/paslang.info"
	@set -e; for tool in paslangc pasdbg pasbind; do \
	  PASLANG_LOCALEDIR="$(DESTDIR)$(localedir)" LC_ALL=es_ES.UTF-8 "$(DESTDIR)$(bindir)/$$tool" -h > $(BUILDDIR)/$$tool-help.es; \
	  grep -q '^Uso:' $(BUILDDIR)/$$tool-help.es; \
	done
	@python3 -I scripts/check_notices.py --installed "$(DESTDIR)$(docdir)" \
	  $(if $(AMD64),--library "$(SDK_LIB)") \
	  $(if $(ARM64),--library "$(SDK_LIB)/aarch64") \
	  --objects $(if $(AMD64),$(call level_objects,$(LVL_X64),$(CORE_UNITS) $(LIB_UNITS)) \
	    $(call level_objects,$(LVL_X64_SHA),$(SHA_UNITS))) \
	  $(if $(ARM64),$(call level_objects,aarch64/$(LVL_A64),$(CORE_UNITS) $(LIB_UNITS))) \
	  --units $(CORE_UNITS) $(LIB_UNITS)
	@set -e; \
	if [ -n '$(AMD64)' ]; then \
	  python3 -I scripts/check_environment_names.py $(SDK_DISCOVERY) --compiler "$(DESTDIR)$(bindir)/paslangc" --library "$(SDK_LIB)" --target amd64; \
	fi; \
	if [ -n '$(ARM64)' ]; then \
	  if [ -z '$(AMD64)' ]; then \
	    python3 -I scripts/check_environment_names.py $(SDK_DISCOVERY) --compiler "$(DESTDIR)$(bindir)/paslangc" --library "$(SDK_LIB)/aarch64" --target arm64; \
	  elif [ -x "$(QEMU_A64)" ]; then \
	    python3 -I scripts/check_environment_names.py $(SDK_DISCOVERY) --compiler "$(DESTDIR)$(bindir)/paslangc" --library "$(SDK_LIB)/aarch64" --target arm64 --qemu "$(QEMU_A64)"; \
	  else \
	    echo 'check_environment_names: installed arm64 execution skipped, QEMU is not built'; \
	  fi; \
	fi
	env -u PASLANG_LIB "$(DESTDIR)$(bindir)/paslangc" $(SDK_FU) -cpu base -o $(BUILDDIR)/paslang-installcheck testdata/hello.paslang
	$(BUILDDIR)/paslang-installcheck
	rm -f $(BUILDDIR)/paslang-installcheck $(BUILDDIR)/paslang-installcheck.s $(BUILDDIR)/paslang-installcheck.o $(BUILDDIR)/paslang-installcheck.ld $(BUILDDIR)/paslang-installcheck.link
	env -u PASLANG_LIB "$(DESTDIR)$(bindir)/paslangc" $(SDK_FU) -cpu base -o $(BUILDDIR)/paslang-installcheck-who examples/pasroutines/who.paslang
	$(BUILDDIR)/paslang-installcheck-who
	rm -f $(BUILDDIR)/paslang-installcheck-who $(BUILDDIR)/paslang-installcheck-who.s $(BUILDDIR)/paslang-installcheck-who.o $(BUILDDIR)/paslang-installcheck-who.ld $(BUILDDIR)/paslang-installcheck-who.link

# Check distributed, machine-independent editions without rewriting sources.
dist: check-seeds check-po $(srcdir)/doc/paslang.texi $(srcdir)/doc/paslang.info $(srcdir)/doc/paslang.txt $(srcdir)/docs/manual/index.html
	MAKEINFO='$(MAKEINFO)' python3 -IB scripts/manual_texi.py --check
	python3 -IB scripts/source_dist.py

distcheck: dist
	python3 -IB scripts/check_dist.py

mostlyclean: clean

distclean: clean
	@set -e; for f in $(source_links); do \
	  if [ -L "$$f" ] && [ "$$(readlink "$$f")" = "$(srcdir)/$$f" ]; then rm -f "$$f"; fi; \
	done
	rm -f config.mk config.status config.log

maintainer-clean:
	@echo 'This command is intended for maintainers to use; it'
	@echo 'deletes files that may need special tools to rebuild.'
	rm -f TAGS
	$(MAKE) distclean

clean:
	rm -rf $(OUTDIR) $(BUILDDIR)

# P412: by hand, not in check. make sqllogic SLT=DIR runs every .test file under DIR (sqllogictest's test
# directory) through testdata/sqllogic.paslang, JOBS at a time; make sqldiff FIRST=1 LAST=100 NQ=300 makes the
# scripts of those seeds with scripts/gen_sqllogic.py (the answers SQLite's own) and runs them.
.PHONY: sqllogic sqldiff
JOBS ?= 4
FIRST ?= 1
LAST ?= 20
NQ ?= 300
sqllogic: $(OUTDIR)/paslangc libs | $(BUILDDIR)
	@test -n "$(SLT)" || { echo "make sqllogic SLT=DIR, DIR holding the .test files of sqllogictest"; exit 1; }
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqllogic testdata/sqllogic.paslang
	find $(SLT) -name '*.test' | sort | xargs -n 8 -P $(JOBS) $(BUILDDIR)/sqllogic -q

sqldiff: $(OUTDIR)/paslangc libs | $(BUILDDIR)
	$(OUTDIR)/paslangc -o $(BUILDDIR)/sqllogic testdata/sqllogic.paslang
	mkdir -p $(BUILDDIR)/sqldiff
	s=$(FIRST); while [ $$s -le $(LAST) ]; do \
	  python3 -I scripts/gen_sqllogic.py $$s $(NQ) $(BUILDDIR)/sqldiff/g$$s.test; \
	  if $(BUILDDIR)/sqllogic -max 8 $(BUILDDIR)/sqldiff/g$$s.test > $(BUILDDIR)/sqldiff/g$$s.log 2>&1; then rm -f $(BUILDDIR)/sqldiff/g$$s.test $(BUILDDIR)/sqldiff/g$$s.log; else echo "seed $$s differs: $(BUILDDIR)/sqldiff/g$$s.log"; fi; \
	  s=$$((s+1)); done
