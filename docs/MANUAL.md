# The paslang programmer's manual

paslang is Pascal with the good parts of Go underneath: 64-bit integers,
UTF-8 strings, routines that park instead of blocking a thread, channels,
a hash map in the language, and the sync types of a modern runtime. The
compiler, `paslangc`, emits native code for GNU/Linux on amd64 and arm64.
Programs link statically unless they declare external C routines. A
garbage collector gives back the memory a program no longer reaches.

Every program in this manual lives in `examples/` with the output it must
print beside it. `make check` compiles and runs them all, so what you read
here is what the compiler does today. Where a section says "prints", the
text that follows is the exact output.

Contents

1. Getting started
2. Programs and units
3. Values and types
4. Control flow
5. Routines
6. Records, pointers, arrays and slices
7. Classes and interfaces
8. Generics
9. Errors: raise, try, finally
10. Routines that run concurrently: pas, channels, select
11. Maps
12. JSON
13. Sync: mutex, rwmutex, waitgroup, cond, once
14. Strings and hashing
15. Reals and the calculation set
16. The core library and pasnet
17. The clock, chance and order
18. SysUtils
19. The runtime model
20. Limits and differences from other Pascals
21. Reserved words
22. Command reference

## 1. Getting started

Install a binary package or unpack a release archive to get `paslangc`
and its units. [Latest release](https://github.com/garacil/paslang/releases/latest)

To build from source, get the [development archive](https://codeload.github.com/garacil/paslang/tar.gz/refs/heads/main)
or use the Git checkout below. Both work without a browser or account.
See the [build requirements](../README.md#building) for the bootstrap and tools.
With no compatible compiler installed, the build starts from the assembly
in `bootstrap/`. Run `make check-seeds` to check the two archives and
their link commands. The [bootstrap guide](../bootstrap/README.md)
explains how to regenerate both from the original Pascal sources.
Run the last three commands from the source directory if you unpacked the archive.

```sh
git clone --depth 1 https://github.com/garacil/paslang.git
cd paslang
./configure
make all
sudo make -o all install    # optional, for the default prefix /usr/local
```

To try the tools without installing them permanently, run `make check-offline`
as an ordinary user from a fresh source directory. The test builds from
the shipped seed, installs under a temporary prefix and runs `make installcheck`.
It compares the installed files and runs the condition variable and channel
examples with one scheduler processor. See [INSTALL](../INSTALL) for the
prerequisites and how to run with the network disconnected.

The build uses GNU gettext `msgfmt` to compile the message catalogs.
It produces `bin/paslangc`, `bin/pasdbg`, `bin/pasbind` and the host's core and library units. On amd64, configure with `--enable-arm64` to build
the arm64 units as well. Use `bin/paslangc` from the checkout if you
skip installation.

To keep the source directory read-only, run its `configure` script
from an empty build directory. For example, from the parent of the
`paslang` checkout, run

```sh
mkdir paslang-obj
cd paslang-obj
../paslang/configure --prefix="$HOME/.local"
make all
make install
make installcheck
```

Another build directory can use the same sources with different options.
`--srcdir=../paslang` sets the source directory explicitly. By default
`configure` checks the script directory, the current directory and its
parent. Run `./config.status` to recreate the configuration in the
original build directory. The source links there include the Makefile.
Keep the sources available while using the build directory.

For a staged installation, use the same absolute `DESTDIR` and directory
overrides throughout. From the build directory above, run

```sh
make install prefix=/usr DESTDIR="$PWD/stage"
make installcheck prefix=/usr DESTDIR="$PWD/stage"
make uninstall prefix=/usr DESTDIR="$PWD/stage"
```

The staged tools are in `stage/usr/bin` and their units are in
`stage/usr/lib/paslang`. The compiler finds this layout after relocation.
If you set `bindir` and `libdir` independently and move the units away
from this layout, pass `-Fu` with the actual unit directory when compiling
a client. For arm64 use its `aarch64` subdirectory.

All three tools translate their help, warnings and errors. Try
`LC_ALL=es LANGUAGE=es paslangc -h` after installation. Use `LC_ALL=C`
for English output in scripts. The first nonempty value of `LC_ALL`,
`LC_MESSAGES` and `LANG` selects the locale. An unset locale, C or POSIX
keeps English, including C.UTF-8. Otherwise `LANGUAGE` can specify a
colon-separated list of languages in order of preference. Missing
translations fall back to English. Command names, identifiers, source
positions, generated code and the debugger protocol stay unchanged.

The tools look for `share/locale` under the prefix containing their
`bin` directory. For a separate `--localedir`, set `PASLANG_LOCALEDIR`
to that directory. To try the catalogs before installation, run
`PASLANG_LOCALEDIR="$PWD/build/locale" LC_ALL=es LANGUAGE=es bin/pasdbg -h`
from the build directory. The source tree includes a translator guide
in `po/README.md`. Run `make check-po` to check the template and catalogs.

The default installation includes the GNU Info manual. Run `info paslang`
or `info -f /usr/local/share/info/paslang.info` with the default prefix.
If `install-info` is available, installation also registers the manual in
the Info directory. Use `make install-info` to register it later.
The `install-html`, `install-pdf`, `install-dvi` and `install-ps` targets
build and install individual editions. Pass `--infodir`, `--htmldir`,
`--pdfdir`, `--dvidir` and `--psdir` to `configure` to choose their directories.
Use the same `DESTDIR` when installing or removing staged manuals.

Run `make dist` to create a versioned source archive. See `INSTALL` in
its top directory for the build requirements and a reproducibility check.

Run `make uninstall` without overrides to remove the original installation.
It leaves unrelated files in the SDK directory. Run `make distclean`
to remove `bin/`, `build/`, the configuration and the links created by
`configure`. An in-tree build keeps the source Makefile.

Use `./configure --version` to identify the sources before building.
The last field on the first line is the release number. Compare it
with the same field from `bin/paslangc --version`,
`bin/pasdbg --version` and `bin/pasbind --version` to check the tools you built.

For help, bug reports, patches and corrections to this manual, email
`garacilb@gmail.com`. Include the relevant section or a small example,
the output of `paslangc -v`, the target, the command, and the expected and
actual results. Remove private data first. See the [contribution guide](../README.md#support-and-contributions)
for patch instructions.

By default, `make` builds paslangc for the processor of the machine
that builds it. Use `make SELF_CPU=base` in a clean build to make a
compiler that runs on the architecture's baseline CPU. Release packages
carry compilers built for `base`. See `-cpu` in §22.

To read this manual offline in a source checkout, run
`info -f ./doc/paslang.info`. Press `m` and enter a chapter name such
as `Channels`. Press `u` to return to its parent, `i` to look up a
subject such as `TcpListenAt`, or `q` to quit. To open the debugger
reference directly, run `info -f ./doc/paslang.info -n Debugging`.

The smallest program is a name, a body and one line of output
(`examples/hello.paslang`):

```pascal
{ The smallest program: a name, a body, one line of output.
  Compile and run:  paslangc -o hello examples/hello.paslang && ./hello }
program hello;

begin
  WriteLn('hello world');
end.
```

```
paslangc -o hello examples/hello.paslang
./hello
```

prints

```
hello world
```

A source file ends in `.paslang` and is one program, one unit, or one
package. Comments are `{ braces }` and `// to the end of the line`. A
brace comment ends at its first `}` and does not nest, as in every
Pascal: in `{ see {x} here }` the comment ends after `x` and ` here }` is
read as code, which the compiler says with the place of the comment,
the brace inside it and the `}` that ended it (1.3.15, P647).
A stray `}` also points to the end of a preceding brace comment on the
same line.
Identifiers and keywords are case-insensitive, as in every Pascal:
`Total` and `total` are one name, and a second declaration of it says
so, `duplicate identifier total (written Total before: the case of
letters does not tell names apart)`. The optional `-warn-case-shadow` reports
a local declaration that hides a name whose spelling differs only in
case in an enclosing scope. The warning gives both spellings and the
local declaration's position. Warnings go to standard error and
successful compilation exits 0.

### Security

To report a sensitive issue, email Germán Luis Aracil Boned at
`garacilb@gmail.com` with the affected component and version. Ask how
to exchange details privately. Keep personal data, credentials, source
archives, logs and core dumps out of the first message and public
reports. Ordinary email provides no guarantee of end-to-end encryption.

#### Installation and access

Build as an ordinary user in a directory you control. The compiler
runs GNU `as` and `ld`. Treat source trees, build scripts, units, tools
and the programs you run as trusted inputs. The build, installation
under a writable prefix and `make installcheck` need no elevated rights.
Installation copies files and can update the Info directory. It installs
no privileged helper, set-user-ID program or system service. Use a
writable `DESTDIR` to stage files destined for a protected prefix.
Only the final copy into a protected location needs permission to write
there.

Programs run with the caller's permissions. Linux applies its usual
checks to `Syscall`, files, child processes and sockets. A protected
port or a change of socket group in `httpserver` may require additional
rights. A service can use an inherited listener through `THttpServer.ListenSystemd`.
In `pasnet`, `RaiseFdLimit` only tries to raise the soft descriptor
limit to the current hard limit.

Leave `-debug` off production builds. A connected debugger can read
source and variables, stop routines and restart the program with new
arguments. Use a socket in a private directory as shown in §22.
The terminal mode also opens a socket.

#### Network connections

A TCP stream starts in clear text. Choose HTTPS or another protocol
using TLS when sending credentials or private data. Linking `pastls`
supplies the TLS dialer and upgrader for `pasconn`. The units below
live in `src/lib` and use paslang code and Linux system calls. No
external crypto library or C runtime is linked. Development tests can
use Go and OpenSSL for comparison.

- A `pastls` client offers TLS 1.3 and 1.2 by default. A server requires
  TLS 1.3 unless its `MinVersion` explicitly allows 1.2. The client
  checks the server chain, time and host using `pasx509`. Supply the
  expected host when wrapping an existing stream. `ServerName` overrides
  the host. Keep `InsecureSkipVerify` off. It bypasses trust and name
  checks. Reserve it and synthetic `NowUnix` values for isolated tests.
- The system root pool is loaded once per process on first use.
  `SSL_CERT_FILE` and `SSL_CERT_DIR` influence that load. Control the
  environment and trust files. Nonempty `RootsPem` replaces the system
  pool for that configuration. The client sends an empty certificate
  when asked. Applications must handle client authentication separately.
- `httpclient` encodes Basic credentials in Base64. Anyone who receives
  the header can decode it. The optional `TCookieJar` keeps cookies in
  memory across requests. Keep separate jars for separate identities
  and reset or discard them when finished.
- In `passmtp`, `SmtpAuto` can continue without TLS. In `pasimap`,
  `ImapPlain` starts without TLS. For private mail, require STARTTLS or
  use implicit TLS before authentication, including bearer tokens.
  The guards on LOGIN and PLAIN allow local hosts. Do not rely on them
  for other mechanisms. SMTP also supports legacy CRAM-MD5.

#### Keys and algorithms

- TLS uses ephemeral X25519 or NIST P-256 or P-384 key exchange.
  `pasx25519` and `pased25519` use field arithmetic in `pasfield25519`.
  `pasnist` implements ECDH and ECDSA. The signature units support
  Ed25519, ECDSA and RSA (`pasrsa`) with PSS or PKCS #1 v1.5. TLS 1.3
  uses PSS for RSA handshake signatures.
- `pascipher` supplies AES-128-GCM, AES-256-GCM and ChaCha20-Poly1305
  for TLS records, HKDF and the TLS 1.2 pseudorandom function. The suites
  use SHA-256 or SHA-384. The client offers AES-GCM first in builds with
  AES instructions and ChaCha20 first otherwise. Low-level calls also
  expose AES blocks (including AES-192), counter mode, ChaCha20 and
  Poly1305. Use authenticated encryption and never repeat a nonce with
  the same key.
- `pashash` supplies SHA-2, SHA-3, HMAC, SHA-256 Merkle trees and
  PBKDF2 with HMAC-SHA-1 or HMAC-SHA-256. Reserve MD5 and SHA-1 for
  compatibility. SipHash is a keyed hash for short inputs. Checksums
  and table hashes such as CRC, Adler, FNV, Murmur and xxHash cannot
  authenticate a message.
- For password storage, `argon2` provides Argon2id, Argon2i and Argon2d
  with BLAKE2b. `Argon2idHash` uses 64 MiB, three passes, four lanes,
  a fresh 16-byte salt and a 32-byte tag. Protect the returned verifier,
  which includes the parameters and salt. The application decides where
  to store it. Use `RandomBytes` in `src/rtl/sysutils.paslang` for
  secret bytes. It calls Linux `getrandom`. Use `pasrand` for simulation.
- For existing documents, `paspdf` and `paspdfcrypt` read standard PDF
  encryption revisions 2 through 6 with an empty user password, including
  RC4 and AES-CBC. `paszip` can extract traditional ZipCrypto entries
  and WinZip AES (AE-1 and AE-2, PBKDF2-HMAC-SHA-1, AES in counter mode
  and a truncated HMAC-SHA-1). ZipCrypto lacks authentication.

#### Data lifetime

Keep private key files readable only by the service account. Load the
PEM chain and unencrypted signing key into a `TTlsServerConfig` before
serving. Keep that configuration alive and unchanged while in use.
`SessionTickets` is off by default. If enabled, the configuration can
hold up to 1024 resumable sessions with secrets valid for up to one
hour. Expiry prevents reuse but does not erase the slot immediately.

`TTlsStream.Dispose` closes the transport and drops traffic keys,
initialization vectors and pending record buffers. The stream can
still reference peer certificates and plaintext. Release the stream
and any caller-held copies. The server identity and ticket cache belong
to the configuration. Credentials, headers, keys, decrypted data and
error strings may survive in other buffers. Garbage collection gives
no guarantee of immediate erasure. Test keys and certificates shipped
with the sources are public fixtures. Never deploy them.

Use a private working directory. Generated assembly, objects, unit
interfaces, linker scripts, link arguments and executables can retain
paths, names or literals after compilation. Compiler diagnostics and
debugger transcripts may expose source locations and values. Protocol
errors can include peer text. Limit access to terminal history, saved
output, service logs and crash dumps for as long as they exist.
Redact sensitive fields before sharing a reproducer.

SysUtils uses `TMPDIR` or `/tmp` when the caller omits a temporary
directory. Its temporary file and directory helpers request modes
0600 and 0700 respectively, with fresh random names and exclusive
creation. Close open handles and remove the entries when finished,
including after errors. `GetTempFileName` closes the file it creates
and leaves it on disk. Protect persistent application files too,
including SQLite databases, journals, WAL files and backups.
Removing a file gives no guarantee that its bytes were overwritten.

### Distributing a compiled program

For example, a program that calls `SysUtils.IntToStr` can use the
runtime without incorporating library source into its own modules.
The [paslang Runtime Library Exception](../COPYING.RUNTIME) lets you
distribute the combined target code under terms of your choice if
the modules are independent and you comply with their licenses.
Section 0 defines an independent module. Copying implementation code
into a module can affect whether it qualifies.

The file notices cover the marked units in `src/lib`, including
`pasinotify`, and their compiled forms. The separate notice in
`src/rtl/sysutils.paslang` extends the same permission to SysUtils and
its compiled forms. Of `src/compiler/pasemit.paslang` only the runtime
it emits is covered. The compiler, the library source and compiled
units distributed on their own remain under the GPL.

The permission covers the author's contributions. Check [NOTICE](../NOTICE)
for separate third-party terms, including the math routines in `sqlite`.
The default installation puts both notices in `share/doc/paslang`
under the installation prefix.

## 2. Programs and units

A program is `program Name;` then declarations, then `begin ... end.`.
A unit has an `interface` that programs see, an `implementation`, and
optional `initialization` and `finalization` parts. `uses` names the
units a program or unit needs. The compiler reads the unit's compiled
interface, a `.pi` file, and links its `.o`; it never reparses the unit
source. The constants, types, routines and variables of the interface
are the user's; a variable there is the unit's one copy, which the
program reads and writes. A global of the program with the name of one
in a unit's implementation is another variable. A name the program
declares hides the one of that name a unit it uses declares, whatever
the kind of either, and a variable or a parameter of a routine hides it
inside the routine; the unit's name still reaches it (`geometry.Area`),
and a later unit in `uses` hides an earlier one's the same way (§20).

A unit is how a program of your own is split into parts. What the
language itself provides (strings, maps, trees, heaps, the store, the
hash words, the rotations, the sync types, the calculation set, the
collector, `TObject`) is in the language and needs no `uses`: it is
written as ten core units that every program links without naming
them (§16).
The unit below is a programmer's own:

`examples/units/geometry.paslang`:

```pascal
{ A unit: an interface that programs use, an implementation, and an
  initialization part that runs once before the program body. }
unit geometry;

interface

type
  TPoint = record
    X, Y: Integer;
  end;

function MakePoint(X, Y: Integer): TPoint;
function Manhattan(const A, B: TPoint): Integer;

implementation

function MakePoint(X, Y: Integer): TPoint;
var
  p: TPoint;
begin
  p.X := X;
  p.Y := Y;
  Result := p;
end;

function Manhattan(const A, B: TPoint): Integer;
begin
  Result := Abs(A.X - B.X) + Abs(A.Y - B.Y);
end;

initialization
  WriteLn('geometry ready');
end.
```

`examples/units/usegeom.paslang`:

```pascal
{ Uses the geometry unit. The compiler reads geometry.pi, the compiled
  interface, and links geometry.o; it never reparses the unit source.
  Build: paslangc examples/units/geometry.paslang    (writes build/geometry.pi and .o)
         paslangc -Fu build -o usegeom examples/units/usegeom.paslang }
program usegeom;

uses geometry;

var
  a, b: TPoint;

begin
  a := MakePoint(1, 2);
  b := MakePoint(4, 6);
  WriteLn(Manhattan(a, b));          { 7 }
end.
```

prints

```
geometry ready
7
```

A unit compiled without `-o` goes to `build/<name>.pi` and
`build/<name>.o`, or under `build/a64/` when the target is arm64.
`-Fu <dir>` adds a directory of compiled units. The compiler looks for
a unit's `.pi` in each `-Fu` directory in the order given, then in
`PASLANG_LIB`, in `lib/paslang` beside the directory of the compiler's
`bin` (`/usr/local/lib/paslang` for `/usr/local/bin/paslangc`;
`lib/paslang/aarch64` when the target is arm64), in `build/a64` (arm64
only), in `build`, in
`.`, and beside the source file, and reads the first one it finds.

Separate declarations retain their scopes: a program's `a_b`, unit `a`'s
`b`, and a nested `a.b` are independent routines. The same applies to
unit, type, helper and method names with underscores. Case remains
insignificant within a Pascal scope, so `Same` and `sAME` cannot declare
two routines with the same parameters there.

The compiled interface format is `PASLANGI36`. Its symbol identities keep
length-framed scope components and separate namespaces for ordinary,
member, nested, anonymous and operator routines. These names are resolved
when compiling and linking; programs need no name registry or decoder.
Aliases and generic instances retain their existing declaration identity.
Direct assembler references to generated symbols must use the scoped names:
for example, a program routine `Bait` is `p_f.0_4_bait`. Literal labels written
inside an `asm` block keep exactly the spelling in that block.
Rebuild every application and library `.pi` and `.o` from older formats,
including the matching CPU variants. The loader rejects older interfaces
and names the unit to compile again; dependency checksums also reject a
unit built against another interface. The checksum also covers how an
exported routine uses its parameters. If a routine that borrowed an array
starts saving its address, recompile the units that call it. Changes that
preserve the public declarations and parameter behavior keep the checksum
stable. A caller reading an interface without parameter summaries assumes
the routine may retain a reference.

A cycle between units is permitted when at least one dependency is in an
`implementation uses` clause. A cycle consisting entirely of interface imports
is a compile error. Interfaces record public `USE` edges and private `LINK`
edges separately. The loader completes public bindings before following private
links, which contribute objects and initialization without importing names.
Every unit initializer runs once; finalizers retain reverse completion order.
The emitted public type graph omits private imports and body types that
exported declarations do not reference. Private dependency changes preserve
the public interface checksum when exported declarations and parameter
behavior stay unchanged.
Dependency checksums record direct source imports and implicit core units,
excluding the compiling unit itself. Each imported unit checks its own
dependencies, including private and transitive ones used by the body.
Mutually dependent sources need existing compatible compiled interfaces;
the loader reads `.pi` files and never includes another unit's source.

### Import migration and call ownership

P462 introduced private import isolation in 1.2.402. If an upgrade reports
`unknown identifier NowUnix`, add `pastime` to the affected source's
`uses` clause. Importing `sqlite` does not expose its private time
dependency. The same rule applies to `Monotonic` from `pastime` and to
application helpers: import their declaring unit directly.
When an unknown identifier, procedure or type is exported by an already
linked private unit, the error names that unit and suggests adding it to
`uses`. It still refuses the inaccessible name. More than one possible
unit is listed without choosing one automatically.

Later units in `uses` retain priority, including names exposed through a
public interface import. Earlier compilers applied this inconsistently to
SysUtils and paslib routines. Their shared names are `FileClose`,
`FileCreate`, `FileExists`, `FileOpen`, `FileRead`, `FileSeek`,
`FileWrite`, `IntToStr` and `StrToInt64`. `ToLower` is a SysUtils
string/character helper method and a paslib global, rather than a shared
global routine.
Their contracts can differ: `sysutils.FileExists` excludes directories
and accepts the optional link-following argument, while `paslib.FileExists`
also accepts directories. Use `sysutils.FileExists(path, False)` or
`sysutils.IntToStr(value)` when those are the intended declarations.

The compiler's optional `-warn-import-shadow` flag reports an unqualified
routine call that selects a unit imported through another unit while the
source directly imports another unit exporting the same routine name. It
names the selected declaration, the source import through which it arrived
and the directly imported alternative; qualify the call to choose explicitly.
Warnings use standard error and successful compilation still exits 0.
Default compilation, explicitly qualified calls and deliberate direct imports
of both units remain quiet. Wrong-arity errors name the selected imported
routine and relevant alternative even without the warning flag.

`pasx509` keeps its `paslib` dependency in implementation imports, so
using `pasx509` or `pastls` does not expose compiler file/string helpers.
Rebuild the affected units and their dependants after this dependency change,
including CPU variants; the interface format remains `PASLANGI36`.

Units may use units that use others, to any depth, and a program may
name them in any order: a record of a unit, `TSysError` of `SysUtils`
or one of your own with methods, is one type however many units' `.pi`
bring it in, and a routine of any unit of the chain takes it by `var`
or `out` (1.1.273; the `.pi` of a unit whose interface used a unit that
used a record with methods named the record's own helper by the
record's name, and the record became that helper where the next unit
read it: `var parameter of type TSysError given a TSysError`).

Eleven units are part of the language and need no `uses`; every program
links them. `pasobject` (`TObject`, the root of every class),
`pasroutines` (the sync types), `pasfmt` (what `Write`
prints), `passtr` (the string words), `pashash` (the hash words) and
`pastree` (the ordered tree, the heap and the store) also put their
names in every program; `pasnum` (numbers as text), `pasmap` (the hash
map), `pasheap` (the heap and the collector), `pasquad` (`Quad`) and
`pasjson` (JSON's scans) are only linked. Of each unit only the routines
the program reaches stay in it (§22). Section 16 describes them.

### Packages

A package compiles several units in one go and installs them. Its file
names the package and the units it contains, and nothing else:

```pascal
package shapes;

contains
  geom, draw;

end.
```

`paslangc -install lib shapes.paslang` compiles each unit listed from
its source beside the package file (`geom.paslang`, `draw.paslang`), in
the order given, into `build/` (`build/a64/` for arm64), copies its `.pi`
and `.o` into `lib`, and writes `lib/shapes.pkg`, a few lines of text
naming the package and its units. A unit may use one listed before it.
A program then uses them as any other units: `paslangc -Fu lib -o app
app.paslang`. A package compiled without `-install` stops with `package
requires -install dir`, and a listed unit without its source with
`missing package unit ...`.

### Embedding a file in a string

Use `{$includetext 'path'}` where a string literal can appear in an
expression. For example, a unit can expose a template with

```pascal
const
  Template: string = {$includetext 'templates/welcome.txt'};
```

The compiler reads the file while compiling the unit. The program can
use `Template` after the file is removed. An untyped declaration such as
`const Greeting = {$includetext 'hello.txt'};` also works. The normal
rules for string constants apply, including adjacent literals and
`#nn` bytes. A public untyped constant carries its value in the unit
interface. A client of a compiled unit needs the usual `.pi` and `.o`
files.

Give one nonempty relative file name in single quotes. Double a quote
in a name. Backslashes are literal. A closing brace ends the directive.
The path cannot contain a line break or zero byte. It starts in the
directory of the Pascal source as supplied to the compiler, including
for each unit in a package. A unit in `sources/` can thus read
`'../build/kernel.ptx'`. The compiler follows normal filesystem rules
for symlinks and `..`. It does not search `-Fu` directories. Only use
trusted sources. An inactive conditional branch opens no file.

The value contains every byte in order. The compiler preserves UTF-8,
other encodings, a byte order mark, zero bytes, CRLF and any final
newline. Empty files give an empty string. There is no decoding,
trimming, source expansion or extra byte in the value. Converting a
string for a C API is a separate operation. A missing, unreadable,
nonregular or oversized file gives a compile error at the directive.
The limit is 16 MiB per file. Keep inputs stable during compilation.

Build the file before compiling the source that names it. For example,
add `build/kernel.ptx` as a prerequisite of the unit object in Make.
With `-build-inputs`, the SHA-256 list for that compilation includes
the bytes actually read. Check the list before reusing a compiled
unit. A content change invalidates the list even when the file size
and modification time are unchanged. Rebuild the unit and relink.
Recompile clients when the exported interface changes.

### Conditional compilation

`{$ifdef NAME}`, `{$ifndef NAME}`, `{$else}` and `{$endif}` keep or drop
the code between them, nested as deep as needed, and `{$define NAME}`
and `{$undef NAME}` set a name for the rest of the file. paslang
defines `PASLANG`, `LINUX`, `UNIX` and `CPU64`, and the processor under
the names Free Pascal uses: `CPUX86_64` and `CPUAMD64` on amd64,
`CPUAARCH64` on arm64, so one source builds on either machine:

```
{$ifdef CPUX86_64}
  WriteLn('amd64');
{$else}
  WriteLn('arm64');
{$endif}
```

The processor the code is compiled for (`-cpu`, §22) names its
features too: `CPU_AVX2`, `CPU_SSE42`, `CPU_BMI1`, `CPU_SHA2` on amd64,
`CPU_CRC32`, `CPU_AES`, `CPU_PMULL`, `CPU_SHA2` on arm64, one for every
feature name `-cpu` takes, each defined when that processor has it. A
unit or a program chooses its bodies with them when it is compiled, as
the language's own words choose their kernels, and nothing is tested at
run time; a unit's build for a level (§22) takes that level's (1.1.23,
P148):

```
{$ifdef CPU_AVX2}
  r := PasCaseCmpCpu(p, q, n);   { vpcmpeqb, 32 bytes a step }
{$else}
  r := PasCaseCmpBase(p, q, n);  { the SSE2 or NEON body }
{$endif}
```

The code says its processor itself with `{$CPU spec}` and `{$TUNE
name}` (1.1.114, P261), which take the place of `-cpu` and `-tune`
(§22) from where they stand: `spec` is what `-cpu` takes (a processor
by name, a level, features joined by `+`, `native`, `base`, `max`), and
`name` a processor of the target, `native` or `generic`. A routine is
compiled for the processor in force where its body begins, and the
main block, and a unit's initialization and finalization, for the one
in force where they begin; `CPU_<NAME>` follows `{$CPU}` at once.
`{$CPU DEFAULT}` and `{$TUNE DEFAULT}` give the command line's back.
The directives stand between routines: one inside a body is an error,
since a body's code is one processor's. So the code says what the
command line cannot, and it prevails over it (Regla 14):

```
{$CPU zen4}
function Sum(p: PByte; n: Integer): Integer;   { AVX-512 allowed here }
...
{$CPU DEFAULT}
```

A routine compiled for one processor is not put in place in the code
of another (§5): its instructions are its own.

`{$if expr}` and `{$elseif expr}` keep the code after them when the
expression is true, as Free Pascal's compile-time expressions do. It
takes numbers, `defined(NAME)`, the comparisons `=`, `<>`, `<`, `<=`,
`>` and `>=`, `not`, `and`, `or` and `xor`, bound as paslang's
operators bind (a comparison before `and`, §3), and parentheses; a
value is true when it is not 0, and a name that is not a number is an
error. `{$ifend}` ends one as `{$endif}` does, and a branch not taken
is not read. The version of the paslangc compiling is four numbers:
`PASLANG_VERSION`, `PASLANG_RELEASE`, `PASLANG_PATCH` and
`PASLANG_FULLVERSION`, the three in one, major times a million plus
release times a thousand plus patch (1.1.108 is 1001108). So a source
uses what a version brought and keeps another body for an older
compiler (1.1.108, P263):

```
{$if PASLANG_FULLVERSION >= 1001108}
  r := NewWay(x);                { what 1.1.108 brought }
{$else}
  r := OldWay(x);
{$endif}
```

`{$info msg}`, `{$note msg}`, `{$hint msg}`, `{$warning msg}` and
`{$message msg}` print `msg` on the standard error with the line and
the file, and the compilation goes on; `{$error msg}` and `{$fatal
msg}` stop it there, so a source says which paslangc it needs:

```
{$if PASLANG_FULLVERSION < 1001108}
  {$error this program needs paslangc 1.1.108 or later}
{$endif}
```

Any other directive (`{$mode objfpc}`, `{$H+}`) is read as a comment.
A brace comment ends at the first `}`, so a comment that names a
directive writes it without braces (`$CPU`).

## 3. Values and types

A `const` section names a value of any of these kinds: `N = 3`,
`Ratio = -1.5`, `Name = 'paslang'`, `Nl = #10` (a `Char`, by its code
in decimal, or in hexadecimal as `#$0A` since 1.3.15, as Free Pascal
and Delphi write it; codes join with strings and with each other, so
`#$e2#$82#$ac` is the euro sign's three octets in UTF-8), `Yes = True`,
and `Alias = Name` for another constant. A unit exports the constants of
its interface and keeps those of its implementation. A constant is any
expression of constants: `Size = N * 4 + 1`, `Mask = not 0 shr 1`,
`Greeting = Name + '!'`, `Half = 1 / 2`, `Last = Chr(Ord('A') + 25)`,
`Words = SizeOf(Integer) * 8`, with `Ord`, `Chr`, `Succ`, `Pred`, `Abs`,
`Sqr`, `Odd`, the `Length` of a string, and `Int`, `Trunc`, `Round` and
`Frac` of a real, which give what the program would (`Round` a tie to
even; `UnixDateDelta = Trunc(UnixEpoch)`, 1.1.33, P163). The compiler
works it out; an integer that leaves the 64-bit range (a `Trunc` or a
`Round` too), a division by zero and a `Chr` beyond 255 are compile
errors. An array bound, a subrange, a `case`
label and a default value take the same expressions:
`array[0..N - 1] of Integer`.

An array's index is a range or an ordinal type, as in Free Pascal:
`array[Boolean] of TDayTable`, `array[TColor] of string`,
`array[Char] of Byte`, `array['a'..'z'] of Integer`; `Low` and `High`
of such an array are of that type, so `for c := Low(a) to High(a)` runs
over the colours. Several indexes declare an array of arrays, the first
the outermost, and `m[i, j]` is `m[i][j]`: `const Grid: array[1..2,
1..2] of Integer = ((1, 2), (3, 4))` has `Grid[2, 1] = 3` (1.1.31, P161;
a type name as an index said unknown identifier, a comma a syntax
error). An array fits in 2^31 - 1 bytes: `array[Integer] of Byte` and
a range that runs backwards are compile errors (a backward range made a
dynamic array in silence).

A typed constant, `Limit: Integer = 10`, is a variable that starts with
its value, as in every Pascal: the program may change it. An array
takes `(a, b, c)`, an `array of Char` a string of its length, a record
`(X: 1; Y: 2)` (a field left out is zero), a set `[1, 3..5]`, and a
pointer, class or routine `nil`. One declared in a routine is a static
variable: it keeps its value from call to call.

A variable may be declared with its value too, `var Count: Integer =
40;`, with the values a typed constant takes: a global starts with it,
and a routine's variable takes it again every time the routine is
called, as in Free Pascal. `var Current: TSettings absolute Settings;`
is another name for the variable `Settings`, of the same type: a
global, a routine's variable or a parameter; a unit exports it as that
variable. To see a variable as another type, a view does it:
`PByte(@x)^` (1.1.19, P144; both were syntax errors). `var Window: Word
absolute Settings.Window;` is another name for that field of a global
record, and of a record inside it, `Settings.Inner.Hi`, as SysUtils'
`TwoDigitYearCenturyWindow` is `DefaultFormatSettings`' field of that
name (1.1.32, P162).

`examples/values.paslang`:

```pascal
{ The basic values: 64-bit integers, UTF-8 strings, characters,
  booleans and binary64 reals, with the operators that belong to each. }
program values;

var
  i, j: Integer;          { 64-bit, signed; LongInt and Int64 are the same }
  s: string;              { UTF-8 bytes, any length }
  c: Char;                { one byte }
  b: Boolean;
  r: Real;                { IEEE binary64, as Double; Single is binary32 }

begin
  i := 9223372036854775807;         { the largest Integer }
  WriteLn(i);
  j := 7;
  WriteLn(j div 2, ' ', j mod 2);   { integer quotient and remainder: 3 1 }
  WriteLn(j / 2);                   { / is always real division: 3.5 }
  WriteLn(j shl 3, ' ', j shr 1, ' ', j and 3, ' ', j or 8, ' ', j xor 1);
  s := 'año';                       { three characters, four bytes }
  WriteLn(Length(s));               { 4: Length counts bytes }
  c := s[1];                        { s[i] is a byte, 1-based }
  WriteLn(c);                       { a Char prints as the character: a }
  WriteLn(Ord(c));                  { 97, the code of a }
  s := s + ' nuevo';                { + concatenates }
  WriteLn(s);
  WriteLn(Copy(s, 6, 5));           { Copy(s, from, count), 1-based: nuevo }
  b := (j > 3) and (s <> '');       { and, or, not on booleans short-circuit }
  WriteLn(b);                       { a Boolean prints as True or False }
  r := 1.5 + j;                     { an integer promotes to real }
  WriteLn(r);                       { 8.5 }
  WriteLn(Round(2.5), ' ', Trunc(-2.7), ' ', Sqrt(16));   { 2 -2 4.0 }
end.
```

prints

```
9223372036854775807
3 1
3.5
56 3 3 15 6
4
a
97
año nuevo
nuevo
True
8.5
2 -2 4.0
```

The sizes are fixed and the same on both targets:

| Type | Size | Notes |
|------|------|-------|
| `Integer`, `LongInt`, `Int64`, `SizeInt`, `NativeInt`, `PtrInt`, `Cardinal`, `QWord`, `UInt64`, `Rune` | 8 | one signed 64-bit integer under every name |
| `Byte` `UInt8` · `Int8` `ShortInt` · `Word` `UInt16` · `Int16` `SmallInt` · `UInt32` `LongWord` `DWord` · `Int32` | 1, 1, 2, 2, 4, 4 | six types (the names between dots are one), whose values keep their width: `Byte` 0..255, `Int8` −128..127, `Word` 0..65535, `Int16` −32768..32767, `UInt32` 0..4294967295, `Int32` −2147483648..2147483647; 1, 2 or 4 bytes in memory (a local or a global keeps a word's slot); `High(T)` and `Low(T)` are constants of the type; the names are reserved words (§21) |
| `Boolean` | 8 | `False` is 0, `True` is 1; only a Boolean goes into one, `Boolean(x)` turns a number or a pointer into one (§3) |
| an enumeration, a subrange | 8 | an integer; a subrange's values are its host's: `1..10` integers, `'0'..'9'` characters, `Mon..Fri` the enumeration's members |
| `Char`, `AnsiChar` | 1 | a byte, its own type: `Ord(c)` is its code |
| `string` | 16 | pointer and byte length; no 255 cap, no trailing zero; the characters are copied on the first write after they are shared |
| `Real`, `Double` | 8 | one IEEE binary64 |
| `Single` | 4 | IEEE binary32, worked out in 32 bits; with a Double it widens, and a Double becomes a Single only through `Single(x)` |
| `Quad` | 16 | IEEE binary128 in software, the same bits on both machines; everything widens to it, and it becomes a Double only through `Double(x)` (§15) |
| `Currency` | 8 | signed integer ten-thousandths from −922337203685477.5808 to 922337203685477.5807; checked arithmetic and once-rounded decimal input; binary-float conversions are explicit (§18) |
| `^T`, a class, a map, a chan | 8 | one machine word; `nil` is zero; two pointer types to one type are one type, whichever unit declares them, `PChar` too (1.1.34, P164) |
| `array of T` | 24 | a slice: pointer, length, capacity |
| `array[a..b] of T`, `array[I] of T` | (b-a+1) × SizeOf(T) | fixed, no header; the index a range or an ordinal type `I` (`Boolean`, `Char`, `Byte`, an enumeration, a subrange), and `array[1..3, 1..4] of T` is `array[1..3] of array[1..4] of T` |
| `set of T` | 8 or 32 | a bitset: one word for elements 0..63, 32 bytes up to 255 |
| `procedure of object`, `function ... of object` | 16 | code pointer and Self |
| a routine value, `procedure(...)`, `function(...): T` | 16 | code pointer and environment (§5) |
| an interface value | 16 | object and method table |

The type that is asked for decides the width of integer work: the
variable assigned, a value parameter, `Result`, a `for` counter, a
conversion `T(e)`. With `b: Byte = 255`, `i := b + 1` and `Integer(b + 1)`
are 256 while `b := b + 1` is 0. With no such context an integer
expression works in its widest operand's type (a constant with no type
adapts to the other operand), so `WriteLn(b + 1)` prints 0 and
`WriteLn(b + 1 + i)` works in `Integer`. A signed and an unsigned type
join in the signed type that holds both: `Byte` and `Int8` in `Int16`,
`Word` and `Int16` in `Int32`, `UInt32` and `Int32` in `Integer`.
Widening is implicit; narrowing needs a conversion, which keeps the low
bits (`Byte(300)` of a variable is 44), so `b := i` and `b := b + i` do
not compile, and an `Int8` into a `Word` needs `Word(x)`, since -1
is no `Word`. A constant that does not fit is a compile error:
`b := 300`, `Byte(300)`, `Byte(-1)`, a case label, a typed constant, a
default value, an argument, `WriteLn(b + 300)`. `shr` keeps the sign in
`Int8`, `Int16` and `Int32`; `div` and `mod` wrap like the rest; `Inc`
and `Dec` wrap; a `for` with a narrow counter stops on its limit, so
`for b := 0 to 255` ends. A `var` parameter takes its own type.
`Inc` and `Dec` of a variable in memory, a field or an element, by a
constant, a variable or a field of an object a register holds, are on
amd64 one `add` or `sub` at the place's width with the place as its
operand (`addq $1, v_g(%rip)`, `addb $100, 18(%rdi)`), whose stored
bits are those the wrap leaves, and on arm64 its load, add and store
(1.1.288, P402).

Arithmetic whose result is `UInt32` uses 32-bit add, subtract, multiply,
bitwise and negation instructions on amd64 and arm64. Their register
results are zero-extended directly. Constant products use the selected
processor's costs at that width. A wider result context still computes
at its wider width, and a pointer read keeps its declared memory width
even when an explicit conversion keeps only its low 32 bits. Shift counts
keep the language's modulo-64 rule; rotations use the operand width.

`examples/narrow.paslang`:

```pascal
{ Integers of every width: the type that is asked for decides the width
  of the work, a narrow value wraps at its width, widening is free and
  narrowing is written. }
program narrow;

type
  TPacked = record
    B: Byte;
    W: Word;
    I: Int32;
  end;

var
  b: Byte;
  s8: Int8;
  w: Word;
  i: Integer;

begin
  b := 255;
  i := b + 1;                       { the target is an Integer: 256 }
  WriteLn(i, ' ', Integer(b + 1));  { 256 256 }
  b := b + 1;                       { the target is a Byte: it wraps to 0 }
  WriteLn(b);                       { 0 }
  b := 200;
  WriteLn(b + 100);                 { no target: Byte work, 44 }
  s8 := -128;
  WriteLn(s8 - 1, ' ', s8 shr 1);   { Int8 wraps to 127; shr keeps the sign: -64 }
  w := Word(s8);                    { an Int8 into a Word needs Word(x) }
  WriteLn(w);                       { 65408 }
  WriteLn(b + s8);                  { a Byte and an Int8 join in Int16: 72 }
  i := 300;
  b := Byte(i);                     { narrowing keeps the low bits: 44 }
  WriteLn(b, ' ', High(Byte), ' ', Low(Int8), ' ', High(Word));
  WriteLn(SizeOf(Byte), ' ', SizeOf(Word), ' ', SizeOf(Int32), ' ', SizeOf(TPacked));
  i := 0;
  for b := 250 to 255 do            { a narrow counter stops on its limit }
    i := i + b;
  WriteLn(i, ' ', b);               { 1515 255 }
end.
```

prints

```
256 256
0
44
127 -64
65408
72
44 255 -128 65535
1 2 4 8
1515 255
```

A string is a value, as an integer is: `t := s` then `s[1] := 'j'`
leaves `t` as it was. Assigning a string, passing it or storing it in a
record, an array or a map shares its characters, and the first write
through any holder copies them (copy on write); writing into a literal
writes into a copy. A pointer taken with `@s[i]` points into characters
of `s` alone.

`WriteLn` and `Write` print integers, reals, strings, booleans (as
`True` or `False`) and characters. A `Char` prints as the character, its byte;
`Ord(c)` prints the code. A `Rune` is an integer and prints as one.

`/` always divides as reals, even `10 / 4`. `div` and `mod` stay integer.
`+ - *` are real when either side is real, and a comparison promotes an
integer side. An integer where a real is expected becomes that real: in
an assignment, an argument for a real parameter, `Result`, `Exit(n)` and
`Send` on a channel of reals. A `var` parameter takes a variable of its
own type. `Round` is round-to-nearest, ties to even. `WriteLn` of a
real prints up to 6 decimals, always at least one: `4.0`, `2.5`. It is
the exact value rounded once to that precision, a tie to the even
digit, at any size: `1e20` is `100000000000000000000.0`, `2/3` is
`0.666667`, `1/0` is `+Inf`, `-1/0` is `-Inf`, `0/0` is `NaN`. A real
literal is the nearest double to what it says, subnormals too.
A real where an integer, a `Boolean` or an enumeration goes is a compile
error that says to write `Trunc` or `Round`, and `Ord` of a real is one
too, as is a conversion like `Int64(d)` or `Byte(d)`; `d as UInt64` sees
its bits (§3, views). `Trunc`, `Round`, `Floor` and `Ceil` of a NaN, an infinity or a
real out of `Integer`'s range stop the program with
`real out of integer range at line N`, the same on both machines
(-2^63 itself converts). `Single` and `Quad` are in §15.

An enumeration and a subrange are integers. A subrange is of a host
type, the type of its bounds, and its values are the host's: `TDigit =
'0'..'9'` is a subrange of `Char`, so a `TDigit` prints as a character,
joins a string, compares with a `Char` and takes a `'7'`; `TWork =
Mon..Fri` is a subrange of the enumeration, whose members it takes and
into which it goes, and `set of TWork` is a set of that enumeration's
kind (`[Red]` of another is refused). A constant out of the subrange is
a compile error (`constant #120 does not fit TDigit`).
`Ord(x)` reads any ordinal;
`Succ(x)` and `Pred(x)` are the next and the previous value, of the same
type. `Chr(n)` is the `Char` whose code is `n`: a constant past 255 is a
compile error, and a value that varies keeps its low byte (`Chr(i)` of
an `i` of 300 is `Chr(44)`). `Char(n)` and aliases of `Char` have the
same conversion rule. A one-byte literal stays a character constant:
`Char('A')` and `Char(#255)` can appear in constant declarations and
default arguments. The byte boundary remains inside an enclosing
conversion: `Integer(Chr(i))` and `Ord(Char(i))` both read 44 for an
`i` of 300. The argument is evaluated once. A constant outside 0..255
is refused at its character constructor, including in an ordinary
expression such as `WriteLn(Integer(Chr(256)))`.
`not` of a Boolean negates it and `not` of an integer flips its bits:
`not 5` is -6.
`Integer(p)` reads a pointer, class, map, chan or ordinal as a number;
`Pointer(n)` is the way back. `@x` is the address of `x`, and `%x` is
the same, a second spelling. Pointers, views over memory and how they
are checked are in §6.
`Default(T)` is the zero value of any type `T`; `Default(Integer)`,
`Default(string)` and `Default(Boolean)` too since 1.0.136 (the compile
stopped on them with `Default type`). A record's, a static array's or a
set's `Default(T)` is a value wherever one stands, an argument by value or
`const` among them (1.1.272: until then the routine read it through nil).
`SizeOf(T)` and `SizeOf(expr)` give sizes. A bare type name, including
`json`, is a type operand; a quoted name is a string expression, so
`SizeOf('Byte')` is 16. The expression is checked but not evaluated:
`SizeOf(Char('A'))` is 1, and an invalid conversion such as
`SizeOf(Integer(1.5))` is refused just as it is outside `SizeOf`.
A cast inside `High` or `Low` is also a complete expression:
`Ord(High(Char('A')))` is 255 and `Ord(Low(Char('A')))` is 0.

A set, `set of T`, is a bitset for a `T` whose values lie in 0..255:
`Char`, `Byte`, a `Boolean`, an enumeration or a subrange. Up to
element 63 it is one word; past it, 32 bytes (`set of Char`, `set of
Byte`). `[1, 3..5]` is a set and `[]` the empty one; `+` is the union,
`*` the intersection, `-` the difference, `=` and `<>` compare, `<=`
and `>=` test a subset and a superset, `x in s` tests (a value of
0..255 against a set of constants is one test of the bit in the set's
word, nothing pushed, 1.1.281), `Include(s, x)` and `Exclude(s, x)`
change the variable, and `for x in s do` walks the members from the
lowest:

```pascal
type
  TChars = set of Char;
const
  Blanks: TChars = [' ', #9];
var
  ident: TChars;
  c: Char;
begin
  ident := ['a'..'z', 'A'..'Z', '0'..'9', '_'];
  Include(ident, '$');
  if not ('-' in ident) and (Blanks * ident = []) then
    for c in ident - ['a'..'z', 'A'..'Z'] do
      Write(c);                     { $0123456789_ }
  WriteLn;
end.
```

A list takes its type from its elements and from where it goes; sets
of one kind and other ranges meet in the set that holds both, and a
set goes into another of its kind keeping what that one can hold, as
Free Pascal does. An element out of the set's range is in no set (`x
in s` is false); a list's element known only at run time outside the
set's range stops the program. A list of strings or reals is a list,
not a set: it goes where a slice or an open array goes, and `for s in
['ab', 'cd'] do` walks it in its order. A set goes only where a set
goes: `i := [1, 2]` is a compile error (1.0.136; it stored the
bitmask), and `Write` does not print one. On a processor with AVX2 an
operation on two sets of 32 bytes is one instruction (TYPES.md, Sets).

Every local variable starts as zero: an `Integer` is 0, a `string` is
empty, a slice and a map are `nil`, a record has zero fields. A local,
or a `Result`, that every path of the routine writes before reading it
is not cleared at all, since nothing could tell (1.1.138).

### Operators, bits and compound assignment

The operators bind in six levels, the tightest first:

| Level | Operators |
|---|---|
| 1 | unary `+`, `-`, `not`, `@` (also written `%`) |
| 2 | `*` `/` `div` `mod` `shl` `shr` `sar` `rol` `ror` |
| 3 | `+` `-` |
| 4 | `=` `<>` `<` `<=` `>` `>=` `in` `is` `as` |
| 5 | `and` `nand` `andnot` |
| 6 | `or` `xor` `nor` `xnor` |

A comparison binds before `and` and `or`, as in C and Go (in other
Pascals it binds after them): `(j > 3) and (s <> '')` needs no
parentheses, and `x and 4 = 4` reads `x and (4 = 4)`. That mixes a
Boolean with an integer, so it is a compile error that says to write
`(x and 4) = 4`.

The operands of an expression are worked out left to right, and so are
the arguments of a call and the calls among them: in `v + Bump(v)`,
where `Bump` changes its `var` parameter, `v` is read before the call,
and `F(1) + G(2) * H(3)` calls `F`, `G` and `H` in that order. An operand
no call can change, a constant or a variable of the routine whose
address nobody takes, that no nested routine or closure names and that
is no `var` parameter, may be read after a call to its right, which
gives the same value (P326); so may `Result`, when no nested routine
names it and its address is not taken, and a global of the program
that no routine names and whose address nobody takes, read in the main
block (1.1.223); every `-inline` gives
the same answer.

`and`, `or`, `xor` and `not` work on two Booleans (a Boolean `and` and
`or` short-circuit) or on the bits of two integers. A test of one value
against both ends of a constant range, `(c >= '0') and (c <= '9')` or
`(b < 48) or (b > 57)`, constants on either side and `<` or `<=` alike,
is worked out as one subtraction and one compare without sign
(1.1.146), as Go's compiler does; the value is read once, which is all
the two tests would read, since neither side may call. A comparison of
integers as a condition, of an `if`, a `while` or an `until`, is one
compare and one branch however deep its sides, never a Boolean made and
tested (1.1.277, P390), and the left side of an operation deeper than
the registers left to work it out waits in a register while the right
one is worked out, not on the stack (1.1.278, P391). The logic family
adds four words, on Booleans and integers alike:

| Operator | Is | `12 op 10` |
|---|---|---|
| `a nand b` | `not (a and b)` | -9 |
| `a nor b` | `not (a or b)` | -15 |
| `a xnor b` | `not (a xor b)` | -7 |
| `a andnot b` | `a and not b`: the bits of `a` that `b` clears | 4 |

`sar`, `rol` and `ror` complete the shifts:

- `a shl n` moves the bits left; zeros come in.
- `a shr n` moves them right: zeros come in, except in `Int8`, `Int16`
  and `Int32`, where copies of the sign do.
- `a sar n` moves them right with copies of the top bit of `a`'s width
  coming in, whatever its sign: for `b: Byte = $C8`, `b sar 1` is `$E4`
  (228).
- `a rol n` and `a ror n` rotate within the width: for `b = $C8`,
  `b rol 1` is `$91` (145) and `b ror 1` is `$64` (100).

The count is taken as the machines take it, the same on both: `shl`,
`shr` and `sar` count modulo 64, so `b sar 9` of a `Byte` is all sign
(255) and `i sar 64` is `i`; `rol` and `ror` count modulo the width, so
`b rol 9` is `b rol 1` and `i rol -1` is `i ror 1`. The width is the
indicated type's, as for `+` (§3): `i := b rol 1` rotates in `Integer`
(400), `Byte(b rol 1)` rotates the byte (145).

These seven words are reserved (1.0.131): no variable, field or routine
takes their names (§21).
Each instruction is one machine instruction on a register (`rolb`,
`rorw`, `sarq`; `ror`, `asr` on arm64); a byte or a halfword rotation
on arm64 is two shifts and an `orr`.

An assignment needs a writable destination. If `F` returns an integer,
`F(1) := 2` and `(F(1)) += 2` both try to change a temporary value.
The compiler reports `cannot assign to the result of a call` at the
line and column where the destination starts. To keep the result and
change it, write `x := F(1)` and then update `x`.

A pointer returned by a function can still point to a variable.
`Ptr()^ := 2` writes to that variable. Likewise, `Values()[0] += 1`
updates the first element when `Values` returns a dynamic array.
A record or fixed array returned by value is a copy. Store it in a
variable before changing its fields or elements.

Every binary operator has a compound assignment, `x op= e`, which is
`x := x op e` with the same rules: `i += 5`, `s += 'lang'`, `d /= 4`,
`q *= 3`, `m xor= k`, `x rol= 3`, `mask andnot= bit`, `i div= 2`. So
`b += i` for a `Byte` `b` and an `Integer` `i` is refused as
`b := b + i` is. The destination is bound once, before evaluating the
right-hand side: `a[F] += 1` calls `F` once, and `a[i] += ChangeIndex`
still writes the original element if that call changes `i`. Logical map
entries retain their original map and key across growth or rebinding.
The whole is a statement, never an expression.

The rotations are the tool for anything circular: a byte swap (`w rol
8` on a `Word`, `u rol 16` swaps the halves of a `UInt32`), a pattern
that walks round a register, and the mixing step of every hash of the
last twenty years (MurmurHash3, xxHash, SipHash and SHA-2 are built on
`rol`, `ror` and `xor`). `sar` is the division by a power of two that
rounds down, where `div` rounds towards zero: `-41 sar 3` is -6 and
`-41 div 8` is -5.

`examples/rotations.paslang`:

```pascal
{ Rotations in a register: rol, ror and sar on each width, the count
  rules, the width by context, a byte swap, a pattern that walks round,
  and a hash mixed by rotation: MurmurHash3 written by hand equals the
  word Murmur3. }
program rotations;

var
  b: Byte;
  w: Word;
  u, h: UInt32;
  i, k: Integer;
  t: string;

function Bits8(x: Byte): string;   { the byte as eight characters, bit 7 first }
var
  j: Integer;
begin
  Result := '';
  for j := 7 downto 0 do
    if IsBitSet(x, j) then
      Result += '#'
    else
      Result += '.';
end;

begin
  b := $C8;                                                     { 1100 1000 }
  WriteLn(b rol 1, ' ', b ror 1, ' ', b sar 1, ' ', b shr 1);   { 145 100 228 100 }
  WriteLn(b rol 9, ' ', b rol -1, ' ', RotateLeft(b), ' ', RotateRight(b, 12));   { 145 100 145 140 }
  i := b rol 1;                                                 { turned as an Integer }
  WriteLn(i, ' ', Byte(b rol 1), ' ', Integer(b) rol 1);        { 400 145 400 }
  w := $1234;
  WriteLn(w rol 8, ' ', ByteSwap(w), ' ', w rol 8 = ByteSwap(w));   { 13330 13330 1 }
  u := $80000001;
  WriteLn(u rol 1, ' ', u ror 1, ' ', u sar 1, ' ', u shr 1);   { 3 3221225472 3221225472 1073741824 }
  WriteLn(-41 sar 3, ' ', -41 div 8, ' ', -41 shr 61);          { -6 -5 7: sar rounds down, div towards 0 }
  b := 3;                                                       { two lit bits walk round the byte }
  for k := 1 to 8 do
  begin
    WriteLn(Bits8(b));
    b rol= 1;
  end;
  { MurmurHash3 (x86, 32 bits) of a text of whole 4-byte blocks, by hand }
  t := 'The quick brown fox jumps over the lazy dog!';
  h := 0;
  i := 1;
  while i + 3 <= Length(t) do
  begin
    u := UInt32(Ord(t[i])) or (UInt32(Ord(t[i + 1])) shl 8) or
      (UInt32(Ord(t[i + 2])) shl 16) or (UInt32(Ord(t[i + 3])) shl 24);
    u *= $cc9e2d51;
    u rol= 15;
    u *= $1b873593;
    h := h xor u;
    h rol= 13;
    h := h * 5 + $e6546b64;
    i += 4;
  end;
  h := h xor UInt32(Length(t));
  h := h xor (h shr 16);
  h *= $85ebca6b;
  h := h xor (h shr 13);
  h *= $c2b2ae35;
  h := h xor (h shr 16);
  WriteLn(h, ' ', Murmur3(t));                                  { 2991849531 2991849531 }
end.
```

prints

```
145 100 228 100
145 100 145 140
400 145 400
13330 13330 True
3 3221225472 3221225472 1073741824
-6 -5 7
......##
.....##.
....##..
...##...
..##....
.##.....
##......
#......#
2991849531 2991849531
```

Every line of that program gives the same on arm64: a rotation is the
same instruction, or on a byte two shifts and an `orr`, and the count
rules are the language's, not the machine's. The Murmur loop is the
reference algorithm line for line, `k rol= 15` and `h rol= 13` being
its two rotations; `Murmur3` (§14) is the same code in the core unit,
so the two numbers agree.

A `Boolean` in integer arithmetic is its `Ord`, as a `Char` is its
code: `t + 1` is 2 for a true `t`, `-t` is -1. Only a Boolean goes
into a Boolean: `t := i` and `t := t + t` are compile errors.
`Boolean(x)` turns an integer, a `Char`, an enumeration or a pointer
into one: it is `x <> 0` (`x <> nil`), and `Boolean(5)` is a constant
`True`. `if`, `while` and `until` take an integer as that test
directly: `while n do` runs while `n` is not zero. `Ord(b)`,
`Integer(b)` and `Byte(b)` give 0 or 1 for any Boolean expression.

A `string` takes `+`, which joins it with a string or a `Char`, the
comparisons, and the logic words byte by byte with a string of its
length (logic on whole blocks, below). Any other operator on a string,
any arithmetic operator on an array, an object, a map, a channel or a
routine value, or on a record that does not declare it (below), and
any logic operator on a slice, an object, a map, a channel or a
routine value, is a compile error at its line and column: they compiled before and worked
on the hidden address (`s + 1` dropped the 1, `-s` stopped the program,
`a + a` added two addresses).

A record takes the operators declared for it at the top level of a
program or a unit: `+ - * / div mod` and `= <> < <= > >=`, each a
function of two operands with a body:

```
operator + (A, B: TPoint): TPoint;
begin
  Result.X := A.X + B.X;
  Result.Y := A.Y + B.Y;
end;
```

Then `c := a + b` calls it; the operands may be of two types
(`operator * (A: TPoint; K: Integer): TPoint`), and a comparison
returns a Boolean (`testdata/opadd`, `opmore`).

A unit's interface may declare an operator's head alone,
`operator + (A, B: TVec): TVec;`, as Free Pascal's does, and its
implementation gives the body, where an operator may call one whose
body comes later. The unit's `.pi` carries it, and a program or a unit
that uses the unit finds it (1.1.230): a later unit's operator on the
same types hides an earlier one's, and the program's own hides a
unit's, as routines do, while inside each unit its own stays in force
(`testdata/units/opvecuse`). An operator only the implementation
declares stays the unit's. One operator on the same types declared
twice in one program or unit, two heads or two bodies, is a compile
error at the second, where the assembler saw one symbol twice; so is
an interface's operator with no body, or whose body returns another
type. Operators on two types with no name, `array of Integer` and
`array of Byte`, are two routines (`testdata/opanon`), where they were
one symbol.

A record declares its operators as well (1.1.233), as Free Pascal's
extended records do, by symbol or by Delphi's name (table 9.1 of Free
Pascal's reference): `class operator +(a, b: TComplex): TComplex;` or
`class operator Add(const a, b: TComplex): TComplex;` in the record, and
the body after the declarations, `class operator TComplex.+ (...)` or
`class operator TComplex.Add(...)`. `Add`, `Subtract`, `Multiply`,
`Divide`, `IntDivide`, `Modulus`, `Equal`, `NotEqual`, `LessThan`,
`LessThanOrEqual`, `GreaterThan` and `GreaterThanOrEqual` are the binary
operators, found for the record's values as a top-level one is; a
comparison gives a Boolean, and one of the operands is the record.
`Implicit` (or `:=`) makes a value of one type another, the record one
of the two: wherever the value is assigned, passed or returned
(`m := 250`, `Cents(300)`, `i := m`), and in a cast; `Explicit` in a
cast alone (`Double(c)`, `TMoney(125)`). A value passes through one
such operator at most, the one whose parameter takes it nearest. An
operator's operands, a top-level one's too, take what a call's
arguments take: `a * 3` finds `Multiply(a: TComplex; k: Double)`. A
unit's interface record exports them (`testdata/recops`,
`testdata/units/recopsuse`). Another type cast to a record or a static
array with no such operator is refused, where `TR(5)` relabelled the
integer as the record; `x as T` sees the bytes.

The rest of Free Pascal's operators are declared too (1.1.234): at the
top level `operator := (n: Integer): TVec;` and `operator explicit`,
the conversions; `-` and `+` of one operand, `not`, `inc` and `dec`
(whose result is its operand's type; `Inc(v)` is then `v := inc(v)`,
with no step); and the binary `and`, `or`, `xor`, `shl`, `shr` and
`in`. A record's class operator takes, besides those symbols, the rest
of Delphi's names: `Negative`, `Positive`, `LogicalNot`, `BitwiseAnd`,
`LogicalAnd`, `BitwiseOr`, `LogicalOr`, `BitwiseXor`, `LeftShift`,
`RightShift`, `In`, `Inc`, `Dec`, `Trunc` and `Round`. A declared
operator comes before the language's meaning of the operator on its
values, the logic of a record's bytes among them (`testdata/opunary`,
`testdata/recops2`, `testdata/units/opunuse`).

`examples/bits.paslang`:

```pascal
{ The logic family, the shifts and rotations, and compound assignment:
  flags packed in a byte, a hash mixed by rotation, a mask cleared. }
program bits;

const
  FRead = 1;
  FWrite = 2;
  FExec = 4;

var
  flags: Byte;
  h: Integer;
  w: Word;
  i: Integer;
  on: Boolean;

begin
  flags := FRead or FWrite or FExec;
  flags andnot= FWrite;                     { clear one flag }
  WriteLn(flags, ' ', flags and FWrite, ' ', flags nand FRead);   { 5 0 254 }
  on := (flags and FExec) <> 0;             { a test is a comparison }
  WriteLn(on, ' ', Boolean(flags and FRead), ' ', Ord(on) + 1);   { 1 1 2 }
  h := 0;
  for i := 1 to 4 do
  begin
    h := h xor i;
    h rol= 13;                              { mix: a rotation, no loss }
    h *= 31;
  end;
  WriteLn(h);
  w := $8421;
  WriteLn(w rol 4, ' ', w ror 4, ' ', w sar 4, ' ', Integer(w) sar 4);   { 16920 6210 63554 2114 }
  WriteLn(-40 sar 3, ' ', 5 xnor 3, ' ', 12 nor 10);                { -5 -7 -15 }
end.
```

prints

```
5 0 254
True True 2
8684170628557668569
16920 6210 63554 2114
-5 -7 -15
```

A record type needs no name where a type goes: `var pt: record X, Y:
Int32 end;` declares a variable of a record of its own, and a field,
an array element or a unit's variable can be one too.

### Bit words

The bit words work on any variable. Bit `n` is bit `n mod 8` of byte
`n div 8`, in memory's order, which on both machines is the value's
own: bit 0 of an integer is its lowest, and bit 63 of a `Double` its
sign.

| First argument | Its bits |
|---|---|
| an integer or a `Char` | its width's: 8 for a `Byte`, an `Int8` or a `Char`, then 16, 32 and 64; a signed type's are its two's complement (`PopCount(Int8(-1))` is 8) |
| a `Single`, a `Double`, a `Boolean`, an enumeration, a pointer, a set | its own 32 or 64, in a register: `IsBitSet(d, 63)` is the sign, `SetBit(p, 0, 1)` tags a pointer, `PopCount(st)` counts a set |
| a record, a static array, a `Quad`, an object | its bytes, padding included; an object's instance, its method table too |
| a `string` | its characters, as many as it has now; a write makes them its own first, as `s[i] :=` does |
| a slice (`array of T`) | its elements, as many as it has now |
| `p^` of an untyped `Pointer` | the memory there, with no end the compiler knows (`safe` code refuses it) |

| Word | What it does |
|---|---|
| `IsBitSet(x, n)` | the `Integer` 0 or 1; `if IsBitSet(x, 3) then` works, since `if` takes an integer |
| `SetBit(x, n, v)` | sets bit `n` of the variable `x` when `v` is not 0 (or is `True`), clears it when it is |
| `ToggleBit(x, n)` | flips bit `n` of the variable `x` |
| `GetBits(x, pos, width)` | the `width` bits from `pos` up, an `Integer` from 0; `width` is a constant |
| `SetBits(x, pos, width, v)` | puts the low `width` bits of `v` there in the variable `x` |
| `PopCount(x)` | how many bits are 1 |
| `LeadingZeros(x)`, `TrailingZeros(x)` | the zeros above the highest 1 and below the lowest, the width when `x` is 0 |
| `ReverseBits(x)`, `ByteSwap(x)` | the bits and the bytes in the other order, of `x`'s type |
| `RotateLeft(x, n)`, `RotateRight(x, n)` | `x rol n` and `x ror n` in `x`'s own width, whatever the context; a bigger value, a string or a slice turns whole, `n` is 1 when left out (1.0.130), and a negative `n` turns the other way |

A routine value (16 bytes, §5) is refused by every bit word:
`PopCount(f)` says `PopCount takes an integer`.

`AtomicSetBit(x, n)` and `AtomicClearBit(x, n)` change one bit for
every routine at once, on its byte alone, and give the `Integer` 0 or 1
the bit was, so a test-and-set is one call; they take any variable but
a string, whose characters may be shared.

A constant bit number or field outside the value is a compile error
(`bit 8 out of range [0..7]`, `bits 6..9 out of range [0..7]`); one
that varies is checked with one compare and a jump, against the length
a string or a slice has at that moment, and stops the program with
`bit N out of range [0..M] at line L`. Raw memory is not checked,
unless the unit is compiled with `-checkptr`. `ReverseBits` and
`ByteSwap` take a value of up to 8 bytes (a `Double` comes back a
`Double`), the rotations any value (see Carry, rotations and shifts); `PopCount`, `LeadingZeros` and `TrailingZeros` count a
record, an array, a string or a slice whole, the highest bit being bit
7 of its last byte. `SetBits` takes the
low `width` bits of a value that varies, and a constant must fit the
field. The counts are `Integer`s. The bit words' names are reserved
(1.0.131, §21).

The code is the machine's own: `SetBit(b, 3, 1)` is `orb $8` on `b`'s
byte, or `orq $8` on the register a loop keeps it in; `IsBitSet` a
shift and an `and`; `TrailingZeros` `tzcnt` and `LeadingZeros`
`lzcnt` when the processor has BMI1 and LZCNT (`-cpu`, §22; 1.1.114),
each giving the width for 0 by itself, and else `bsf` over a sentinel
bit and `bsr` with a `cmov` for 0 (`rbit` + `clz` and `clz` on arm64),
or `bsf` and `bsr` alone for a variable an `if x <> 0` proved not zero
(1.1.282);
`ByteSwap`
`bswap` or `rev`; `ReverseBits` `rbit` on arm64 and a `bswap` with three
swaps on amd64, which has no bit reversal; `PopCount` `popcnt` when the
processor the program is compiled for has it (`-cpu`, §22) and twelve
instructions when it does not, `cnt` on arm64. On memory a constant bit is one instruction
on its byte, and a count over a record or a string a loop in the
runtime, eight bytes a step.

`examples/bitfields.paslang`:

```pascal
{ Bit words: a packed status register decoded with GetBits and changed
  with SetBits and SetBit, a Unix mode printed as ls shows it, a bitmap
  of slots searched with TrailingZeros and counted with PopCount, and
  the next power of two from LeadingZeros. }
program bitfields;

const
  Status = $002A1C85;      { bits 0..3 channel, 4..11 level, 12 enabled, 16..31 count }

var
  reg: UInt32;
  mode, w: Word;
  used: Byte;
  n, slot: Integer;

function Rwx(M: Word): string;      { the nine permission bits, as ls prints them }
const
  Letters = 'rwx';
var
  k: Integer;
begin
  Result := '';
  for k := 8 downto 0 do
    if IsBitSet(M, k) then
      Result := Result + Letters[3 - k mod 3]
    else
      Result := Result + '-';
end;

begin
  reg := Status;
  WriteLn(GetBits(reg, 0, 4), ' ', GetBits(reg, 4, 8), ' ', IsBitSet(reg, 12), ' ',
    GetBits(reg, 16, 16));                                    { 5 200 1 42 }
  SetBits(reg, 4, 8, 15);                                     { level := 15 }
  SetBit(reg, 12, 0);                                         { enabled := off }
  SetBits(reg, 16, 16, GetBits(reg, 16, 16) + 1);             { count += 1 }
  WriteLn(reg, ' ', GetBits(reg, 4, 8), ' ', GetBits(reg, 16, 16));   { 2818293 15 43 }
  mode := $41E8;                                              { a directory, mode 0750 }
  WriteLn(GetBits(mode, 12, 4), ' ', GetBits(mode, 6, 3), GetBits(mode, 3, 3),
    GetBits(mode, 0, 3), ' ', Rwx(mode));                     { 4 750 rwxr-x--- }
  used := $B7;                                                { slots 3 and 6 are free }
  n := 8 - PopCount(used);
  slot := TrailingZeros(Byte(not used));                      { the lowest free slot }
  WriteLn(n, ' ', slot);                                      { 2 3 }
  SetBit(used, slot, 1);                                      { take it }
  WriteLn(TrailingZeros(Byte(not used)), ' ', PopCount(used));   { 6 7 }
  used := $FF;
  WriteLn(TrailingZeros(Byte(not used)));                     { 8: no slot is free }
  n := 100;
  WriteLn(64 - LeadingZeros(n), ' ', 1 shl (64 - LeadingZeros(n - 1)));   { 7 128: bits, next power of two }
  w := $1234;                                                 { a big-endian field }
  WriteLn(ByteSwap(w), ' ', ReverseBits(Byte(1)));            { 13330 128 }
end.
```

prints

```
5 200 1 42
2818293 15 43
4 750 rwxr-x---
2 3
6 7
8
7 128
13330 128
```

`GetBits` and `SetBits` are the way to a field of a packed word, with
no mask or shift written by hand: the count in bits 16..31 is read,
added to and put back in one line, and the level in 4..11 is replaced
whole. `Rwx` takes the permission bits from 8 down to 0 with a bit
number that varies. A bitmap of taken slots is searched through its
complement: `not used` keeps the `Byte`'s eight bits, so
`TrailingZeros` of it is the lowest free slot, and 8, the width, when
none is; `8 - PopCount(used)` is how many are free. `64 -
LeadingZeros(n)` is the number of bits `n` takes, and `1 shl (64 -
LeadingZeros(n - 1))` the power of two at or above `n` (128 for 100, 64
for 64). `ByteSwap` of a `Word` turns a big-endian field into the
machine's order and back.

### Carry, rotations and shifts

Carry is one bit of the running routine, as a processor's carry flag is
one per thread: each routine has its own, 0 when it starts, kept across
the calls it makes, and only the words here change it. The operators
`rol`, `ror`, `shl`, `shr` and `sar` never touch it.

| Word | What it does |
|---|---|
| `Carry` | the routine's Carry, a `Boolean`; `Carry := b` sets it |
| `CarryOn`, `CarryOff`, `CarryFlip` | set it to 1, to 0, flip it |

The rotation and shift words take a value and a count `n`, 1 when it is
left out (`RotateLeftToCarry(x)`). The value is an integer or a `Char`
in its width, or a real, a `Boolean`, an enumeration or a pointer as
its bits; since 1.0.130 anything else too, whole: a record, a static
array, a `Quad`, a `V128` or a `V256` as its bytes, a string as its
characters and a slice as its elements, as many as it has, one number
whose bit i is bit i mod 8 of byte i div 8, as for the bit words. The
word gives a value of the same type (a new string or slice; the
operand is left as it was), turned or shifted in that whole width. Being functions, they work on variables
(`x := RotateLeftThroughCarry(x)`) and on constants: a constant with no
type takes the width of where it goes (`b := RotateLeftToCarry($81)`
turns a `Byte`'s 8 bits and gives 3; alone, 64 bits).

| Word | The bits | Carry | amd64 · Z80 |
|---|---|---|---|
| `RotateLeft`, `RotateRight` | circular | untouched | `rol`, `ror` |
| `RotateLeftToCarry`, `RotateRightToCarry` | circular | gets the last bit that came round | `rol`, `ror` · RLC, RRC |
| `RotateLeftThroughCarry`, `RotateRightThroughCarry` | circular through Carry: a ring of the width + 1 bits | is the ring's extra bit | `rcl`, `rcr` · RL, RR |
| `ShiftLeft`, `ShiftRight` | zeros come in | untouched | `shl`, `shr` |
| `ShiftRightSigned` | copies of the top bit come in | untouched | `sar` |
| `ShiftLeftToCarry`, `ShiftRightToCarry` | zeros come in | gets the last bit out | `shl`, `shr` · SLA, SRL |
| `ShiftRightSignedToCarry` | copies of the top bit come in | gets the last bit out | `sar` · SRA |
| `FunnelLeft(hi, lo, n)` | the top half of `hi:lo` shifted left | untouched | `shld` (arm64 `extr`) |
| `FunnelRight(hi, lo, n)` | the low half of `hi:lo` shifted right | untouched | `shrd` (arm64 `extr`) |

- A count of 0 or less changes nothing, the value or Carry, except in
  `RotateLeft` and `RotateRight`, which are `rol` and `ror`: a negative
  count turns the other way, `RotateLeft(x, -3)` being `RotateRight(x,
  3)`, in a register and on a whole value alike (1.0.147).
- A count past the width is exact, never the processor's count modulo
  32 or 64: a rotation turns `n mod` the width, `n mod` (the width + 1)
  through Carry; a shift of the width or more gives 0, or copies of the
  sign; a `ToCarry` shift past the width leaves 0 in Carry (a signed
  one, the sign), and exactly the width leaves the last bit there.
- A funnel's two values join in one width as the two sides of `hi + lo`
  do (a `Byte` and a `Word` in a `Word`, a constant in the other's); a
  count of twice the width or more gives 0. `hi` comes back for a count
  of 0 or less on the left, `lo` on the right.
- A word as a statement keeps only its Carry: `ShiftRightToCarry(i, 5);`
  puts bit 4 of `i` in Carry and leaves `i` alone.
- `AddCarry` and `SubBorrow` keep their carry in the variables they are
  given, not in Carry: `s := AddCarry(a, b, Ord(Carry), c); Carry := c
  <> 0` chains one through it.
- A record or an array that holds strings, pointers or objects is
  refused, since a turn would make addresses up, and so is an object;
  `p^` of an untyped `Pointer` needs its type first. A funnel's two
  values have one type, and two strings or slices one length, or the
  program stops: `a funnel of 3 and 4 bytes at line L`. An empty string
  or slice has no bits: it comes back empty, and a shift to Carry leaves
  0 there.
- Their names are reserved (1.0.131, §21): no variable, routine, field
  or type takes one.

```
{ a 256-bit number one place to the left, a word at a time }
CarryOff;
for i := 0 to 3 do
  a[i] := RotateLeftThroughCarry(a[i]);

{ a 264-bit number, an array of 33 bytes, turned in one word }
big := RotateLeftThroughCarry(big);

{ CRC-8, polynomial 7 }
crc := crc xor b;
for k := 0 to 7 do
begin
  crc := ShiftLeftToCarry(crc);
  if Carry then
    crc := crc xor $07;
end;
```

The code is the machine's. Carry is a byte in the routine's record,
which a register always holds (r14, x28): `CarryOn` is one `movb`,
`Carry` one `movzbl` (`ldrb`). With a constant count, `x :=
RotateLeftThroughCarry(x)` is `btl` (Carry into the flag), `rclb $1` on
`x`'s byte or on the register a loop keeps it in, and `setc`; a count of
the width is one turn the other way (`rcrq $1`); `ShiftLeftToCarry(x,
3)` is two shifts and a `setc`; `FunnelLeft(hi, lo, 5)` one `shldq` or
one `extr`. A count that varies adds a compare for 0 or less and one for
past the width, unless the compiler can show that it lies in 0 to 63
(`n and 63`, `(n and 255) mod 64`, `n shr 58`, the counter of a `for` from
0 to 63, a `Byte` masked by 63): `FunnelLeft(hi, lo, n and 63)` is then
one `shldq %cl` (on arm64 two shifts, the complement of the count and an
`orr`). The values of a funnel that are variables, constants or sums of
them go to its registers from where they are, none pushed (1.2.342);
through Carry, a division by the width + 1 only when the
count is larger than the width. arm64 has no rotation through a flag: a
ring of up to 33 bits is two shifts and an `orr` in one register, one of
65 bits five instructions. An element, a field or `p^` turns in place
too, its address worked out once (`rclq $1` on `a[i]`). A loop that uses
Carry keeps it in a register, as it keeps a variable, loaded when the
loop starts and stored when it ends: a 256-bit number shifted a word at
a time through Carry is `btl $0, %r10d`, `rclq $1, -32(%rbp,%r9,8)` and
`setc %r10b` a word. For larger values, `PasRotMem` writes into a separate
result block.
The runtime combines adjacent words in parallel with SSE2 or AVX2
on amd64 and NEON on arm64. It handles partial words, wraparound
and the extra Carry bit at the boundaries. After at most 64 KiB of
output it checks whether another routine needs to run. On amd64,
large results can use streaming stores. The routine orders those
stores before it can move to another worker.

Measured on amd64 (ticks of the cycle counter): a CRC-8 about 100 a
byte, bound by the `if Carry` branch the processor mispredicts; a
carry chain over 128 words about 330 a KB (2.6 a word; 2800 with Carry
in memory); a whole 1 KB array turned through Carry about 680 a KB,
the copy back included.

`examples/carry.paslang` shows the Carry words at work: the ring a byte
and Carry make, a 256-bit number doubled a word at a time, ones counted
by turning them into Carry one by one, the CRC-8 of the standard check
text, a 128-bit shift with the funnels, and a word run as a statement
for its Carry alone.

`examples/carry.paslang`:

```pascal
{ Carry: a ring of nine bits through the flag, a 256-bit number
  doubled a word at a time, ones counted by rotating them into Carry,
  CRC-8 with ShiftLeftToCarry, a 128-bit shift with the funnels, and a
  word used as a statement for its Carry alone. }
program carry;

var
  b, crc: Byte;
  k, n, ones, hi, lo: Integer;
  big: array[0..3] of Integer;
  text: string;

function HexInt(x: Integer): string;   { the 16 hex digits of a word }
const
  Digits = '0123456789abcdef';
var
  j: Integer;
begin
  Result := '';
  for j := 15 downto 0 do
    Result += Digits[GetBits(x, j * 4, 4) + 1];
end;

begin
  b := 1;                             { the byte and Carry make a ring of 9 bits }
  CarryOff;
  for k := 1 to 9 do
  begin
    b := RotateLeftThroughCarry(b);
    Write(b, '/', Ord(Carry), ' ');
  end;
  WriteLn;                            { 2/0 4/0 8/0 16/0 32/0 64/0 128/0 0/1 1/0 }
  big[0] := -1;                       { a 256-bit number: all ones, 0, 3, 0 }
  big[1] := 0;
  big[2] := 3;
  big[3] := 0;
  CarryOff;                           { doubled: each word takes the bit the one below it lost }
  for k := 0 to 3 do
    big[k] := RotateLeftThroughCarry(big[k]);
  WriteLn(HexInt(big[3]), ' ', HexInt(big[2]), ' ', HexInt(big[1]), ' ', HexInt(big[0]), ' ', Ord(Carry));
  b := $B5;                           { 1011 0101: five ones, counted through Carry }
  ones := 0;
  for k := 1 to 8 do
  begin
    b := RotateLeftToCarry(b);
    ones += Ord(Carry);
  end;
  WriteLn(ones, ' ', PopCount(b), ' ', b);        { 5 5 181: eight turns bring the byte back }
  text := '123456789';                { CRC-8, polynomial 7: the check value is $F4 }
  crc := 0;
  for n := 1 to Length(text) do
  begin
    crc := crc xor Byte(Ord(text[n]));
    for k := 1 to 8 do
    begin
      crc := ShiftLeftToCarry(crc);
      if Carry then
        crc := crc xor $07;
    end;
  end;
  WriteLn(crc, ' ', Hex(Char(crc)));              { 244 f4 }
  hi := $0123456789ABCDEF;            { hi:lo, a 128-bit value, shifted 4 left, then 4 right }
  lo := $F000000000000001;
  WriteLn(HexInt(FunnelLeft(hi, lo, 4)), ' ', HexInt(lo shl 4));      { the top nibble of lo enters hi }
  WriteLn(HexInt(hi shr 4), ' ', HexInt(FunnelRight(hi, lo, 4)));     { the low nibble of hi enters lo }
  ShiftRightToCarry(hi, 1);           { a statement: only Carry changes }
  WriteLn(Ord(Carry), ' ', hi = $0123456789ABCDEF);   { 1 1 }
end.
```

prints

```
2/0 4/0 8/0 16/0 32/0 64/0 128/0 0/1 1/0 
0000000000000000 0000000000000006 0000000000000001 fffffffffffffffe 0
5 5 181
244 f4
123456789abcdeff 0000000000000010
00123456789abcde ff00000000000000
1 True
```

`HexInt` there is `GetBits` four bits at a time; `$F4` is the check
value every CRC-8 (polynomial 7) implementation must give for
`'123456789'`. The doubling loop is what `RotateLeftThroughCarry` is
for: one instruction a word, and the bit that leaves one word enters
the next through Carry, with no mask and no test.

`examples/bigrot.paslang` turns whole values, where the bits of the
bytes are one number, bit i being bit i mod 8 of byte i div 8: a bitmap
of four bytes, a string, a slice of words and a record.

`examples/bigrot.paslang`:

```pascal
{ Rotations of whole values: a bitmap of 32 bits in four bytes, a string
  turned by whole characters, a slice, a record of four channels, and
  the count rules on them. }
program bigrot;

type
  TColor = record
    R, G, B, A: Byte;
  end;

var
  bits: array[0..3] of Byte;
  s: string;
  ws: array of Word;
  c: TColor;
  i: Integer;

begin
  bits[0] := 1;                       { bit 31 of the four bytes, as one number, comes round to bit 0 }
  bits[1] := 2;
  bits[2] := 4;
  bits[3] := $80;
  bits := RotateLeft(bits, 1);
  WriteLn(bits[0], ' ', bits[1], ' ', bits[2], ' ', bits[3]);   { 3 4 8 0 }
  bits := RotateRight(bits, 1);
  WriteLn(bits[0], ' ', bits[1], ' ', bits[2], ' ', bits[3]);   { 1 2 4 128 }
  bits := ShiftLeft(bits, 8);         { a byte up; the top one is lost }
  WriteLn(bits[0], ' ', bits[1], ' ', bits[2], ' ', bits[3]);   { 0 1 2 4 }
  s := 'paslang';                     { 8 bits move every character up one place, the last to the front }
  WriteLn(RotateLeft(s, 8), ' ', RotateLeft(s, 16), ' ', RotateRight(s, 8), ' ', s);   { gpaslan ngpasla aslangp paslang }
  WriteLn(RotateLeft(s, -8) = RotateRight(s, 8), ' ', RotateLeft(s, 56) = s, ' ', RotateLeft(s, 0) = s);   { 1 1 1 }
  SetLength(ws, 4);                   { a slice of words, one element up }
  for i := 0 to 3 do
    ws[i] := Word(10 * (i + 1));
  ws := RotateLeft(ws, 16);
  WriteLn(ws[0], ' ', ws[1], ' ', ws[2], ' ', ws[3]);   { 40 10 20 30 }
  c.R := 1;                           { a record of four bytes: each field takes the one before it }
  c.G := 2;
  c.B := 3;
  c.A := 4;
  c := RotateLeft(c, 8);
  WriteLn(c.R, ' ', c.G, ' ', c.B, ' ', c.A);     { 4 1 2 3 }
  c := RotateRight(c, 16);
  WriteLn(c.R, ' ', c.G, ' ', c.B, ' ', c.A);     { 2 3 4 1 }
  c.A := $80;                         { a shift to Carry over the whole record: A's top bit leaves }
  c := ShiftLeftToCarry(c, 1);
  WriteLn(Ord(Carry), ' ', c.R, ' ', c.G, ' ', c.B, ' ', c.A);   { 1 4 6 8 0 }
end.
```

prints

```
3 4 8 0
1 2 4 128
0 1 2 4
gpaslan ngpasla aslangp paslang
True True True
40 10 20 30
4 1 2 3
2 3 4 1
1 4 6 8 0
```

A string or a slice turned by a multiple of 8 bits (or of its element's
width) moves whole elements: 8 bits move every character up one place
and bring the last to the front, so `RotateRight(s, 8)` is the rotation
of a text by one character to the left. The result is a new string or
slice; `s` is left as it was. A record turns as its bytes, padding
included, so a record of four bytes is a 32-bit ring and its fields
take each other's values in memory order; one that holds a string, a
pointer or an object is refused, since a turn would make an address
up.

### Views: x as T

`x as T` sees the bytes of `x` as a `T`, as they are: nothing is
converted, and the view can be written. `T(x)` stays the conversion of
the value (`Integer(2.5)` is refused, `UInt64(d)` asks for `Trunc`),
and `obj as TClass` stays the checked cast of an object.

```
(d as UInt64) xor= $8000000000000000;     { flips a Double's sign }
(r as TPair).Hi := 7;                     { the second 4 bytes of a record }
(s as array[0..3] of Char)[0] := 'Z';     { a string's first character }
Inc(i as Byte, 10);                       { the low byte of i wraps alone }
```

- A value of one register seen as another (`d as UInt64`, `i as
  Double`, `w as Byte`, `s8 as Byte`) is its bits in the register: no
  code, and `x` keeps its register. A write puts the view's bits into
  the low bytes of `x` and keeps the others, as memory would.
- Anything else is a `T` at `x`'s address: a record, an array, a
  `Quad`, an object's instance, a string's characters (made its own
  first, as any write does), a slice's elements, and `p^` of an untyped
  `Pointer`. The view is a variable: it takes `:=`, compound
  assignment, `Inc`, `SetBit` and a field or an index after it.
- A view bigger than its variable is a compile error (`a view of 2 bytes
  on Byte of 1`); on a string or a slice it is checked at run time
  against the length it has (`bit 31 out of range [0..15]` for four
  bytes of a two-byte string); raw memory has no end the compiler knows,
  and `safe` code refuses it.
- `as` binds as a comparison does: `d as UInt64 xor m` needs no
  parentheses, and a field, an index or `+` after a view does: `(r as
  TPair).Hi`, `(d as UInt64) + 1`. A statement may begin with the
  parenthesis: `(d as UInt64) := 0`.

Constant folding and a constant function's replacement preserve the type
and width of a scalar view. `($3F800000 as Single) + ($3F800000 as Single)`
is Single arithmetic and gives `2.0`; it does not add the encoded integers.
A function returning a scalar view keeps that same type in an assignment or
an argument. Integer work inside a later view remains integer work:
`($3F800000 + $3F800000) as Single` sees the bits of that integer sum.

### Logic on whole blocks

`and`, `or`, `xor`, `not`, `nand`, `nor`, `xnor` and `andnot` take whole
records, static arrays and strings, byte by byte:

```
r3 := r1 xor r2;                 { two records of one size }
key xor= pad;                    { in place }
mask := not mask;                { every bit of an array }
a := a and $FF00FF00;            { one integer over every element }
s := s xor '      ';             { flips the case of six letters }
```

- Two records or static arrays of one size, or a static array of
  integers and one integer, which is repeated over its elements. The
  result goes into a variable (`r := a xor b`, `r xor= b`); in any other
  place it is a compile error, since a record is not a number. Nested
  forms (`(a xor b) and c`) and a record a routine gives back work.
- Two strings of one length give a new string, anywhere a string goes;
  of two lengths they stop the program with `logic on 3 and 4 bytes at
  line L`.
- A record or an array that holds strings, slices, pointers or objects
  is refused: its logic would make addresses up.
- The runtime works eight bytes a step, then one.

A record, a static array, a string and a slice go only where their own
type goes: `i := r`, `s := r` and `r := r2` of another record are compile
errors (they compiled, and moved words that did not belong). `x as T`
(views, above) sees one as another. The one exception is Pascal's open
array parameter: a static array goes into a `const` or a value
`array of T` parameter of its element type as its whole slice (§20).

`examples/views.paslang`:

```pascal
{ Views and logic on whole blocks: a Double taken apart through its bits
  as a UInt64 and stepped to the next value by Inc of the view, a record
  seen as its bytes, a header put on the wire big-endian with StoreBE
  and read back with LoadBE, two records xor-ed whole, and a string's
  case flipped by a mask. }
program views;

type
  THeader = record
    Magic: UInt32;
    Len: Word;
    Kind, Flags: Byte;
  end;

var
  d: Double;
  bits: UInt64;
  h, k, m: THeader;
  wire: array[0..7] of Byte;
  i, sum: Integer;

begin
  d := -6.5;
  bits := d as UInt64;                                { the same 64 bits }
  WriteLn(bits shr 63, ' ', GetBits(bits, 52, 11) - 1023, ' ', GetBits(bits, 0, 52));
  { 1 2 2814749767106560: sign, exponent, fraction }
  (d as UInt64) xor= $8000000000000000;               { the sign alone }
  WriteLn(d);                                         { 6.5 }
  d := 1.0;
  bits := d as UInt64;
  Inc(d as UInt64);                                   { the next Double above 1.0 }
  WriteLn(d > 1.0, ' ', (d as UInt64) - bits, ' ', (d - 1.0) * 4503599627370496);   { 1 1 1.0 }
  bits := $3FF8000000000000;
  WriteLn(bits as Double);                            { 1.5 }
  i := 250;
  Inc(i as Byte, 10);                                 { the low byte wraps alone }
  WriteLn(i);                                         { 4 }
  h.Magic := $50415321;
  h.Len := 300;
  h.Kind := 7;
  h.Flags := $81;
  sum := 0;
  for i := 0 to SizeOf(h) - 1 do
    sum := sum + (h as array[0..7] of Byte)[i];       { a checksum over its bytes }
  WriteLn(SizeOf(h), ' ', (h as array[0..7] of Byte)[0], ' ', sum);   { 8 33 442 }
  StoreBE32(@wire[0], h.Magic);                       { on the wire, big-endian }
  StoreBE16(@wire[4], h.Len);
  wire[6] := h.Kind;
  wire[7] := h.Flags;
  WriteLn(wire[0], ' ', wire[3], ' ', wire[4], ' ', wire[5]);   { 80 33 1 44 }
  k.Magic := LoadBE32(@wire[0]);                      { and back }
  k.Len := LoadBE16(@wire[4]);
  k.Kind := wire[6];
  k.Flags := wire[7];
  m := h xor k;                                       { the same: every byte 0 }
  WriteLn(m as UInt64, ' ', k.Len, ' ', k.Magic = h.Magic);   { 0 300 1 }
  WriteLn('paslang' xor '       ', ' ', 'Ab' xor '  ');   { PASLANG aB }
end.
```

prints

```
1 2 2814749767106560
6.5
True 1 1.0
1.5
4
8 33 442
80 33 1 44
0 300 True
PASLANG aB
```

`d as UInt64` is the `Double`'s own 64 bits, so `GetBits` on the view
takes it apart: bit 63 the sign, 52..62 the exponent with its bias of
1023, 0..51 the fraction (-6.5 is -1.625 × 2², and 0.625 × 2⁵² is
2814749767106560). `Inc` of the view steps to the next `Double` above,
one unit in the last place, 2⁻⁵² at 1.0, which is why `d - 1.0` is
printed times 2⁵². `bits as Double` goes the other way. A record seen
as `array[0..7] of Byte` walks its bytes in memory's order: `Magic`
lies first and little-endian, so byte 0 is $21, and the checksum is the
sum of all eight. `StoreBE32` and `StoreBE16` (memory words, below)
put the header on the wire big-endian, `LoadBE32` and
`LoadBE16` read it back, and `h xor k` of the two records is 0 in every
byte when they agree, which `m as UInt64` reads as one integer. Two
string constants of one length go through `xor` as well: a mask of
spaces flips the case of the letters under it.

### Wide arithmetic

Words that reach what both machines do on 64-bit words in one or two
instructions (P106):

| Word | Gives | amd64 | arm64 |
|---|---|---|---|
| `MulHi(a, b)`, `MulHiS(a, b)` | the high 64 bits of the 128-bit product, unsigned or signed | `mulq`/`imulq` (rdx) | `umulh`/`smulh` |
| `Mul128(a, b, hi, lo)` | the whole unsigned product into two `Integer`s | `mulq`, or `mulxq` with BMI2 | `mul` and `umulh` |
| `DivMod128(hi, lo, d, q, r)` | `hi:lo` divided by `d`, unsigned, quotient and remainder | `divq` | 64 shifts and subtractions (it has no such division) |
| `AddCarry(a, b, cin, cout)` | `a + b + cin`, the carry out in `cout` (0 or 1) | `adcq` | `adcs` |
| `SubBorrow(a, b, bin, bout)` | `a - b - bin`, the borrow out in `bout` | `sbbq` | `sbcs` |
| `AddOverflow(a, b, r)`, `SubOverflow`, `MulOverflow` | `r` gets the result in its type; `True` when it did not fit | `seto` | `cset vs`, `smulh` |
| `AddSat(a, b)`, `SubSat(a, b)` | the sum or difference held at the ends of the operands' type | `cmov` | `csel` |

`Mul128` evaluates the two inputs once, then writes `hi` followed by
`lo`. Either output may name an input variable.

A carry and a borrow are 0 or 1, and any other value in `cin` counts as
1, so a chain of words adds numbers of any length:

```
lo := AddCarry(a0, b0, 0, c);
hi := AddCarry(a1, b1, c, c);            { a1:a0 + b1:b0 }
```

`MulHi` and `MulHiS` are operators the register pool keeps a loop's
values in; the others are a few instructions in line. `DivMod128` stops
the program with `128-bit division overflow at line L` when the
quotient does not fit 64 bits (`hi` not below `d`), and with `integer
divide by zero` for `d = 0`. The operands are `Integer`s: narrower ones
widen, and `cout`, `bout` and `r` may be of any integer width.

`examples/wide.paslang`:

```pascal
{ Wide arithmetic: a 128-bit product printed in decimal through DivMod128,
  a modular multiply that never overflows, MulHi as a division-free range
  reduction, a factorial that stops where MulOverflow says, and pixel
  arithmetic held at the ends by AddSat and SubSat. }
program wide;

var
  hi, lo, h2, l2, c, n, f, t: Integer;
  px: Byte;

function Decimal(Hi, Lo: Integer): string;   { the unsigned hi:lo in decimal }
var
  q, r: Integer;
begin
  Result := '';
  repeat
    DivMod128(0, Hi, 10, q, r);              { hi div 10, and its rest r }
    Hi := q;
    DivMod128(r, Lo, 10, q, r);              { r:lo div 10, and the digit }
    Lo := q;
    Result := Chr(Ord('0') + r) + Result;
  until (Hi = 0) and (Lo = 0);
end;

function MulMod(A, B, M: Integer): Integer;  { a * b mod m, for a, b < m }
var
  h, l, q: Integer;
begin
  Mul128(A, B, h, l);
  DivMod128(h, l, M, q, Result);
end;

begin
  Mul128(10000000000, 10000000000, hi, lo);  { 10^20 does not fit 64 bits }
  WriteLn(hi, ' ', lo, ' ', Decimal(hi, lo));   { 5 7766279631452241920 100000000000000000000 }
  l2 := AddCarry(lo, lo, 0, c);
  h2 := AddCarry(hi, hi, c, c);              { hi:lo + hi:lo }
  WriteLn(Decimal(h2, l2), ' ', c);          { 200000000000000000000 0 }
  n := 9223372036854775783;                  { the largest prime below 2^63 }
  WriteLn(MulMod(n - 1, n - 1, n), ' ', MulMod(n - 2, n - 3, n));   { 1 6: (-1)(-1) and (-2)(-3) }
  WriteLn(MulHi($DEADBEEFCAFEBABE, 100), ' ', MulHi(-1, 100));      { 86 99: x / 2^64 * 100, a bucket of 0..99 }
  f := 1;
  n := 0;
  while not MulOverflow(f, n + 1, t) do      { the last n! that fits }
  begin
    n := n + 1;
    f := t;
  end;
  WriteLn(n, ' ', f);                        { 20 2432902008176640000 }
  WriteLn(AddOverflow(f, 3 * f, t), ' ', t, ' ', AddSat(f, 3 * f));   { 1 -8715136041002991616 9223372036854775807 }
  px := 200;
  WriteLn(AddSat(px, 100), ' ', SubSat(px, 250), ' ', Byte(px + 100), ' ', Byte(px - 250));   { 255 0 44 206 }
end.
```

prints

```
5 7766279631452241920 100000000000000000000
200000000000000000000 0
1 6
86 99
20 2432902008176640000
True -8715136041002991616 9223372036854775807
255 0 44 206
```

`Decimal` prints a 128-bit number with a quotient that only fits 64
bits: `0:hi` by 10 first, then that remainder over `lo`, and the second
remainder is the digit; the two quotients are the next `hi:lo`. `MulMod`
is `a * b mod m` with no overflow at all: for `a` and `b` below `m` the
product is below `m²`, so its high word is below `m` and `DivMod128`
cannot overflow; `Result` stands where the remainder goes. `MulHi(x, n)`
is `x * n div 2⁶⁴`, which for an `x` spread over its 64 bits (a hash, a
random word) is a number in `0..n-1`: the range reduction that costs
one multiply and no division. The factorial loop keeps in `f` the last
product that fit; `t` takes the one that did not, wrapped, and is
thrown away. `AddSat` and `SubSat` are the one exception to the
widening: they work in the type their two operands join to, so with a
`Byte` `px` the literal joins to `Byte` and the sum holds at 255, where
`Byte(px + 100)` is the same sum done in `Integer` and cut to eight
bits, 44.

### Memory words

| Word | What it does | amd64 | arm64 |
|---|---|---|---|
| `LoadFence`, `StoreFence`, `FullFence` | order the loads, the stores, or both, before against after | `lfence`, `sfence`, `mfence` | `dmb ishld`, `ishst`, `ish` |
| `Prefetch(p)`, `PrefetchWrite(p)` | ask for the cache line at `p` early, to read or to write | `prefetcht0`, `prefetchw` | `prfm pldl1keep`, `pstl1keep` |
| `PrefetchNTA(p)` | hint that the next read has little reuse | `prefetchnta` | `prfm pldl1strm` |
| `VStoreNT(p, v)` | write 16 or 32 bytes from a vector | `movntdq` or `vmovntdq` when aligned | `stnp` |
| `MoveNT(a, b, n)` | copy a byte range to a cold destination | SSE2 or AVX streaming stores | `stnp` |
| `CacheLine` | the cache line of both machines, 64 bytes, a constant | | |
| `StoreNT(x, v)` | a store past the cache | `movnti` | `str` (it has no single one) |
| `AtomicLoad(x)`, `AtomicStore(x, v)` | a load that acquires, a store that releases | `mov` (x86 orders them) | `ldar`, `stlr` |
| `AtomicExchange(x, v)` | puts `v` and gives what `x` held | `xchg` | `ldaxr`/`stlxr` |
| `AtomicAnd(x, v)`, `AtomicOr`, `AtomicXor` | change `x` for every routine at once and give what it held | `lock cmpxchg` loop | `ldaxr`/`stlxr` loop |
| `LoadBE16(p)`, `LoadBE32`, `LoadBE64`, `LoadLE16`… | the bytes at `p`, aligned or not, in big- or little-endian order | `mov` + `bswap` | `ldr` + `rev` |
| `StoreBE16(p, v)`, …, `StoreLE64(p, v)` | the low bytes of `v` there in that order | `bswap` + `mov` | `rev` + `str` |

The atomic words take an integer variable of any width (`Byte` to
`Integer`) and work at its width; the loads and stores in an order take
any pointer and give a `Word`, a `UInt32` or an `Integer`. A fence
ends a run of the register pool. A prefetch with a simple pointer or
a call-free offset can keep both scalar and vector values in registers.
A prefetch is a cache hint. It provides no synchronization. `safe` code refuses a load or a store at a
pointer, which sees memory as another type.

`examples/atomics.paslang`:

```pascal
{ Memory words from many routines: a counter kept by AtomicAdd, a flag
  claimed once with AtomicSetBit, a maximum kept by AtomicCas, a bit for
  each routine that finished, and a value published with AtomicStore and
  read with AtomicLoad. Sixteen routines, and a result that is always
  the same, with no lock. }
program atomics;

const
  N = 16;

var
  hits, claimed, best, ready, data, i: Integer;
  flag: Byte;
  done: Word;                              { one bit for each routine }
  wg: waitgroup;

procedure Worker(K: Integer);
var
  j, old, v: Integer;
begin
  for j := 1 to 1000 do
    AtomicAdd(@hits, 1);                   { one instruction, no lock }
  if AtomicSetBit(flag, 0) = 0 then        { the first to get here }
    AtomicAdd(@claimed, 1);
  v := (K * 7919) mod 1000;
  repeat                                   { best := max(best, v) }
    old := AtomicLoad(best);
  until (v <= old) or AtomicCas(@best, old, v);
  AtomicSetBit(done, K);
  wg.Done;
end;

procedure Publish;
begin
  data := 42;                              { written before the flag; }
  AtomicStore(ready, 1);                   { the store releases it }
end;

begin
  wg.Add(N);
  for i := 0 to N - 1 do
    pas Worker(i);
  wg.Wait;
  WriteLn(hits, ' ', claimed, ' ', best);  { 16000 1 947 }
  WriteLn(done, ' ', PopCount(done));      { 65535 16 }
  WriteLn(AtomicExchange(hits, 0), ' ', hits);   { 16000 0: read and reset in one step }
  pas Publish;
  while AtomicLoad(ready) = 0 do           { the load acquires: data is seen after ready }
    Sleep(1);
  WriteLn(data);                           { 42 }
end.
```

prints

```
16000 1 947
65535 16
16000 0
42
```

`AtomicAdd(@v, d)` and `AtomicCas(@v, old, new)` are the runtime's
words (§19): unlike the words above they take the address of an
`Integer`, and a narrower one is refused (`AtomicAdd needs an 8-byte
integer, not a Byte`). `AtomicCas` also takes the address of a `UInt32`
or an `Int32`, as two processes share them, and compares and writes its
4 bytes alone. The variable itself is refused where its address
goes (`AtomicAdd takes the address of an Integer, as AtomicAdd(@v,
...)`, 1.0.147).
`AtomicSetBit(flag, 0)` is the test-and-set: sixteen routines call it
and exactly one gets the 0 back. The `AtomicCas` loop is a maximum
without a lock: read, compare, and put the larger value only when
nobody changed the word meanwhile; a routine that lost the race reads
again. `done` gathers one bit per routine and `PopCount` counts them.
`AtomicStore` and `AtomicLoad` publish a value: what `Publish` wrote
before the store is seen by whoever loaded the 1 (a release and an
acquire), so `data` is 42 once the loop ends, and the loop parks in
`Sleep` rather than spin. `AtomicExchange(hits, 0)` reads a counter and
resets it in one step, so no count is lost between the two. A spin lock
is the same words in a loop:

```
while AtomicExchange(lock, 1) <> 0 do   { a spin lock }
  Pause;
Inc(total);
AtomicStore(lock, 0);
```

### Streaming copies and vector stores

Use `MoveNT(src, dst, n)` for a large block that the program will
write once and leave alone for a while. For example, copy an input
buffer into a much larger table with `MoveNT(input[0], table[i], n)`.
Keep using `Move` for small buffers or data you read again immediately.
Streaming stores can avoid fetching the old contents of a cold cache
line. They can also evict data you wanted to keep.

The first two arguments name variables, as in `Move`. For two
`PByte` values use `MoveNT(p^, q^, n)`. The count is in bytes.
A nonpositive count copies nothing. Arguments are still evaluated.
For a positive count keep the full source readable and the destination
writable, with exclusive access to the destination until completion.
Overlapping ranges behave as if copied through a temporary buffer.
No alignment is required. The compiler retains the ordinary collector
barrier for a destination that can contain managed references.

The streaming path handles disjoint ranges of at least 512 bytes.
It first reaches a 64-byte destination boundary with ordinary stores.
It streams complete 128-byte groups on amd64 and 64-byte groups on
arm64. The remaining bytes use the ordinary copy. On amd64 the
runtime fences streaming stores before yielding to the scheduler and
before copying the tail or returning. A scheduler check that continues
on the same worker needs no fence. On arm64 each streaming piece
ends with a store barrier.
Long copies let the scheduler run other routines at least as often
as `Move`, with at most 256 KiB between checks.

`VStoreNT(p, v)` writes the bytes of a `V128` or `V256` value to
a pointer to 16 or 32 writable bytes of ordinary, pointer-free memory.
Use `StoreFence` after a batch, before reading those bytes, publishing
them or yielding. For example, write two `V256` values with
`VStoreNT(p, a)`, `VStoreNT(p + 32, b)` and `StoreFence` for a
`PByte` pointing to 64 bytes. A copy or vector store is not atomic.
Use a channel, lock or release/acquire protocol to hand off the data.
A store fence alone does not coordinate two routines.

On amd64, align the destination to the vector width for streaming.
An unaligned vector uses ordinary stores. The base processor uses
SSE2, splitting a 32-byte value in two. With `-cpu avx` or `v3`
it uses one 256-bit AVX store. Arm64 uses a pair of 64-bit or
128-bit registers. The compiler selects instructions at compile time.

`PrefetchNTA(p)` asks the processor to fetch the line at `p` for
a single use. It has no ordering effect. Keep the pointer within the
buffer. Processors may ignore cache hints, and no hint guarantees a
particular cache state. Like other raw memory operations, the two
pointer words are unavailable in `safe` code.

### Vectors: V128 and V256

Ordinary `for` loops that combine integers from an array with `+`, `xor`,
`and` or `or` can use vectors automatically. The section on `for` loops
explains when this is safe. You can also use vector types directly.

`V128` and `V256` are 16 and 32 bytes that the vector words work on lane
by lane, in the machine's vector registers: lanes of 8, 16, 32 or 64
bits, as the word's name says. Everything a record can do they do: a
variable, a field, an element of an array, a parameter, a function's
result, `p^` through `^V128`; `:=` copies them. A lane is read and
written through a view, and memory is read as vectors through a typed
pointer:

```
type
  PV = ^V128;
var
  v, w: V128;
  p: PV;
...
(v as array[0..15] of Byte)[3] := 200;        { lane 3 of the bytes }
w := VAddSatU8(v, VSplat8(100));              { 16 saturating adds }
p := PV(@buf[0]);
p[i] := VMaxU8(p[i], w);                      { 16 bytes at a time }
```

| Words | Lanes | What each lane gets |
|---|---|---|
| `VAdd8` `VAdd16` `VAdd32` `VAdd64`, `VSub8`…`VSub64` | all | the sum or difference, wrapping |
| `VAddSatU8` `VAddSatS8` `VAddSatU16` `VAddSatS16`, `VSubSatU8`…`VSubSatS16` | 8, 16 | the sum or difference held to the lane's range, unsigned (U) or signed (S) |
| `VMul16`, `VMul32` | 16, 32 | the low half of the product |
| `VAvgU8`, `VAvgU16` | 8, 16 | (a + b + 1) div 2, unsigned |
| `VMinU8` `VMaxU8` `VMinS8` `VMaxS8`, the same for 16 and 32 | 8, 16, 32 | the smaller or larger, unsigned or signed |
| `VCmpEq8`…`VCmpEq64`, `VCmpGtS8`…`VCmpGtS32`, `VCmpGtU8`…`VCmpGtU32` | all; 8, 16, 32 | all ones where the lanes are equal (a is greater), else zero: a mask |
| `VAnd`, `VOr`, `VXor`, `VAndNot(a, b)` (a and not b), `VNot` | bits | the logic of the bits; `and`, `or`, `xor`, `not`, `andnot`, `nand`, `nor`, `xnor` and `x op= y` on vectors are these words |
| `VSelect(m, a, b)` | bits | a where m's bits are 1, b where they are 0 |
| `VShl16` `VShl32` `VShl64`, `VShrU16`…`VShrU64`, `VShrS16` `VShrS32` `VShrS64` | 16, 32, 64 | every lane shifted by one count, a constant or a variable: left, right with zeros (U) or with the sign (S); a count past the lane, or negative, leaves 0 (or the sign). `VShrS64` (1.0.136) is `sshr` (`sshl` for a count that varies) on arm64 and six instructions on amd64, which has no such shift before AVX-512 |
| `VSplat8(x)`…`VSplat64(x)` | all | x's low bits in every lane; a V128 or a V256 as the other operand or the variable it goes into says |
| `VShuffle8(a, idx)` | 8 | a's byte number idx, 0 where idx is past 15: a table of 16 bytes looked up 16 times at once (pshufb, tbl) |
| `VZipLo8`…`VZipLo64`, `VZipHi8`…`VZipHi64` | all | the low (high) lanes of a and b one after the other: a0 b0 a1 b1…; with `VSplat8(0)` as b, bytes widened to words |
| `VPackU16`, `VPackS16`, `VPackS32` | 16, 32 | a's lanes then b's, each held to the half-width lane: Word to Byte unsigned, to Int8, Int32 to Int16 |
| `VAddF32` `VSubF32` `VMulF32` `VDivF32`, the same for `F64` | Single, Double | IEEE arithmetic, rounded to nearest |
| `VFmaF32(a, b, c)`, `VFmaF64(a, b, c)` | Single, Double | a times b plus c in each lane. The target determines the rounding as described below. |
| `VMinF32` `VMaxF32` (and `F64`) | Single, Double | a < b ? a : b and a > b ? a : b: b when either is a NaN, as x86 has it, on both machines |
| `VCmpEqF32` `VCmpLtF32` `VCmpLeF32` (and `F64`) | Single, Double | a mask; false where a NaN is |
| `VSqrtF32`, `VSqrtF64`, `VCvtS32F32` | Single, Double | the square root; Int32 lanes to Single |
| `VSplatF32(x)`, `VSplatF64(x)` | Single, Double | x in every lane |
| `VMoveMask8(v)` | 8 | an `Integer`: bit i the top bit of byte i (16 bits, 32 for a V256) |
| `VSumU8(v)`, `VSumS32(v)`, `VSum64(v)` | 8, 32, 64 | an `Integer`: the sum of the lanes, unsigned bytes, signed Int32 (exact), 64 bits (wrapping) |
| `VSumF32(v)` | Single | one `Single` from four or eight lanes, in the order below |

All vector operands of a word have the same width. `VShuffle8`, the zips
and the packs work within each 128-bit half. The sign and payload of a
NaN depend on the machine.

`VFmaF32` and `VFmaF64` round once on arm64 (including `-cpu base`) and
on amd64 targets with FMA3, including `-cpu zen1` and `-cpu v3`. On amd64
without FMA, including `-cpu base` or `-cpu avx2` alone, the compiler
emits a multiply followed by an add. This rounds twice, first the
product and then the sum, in the lane type. The product can overflow
before cancellation. The choice is made at compile time. Scalar `Fma`
always rounds once, even on the base processor.

For `VSumF32`, number lanes from zero in memory order. For a V128,
let `p[i] = v[i]`. For a V256, first form `p[i] = v[i] + v[i+4]`
for i from 0 to 3. The result is `(p[0] + p[1]) + (p[2] + p[3])`.
Each addition rounds to Single. For example, the eight lanes
`[1e20, 1, 2, 3, -1e20, 4, 5, 6]` give 21. A left-to-right sum or
adding the totals of two independent halves can give a different result.

For a row of eight outputs, keep the accumulator in a V256. Here
`x` points to V256 values and `w` to Single weights.

```
acc := VSplatF32(0);
for k := 0 to n - 1 do
  acc := VFmaF32(x[k], VSplatF32(w[k]), acc);
s := VSumF32(acc);
```

Omit the last line to keep all eight outputs. The example in
`scripts/bench/vfma/tile.paslang` reuses each input for six rows.

For several rows, keep each partial sum in a local vector. Assign
`VSplatF32(w[k])` to a local once and reuse it across columns. Write the
results through typed pointers after the loop. The compiler can keep
the sums in registers even when their final destination is indirect.
Taking the address of an accumulator can prevent this optimization.

The example in `scripts/bench/convblock/tile.paslang` computes four
rows of sixteen outputs. For the other layout, `testdata/convwide.paslang`
broadcasts three inputs across thirty-two output channels. With
`-cpu zen1`, the latter loop uses twelve YMM accumulators, three
broadcasts and one weight vector. Inspect the generated `.s` file to
check the register assignment for a particular loop. Changing the
layout must preserve the order of the additions if exact reproducibility
is required.

A comparison's mask goes on into `VSelect`, `VAnd`,
a view or `VMoveMask8`:

```
m := VCmpGtU8(v, limit);          { 255 where v > limit }
v := VSelect(m, limit, v);        { v held to limit }
k := VMoveMask8(VCmpEq8(p[i], VSplat8(Ord(','))));   { where the commas are }
if k <> 0 then
  pos := 16 * i + TrailingZeros(k);
```

A statement is worked out whole in registers: the vectors are loaded,
the words run, and the result is stored, with no call between; an
operand whose address needs a call (`F(x)[i]`) is computed first, the
others where they are loaded (`p[i]` is one `movdqu (%r10,%rax)`). The
tree may be as deep as the 14 registers allow on its right side; a
left-leaning one (`VAdd8(VAdd8(VAdd8(a, b), c), d)`) costs no more than
one word.

A loop, or any run of statements that calls no routine, keeps its
vector variables in vector registers from one statement to the next, as
it keeps integers (P107): `acc` below is loaded once before the loop,
added to in its register and stored once after it.

```
acc := VSplat32(0);
for i := 0 to n - 1 do
begin
  x := p[i];                           { a load: the copy is x's register }
  acc := VAdd32(acc, VMul32(x, x));    { vpmulld, vpaddd on acc itself }
end;
s := VSumS32(acc);
```

A variable goes into a register when every use of it in the run is an
operand of a vector word, the variable a vector word or a copy assigns,
or a copy's source, and nobody takes its address in its routine (`@v`,
a view `v as T`, which read its memory, keep it there). A local of the
routine or a program's global can; a unit's global, a `var` parameter
and the function's result stay in memory. amd64 gives up to eight
registers (xmm15 down, fewer when a statement's tree is deep: the
tree's registers come first), arm64 v8 to v15; a V256 takes two on
arm64 and in SSE2. On amd64 such a run is compiled once, for the
processor `-cpu` names (§22): for AVX2 when it has AVX2 (a V256 in one
ymm register, every instruction VEX, `vpmulld` and the other SSE4.1
instructions SSE2 lacks), for SSE2 otherwise; nothing is tested at run
time. A constant `VSplat16(255)` is one load of 32 bytes the
object file holds.

On amd64 a V128 is SSE2 and a V256 is AVX2 when the program is
compiled for a processor with it (`-cpu`, §22; the default is the
machine compiling), or two SSE2 halves otherwise; nothing is decided at
run time. `-cpu base` compiles the SSE2 paths, to test them on one
machine. `VShuffle8` is SSSE3's `pshufb` when the set has it and a loop
over the bytes when not. On arm64 a V128 is NEON and a V256 two NEON
halves. The words
SSE2 lacks (`VMul32`, `VMinS8`, `VMinU16`, `VMaxU32`, `VCmpEq64`, the
unsigned compares) are a few of its instructions. `Write` refuses a
vector (and a record or an array): it prints values, and a vector's are
its lanes.

Measured on an AMD Ryzen 9 5950X, the time-stamp counter's ticks per
1000 bytes:

| Loop | 1.0.127 | 1.0.128 |
|---|---|---|
| `c[i] := a[i] + b[i]` over 16 MiB, bytes | 1702 | 1696 |
| the same, `p[i] := VAdd8(q[i], r[i])`, V128 | 503 | 203 |
| the same, V256 (AVX2; SSE2) | 292 | 195; 199 |
| `acc := VAdd32(acc, VMul32(x, x))` and an xor, 1 MiB, V128 (AVX2; SSE2) | 1862; 1895 | 99; 169 |
| `m := VMaxU8(m, q[i])` and an add, 1 MiB, V256 (AVX2; SSE2) | 301; 383 | 50; 95 |

`examples/vectors.paslang`:

```pascal
{ Sixteen or thirty-two lanes at once: a buffer summed a vector at a
  time, its smallest and largest byte, the bytes over a limit found by
  a mask, a saturating add beside a wrapping one, and a V256 doing the
  same on 32 lanes; a lane is read through a view. }
program vectors;

type
  PV = ^V128;
  PW = ^V256;

var
  buf: array[0..63] of Byte;
  i, s, k, least, most: Integer;
  v, lo, hi, m, limit: V128;
  w: V256;
  p: PV;
  q: PW;

function Lane(const x: V128; i: Integer): Integer;
begin
  Result := (x as array[0..15] of Byte)[i];   { a view reads the lane }
end;

begin
  for i := 0 to 63 do
    buf[i] := Byte((i * 37) mod 101);         { 0 37 74 10 47 84 20 57 94 30 ... }
  p := PV(@buf[0]);
  s := 0;
  lo := VSplat8(255);
  hi := VSplat8(0);
  for i := 0 to 3 do                          { the 64 bytes, four vectors }
  begin
    s := s + VSumU8(p[i]);                    { 16 lanes added into an Integer }
    lo := VMinU8(lo, p[i]);                   { 16 running minimums }
    hi := VMaxU8(hi, p[i]);
  end;
  least := 255;
  most := 0;
  for i := 0 to 15 do                         { then the 16 lanes folded to one }
  begin
    if Lane(lo, i) < least then least := Lane(lo, i);
    if Lane(hi, i) > most then most := Lane(hi, i);
  end;
  WriteLn(s, ' ', least, ' ', most);          { 3185 0 100 }
  limit := VSplat8(50);
  m := VCmpGtU8(p[0], limit);                 { 255 in the lanes over 50 }
  k := VMoveMask8(m);                         { those lanes as bits }
  WriteLn(k, ' ', PopCount(k), ' ', TrailingZeros(k));   { 9636 6 2 }
  v := VSelect(m, limit, p[0]);               { the bytes held to 50 }
  WriteLn(Lane(p[0], 2), ' ', Lane(v, 2), ' ', Lane(v, 3));   { 74 50 10 }
  v := VAdd8(p[0], VSplat8(200));
  WriteLn(Lane(v, 8), ' ', Lane(VAddSatU8(p[0], VSplat8(200)), 8));   { 38 255: 94 + 200 wraps, or is held }
  q := PW(@buf[0]);
  w := VMaxU8(q[0], q[1]);                    { 32 lanes: the larger of byte i and byte 32 + i }
  k := VMoveMask8(VCmpGtU8(w, VSplat8(50)));  { 32 bits }
  WriteLn(VSumU8(w), ' ', PopCount(k), ' ', (w as array[0..31] of Byte)[31]);   { 2243 24 36 }
end.
```

prints

```
3185 0 100
9636 6 2
74 50 10
38 255
2243 24 36
```

A typed pointer over a byte array (`PV(@buf[0])`) reads the vectors
where they lie, an unaligned load (`movdqu`), so the array needs no
alignment. A running minimum or maximum is sixteen lanes wide
(`VMinU8`, `VMaxU8`); no word folds them to one, so the last step reads
the lanes through a view. The three sums and the mask are the
reductions there are, and on a V256 each takes every lane: `VSumU8`
adds its 32 bytes, `VMoveMask8` gives 32 bits. A mask goes on to the
integer words: `PopCount` of it counts the lanes that passed,
`TrailingZeros` finds the first. What goes into the buffer is narrowed
as any Integer is (`Byte(...)`).

### The machine's words

| Word | What it gives | amd64 | arm64 |
|---|---|---|---|
| `CycleCount` | the time-stamp counter, an `Integer` that only goes forward | `rdtsc` | `mrs cntvct_el0` |
| `CycleFreq` | the counter's ticks per second | worked out once, against the clock | `mrs cntfrq_el0` |
| `CpuHas('avx2')` | whether the processor has that feature, a `Boolean` | one bit of a word read at start | the same |
| `CpuFeatures` | that whole word, an `Integer` | cpuid and xgetbv | `AT_HWCAP`, `AT_HWCAP2` |

`CycleCount` and `CycleFreq` take no argument; the parentheses may be
written or not. On amd64 the counter runs at a constant rate (the
processor's base frequency), not with the core's clock; on arm64 it is
the generic timer (1 GHz from Armv8.6 on, often 24 MHz to a few hundred
MHz before).
So `(CycleCount - c0) / CycleFreq` is seconds on both. The first
`CycleFreq` of amd64 compares the counter and the monotonic clock with
their values at start: it waits only in a program younger than 10 ms,
and it is kept for every later call.

```
c0 := CycleCount;
Work;
WriteLn('took ', (CycleCount - c0) / CycleFreq:0:6, ' s');
```

`CpuHas` takes the name of a feature in quotes, in any case, and is
decided with the program: a feature the target machine never has is
the constant `False`, one it always has (`sse2` on amd64, `lzcnt` on
arm64) the constant `True`, and the branch that cannot run is not in
the program at all. A name neither machine knows is a compile error, so
a typo does not quietly pick the slow path. The kernel's say counts:
the AVX features are there only when it saves the `ymm` registers, the
AVX-512 ones only when it saves the `zmm` ones.

```
if CpuHas('avx2') then
  SumAvx2(a)            { amd64 with AVX2 }
else if CpuHas('neon') then
  SumNeon(a)            { every arm64 }
else
  SumPlain(a);
```

| Names | amd64 | arm64 |
|---|---|---|
| `simd128` | always (SSE2) | `asimd` |
| `simd256` | `avx2` | never |
| `aes`, `crc32`, `sha1`, `sha2`, `rng` | AES-NI, `sse42`, `sha`, `sha`, `rdrand` | the feature of that name |
| `pclmul` = `pmull` | PCLMULQDQ | PMULL |
| `popcnt`, `fma`, `lzcnt`, `cx16` | the feature | `asimd`, always, always, always |
| `sse2`, `sse3`, `ssse3`, `sse41`, `sse42`, `avx`, `avx2`, `f16c`, `movbe`, `rdrand`, `rdseed`, `bmi1`, `bmi2`, `adx`, `sha`, `erms`, `gfni`, `vaes`, `vpclmulqdq`, `avx512f`, `avx512bw`, `avx512vl`, `avx512dq`, `avx512vbmi`, `avx512vnni` | the feature | never |
| `fp`, `neon` = `asimd`, `atomics` = `lse`, `fphp`, `asimdhp`, `rdm`, `jscvt`, `fcma`, `lrcpc`, `ilrcpc`, `dcpop`, `dcpodp`, `sha3`, `sha512`, `sm3`, `sm4`, `dotprod`, `fhm`, `i8mm`, `bf16`, `frint`, `flagm`, `flagm2`, `sve`, `sve2`, `sveaes`, `svepmull`, `svebitperm`, `svesha3`, `svesm4`, `svei8mm`, `svef32mm`, `svef64mm`, `svebf16`, `dit`, `uscat`, `ssbs`, `sb`, `paca`, `pacg`, `dgh`, `bti`, `mte` | never | the feature (its `HWCAP_` or `HWCAP2_` bit) |

`PASLANG_CPU=base` in the environment makes `CpuHas` and `CpuFeatures`
see the baseline processor, SSE2 on amd64 and NEON on arm64 and nothing
more. The language's own words do not ask them: the vectors, `PopCount`,
the maps' hash, `Fma` and the hash words are chosen when the program is
compiled (`-cpu`, §22), and `-cpu base` compiles their base paths.

`CpuFeatures` holds, on amd64, bit 0 `sse2`, 1 `sse3`, 2 `ssse3`, 3
`sse41`, 4 `sse42`, 5 `popcnt`, 6 `aes`, 7 `pclmul`, 8 `avx`, 9 `fma`, 10
`f16c`, 11 `movbe`, 12 `rdrand`, 13 `avx2`, 14 `bmi1`, 15 `bmi2`, 16
`adx`, 17 `rdseed`, 18 `sha`, 19 `erms`, 20 `avx512f`, 21 `avx512bw`, 22
`avx512vl`, 23 `avx512dq`, 24 `vaes`, 25 `vpclmulqdq`, 26 `gfni`, 27
`lzcnt`, 28 `avx512vbmi`, 29 `avx512vnni` and 30 `cx16`, and, on arm64, `AT_HWCAP`'s low 32 bits with
`AT_HWCAP2`'s low 32 above them: `IsBitSet(CpuFeatures, 22)` is SVE
there.

`examples/machine.paslang`:

```pascal
{ The machine's words, printed so that both machines agree: a feature
  every target has, one that only one has, the features word, the
  cycle counter against its rate, and Amd64 choosing a system call
  number. }
program machine;

var
  c0, c1, n, nr: Integer;
  s: string;

begin
  WriteLn(CpuHas('simd128'), ' ', CpuHas('sse2') <> CpuHas('neon'));   { 1 1: 16-byte vectors everywhere, one machine or the other }
  WriteLn((not CpuHas('simd256')) or CpuHas('avx2'));   { 1: 32-byte vectors are AVX2 }
  if CpuHas('sse2') then
    s := 'sse2'                    { on arm64 this branch is not in the program }
  else if CpuHas('neon') then
    s := 'neon';                   { on amd64 this one is not }
  WriteLn(Length(s));              { 4 }
  WriteLn(IsBitSet(CpuFeatures, 0), ' ', CpuFeatures <> 0);   { 1 1: bit 0 is sse2, or fp on arm64 }
  c0 := CycleCount;
  c1 := CycleCount;
  WriteLn(c1 >= c0, ' ', CycleFreq > 0, ' ', (c1 - c0) / CycleFreq < 1.0);   { 1 1 1 }
  nr := 64;                        { write on arm64 }
  if Amd64 = 1 then
    nr := 1;                       { write on amd64 }
  s := 'written by a system call' + #10;
  n := Syscall(nr, 1, @s[1], Length(s));
  WriteLn(n);                      { 25: the bytes written }
end.
```

prints

```
True True
True
4
1 True
True True True
written by a system call
25
```

`CpuHas` is decided when the program is compiled, so the string `neon`
is nowhere in the amd64 program and `sse2` nowhere in the arm64 one:
what a machine can never run is not in its program. The constant
`Amd64` (§19) says which machine the program is compiled for, as
`CpuHas` says what that machine has; the first picks a system call
number (`write` is 1 on amd64 and 64 on arm64), the second the code for
a feature. Bit 0 of `CpuFeatures` is 1 on both machines because it is
`sse2` on amd64 and `fp` on arm64, each part of the base. Two reads of
`CycleCount` in a row go forward, and their difference divided by
`CycleFreq` (`/`, so a real) is seconds on both.

### Calling C libraries

Use a top-level Pascal declaration for a function or procedure exported by
a GNU/Linux shared object. For example, declare
`function CLength(text: PChar): SizeInt; cdecl; external 'libc.so.6' name 'strlen';`
and call `CLength(PChar('paslang'))` to get 7. A procedure has no result.
When you omit `name`, the linker uses the spelling in the declaration,
including its case. A short library name such as `'m'` selects
`libm.so`. Use the complete name, such as `'libsqlite3.so.0'`, to request
that file. The [SQLite example](../scripts/bench/external/query.paslang)
opens a database, prepares a query and releases both handles.

A declaration may stand in a program or in either section of a unit.
The compiler collects library names through compiled units, including
private dependencies. With any such declaration, install the target
glibc development files and the required shared objects for linking. Repeat
`-Fl <directory>` to add linker search directories. The dynamic loader
uses its own runtime search path. A private installation can use
`LD_LIBRARY_PATH` when running the executable. Check the dependencies
with `readelf -Wld`. Ordinary programs, the compiler and bootstrap keep
their original static startup.

**Match the C prototype exactly.** The compiler reads your Pascal
signature. It cannot infer a prototype from an exported symbol.
Use `ctypes` for the LP64 names in this table.

| C declaration | Pascal declaration |
|---|---|
| `_Bool` | `Boolean` by value or `CBool` for a byte in memory |
| signed or unsigned char | `CSChar` or `CUChar` |
| short or unsigned short | `CShort` or `CUShort` |
| int or unsigned int | `CInt` or `CUInt` (32 bits) |
| long or unsigned long | `CLong` or `CULong` (64 bits) |
| long long or unsigned long long | `CLongLong` or `CULongLong` |
| `size_t` | `CSize_t` |
| float or double | `CFloat` or `CDouble` |
| long double | `CLongDouble` |
| float, double or long double with `_Complex` | `CFloatComplex`, `CDoubleComplex` or `CLongDoubleComplex` |
| `void *`, `char *`, `T *` | `Pointer`, `PChar`, `^T` or a `var` / `out` argument of type `T` |

Pascal `Integer` and `LongInt` are 64 bits. The unsigned 64-bit aliases
preserve the bits and use Pascal's signed arithmetic. `Extended` is a
Double. Use `CLongDouble` to carry C's native 16-byte slot unchanged.
Its storage holds an x87 extended value with padding on amd64 and a
binary128 value on arm64. Only the latter is numerically a Pascal
`Quad`. A `Quad` parameter itself uses the binary128 ABI. The complex
types have `Re` and `Im` fields. Pass ordinary records by address and
check field offsets, alignment and total size against the C definition.

**Borrowed storage.** `PChar(text)` makes a writable UTF-8 snapshot
with a trailing zero. An empty string has a terminator. An embedded
zero ends a C string at that byte. Keep Pascal storage live while C
uses it. A synchronous call keeps its arguments rooted. Do not retain
addresses into a moving Pascal stack or write managed Pascal references
from C. Use library-owned memory for retained data and release it with
the matching library function. Synchronize shared writes explicitly.

The call runs on a system thread stack. Other pasroutines can run while
it blocks, even with one P. A pasroutine may resume on a different
thread on return. Use explicit error results. A separate call cannot
reliably recover the same thread's `errno`. At normal termination libc
runs the library finalizers. `Halt` still exits immediately.

These declarations support fixed signatures. Variadic calls, callbacks
into Pascal, passing arbitrary records by value and looking up arbitrary
names at run time are outside this interface. A Pascal procedural value for the wrapper
still follows the Pascal calling convention. A bare `cdecl` on an
ordinary Pascal body does not export a C entry point.

### Optional C routines

End an external declaration with `optional` when the program can work
without a library or one of its entry points. For a driver, declare
each routine used only on the accelerated path this way. For example,
the following code can run on a machine without a CUDA driver.

```pascal
function InitDriver(flags: UInt32): Int32; cdecl;
  external 'libcuda.so.1' name 'cuInit' optional;
```

Check the declaration before calling it. A successful lookup means the
address is available. The driver can still report an error when called.

```pascal
if ExternalAvailable(InitDriver) then
begin
  if InitDriver(0) = 0 then UseGPU else UseCPU;
end
else
  UseCPU;
```

`ExternalAvailable` takes the unambiguous Pascal name of one optional
routine, including a qualified name such as `driver.InitDriver`. It never
calls the routine. Check all the entry points a path needs. A Pascal
routine variable can hold the wrapper even when its C entry point is
absent, so `Assigned` on that variable cannot test availability. Calling
a missing entry raises `Exception` with the library and symbol names
before entering C. A normal `try … except` can catch it without SysUtils.

Use the actual runtime name, including any version suffix. A short
name such as `'compute'` asks for `libcompute.so`, which must be a
loadable object. Linker scripts are unsuitable. The target needs glibc
with `dlopen` and `dlsym` in libc. An optional-only library need not be
present at link time or at startup. A required declaration for the
same library still makes it a startup dependency. With `pasbind`, add
`optional` before the final semicolon of each selected declaration in
the generated unit.

Before Pascal unit initialization the loader attempts each library
once per declaring module, with immediate binding and local visibility.
The normal loader search path applies. `-Fl` only affects the link.
A missing library or a null lookup gives `False`. Another library's
global symbol cannot stand in for a missing library. As with other
loaded libraries, constructors can run even on a path that never calls
the routine. Use trusted libraries. The handles stay open for the
process lifetime. All pasroutines see the same result, including after
migration. There is no retry or explicit unload.

### Generating a binding with pasbind

A binding is an ordinary Pascal unit. Choose its name with `-unit` and
the shared object with `-lib`. For example, `-unit textapi` writes
`textapi.paslang` in the current directory. Compile that unit once,
then put `uses textapi;` in each client. The unit contains declarations.
The shared library supplies the implementation.

Install Clang on `PATH` and the target's development headers on the
machine that generates the unit. The translator runs `clang` as a
separate process in GNU C11 mode. It uses Clang's JSON syntax tree and
record layout dumps, tested with Clang 23. These formats can change
between versions. Generating the unit is an explicit step. Building
the tools or compiling an existing unit requires no Clang installation.

Run this example with the installed tools and the glibc development
files. It translates one prototype, calls the real `strlen` from libc
and prints `7`. The subshell removes the temporary project on exit.

```sh
(
  set -eu
  project=$(mktemp -d)
  trap 'rm -rf "$project"' EXIT
  cd "$project"
  printf '#include <stddef.h>\nsize_t strlen(const char *text);\n' > lengths.h
  pasbind -unit textapi -lib libc.so.6 -strict lengths.h
  paslangc -c textapi.paslang
  cat > countbytes.paslang <<'EOF'
program countbytes;
uses textapi;
begin
  WriteLn(strlen(PChar('paslang')));
end.
EOF
  paslangc -Fu . -o countbytes countbytes.paslang
  ./countbytes
)
```

The generated interface imports `ctypes` and declares
`function strlen(a1: PChar): CULong; cdecl; external 'libc.so.6';`.
Here `size_t` resolves to `unsigned long`. The unit name is a Pascal
identifier. Use the same spelling for the source and compiled files on
case-sensitive file systems.

Run `pasbind -unit NAME -lib SONAME [options] HEADER` with one header.

| pasbind option | Effect |
|---|---|
| `-o FILE` | Create a new file. Use `-o -` to preview the unit on standard output. Existing files are protected. |
| `-target amd64` or `-target arm64` | Select the Linux ABI and preprocessor defaults. The default is the machine running the tool. |
| `-I DIR`, `-D NAME[=VALUE]`, `-U NAME` | Add a header search directory, define a macro or remove a macro. Repeat as needed, in order. |
| `-prefix TEXT` | Select function names beginning with this exact text. Keep the prefix in the unit. Records and constants are still considered. |
| `-strict` | Fail before writing a unit if any selected declaration is skipped. |
| `-h`, `--help`, `-v`, `--version` | Show usage or version and license. |

For a cross build, supply the target's include directories and generate
separate units for each architecture. Use the matching `paslangc -target`
for both the unit and the client. Pass `-Fu` for directories containing
compiled units and `-Fl` for directories containing shared objects.
Recreate the binding when the header, feature macros or ABI change.
Preview the new file and compare it with the version in use.

**What to review.** Only declarations in the input header are exported.
Included files supply definitions for type resolution. Function arguments
are named `a1`, `a2` and so on. The tool prefixes conflicting names with
`c_` until they are distinct under Pascal's case rules. An explicit
`name` preserves the C symbol when the Pascal spelling changes.

* Scalar types follow the preceding table. A pointer to `char` becomes
  `PChar`. Other data pointers become `Pointer`, including opaque handles
  and pointers to pointers. For an output parameter of type `T **`,
  declare a `Pointer` variable and pass its address with `@`. Check the
  library's rules for ownership, lifetime and writable memory.
* A supported `struct Point` becomes `TPoint`. An anonymous struct can
  take its name from a typedef. Fields may include fixed one-dimensional
  arrays. The tool checks size, alignment and every field offset against
  Clang for the selected target. Pass a record by address with `@point`.
* Enumerators and simple object macros with an integer literal become
  constants. Macro expressions, strings and function-like macros are
  ignored, including in strict mode. Typedefs help resolve types and
  need no separate Pascal aliases.
* The tool reports unsupported declarations on standard error. These
  include external variables, inline or static functions, callbacks,
  variadic or unprototyped functions, signatures with more than 32
  parameters, structures by value, unions, bit-fields and layouts the
  tool cannot verify. By default it emits the supported subset. A parse
  error or an empty selection fails the command.

Check that the chosen library exports each routine you intend to call.
The translator reads declarations without opening the shared object.
Review diagnostics and test a call against the installed library before
distributing the unit.

### Inline assembly

A routine can say what the machine does in its own instructions, one
block for each machine side by side; the one of the machine the program
is compiled for runs, and a block with no partner for that machine is a
compile error:

```
function AddMul(p, q: Integer): Integer;
begin
  asm amd64 (p: in rbx; q: in rcx; Result: out rax)
    movq %rbx, %rax
    imulq %rcx, %rax
    addq %rbx, %rax
  end;
  asm arm64 (p: in x19; q: in x1; Result: out x0)
    mul x0, x19, x1
    add x0, x0, x19
  end;
end;
```

`assembler` is a second spelling of `asm` at the head of either block
in a machine pair, as in `assembler amd64 (...)`.

Place `{$noescape}` immediately before the first `asm` of a machine
pair when both implementations use their input pointers only during the
block. The promise covers every path, including routines the assembly
calls. No address derived from an input may be saved or returned to the
caller. This lets a caller keep a borrowed local buffer on its stack.
The SHA block functions use this contract for their input and state
buffers.

The lines go to the assembler as they are written, GNU as syntax (AT&T
on amd64), one instruction or label a line, from the line after the
header to the line that starts with `end`; local labels are numbers
(`1:` and `jnz 1b`). A binding puts a value in a register before the
block (`in`, any expression), a register into a variable after it
(`out`), or both (`inout`):

| Machine | Registers | Take |
|---|---|---|
| amd64 | `rax` `rbx` `rcx` `rdx` `rsi` `rdi` `r8`…`r13` `r15` | an integer, a Boolean, a Char, a pointer, an object, the bits of a real |
| amd64 | `xmm0`…`xmm15`; `ymm0`…`ymm15` | a Single, a Double or a V128; a V256 |
| arm64 | `x0`…`x15`, `x19`…`x27` | as amd64's |
| arm64 | `d0`…`d31`, `s0`…`s31`, `q0`…`q31` (or `v`) | a Double, a Single, a V128 |

`rsp`, `rbp` and `r14` (the running routine) are never bound, nor
`x16`, `x17`, `x18`, `x28`, `x29`, `x30` and `sp`; a block may still use
them if it gives them back. To the rest of the program the block is a
call: nothing stays in a register across it, a narrow variable bound
`out` takes the low bits, and the callee-saved registers the block names
(`rbx`, `r12`-`r15`; `x19`-`x28`, `d8`-`d15`) are saved around it, so it
may use any register. The stack may move by pushes and pops and by
constant adds and subtracts (the collector's maps follow them); a block
that aligns it otherwise is refused. After a block that names a `ymm`
register comes a `vzeroupper`. `safe` code takes no asm.

`examples/assembly.paslang`:

```pascal
{ Inline assembly, one block per machine: the bytes of a word reversed,
  a 128-bit add through the carry into a var parameter, and a loop with
  a local label over the bytes of a string, beside the language's own
  words. }
program assembly;

var
  hi, lo: Integer;

function Swap(x: Integer): Integer;
begin
  asm amd64 (x: in rax; Result: out rax)
    bswapq %rax
  end;
  asm arm64 (x: in x0; Result: out x0)
    rev x0, x0
  end;
end;

function Add128(alo, ahi, blo, bhi: Integer; var sumhi: Integer): Integer;
begin
  asm amd64 (alo: in rax; ahi: in rdx; blo: in rcx; bhi: in rsi; Result: out rax; sumhi: out rdx)
    addq %rcx, %rax
    adcq %rsi, %rdx
  end;
  asm arm64 (alo: in x0; ahi: in x1; blo: in x2; bhi: in x3; Result: out x0; sumhi: out x1)
    adds x0, x0, x2
    adc x1, x1, x3
  end;
end;

function SumBytes(const s: string): Integer;
begin
  asm amd64 (@s[1]: in rsi; Length(s): in rcx; Result: out rax)
    xorl %eax, %eax
  1:
    movzbq (%rsi), %rdx
    addq %rdx, %rax
    incq %rsi
    decq %rcx
    jnz 1b
  end;
  asm arm64 (@s[1]: in x1; Length(s): in x2; Result: out x0)
    mov x0, #0
  1:
    ldrb w3, [x1], #1
    add x0, x0, x3
    subs x2, x2, #1
    b.ne 1b
  end;
end;

begin
  WriteLn(Swap($0102030405060708), ' ', Swap($0102030405060708) = ByteSwap($0102030405060708));   { 578437695752307201 1 }
  lo := Add128(-1, 0, 1, 0, hi);              { all ones plus one: the carry goes up }
  WriteLn(lo, ' ', hi);                       { 0 1 }
  lo := Add128(-1, -1, 1, 0, hi);             { 2^128 - 1 plus one wraps to 0 }
  WriteLn(lo, ' ', hi);                       { 0 0 }
  WriteLn(SumBytes('inline assembly'), ' ', SumBytes('x'));   { 1535 120 }
end.
```

prints

```
578437695752307201 True
0 1
0 0
1535 120
```

An `in` binding is any expression, worked out before the block as any
expression is, its checks included (`@s[1]` of an empty string stops
the program with `index 1 out of range`); an `out` or `inout` binding
is a place: a variable, a field, an element, `p^`, `Result` or a `var`
parameter (`sumhi` above, written back after the block). One register
may serve two bindings, `in` under one name and `out` under another
(`ahi: in rdx; sumhi: out rdx`), and a result comes out of whatever
register the instruction leaves it in. A local label is a number on a
line of its own, `1:`, and a jump names it with a direction, `1b` back
or `2f` forward. A directive goes through too: `.p2align 5` on the line
before the label a loop jumps back to starts the loop on 32 bytes, as
paslangc starts the loops it compiles, so a change of the code before it
does not move it (every kernel of the core units does, 1.1.151). The
lines between the bindings and `end` go to the
assembler untouched, so an amd64 block is AT&T (`%rax`, `$10`, source
first) and an arm64 block is the Arm syntax (`#0`, destination first).

`examples/bitmap.paslang`:

```pascal
{ The bit words on any variable: a map of 256 slots in 32 bytes, taken
  and given back a bit at a time, and the fields of a Double read from
  its own bits. }
program bitmap;

var
  used: array[0..31] of Byte;       { bit n is slot n }
  i, slot: Integer;
  d: Double;

function Take: Integer;
var
  n: Integer;
begin
  for n := 0 to 255 do
    if IsBitSet(used, n) = 0 then
    begin
      SetBit(used, n, 1);
      Exit(n);
    end;
  Result := -1;
end;

begin
  for i := 1 to 10 do
    slot := Take;
  WriteLn(slot, ' ', PopCount(used));             { 9 10: slots 0 to 9 }
  SetBit(used, 3, 0);                             { give slot 3 back }
  SetBit(used, 7, 0);
  WriteLn(Take, ' ', PopCount(used), ' ', LeadingZeros(used));   { 3 9 246 }
  d := -6.25;
  WriteLn(IsBitSet(d, 63), ' ', GetBits(d, 52, 11) - 1023, ' ', GetBits(d, 0, 52));
  SetBit(d, 63, 0);                               { the sign, as a bit }
  WriteLn(d);
end.
```

prints

```
9 10
3 9 246
1 2 2533274790395904
6.25
```

## 4. Control flow

`examples/control.paslang`:

```pascal
{ Every structured statement: if, case, while, repeat, for, for in,
  break and continue. }
program control;

type
  TDay = (Mon, Tue, Wed, Thu, Fri, Sat, Sun);   { an enumeration }
  TDays = set of TDay;

var
  i, n: Integer;
  d: TDay;
  s: string;
  r: Rune;
  weekend: TDays;

begin
  n := 0;
  for i := 1 to 10 do            { 1..10, inclusive }
    n := n + i;
  WriteLn(n);                    { 55 }
  for i := 3 downto 1 do
    Write(' ', i);               { Write stays on the line }
  WriteLn('');                   {  3 2 1 }
  i := 0;
  while i < 3 do                 { tested before each turn }
    i := i + 1;
  repeat                         { tested after each turn }
    i := i - 1;
  until i = 0;
  WriteLn(i);                    { 0 }
  d := Sat;
  case d of                      { case on an ordinal; else is allowed }
    Mon, Tue, Wed, Thu, Fri: WriteLn('work');
    Sat, Sun: WriteLn('rest');
  end;
  weekend := [Sat, Sun];         { a set of enumeration values }
  if d in weekend then           { in tests a set }
    WriteLn('weekend')
  else
    WriteLn('weekday');
  s := 'año';
  n := 0;
  for r in s do                  { for in over a string walks Unicode scalars }
    n := n + 1;
  WriteLn(n);                    { 3 }
  for i := 1 to 10 do
  begin
    if i = 2 then
      Continue;                  { skip the rest of this turn }
    if i = 5 then
      Break;                     { leave the loop }
    Write(' ', i);
  end;
  WriteLn('');                   {  1 3 4 }
end.
```

prints

```
55
 3 2 1
0
rest
weekend
3
 1 3 4
```

The statements are: assignment, `begin ... end`, `if ... then ... else`,
`case ... of ... else ... end`, `while ... do`, `repeat ... until`,
`for i := a to b do`, `for i := b downto a do`, `for x in s do` over a
string (Unicode scalars, into a `Rune` or an `Integer`), a slice or a
static array (its elements in order, 1.0.134), a set (its members), a
map (its keys, or `for k, v in m do` for keys and values) or a tree
(its keys in order, `for k, v in t do` too; §11), `with r do`, `break`,
`continue`, `exit`, `Halt(n)`, `try`, `raise`, `pas`, `send`, `recv`,
`close`, `select`, `lock` and `once`, and the empty statement
(`if done then ;`). A `for` works out its limit once, before the first
pass: a body that changes the variables of the limit does not change
the loop. The counter stops on the limit and never passes it, so
`for i := 1 to High(Integer)` ends; after a loop that ran to its end
the counter holds the limit, and a loop that does not run leaves it as
it was, as in FPC. The counter is of an ordinal type, an integer of any
width, a `Char`, a `Boolean`, an enumeration or a subrange, and each
end goes into it as a value goes into a variable, as ISO 7185 and FPC
ask (1.3.128): `for x := 1.0 to 5.0`, `x` a `Double`, walked every real
between its ends and `for i := 'a' to 'e'`, `i` an `Integer`, never
ran; both are compile errors now, and so is a `const` parameter for a
counter. The variable of `for x in s`, `s` a set, is an ordinal that
holds every member: a `ShortInt` took the member 200 of a `set of Byte`
as -56 and is refused. The counter may be a `var` parameter or a variable
a closure shares, and so may the variable of `for x in` (1.0.135; the
loop wrote over the address it holds). A counted `for` and a `for x in` take a variable
named by itself. It may be a local, a parameter, a variable of an enclosing
routine, a writable typed constant or a global, including a unit global such
as `ua.Count`. ISO 7185 §§6.8.3.9 and 6.5.2 describe this as an entire
variable. Ordinary lookup applies inside a method or a `with`. A field found
there cannot serve as the loop counter. A `for` whose body is nothing,
an empty statement or statements the compiler folded away (an `if`
under a false constant, the call of an empty procedure), is no loop
(1.3.129), with `-debug` too: its ends are worked out as in any other,
the limit first, and the counter takes the limit at once when the
first value does not pass it. 2,000,000,001 such passes took half a
second, as they do in Go and in Rust, which keep the loop
(`scripts/bench/emptyfor`); a program that counted to pass the time
gets no delay now and calls `Sleep`. A `for x in` with no body, a
`while` and a `repeat` stay loops: the last two work their condition
out at every pass and may never end. In ordinary compiled code the
scheduler can interrupt the routine by signal (§19).
A simple counted loop compares the counter directly
with the saved limit before stepping. This allows either endpoint to be
the extreme value of its type.

The compiler recognizes an integer reduction when the only statement in
the loop combines an accumulator with the counter or one array
element. For example, `for i := a to b do x := x xor i` can use just the
two endpoints. The XOR from zero through `n` repeats the pattern `n`,
`1`, `n + 1`, `0` according to the low two bits of `n`. Combining two
such results cancels the values outside the interval. Integer addition,
`and` and `or` also have exact formulas. In a routine that the scheduler
can interrupt by signal, the cost of these reductions is independent
of the number of counter values.

For these endpoint formulas, the counter and accumulator can be
distinct globals of a program or a unit. The compiler evaluates the
limit first and the starting value second. It writes the final values
only if the range is nonempty. If the body calls a routine, that
routine sees the current counter and the loop respects any change it
makes. Use synchronization to share a global with another pasroutine.
An unsynchronized reader cannot rely on seeing intermediate values.

For `for i := a to b do x := x + data[i]`, the compiler can read several
integers at once after proving the range safe. It combines four independent
vectors, then any remaining complete vectors and finally the individual
elements left over. The same applies to `xor`, `and` and `or`. The target
selected by `-cpu` determines the vector width. On amd64 the compiler
uses SSE2 or AVX2, and on arm64 it uses NEON. Integer sums wrap at the
accumulator's width. A sum that widens each element or adds floating-point
values keeps its original order.

Both forms support `to` and `downto`. An empty range leaves the counter
and accumulator unchanged. A completed loop leaves the counter at the
limit. If the range check fails, the scalar loop reports the first invalid
index in traversal order. The compiler skips these transformations with
`-debug` or `-checkptr`, or when an alias could observe intermediate writes.

On amd64 with AVX and AVX2, the compiler can also group independent
operations on `Double` values. Write the scalar loop as usual. The
compiler checks which values depend on earlier iterations before
choosing a vector instruction.

* In a forward search such as `while x >= a[j] do Inc(j)`, the compiler
  can compare four adjacent slice elements at once. The first false
  comparison stops the search. This also handles a NaN and requires
  no sorting. A short tail uses the ordinary checked loop. If the
  search runs off the end, it reports the first invalid index.
* In a sum of quotients, the compiler can divide four elements together
  and add the four results to the accumulator in the original order.
  When it uses 32-bit integer lanes for the divisors, a range proof
  covers every intermediate. Larger inputs use full-width arithmetic.
* For independent sequences with a bounded inner loop and an early
  `Break`, the compiler can evaluate four sequences together. It
  records each exit and applies the resulting integer updates and
  calls in sequence. A loop that needs the inner counter at each
  exit keeps the scalar path.
* Short runs of updates to adjacent `Double` fields of records can
  share packed arithmetic. The compiler can group independent square
  roots when it proves each argument is a sum of squares. A product
  and a following addition retain their separate roundings.

These transformations require a proof that the accesses are safe and
that every observable result is preserved. The compiler keeps scalar
code for unproved cases, for base targets and with `-debug` or
`-checkptr`. Local `Double` values can stay in registers in a loop that
contains calls. The compiler saves live values before a call that
could overwrite their registers and restores them on return.

The compiler can split an innermost `for` into groups of up to 1,024
iterations to check array bounds at both ends or to process a safe
range of a pointer walk together. Routines that require cooperative
preemption, including those with inline assembly, keep their scheduler
checks. A counted `while` or `repeat` can also use groups to evaluate
an invariant expression less often. A simple variable or a constant
that fits in the comparison needs no such calculation. The remaining
conditions still run in source order with the usual short circuit.

For general loops, the compiler can keep a local variable in a
register. It can do the same for a program global in the main block
when no routine names it and nobody takes its address. A variable in
a callee-saved register (`rbx`, `r12`, `r13` and `r15` on amd64, `x19`
to `x26` on arm64) can stay there across a call unless the statement
assigns it. The compiler saves other modified values before a call
and reloads them afterwards.
A `try` keeps those registers too, so a routine that catches a raise
from one of the routines it calls still returns them as its caller
left them. A loop of integer arithmetic alone lends one more register, `r8`,
and one whose expressions need the pool's first register alone (an
operation takes a variable or a constant as its right side) lends `rdi`
too (1.2.344, P230): the mixer of `scripts/bench/b10rot`, eight live
values, keeps all of them in registers. A routine's straight code keeps
its variables in registers
the same way (1.1.285, P396), its statements that call left as they
are: a variable takes a register where its uses outweigh what the
register costs the run of statements, its load at the start where a
path may read it first and its stores where a call or what comes after
reads it, and an arm of an `if` or a `case` that calls, raises or
halts counts as less likely to run, as Go's `likelyadjust` ranks a
branch. A `Move` is no call there: its copy keeps every register a
loop or a run keeps a variable in. A local that every path writes
before anything reads it, a `try`'s handler and its `finally` part
among the readers, is not zeroed at the routine's start, and two such
locals whose lives do not meet share one slot, so one register: the
hidden variables of the bodies put in place (P378) and, in a routine
with no call and more than eight variables of its own, those (1.2.343,
P510). A word field
of an object a register holds, of a record in such an object too, and
`Pointer(S)` of a string field of one are one load at an offset from
that register (1.1.287, P397): on amd64 `+`, `*`, `and`, `or` and `xor`
take it as their operand where it lies and a comparison as its right
side, and nothing is pushed to keep the other side while it is
loaded; a constant shifted by a count, `Int64(1) shl n`, is loaded
after the count. An element of a dynamic array or a string such a field
holds, or a global or a local on amd64, indexed by a constant or a
variable, is reached with nothing pushed (1.1.295, P398): the index is
compared with the length where it lies and the pointer is loaded after
it; only a `var` parameter's descriptor, which may be nil, is tested.
`Move(a, b, n)` whose arguments call nothing puts each straight into the
register its copy takes it in (1.1.296, P399): a variable, a fixed
place's address, `p^`, `p[i]` of a pointer and an index in registers, a
field of an object, each in one or two loads, and one argument that is
none of these worked out first, so nothing is pushed. A statement whose
expression calls a function that returns a word keeps the rest of it in
the region too (1.1.298, P400): the call goes first into a hidden
variable, `c := Twice(a) + b` as `h := Twice(a); c := h + b`, when it is
a call of a routine of the program's whose arguments are variables,
constants and addresses but one, the operands before it are ones no
call can change and nothing in them can stop the program (constants,
the routine's own variables whose address is not taken and that no
nested routine names, arithmetic with no division but by a constant),
and what is left calls nothing else; the rest is a statement of the
region. A call alone of a routine of the program's, its arguments variables,
constants, addresses of variables and one other worked out with no
call, takes them straight from the registers that hold them (four at
most on amd64, eight on arm64) and leaves its value in its variable's
register: only what the call takes is stored before it and loaded
after it. A division by a variable that comes before a call keeps the
call after it, in a body put in place too.
A `for` of a constant count of four passes or fewer with a small body
that neither changes its counter nor takes its address is written out
once per pass with the pass's value in the counter's place, then the
counter is set to the limit as the loop would leave it (1.1.1, §5 on
`-inline`; `-inline 0` keeps the loop).
An `if` whose arms only assign an integer, a pointer or a class
reference of 64 bits is a compare and a conditional select, `cmov` on
amd64 and `csel`, `csinc` or `cinc` on arm64, with no branch for the
data to mispredict, as Go's branchelim makes it (1.1.159, P307): the
arm of an `if` without `else` at most two adds, subs, ands, ors or
xors of variables and constants, each arm of one with `else` one, or
the value the condition compares, so `if x < lo then lo := x`, `if x
= k then Inc(n)` and `if a[i] > m then m := a[i]` take no branch. The
branch stays for a variable kept in memory that another routine or
thread could see (a global, one whose address is taken, one a nested
routine reads) and for a pointer or an index that a load then uses,
whose load a branch lets start before the compare.

A `case` label is a constant, a range `'a'..'z'` or a list of them
(`1, 3, 10..19:`); on a string the labels are strings and the whole
string is compared. Two labels that meet are a compile error.

`Write` prints without a newline, `WriteLn` with one, and
`WriteLn(ErrOutput, ...)` writes to standard error. `x:w` pads any value
to `w` columns on the left, and `x:w:d` prints a real with exactly `d`
decimals: `WriteLn(i:5, ' ', x:10:3, ' ', s:8)`; `w` and `d` are any
integer expressions, `x:0:0` rounds to a whole number. `ReadLn(s)` reads a
line of standard input into a string, without its line feed, and
`ReadLn(s, fed)` sets the Boolean `fed` to whether a line feed ended it,
False for a last line that had none. Either destination can be a variable,
a writable field, an indexed element or a pointer's target. In
`ReadLn(rows[Next()].Text, row.Fed)`, the index runs once before input is
consumed. The string keeps its bytes across subsequent reads, including
reads by another routine. A line can span multiple input buffers. NUL and
carriage return are ordinary data. A field named inside a `with` or
method follows ordinary lookup.
Each closure that keeps a loop variable sees the line read in its iteration.
The variable holds the last iteration's value after the loop. `Eof`, also written `Eof(Input)`
or `Eof()`, is True when standard input has nothing left (1.3.13,
P665): ReadLn gives `''` for an empty line and at the end alike, and
Eof tells them apart. It waits for the next octet or the end, as Free
Pascal's `Eof` does on a pipe or a terminal, parking its routine as
ReadLn does, and what it saw is the next ReadLn's. A copy that gives
back exactly what it read, empty lines and a missing last line feed
included, is `while not Eof do begin ReadLn(s, fed); if fed then
WriteLn(s) else Write(s); end` (`testdata/eofcopy`). `Eof` is not a
reserved word: a variable, a parameter, a field or a routine called
Eof is what the name means where it is declared. `Inc(v)`, `Inc(v, n)`, `Dec(v)`, `Dec(v, n)` count;
on a real they add or take away the step, `1.0` unless one is given.
On `Currency` they use checked decimal arithmetic (§18). Their destination
is bound once as for compound assignment, including a calling index.

`Exit` leaves the current routine, running the `finally` parts on the
way; in a function `Exit(v)` is `Result := v` and then `Exit`. `Halt(n)`
ends the whole program at once with exit status `n`, from any routine,
and plain `Halt` is `Halt(0)`: the other routines are not waited for,
and no `finally` part and no unit's `finalization` runs (what `Write`
printed is already out). A program whose main routine reaches its `end.`
waits for its other routines and exits with 0 (§10).

`ParamCount` is the number of arguments the program was started with,
and `ParamStr(i)` the `i`-th of them as a string, `ParamStr(0)` the
program as it was named on the command line. An `i` outside
`0..ParamCount` gives the empty string (1.0.136; the program stopped
with `nil pointer dereference`).

## 5. Routines

`examples/routines.paslang`:

```pascal
{ Procedures and functions: value, var and out parameters, defaults,
  overloads, forward declarations and nested routines. }
program routines;

function Square(X: Integer): Integer;
begin
  Result := X * X;                      { Result is the function value }
end;

procedure Swap(var A, B: Integer);      { var: the caller's own variables }
var
  t: Integer;
begin
  t := A;
  A := B;
  B := t;
end;

procedure Digits(N: Integer; out Tens, Units: Integer);  { out: results only }
begin
  Tens := N div 10;
  Units := N mod 10;
end;

procedure Greet(const Name: string; Times: Integer = 1);   { a default value }
var
  i: Integer;
begin
  for i := 1 to Times do
    WriteLn('hello ', Name);
end;

procedure Show(N: Integer); overload;   { two routines, one name }
begin
  WriteLn('integer ', N);
end;

procedure Show(S: string); overload;
begin
  WriteLn('string ', S);
end;

procedure Later(N: Integer); forward;   { declared now, written below }

procedure First;
begin
  Later(1);
end;

procedure Later(N: Integer);
begin
  WriteLn('later ', N);
end;

procedure Outer;                        { a nested routine sees the outer locals }
var
  total: Integer;

  procedure Add(K: Integer);
  begin
    total := total + K;
  end;

begin
  total := 0;
  Add(2);
  Add(3);
  WriteLn(total);                       { 5 }
end;

var
  a, b, t, u: Integer;

begin
  WriteLn(Square(7));                   { 49 }
  a := 1;
  b := 2;
  Swap(a, b);
  WriteLn(a, ' ', b);                   { 2 1 }
  Digits(47, t, u);
  WriteLn(t, ' ', u);                   { 4 7 }
  Greet('ana');
  Greet('bo', 2);
  Show(3);
  Show('x');
  First;
  Outer;
end.
```

prints

```
49
2 1
4 7
hello ana
hello bo
hello bo
integer 3
string x
later 1
5
```

A routine's constants, types and nested routines are its own, as in
every Pascal (1.1.12): seen in it and in the routines it nests, gone
after it, so two routines may each have a nested `Sub` or a constant
`K`, and a name declared inside hides the ones of the routines around
it and the program's, whatever the kinds of the two, as in Free Pascal:
a nested function `X` is called where a global variable `X` is around
it, and a constant or a type of a routine hides a routine, a variable
or a constant around it (1.1.36, P159; the global variable was read in
silence, and the other kinds were refused). A local or a parameter can
also hide an enclosing routine, including one declared in its own unit
or program (P691). Inside one scope a variable, a parameter, a
constant, a type and a nested routine each need a distinct name (§20).

Parameter names follow the reserved-name rules in §21. The same
checks apply in procedural types, method declarations and operator
signatures (P692).

A routine takes up to 32 parameters. `var` passes the caller's variable,
`out` the same but for results only, `const` promises not to change it.
A `var` or `out` parameter takes a variable of its own type alone, as
Pascal's reference says: a `Single` for a `var Double`, a `TDer`
variable for a `var TBase`, another record or another enumeration is
refused (`var parameter of type TBase given a TDer`), and an open
array parameter, `var A: array of T`, takes any array of `T`, a named
one too, and no array of another element (1.1.252, P422: they were
taken, and the routine wrote one type's bytes into a variable of
another).
A parameter without them is a copy: a routine that changes its string,
record or array parameter changes its own copy, and the caller's
variable keeps its value. A routine may avoid the copy only when
neither its body nor a routine it calls can change that caller storage;
the spelling of a routine's name changes no value-parameter guarantee
(P589). The elements of a dynamic array are shared, as the array is
a reference. A `const` parameter is the caller's value itself (1.1.1):
nothing is copied or marked on the way in, so a hash of a megabyte
passed as `const` costs the hash alone, and the caller's next write to
that string copies nothing; a routine that assigns to a `const`
parameter, passes it as `var` or `out`, or changes it in any other way
is refused (`S is a const parameter: the routine may not change it or
pass it as var; copy it into a variable first`).
Its address may be taken and it may be viewed (`q as array[0..1] of
Integer`, `Move(S[1], ...)`, a kernel's pointer): the bytes are the
caller's, so a write through that pointer is the caller's too.

**Routines put in place.** A small plain routine of the same unit
costs no call (1.1.1): the compiler copies its body where it is
called. Plain means no nested routine, closure or constructor, and of
the methods only an object's method of a class called with the
dispatch the compiler fixes, one no override can change or one reached
through `inherited`: its `Self` is the object the call gives, the
caller's own variable when the body never writes `Self`, else a hidden
one (1.1.221), and a virtual call keeps its dispatch; parameters,
locals and result of an integer, Boolean,
enumeration, subrange or pointer type, `var` or `out` parameters
of a record too (1.1.126), and a result that is a record, a static
array or a set of 32 bytes (1.1.220); a body of assignments, ifs,
cases, `while`, `repeat` and `for` loops (a `for x in` only over a
static array), calls, `Write`, `Inc`, `Dec`, `Halt`, `Sleep`, `Send`,
`Close`, and `Break` or `Continue` in loops of its own, and nothing
else (no `Exit`, `try`, `raise`, `with`, `lock`, `once`, `pas`,
`select`, `ReadLn`, `New`, `asm`, and no `for x in` over a slice, a
string, a set, a map or a tree); a routine
never goes into itself. Small means the body counts `-inline n`
statements and expression nodes or fewer, 40 unless the flag says
otherwise; `inline` after the head puts the routine in whatever its
size, and `-inline 0` is the size level, where every routine exists
once and is called from everywhere. An explicit `inline` also allows
local `V128` and `V256` variables. Each starts at zero on every call
unless the body writes it before any read. The usual parameter and
result restrictions still apply. The places taken are a call
statement, an assignment whose right side is the call, and a call
evaluated first in an `if`, a `case`, an assignment's value or place,
the arguments of a call or of `Write`, and the condition of a `while`
or a `repeat`. The routine's parameters become hidden variables of
the caller assigned from the arguments in order (a `var` parameter is
the place given, its fields the fields of the caller's record; a value
parameter the routine never changes, given a constant or a variable of
the caller's own, is that itself), its
locals hidden variables that start at zero as in the routine, `Result`
the variable the assignment takes; a stop inside reports the routine's
own line, and `DumpLocals` in a routine keeps it a routine. A call
stays a call where the place given for a `var` parameter is found
through a variable another `var` parameter is given, such as
`Bump(b[j], j)`: the routine may change `j` before it writes the place,
and the call reached the place by the address it took first. A
function whose result is a block takes the variable its value goes to
as `Result`, or a hidden one copied there, which starts at zero unless
every path writes it, whole or field by field, before reading it; one
whose body ends with `Result :=` a place, `Result` named nowhere else,
gives that place: `F(x).Field` where the call was reads the field from
where `Result` came, `G[k].Field`, one load, and `r := F(x)` copies it
once (1.1.220). A
function with no locals whose body is `Result :=` one expression that
makes no call goes in as that expression wherever it is used (1.1.112),
in a condition or an operand as well, each argument standing for its
parameter when it is a constant or cannot fail, and a `var` parameter
given a variable being that variable (1.1.126), and a method's object
being its `Self` when it is a variable (1.1.221). A failure inside the
copied expression names the operation's own source line, including
constant and variable indexes, a division or a nil object's field, with
the same line at
`-inline 0`. An argument that fails names its own line at the call.
The
output of a program is the same at every level. `make check` runs
`testdata/inline1` both ways and checks the compilation budget for the
large UInt32 extensions program. The inliner skips repeated address
walks in scopes that cannot expose any local. The emitter indexes large
symbol lists and keeps the same register choices when it bounds the
work of weighing each candidate. `-inline-trace` says on the error
output why a routine called in one of those places stays a call; a
routine called only elsewhere stays a call without a line. To debug a routine that goes in
place, compile with `-inline 0`: a debugger then finds the routine and
its variables where the source has them (`-debug`, §19, does so by
itself).

```
$ paslangc -inline-trace prog.paslang
inline: Count stays a call: its body has a statement that stays in its own frame (Exit, try, raise, with, pas, select, ReadLn, New, asm), or names a routine as a value, or calls itself
inline: Big stays a call: measures 88 against -inline 40
```

**Routines that call nothing.** A routine whose body makes no call and
no `asm`, with a frame of 1 KiB or less, starts with no stack check
(1.1.142; one with a loop too since 1.1.147, its loops tested since
then by nothing): its
caller's check left 2 KiB below the caller's frame, as Go makes such a
function NOSPLIT. A function of that kind with no locals whose body is
`Result :=` one expression is a leaf when the expression is made of
constants, its parameters, and fields of an object parameter (`Self`
too), joined by `+`, `-`, `*`, `and`, `or`, `xor`, `shl`, `shr`, `not`
and unary `-`, its parameters and result are integers, enumerations,
subranges, pointers or objects of a word passed by value, and they are
at most three with `Self` on amd64 and eight on arm64: it has no frame
either, its parameters stay in the registers they arrive in, and its
value is worked out in registers and returned. `Twice`, `Result := K *
2`, runs four instructions where it ran thirteen. A debugger finds a
leaf's parameters in those registers; a nil object read in a leaf stops
the program with the leaf's line, as anywhere; under `-debug` every
routine keeps its frame and its check.

A routine whose variables all fit in registers has no frame when its only
calls are the last thing it does, `Exit(Other(a, b))`: it jumps there.
`Other` is a function of the program or a unit, not a method, a nested
or a C one. It gives the same type of result, and each of its arguments
is a variable of the parameter's type or a constant, in registers. It
checks the stack at the depth of its caller, and a trace shows it in the
caller's place. So the common path of a routine costs no frame when only
its rare one calls. `ShmPublish` is such a routine.

A default value is a constant expression of the parameter's type (an
integer one converts for a real parameter), `nil` for a pointer, an
object, a class, a routine value, an interface or a slice, and a
constant set in brackets for a set (1.1.6); once a parameter has a
default every later parameter needs one. A method, a constructor, a
class method and an interface's method take defaults as a routine does
(1.1.6); a method's body may repeat its declaration's defaults or leave
them out. A call gives every argument that has no default, and no more. Routines of one name
declared together, in one routine, the program or a unit, are overloads
with or without `overload`; the routines of a name inside a routine,
the program's own and a later unit's hide the ones around them and an
earlier unit's, whatever their parameters, unless they are declared
`overload`, as in Free Pascal: a program's `Half(X: Double)` beside a
unit's `Half(X: Integer)` makes `Half(3)` the program's, and declared
`overload` the unit's (1.1.37, P160). The call picks the one whose argument types fit best: the
same types first, then an integer that widens without losing a value
(the nearer width first, the same sign before the other: a `Byte` goes
to `Word` before `Int16`, an `Int8` never to `Word`), then an integer
for a real, a `Double` before a `Single`. A constant with no type of its own is an `Integer`, so
`Put(5)` takes `Put(x: Word)` before `Put(x: Byte)`, and `Int8` before
`Byte`; `Put(300)` takes `Word`. A `var` parameter takes its own type
alone. Two routines that fit equally well are an ambiguous call.
Beyond those, an argument fits every parameter a call converts it into:
a subrange for its host, a list in brackets for a set of its kind, then
for a slice, then for an `array of const`, `nil` for a reference, a
pointer for `Pointer`, an object for an ancestor and a class reference
for another (the nearest first), a `Char` for a string, an object for
an interface it implements, then for `Pointer`. `F('x')` takes `F(C:
Char)` before `F(const S: string)`; `F(k)` with a `TGrand` takes `F(X:
TKid)` before `F(X: TBase)`, and `H(TGrand)` `H(K: TKidClass)` before
`H(K: TBaseClass)`; `F([1, 2])` takes `array of Int64` before `array of
const`, `F(5)` `F(X: Double)` before `F(X: Single)`. Where Free Pascal
3.2.2 ties those pairs, paslang takes the more specific one (1.1.212,
P150); a true tie, two routines that fit at the same price, stays an
ambiguous call. A list of elements of more than one kind, `[n, 'x']`,
is a list: an `array of const` takes it, a set does not (1.1.16, P141;
only the exact types, the integers and the reals matched, so `F(c)`
with a Char for `F(const S: string)` found no overload). `forward` declares a routine before its
body; the later header must repeat the same signature.

A routine is also a value. The type is written the way the header is:

```pascal
type
  TLess = function(A, B: Int64): Boolean;
  TAct = procedure(N: Integer);

var
  f: TLess;
begin
  f := @Up;              { @ takes the routine }
  if f(3, 7) then ...    { the call goes through the value }
  f := nil;              { and nil is a value of it }
```

It is sixteen bytes (1.0.133): the address of the code and an
environment, nil for a routine taken with `@`; a closure keeps its
captured variables there. The signature belongs to the type, so the call
knows what to pass and what comes back. `Assigned(f)` is `f <> nil`, as
for a pointer, an object or a slice. `@` of a nested routine is a
closure (1.0.134): the value carries the link to its parent's
variables. Such a
value can be a parameter, a field of a record, an element of an array,
and what a function gives back, and a call can be written on any of
them, including on what another call returned. A call through one
passes every argument as a direct call does, past the sixth on amd64
and the eighth on arm64 on the stack (1.1.251, P421: such a call was
refused), as Go calls a closure with the ABI of any function.
`passort` takes one as
the order to sort by, which is what Go's `sort.Slice` does.

`procedure(x: Integer) of object` and `function(x: Integer): T of
object` are method values: sixteen bytes, the code and `Self`. The type
keeps its signature, as a routine value's does (1.0.135; it was untyped
and a function of object was refused): a call through one counts its
arguments, converts them as a routine's call does and gives back the
function's answer, in an expression too, and a call can be written on a
field or an element that holds one, `b.OnJoin('x', 1)`. `obj.M` of a
method that takes parameters is its method value, and `@obj.F` that of
a function with none, which `obj.F` alone calls. Any method value still
goes into any other. A call written without `(` through a routine
value, a method value or `obj.M` whose type takes parameters is an
error (1.0.135; it ran on whatever the registers held). A call through one passes a string, a record or a
slice as every other call does (on amd64 it passed a string's first
word alone until 1.0.133).

### array of const

A parameter of type `array of const` takes a list in brackets of values
of any simple kind, as `Format` does (1.1.5):

`examples/varargs.paslang`:

```pascal
{ array of const: a routine that takes a list of values of any simple
  kind, each with its kind, and prints them as a log line. }
program varargs;

procedure Log(const Level: string; const Args: array of const);
var
  i: Int64;
begin
  Write('[', Level, ']');
  for i := 0 to High(Args) do
    case Args[i].VType of
      vtInteger: Write(' ', Args[i].VInteger);
      vtBoolean: Write(' ', Args[i].VBoolean);
      vtChar: Write(' ', Args[i].VChar);
      vtExtended: Write(' ', Args[i].VExtended:0:2);
      vtAnsiString: Write(' ', Args[i].VAnsiString);
      vtObject: Write(' <', Args[i].VObject.ClassName, '>');
      vtClass: Write(' class ', Args[i].VClass.ClassName);
      vtPointer: Write(' pointer');
    else
      Write(' kind ', Args[i].VType);
    end;
  WriteLn;
end;

procedure Warn(const Args: array of const);
begin
  Log('warn', Args);                  { passed on as it came }
end;

type
  TJob = class
  end;

var
  job: TJob;
  n: Int64;

begin
  job := TJob.Create;
  n := 42;
  Log('info', ['started', n, 'jobs,', 0.75, 'load']);
  Log('info', [job, TJob, 'x', True, nil]);
  Warn(['disk at', 91, '%']);
  Log('empty', []);
end.
```

prints

```
[info] started 42 jobs, 0.75 load
[info] <TJob> class TJob x True pointer
[warn] disk at 91 %
[empty]
```

The routine sees an array of `TVarRec`, indexed from 0: `VType` says the
kind of each value and the field of that kind holds it.

| Kind | Values | Field |
|---|---|---|
| `vtInteger` | every integer, of any width, an enumeration | `VInteger: Int64` |
| `vtBoolean` | a Boolean | `VBoolean` |
| `vtChar` | a `Char`, a one-character literal | `VChar` |
| `vtExtended` | a `Double`, a `Single` (widened) | `VExtended: Double` |
| `vtQuad` | a `Quad` | `VQuad` |
| `vtJson` | a `json` (1.1.130) | `VJson: json` |
| `vtCurrency` | a `Currency` | `VCurrency: Currency` |
| `vtAnsiString` | a string | `VAnsiString: string` |
| `vtPChar` | a `PChar` | `VPChar` |
| `vtPointer` | a pointer, `nil`, a routine value (its code) | `VPointer` |
| `vtObject` | an object | `VObject: TObject` |
| `vtClass` | a class, a class reference | `VClass: TClass` |
| `vtInterface` | an interface (its object) | `VInterface: Pointer` |

`TVarRec`, the kinds and their Free Pascal numbers are words of the
language; the kinds paslang does not make (`vtInt64`, `vtWideString`,
…) are there with their numbers for code that names them. The value is
in the record itself, a string's two words and a `Quad` too, where Free
Pascal keeps a pointer to a copy.

The list is built in the caller's frame, not on the heap, and lives for
the call: the routine reads it, indexes it, measures it (`Length`,
`High`), walks it (`for x in`) and passes it on to another `array of
const`, and nothing else. Keeping it (`x := Args`), taking its address,
a closure that holds it, `pas` with one, and a `var` one are compile
errors. A slice of `TVarRec` of the program's goes where an `array of
const` goes too. `array of const` is only a parameter's type.

### Closures

An anonymous routine is a value, in Delphi's syntax (1.0.134):
`function(x: Integer): Integer begin ... end` or `procedure ... begin
... end`, with a `var` section before its `begin` when it needs one. It
keeps the variables of the routines around it by reference: the routine
and its closures share them, and a closure outlives the routine that
made it.

```pascal
type
  TGen = function: Integer;

function Counter(Start: Integer): TGen;
var
  n: Integer;
begin
  n := Start;
  Result := function: Integer
  begin
    n := n + 1;
    Result := n;
  end;
end;

g := Counter(10);
WriteLn(g(), ' ', g());          { 11 12: n lives on after Counter }
```

- A nested routine is a value too, `@Bump`, and `pas Work(a)` runs one
  as a routine of its own; both keep their parent's variables as a
  closure does. `pas procedure begin ... end` runs a closure (§10).
- A counter a closure made in the loop uses is that pass's own, as in
  Go 1.22: `for i := 0 to 3 do fs[i] := function: Integer begin Result
  := i end` gives 0, 1, 2, 3, not four times 3. A change the body makes
  to it still steers the loop, including a `break` or `continue` inside
  a `select` arm (1.3.26, P618). It holds for `for x in` too.
- A closure shares every variable it names, also one it names only as
  the channel of a `select` arm or as the value a send arm sends (1.3.5,
  P618: such a channel read nil, and such a counter came from a frame
  that was gone; `testdata/selclosure`). A counter used only inside a
  channel index also reads that pass's counter (`testdata/selchannelindex`).
  A receive into a captured loop counter updates the current iteration's
  cell and affects the loop just like an assignment. A const parameter
  cannot serve as the destination.
- A routine nested two deep reaches its grandparent's variables (it said
  unknown identifier before 1.0.134).
- A `var` parameter cannot be kept (a closure may outlive the variable
  it points at): copy it to a local. `Result` is not shared with the
  routines inside a routine that has a closure, and a counter a closure
  keeps cannot count another loop inside it.

What it costs: a routine with a closure anywhere inside keeps the
variables its nested routines use in a heap block of its own, made once
per call (one allocation); it reaches them through their field, as a
`var` parameter, and gives the block to its nested routines as their
link. A closure's value is its code and that block. A routine with no
closure inside is compiled as before. A closure made in a loop whose
counter it keeps allocates a small cell each pass.

`examples/closures.paslang` puts them to work: a closure returned, one
passed, two that share a variable, and one run with `pas`:

```pascal
{ Closures: an anonymous routine keeps the variables around it by
  reference, for as long as the value lives. One returned from a
  function, one passed to a routine, two that share a variable, and
  one started with pas. }
program closures;

type
  TFn = function(X: Integer): Integer;
  TAct = procedure(X: Integer);

function Adder(N: Integer): TFn;          { N, a value parameter, is kept }
begin
  Result := function(X: Integer): Integer begin Result := X + N end;
end;

function Compose(F, G: TFn): TFn;         { kept: two routine values }
begin
  Result := function(X: Integer): Integer begin Result := G(F(X)) end;
end;

procedure Each(const A: array of Integer; Act: TAct);
var
  i: Integer;
begin
  for i := 0 to High(A) do
    Act(A[i]);                            { the call goes through the value }
end;

procedure Tally(out Add: TAct; out Total: TFn);
var
  sum: Integer;                           { one variable, two closures }
begin
  sum := 0;
  Add := procedure(X: Integer) begin sum := sum + X end;
  Total := function(X: Integer): Integer begin Result := sum end;
end;

var
  add5, both, total: TFn;
  add: TAct;
  n: Integer;
  wg: waitgroup;

begin
  add5 := Adder(5);
  both := Compose(add5, function(X: Integer): Integer begin Result := X * 2 end);
  WriteLn(add5(1), ' ', both(1));         { 6 12 }
  n := 0;
  Each([1, 2, 3], procedure(X: Integer) begin n := n + X end);
  WriteLn(n);                             { 6 }
  Tally(add, total);                      { Tally returned; sum lives on }
  add(10);
  add(5);
  WriteLn(total(0));                      { 15 }
  wg.Add(1);
  pas procedure begin n := n * 10; wg.Done end;   { a closure as a routine }
  wg.Wait;
  WriteLn(n);                             { 60 }
end.
```

prints

```
6 12
6
15
60
```

What a closure keeps is the variable, not its value at the time:
`Tally`'s `sum` is written through `add` and read through `total` after
`Tally` has returned, and `Adder`'s `N`, a value parameter, is kept the
same way, and so is a `const` one, a string, a record or an array that
arrives as an address, whose value the block takes (1.1.262: until then
a closure over a const string read it empty) (a `var` or `out` parameter cannot be: `X is a var parameter
of Make, which has a closure inside: a closure may outlive the variable
it points at; copy it to a local`). The variables live as long as a
value that keeps them does: their block is on the heap, and the
collector takes it back when the last closure over it is gone (§19).
One call, one block: the two closures one call of `Tally` makes share
`sum`, and two calls of `Adder` keep two `N`s. An anonymous routine
written where no routine encloses it, as `Each`'s argument is, keeps
nothing of its own: it names the globals as every routine does. A
routine value made of an anonymous routine goes wherever `@Name` goes:
`Compose` keeps two in its closure and calls through them, `Each` takes
one as a parameter, and `Tally` gives two back through `out`
parameters.

## 6. Records, pointers, arrays and slices

`examples/records.paslang`:

```pascal
{ Records, pointers, fixed arrays and slices. }
program records;

type
  TPoint = record
    X, Y: Integer;
  end;
  PNode = ^TNode;                    { a pointer type may name a type later in the same section }
  TNode = record
    Value: Integer;
    Next: PNode;
  end;

var
  p: TPoint;
  head, n: PNode;
  fixed: array[1..3] of Integer;     { fixed bounds, no header }
  xs: array of Integer;              { a slice: pointer, length, capacity }
  i, sum: Integer;

begin
  p.X := 3;
  p.Y := 4;
  with p do                          { fields without the prefix }
    WriteLn(X * X + Y * Y);          { 25 }
  head := nil;
  for i := 1 to 3 do                 { build a list on the heap }
  begin
    New(n);                          { New allocates the pointed-to record }
    n^.Value := i * 10;
    n^.Next := head;
    head := n;
  end;
  sum := 0;
  n := head;
  while n <> nil do
  begin
    sum := sum + n^.Value;
    n := n^.Next;
  end;
  WriteLn(sum);                      { 60 }
  fixed[1] := 1;
  fixed[2] := 2;
  fixed[3] := 3;
  WriteLn(fixed[1] + fixed[2] + fixed[3], ' ', Length(fixed));   { 6 3 }
  SetLength(xs, 2);                  { slices are 0-based and grow with SetLength }
  xs[0] := 5;
  xs[1] := 6;
  SetLength(xs, 3);                  { the old elements stay }
  xs[2] := 7;
  sum := 0;
  for i := 0 to High(xs) do
    sum := sum + xs[i];
  WriteLn(sum, ' ', Length(xs), ' ', High(xs));   { 18 3 2 }
end.
```

prints

```
25
60
6 3
18 3 2
```

Record fields lie in source order, each at its natural alignment (a
`Word` on 2, an `Int32` on 4, an `Integer` on 8; a field that holds a
pointer always on 8, where the collector's maps look for it), and the
record's size rounds up to its most aligned field: `B: Byte; W: Word;
I: Int32` puts `W` at 2 and `I` at 4 and is 8 bytes. A trailing
`case Kind: Integer of` overlays variants. `New(p)` allocates the
pointed-to type and `GetMem(p, n)` allocates `n` bytes (`GetMem(p, n, 0)`
for bytes that hold no pointer). As a function, `GetMem(n)` and
`GetMem(n, 0)` give the new block as a `^Integer`, to be seen through
any view: `q := PByte(GetMem(64, 0))`. `FreeMem(p)` does nothing, the
collector gives back what nothing reaches. `safe` code refuses `GetMem`
and `FreeMem`: use typed `New`, whose size and pointer map come from the
pointed-to type. `Move(a, b, n)` copies `n` bytes
between two variables; to copy through pointers write `Move(p^, q^, n)`.
`FillChar(x, n, v)` writes the byte (or `Char`) `v` `n` times from `x`
on, by `rep stosb` on amd64 and 32 bytes a store on arm64 (1.1.122,
P272), zeros by DC ZVA when `-cpu` names an Arm core (1.1.123, P273).
A constant `n` up to 128 is stores in line, and so is `Move` of a
constant count up to 128, which reads every byte before it writes one,
so an overlap still copies right (1.1.155, P304); with AVX (`-cpu v3`,
or a processor that has it) up to 256, in 32-byte words and a
`vzeroupper` after a copy, and on arm64 two 16-byte words side by side
are one `ldp` or `stp` of Q registers (1.1.224). A record, a static
array or a set of 32 bytes assigned, `a := b`, is that `Move` of its
size, the strings it holds marked shared after it, and `x :=
Default(T)` is that `FillChar` of zeros, in line up to 256 bytes into a
variable, into any place with AVX (1.1.219, P370; 1.1.224): `b := a` of 40 bytes is six moves
(four and a `vzeroupper` with AVX), where it
tested the source's address for a zero value and called `rt_memcpy`. A
block read or written through `nil` stops with `nil pointer
dereference` and its line, as a word does (it gave zeros). `CompareByte(a, b, n)` is the difference of the first bytes of `a`
and `b` that differ, 0 when their `n` bytes are equal, and `IndexByte(x,
n, v)` the place from 0 of the byte `v` among the first `n` of `x`, -1
when it is not there: Free Pascal's System words, on the processor's
vectors (AVX2, SSE2, NEON; `docs/KERNELS.md`), at most 64 KiB a call to
the kernel, so a routine comparing or searching a long run can be
stopped between two (1.1.120, P270). A count not above 0 reads nothing,
where Free Pascal reads without an end (1.1.22, P147).
`Low`, `High` and `Length` work on static arrays, slices and
strings (of a variable, a field or an element, the length's word is
read alone, and `(i < 0) or (i > High(a))`, its kin with `>=
Length(a)` and their negations, for a slice `a` and an `Integer` `i`,
are one compare without sign and one branch, 1.1.226; an element of
such a slice is worked out from its pointer and length alone, its
capacity not read, 1.1.279): a string's `Low` is 1, its first index, and its `High` its
length (1.0.136; `Low` gave 0). `Length` also counts the entries of a
map, a tree or a heap and is 1 for a `Char`, and `Low(h)` of a heap is
its least element (§11). `High(x)` and `Low(x)` of an ordinal value are its
type's bounds, as `High(Byte)` is 255. Anything else is a compile error
(1.0.136; `Length(5)` gave an address, `Length` of a real 1, and `High`
of a map nonsense). A slice grows
with `SetLength` and keeps its old elements; the new ones are zero, even
when the block had room, and growing one slice never shows through
another that shares its block.

The variant part is written as in FPC and closes the record: `case
Kind: TKind of kInt: (I: Integer); kStr: (S: string); kPair: (A, B:
Int32);`. The tag, when it has a name, is a field like the others, and
every variant's fields start right after it, one variant over another:
with `A := 1` and `B := 2`, `I` reads both at once, 8589934593. The
record is as long as its longest variant needs, and nothing checks the
tag: `A` after `I := 5` is 5.

A record may also declare methods, constructors and properties. They
add no hidden field and do not change its layout. An instance method
receives the record as `Self`, by reference; its fields and other
members are visible without a prefix:

```pascal
type
  TVector = record
    X, Y: Integer;
    constructor Create(AX, AY: Integer);
    function GetLengthSquared: Integer;
    procedure Scale(K: Integer);
    class function Zero: TVector; static;
    property LengthSquared: Integer read GetLengthSquared;
  end;

constructor TVector.Create(AX, AY: Integer);
begin
  X := AX;
  Y := AY;
end;

function TVector.GetLengthSquared: Integer;
begin
  Result := X * X + Y * Y;
end;

procedure TVector.Scale(K: Integer);
begin
  X := X * K;
  Y := Y * K;
end;

class function TVector.Zero: TVector;
begin
  Result := TVector.Create(0, 0);
end;
```

`v := TVector.Create(3, 4)` constructs a new, initially zero record;
`v.LengthSquared` is 25. `v.Create(6, 8)` instead runs the constructor
on `v` itself, keeping any field it does not assign. Calling another
constructor from a constructor also uses that same `Self`, including
its string fields (§20). A method on a function result works on that
value; on a variable it changes the variable. A `class` method in a
record must be `static`, has no `Self`, and can be called as
`TVector.Zero` or `v.Zero`. A property reads or writes a field, or goes
through its declared accessor methods, with indexes as in a class.

Members are public until a visibility section says otherwise.
`private` is visible within the declaring unit; `strict private` only
inside the record's own methods. Fields precede the methods and
properties. A record has no inheritance, protected section, virtual
method or instance destructor. A record helper can add more methods
without hiding the record's own members. `with v do` finds the
record's fields, methods and properties before names around it.
`testdata/recmeth.paslang` and `testdata/units/recuse.paslang` exercise
these operations, including records exported by a compiled unit.

Inside `with`, the compiler looks for a member on each operand from
last to first. If none matches, ordinary name lookup continues. For
example, in `with Row do begin Reset; A := ReadValue end`, `Reset` can
be an outer procedure and `ReadValue` an outer function. Parentheses
are optional when the call needs no explicit arguments. Overloads and
default arguments work as they do outside the statement. A field named
`ReadValue` on `Row` takes precedence over that function. See
`testdata/withcalls.paslang`.

`with E do` evaluates `E` exactly once, even for an empty body. For a
variable, indexed element or dereference it saves that place's address;
for a function result it saves a record of its own. Thus `with a[Next]
do begin X := 7; Y := 8 end` calls `Next` once and changes one element,
and `with Make(5) do WriteLn(X, Y)` calls `Make` once. Changing a pointer
inside `with p^ do` does not change the saved record. `with A, B do`
is `with A do with B do`: the operands are evaluated left to right,
and the last record's members take precedence. A value parameter is
still the routine's own copy when changed through a `with`; a `const`
record may be read but not assigned through it. The hidden addresses
are tracked across collection and stack growth
(`testdata/withonce.paslang`). A closure created inside keeps the
binding it saw, not a later `with`'s address. A captured local record
lives in its routine's heap box; a captured function result has a
distinct heap cell at each entry. Both remain valid after the routine
returns (`testdata/withcapture.paslang`).

A map or tree entry is a logical place, not a permanent table-slot
address. `with m[NextKey] do` saves the container and key once (and
any indexes into a record's static arrays, in order); its members
resolve that same entry even after insertions grow the table or split
a leaf. Reassigning `m` does not change the saved container. A missing
entry reads as a zero record without inserting it; writing a member
inserts it. A closure keeps the saved container, key and indexes
(`testdata/withmap.paslang`).

`with o do`, `o` an object, reaches what `o.Name` reaches: its fields,
properties and methods, its class's and its ancestors', its class
variables and class methods, `ClassName` and `Free`. A method with
parameters named without `(` is its method value, and `@Get` is a
function's. The reference is worked out once, into a hidden variable:
changing `o` inside does not change the object reached, and `with
TBox.Create do try ... finally Free end` frees the object it made. The
object's names hide a local's, a global's and, in a method, `Self`'s; a
member the code there may not use (strict private, or private to
another unit) is refused, not passed over. `with` takes a record or an
object, and on another type it is refused where the reference starts
(`testdata/withobj.paslang`).

Every concrete method declared here needs an implementation in the
program or the unit's implementation section, even if never called.
The compiler reports a missing body at its declaration, before linking.
Abstract class methods do not need bodies.

Records may also declare `class var` and `class property`. A class
variable is shared storage, not an instance field, and does not add to
`SizeOf` or alter the value's layout. A class property reads or writes
such a variable or a static accessor method, with the record's normal
visibility rules. Both are usable as `T.Name`, `v.Name` and plainly
inside its methods. `class constructor` and `class destructor` take
no parameters and have no `Self`: one of each per record, run once in
declaration order at startup and in reverse order at teardown. In a
unit the constructors precede `initialization` and the destructors
follow `finalization`. These lifetimes do not construct or destroy
individual record values (`testdata/recstatic.paslang` and
`testdata/units/recsuse.paslang`).

Records, classes and helpers can contain ordinary `const` and `type`
sections. The names belong to the enclosing type: `TInfo.Mark`,
`TInfo.TNested` or `nestedu.TInfo.TNested`, not global `Mark` or
`TNested`. Typed constants retain their own global storage; an alias
retains the denoted type's identity. Fields resume after `var` or a
visibility section. Constants, nested types, fields, methods,
properties and class variables share one namespace: duplicate names
are errors in either declaration order. The usual visibility rules
apply to constants and types too, including across compiled units.

A method sees its own type's names, inherited names for a class, then
its enclosing types. Its local declarations take precedence. A nested
record's method is implemented as `TInfo.TNested.Compute`; its header
and body see that lexical scope. The compiler's lexical scope chain
is separate from class inheritance. A helper adds its visible names
to its target without leaking them into the global scope. Constants
can also be read through a value, class reference or `with` binding;
a type-owned constant does not evaluate a value qualifier, which may
be nil. `TInfo.TMode.M1` is an explicit enumeration member, and
`Str`/`Val` use its leaf name `M1`.

Nested declarations may include forward classes and generic records.
The parameter of a generic takes precedence over an enclosing alias
of the same spelling. Qualified specialization is supported, for
example `specialize nestedgu.TContainer.TSlot<string>`. These lexical
scope rules and qualified forms are part of paslang's modern contract,
not limited by what an older Free Pascal accepts. Tests are
`nestednames`, `nestedmore`, `nestedgeneric`, their rejection cases,
and the `nestedu`/`nestedwrap`/`nestedgu` unit clients.

[`examples/scopedtypes.paslang`](../examples/scopedtypes.paslang)
combines nested declarations, record construction, shared class storage
and one generic identity through two aliases. It prints `packet 42 4 1`
and `ready Ready`. The shared counter is deliberately used only by main;
concurrent callers would need an atomic counter or a mutex.

`Append(s, a, b)` is `s` with `a` and `b` after its elements, a slice of
`s`'s type, as Go's `append` (1.0.132); `Append(s, u)` with `u` of `s`'s
type adds `u`'s elements, `s`'s own too. `Cap(s)` is its capacity: a
`SetLength` to a new length takes exactly that many, a grow with room to
spare as many as the block it takes holds, as Go's, and a shrink leaves
the capacity at the new length (1.1.141). `SetLength(s, 0)` leaves `s`
`nil` and lets its block go, as Pascal's `SetLength` and Go's `s = nil`
do (1.1.249: the slice kept its data pointer, so the whole block lived
until the variable died); `[]` and an `Append` of nothing to an empty
slice are `nil` too, and an `Append` of nothing gives the slice as it
was, as Go's `append(s)`. A
list in brackets where a slice goes is a new slice of it: `u := [10,
20, 30]`, `Total([1, 2, 3])`, `g := Append(g, [1, 2])`; `[]` is empty.
So `Append(s, [a, b])` adds `a` and `b` (1.0.136; the list went in as
one set bitmask, and the example below printed `1 2 3 9 1049600`), and
to a slice of slices `[a, b]` is one new element, a slice of its own.

```pascal
s := Append(s, 1, 2, 3);      { 3: 1 2 3 }
t := s;
t := Append(t, 4);            { t: 1 2 3 4 }
s := Append(s, 9);            { s: 1 2 3 9, t keeps its 4 }
s := Append(s, [10, 20]);     { a literal, then all its elements }
```

`Append` grows as `SetLength` does: in place only from the end its block
reached, its frontier, with twice the length as capacity, so a loop of
`s := Append(s, x)` costs a copy now and then, not each time; any other
slice of the block keeps what it saw (`t` above), where Go's `append`
would have written over its `t[3]`. The elements are evaluated first, in
order, and stored as `:=` stores them (a string is shared, a record
copied); `Append`'s result is a value like any other, for an argument
or an element too. `Append(s, x);` alone is refused, as Go refuses
`append(s, x)` alone: it would leave `s` as it was (1.3.6, P655); so are
`Cap`, `Copy`, `Length` and `Default` used as statements.

`examples/slices.paslang` shows what a slice shares and what it does
not:

```pascal
{ Slices: a function that gives one back, Append in a loop, for in,
  two headers on one block, a slice of a slice, a value parameter and
  a var one, and a copy with a block of its own. }
program slices;

function Range(A, B: Integer): array of Integer;
var
  i: Integer;
begin
  Result := nil;                          { Length 0, High -1 }
  for i := A to B do
    Result := Append(Result, i);
end;

procedure Twice(A: array of Integer);     { a copy of the header }
begin
  A[0] := A[0] * 2;                       { the elements are the caller's }
  A := Append(A, 99);                     { the caller's header does not see it }
end;

procedure Grow(var A: array of Integer; X: Integer);   { var: the header too }
begin
  A := Append(A, X);
end;

var
  s, t, u: array of Integer;
  x, n: Integer;

begin
  s := Range(1, 5);
  WriteLn(Length(s), ' ', High(s), ' ', s[High(s)]);   { 5 4 5 }
  t := s;                                 { one block, two headers }
  t[0] := 10;
  u := s[1..3];
  u := u[1..2];                           { a slice of a slice: s[2..3] }
  u[0] := 30;
  WriteLn(s[0], ' ', s[2], ' ', Length(u), ' ', u[1]);  { 10 30 2 4 }
  Twice(s);
  WriteLn(s[0], ' ', Length(s));          { 20 5 }
  Grow(s, 9);
  WriteLn(Length(s), ' ', s[High(s)]);    { 6 9 }
  n := 0;
  for x in s do
    n := n + x;
  WriteLn(n);                             { 20 + 2 + 30 + 4 + 5 + 9 = 70 }
  t := nil;
  WriteLn(Length(t), ' ', High(t), ' ', t = nil);      { 0 -1 1 }
  t := Append(t, s);                      { a copy: a block of its own }
  t[0] := 0;
  WriteLn(s[0], ' ', Length(t), ' ', High(t));         { 20 6 5 }
end.
```

prints

```
5 4 5
10 30 2 4
20 5
6 9
70
0 -1 True
20 6 5
```

`t := s` copies the header, not the block: `t[0] := 10` shows in `s`.
So does a write through a value parameter (`Twice`), while the `Append`
inside it moves only the callee's own header; a routine that must grow
the caller's slice takes it as `var` (`Grow`). Growth in place keeps
the shared elements shared: after `t := s`, `SetLength(t, 8)` when
`s`'s block had room, then `t[1] := 20`, `s[1]` is 20 too; the length
is `t`'s own, the elements up to `s`'s length are still one. A copy
with a block of its own is `t := nil; t := Append(t, s)`: `Append` to a
nil slice allocates, and so does `Copy(xs, i, n)` (and `Copy(xs, i)`,
to the end), whose elements are a new slice's, as Free Pascal's
(1.1.11): 0-based, a start below 0 shortening the count, a count cut
to what is left. `Insert(x, xs, i)` (an element, a slice or a list in
brackets, before `xs[i]`) and `Delete(xs, i, n)` make a new slice for
`xs`, so one that shared its elements keeps them; `s[i..j]` shares
(below); it can be taken again
of what it gave, so `u := s[1..3]; u := u[1..2]` is `s[2..3]`. A nil
slice is a slice: `Length` 0, `High` -1, `= nil` true, `for x in` over
it does nothing, and `Append` or `SetLength` gives it a block; a
function that builds one starts with `Result := nil` or `Result := []`.

### Local scratch arrays

A local fixed array normally starts at zero on each call. If the routine
writes its own data before reading it, place `{$noinit}` after the type
and before the semicolon to skip that first clear.

```pascal
procedure BuildRow;
var
  a: array[0..8191] of Single {$noinit};
  i: Integer;
begin
  for i := 0 to High(a) do
    a[i] := Single(i);
  WriteLn(a[8191]);
end;
```

The directive applies to exactly one variable in a routine's `var`
section. Other declarations retain their usual initialization. The array
still occupies its full stack slot and the same stack checks apply,
including in debug builds. You can pass its address to a routine that
borrows it for the call. A nested procedure can fill it through the
enclosing frame. The compiler rejects a variable that needs a closure
box or whose address may escape the routine.

The array must have fixed bounds and contain only plain data. The check
descends into records and arrays. Pointers, class references, managed
values such as strings and slices, and layouts the compiler cannot
verify are rejected. You cannot combine the directive with an initializer,
an `absolute` alias or a second name, or use it in `safe` code.

**Write each value before its first read on every path.** This includes
reads through aliases, calls, error handlers and `finally` blocks. A
short read initializes only the bytes returned. Before copying raw bytes,
initialize every byte to be copied, including padding. Reading unwritten
storage can disclose data from a previous call. The compiler does not
check this obligation. Use the default initialization when in doubt.

### Pointers and views

A pointer is an address; what it points at has the type of the view it
is seen through where it is used. `Pointer` is untyped: its target has a
type only through a view, and `p^` alone goes only to `Move`,
`FillChar` and the bit words (§3). These pointer types are predefined, each `^` of its type:
`PByte`, `PWord`, `PDWord`, `PInt8`, `PInt16`, `PInt32`, `PUInt8`,
`PUInt16`, `PUInt32`, `PShortInt`, `PSmallInt`, `PLongWord`,
`PInteger`, `PInt64`, `PSingle`, `PDouble`, `PQuad`, `PBoolean`,
`PPointer` and `PChar`; a program that declares one of these names
itself uses its own.

- `PT(q)` sees any pointer (or an address held in an `Integer`) as a
  pointer to `T`; `^T(q)` does the same in line for any type:
  `^TRec(p)^.W`.
- `T(q^)` is the `T` at that address, a variable (`Word(p^) := 7` writes
  two bytes), and `TRec(q)` of a `Pointer` is `TRec(q^)`. Through a
  typed pointer the conversion converts, as in FPC: with `pb: PByte`,
  `Integer(pb^)` is the byte widened, `PInteger(pb)^` the 8 bytes there.
- Arithmetic counts elements of the view: `PDWord(p) + 1` is 4 bytes
  on, `p + 1` of a `Pointer` 1 byte, `p[i]` the element `i` on. As a
  result only (`q := PDWord(p) + 1`) or for good (`Inc(PDWord(p))`,
  `Inc(PWord(p), 3)`, `p := PByte(p) + 1`). `q - r` of two pointers of
  one type is the elements between them (two types need one view);
  `=`, `<>`, `<` and `>` compare addresses. `@p[i]` is that element's
  address, one instruction from the registers that hold `p` and `i`
  in a loop, a `lea` on amd64 and an `add` of the shifted register on
  arm64, and a load or a store through it, `PInt64(@p[i])^`, takes
  them itself (1.1.242, P385); the value stored goes from the register
  it was worked out in, with no push while the place is named
  (1.1.243, P386).

`examples/pointers.paslang`:

```pascal
{ A pointer is an address, seen as any type where it is used: views,
  arithmetic in elements of the view, View over raw memory, slices that
  share elements, and the object an address is in. }
program pointers;

type
  TPair = record
    B: Byte;
    W: Word;
    I: Int32;
  end;

var
  x: Integer;
  p, q: Pointer;
  pb: PByte;
  d, part: array of Integer;
  v: array of Byte;
  i, n: Integer;

begin
  x := $0807060504030201;
  p := @x;                                    { an untyped address }
  WriteLn(PByte(p)^, ' ', PWord(p)^, ' ', PDWord(p)^);
  WriteLn((PByte(p) + 1)^, ' ', (PWord(p) + 1)^, ' ', PWord(p)[3]);
  WriteLn(TPair(p^).W, ' ', ^TPair(p)^.I);    { a record seen at that address }
  pb := PByte(p);
  WriteLn(Integer(pb^), ' ', PInteger(pb)^ = x);   { the byte converted; 8 bytes seen }
  q := p;
  Inc(PDWord(q));                             { for good: 4 bytes on }
  WriteLn(PByte(q) - PByte(p), ' ', PDWord(q) - PDWord(p));
  v := View(PByte(p), 8);                     { the 8 bytes of x, index checked }
  n := 0;
  for i := 0 to High(v) do
    n := n + v[i];
  WriteLn(Length(v), ' ', n);
  SetLength(d, 6);
  for i := 0 to 5 do
    d[i] := i * 10;
  part := d[2..4];                            { elements 2 to 4, shared }
  part[0] := 99;
  WriteLn(Length(part), ' ', d[2], ' ', part[2]);
  WriteLn(MemSize(@d[0]) >= 48, ' ', MemBase(@d[3]) = MemBase(@d[0]));
end.
```

prints

```
1 513 67305985
2 1027 2055
1027 134678021
1 True
4 1
8 36
3 99 40
True True
```

`View(p, n)` is the `n` elements `p` points at as a slice (`array of T`,
bytes for a `Pointer`), Go's `unsafe.Slice`; its index is checked like
any slice's, and a length below 0 stops the program. `d[i..j]` is
elements `i` to `j` of a slice or a static array as a slice that shares
them, checked where it is made (`index 9 out of range [0..4]`); it has
capacity 0, so `SetLength` gives it a block of its own. `s[i..j]` of a
string is a copy, `Copy(s, i, j - i + 1)`. `MemBase(p)`, `MemSize(p)`
and `MemEnd(p)` are the object an address is in (a heap block, the
routine's stack, the globals; 0 when none), to check by hand.

`PasStrView(p, n)` is the `n` bytes at `p` as a string, with no copy,
Go's `unsafe.String`: a view, for text that lies in a block the program
has filled and never writes again (a file read whole, a parsed
document). The byte before `p` must be in the same block and have bit 0
set, the mark of characters another string shares: no store writes it,
any number of routines read the view at once, a write through the view
copies the characters first, and the view keeps its whole block alive.
`n = 0` gives `''`; a length below 0, a nil `p` with a length, a range
past the end of the address space, and a byte before `p` without the mark
stop the program
(`paslang: string view over bytes not marked shared`). A range whose
last byte is the address space's last address passes the range check; the
bytes and their preceding shared mark must still lie in the promised
block. Nothing checks
that the bytes are not changed later through a pointer; that is the
program's promise, as in Go.

```pascal
b := PByte(GetMem(6, 0));
b[0] := 1;                                   { the shared mark }
b[1] := Byte('h'); b[2] := Byte('e'); b[3] := Byte('l'); b[4] := Byte('l'); b[5] := Byte('o');
s := PasStrView(b + 1, 5);                   { 'hello', no copy }
t := s;                                      { shared, the mark already set }
s[1] := 'j';                                 { s is 'jello', t 'hello', b unchanged }
```

A pointer one past the end of a heap block is allowed (a walk may end
there), but it points where the next block starts, so it does not keep
its own block alive: while such a pointer is in use, keep a pointer to
the block itself, as a walk that also holds its start does.

### Checking pointers

By default a pointer step or access is the instruction and nothing more.
Two checks are there when wanted.

Where the code itself names the object and the offset is a constant
(`@x`, a field or a constant element of one, a constant step on from
it), an access outside the object is an error when compiling, with or
without `-checkptr`:

```
paslangc: pointer outside its object: x has 8 bytes and this reaches bytes 8 to 8 at 6:27 in reach.paslang
```

That covers `(PByte(@x) + 8)^` of an 8-byte `x`, `PInteger(@b)^` of a
`Byte`, `^TRec(@x)^` of a smaller `x`, and `FillChar(r, 100, 0)` or
`Move(x, a, 16)` past `r` or `x`. A step alone never is
(`PByte(@x) + 8` is a fine end pointer), and a var parameter is never the
whole object: it may be one element of a bigger array.

`paslangc -checkptr` checks every step and access while the program
runs: `p + n`, `Inc`, `Dec`, `p^`, `p[i]` and every view must stay in
the object the pointer came from (a heap block, the routine's stack, the
globals), or the program stops with `pointer outside its object at line
N`. A step may reach one past the end, as in C, so a walk can end there
and come back; an access there is outside, and `p[i]` and `(p + n)^`
are held to `p`'s own object even when another block follows it. One
case is left to chance: a pointer stepped to the very end of a block and
then read with `p^` is checked against the block that follows, when one
does. The option is chosen per unit (its `.pi` says `CHECKPTR`). The
last object found is kept in the routine's record, so a loop that only
walks a pointer takes about 11 times its time, a list walk about 5 and
code without pointers the same (`make bench` measures it on `b8ptr`);
without the option no check is emitted at all. `safe` code (§21) has no
raw pointer work to check.

## 7. Classes and interfaces

`examples/classes.paslang`:

```pascal
{ Classes: fields, constructors, methods, virtual and override, inherited,
  a property, is and as, and an interface. }
program classes;

type
  IShape = interface
    function Area: Integer;
  end;

  TShape = class(IShape)
    FName: string;
    constructor Create(const AName: string);
    function Area: Integer; virtual;
    function Describe: string;
    property Name: string read FName write FName;
  end;

  TSquare = class(TShape)
    FSide: Integer;
    constructor Create(ASide: Integer);
    function Area: Integer; override;
  end;

constructor TShape.Create(const AName: string);
begin
  FName := AName;
end;

function TShape.Area: Integer;
begin
  Result := 0;
end;

function TShape.Describe: string;
begin
  Result := FName;
end;

constructor TSquare.Create(ASide: Integer);
begin
  inherited Create('square');        { the parent constructor first }
  FSide := ASide;
end;

function TSquare.Area: Integer;
begin
  Result := FSide * FSide;
end;

var
  s: TShape;
  q, back: TSquare;
  a: IShape;

begin
  q := TSquare.Create(5);
  s := q;                            { a descendant fits the parent type }
  WriteLn(s.Describe, ' ', s.Area);  { the override runs: square 25 }
  s.Name := 'box';                   { the property writes the field }
  WriteLn(s.Name);
  if s is TSquare then               { is asks the class at run time }
  begin
    back := s as TSquare;            { as casts, checked }
    WriteLn(back.FSide);             { 5 }
  end;
  a := q;                            { through the interface }
  WriteLn(a.Area);                   { 25 }
end.
```

prints

```
square 25
box
5
25
```

A type made from its shape, `array of T`, a static array, a map, a
channel, a pointer, a set or a routine type, is one type in every unit:
`array of Integer` written in two units, or a unit's alias of it, is the
same type, whatever aliases the units use (1.3.4, P619: an override in
another unit with such a parameter took no slot when the base class's
unit used a unit of aliases). A message calls it by its shape unless an
alias of the compilation's own names it.

An implicit class value conversion accepts `nil`, the same class (including
an alias), or a descendant where an ancestor is required. This applies to
assignments, fields, collection elements, value and `const` arguments,
and function results. Unrelated classes, implicit narrowing from an
ancestor to a descendant, and implicit object/scalar conversions are
compile errors. `var` and `out` retain their exact variable type contract.
A forward class is checked after its complete declaration supplies its
ancestry, retaining the original conversion's source position.

`x as TChild` performs a checked class cast. Explicit byte views and
casts follow their existing rules (§6); an object can still be passed
or assigned to untyped `Pointer`. Declared implicit operators and
implemented interfaces retain their conversion rules. Valid upcasts
add no runtime check. Recompile earlier application and library sources
to apply these static checks; existing compiled bodies are not checked
again when imported. `testdata/classvalues/` covers these contexts on
both targets, with GC stress and one scheduler CPU.

A class value is one pointer to an instance whose first word points to
the method table. `class`, `class(Parent)` and `class(Parent, IFace)`
declare one; a class with no parent may list interfaces directly.
`TName.Create(...)` allocates and runs the constructor chosen by the
argument count and types, most derived first, so a descendant may give
`Create` another signature than its parent. A class without a
constructor still has `Create`. `virtual` and `override` dispatch through
the table; `virtual; abstract;` leaves the body to a descendant, and
creating a class that still has an abstract method is an error. So is
`inherited` of a method that is abstract in the parent, which has no
body to call (1.2.380, `testdata/classbad/inhabstract`).
`inherited Name(args)` calls the parent's version. A `property` reads
and writes a field or a method and may be indexed. The two accessors
are independent: `property Pair: TPair read FPair write SetPair;` reads
the whole field and calls `SetPair` only for an assignment. A record,
static array or 32-byte set keeps every byte when copied, passed by
value or passed as `const`; a following field or array index reads that
value. `box.Values[2]` may index an array-valued plain property. A
bracket-parameter property such as `Items[I: Integer]` instead uses
accessor methods. `testdata/propfield.paslang` covers the mixed field
reader and method writer, including one-word records on both targets.
`is` tests and `as` casts. A method value, `procedure of object` or
`function ... of
object`, carries the code and `Self` (§5). A call through an interface
takes its arguments as every other call does: a string, a record, a
slice, a real, and more than five of them (1.0.135; it passed one word
an argument, so a string lost its length, and at most five). An
interface's method takes `const`, `var` and `out` parameters as a
class's does (1.0.136; `const` was a syntax error there, and a `var`
argument went as its value).

An object goes wherever its interface goes: into a variable, as an
argument (`Show(sq)` for `procedure Show(S: IShape)`), as a function's
result or `Exit(obj)`, into an element or a field. The interface value
is the object and its class's table for that interface. A call through
it runs the object's own method, and a virtual one is looked up in the
object's table, so a descendant's override runs as it does through the
class. A class goes only into an interface that it or an ancestor
lists; an interface goes where its parent interface goes, but an object
whose class lists `IMore` does not go into an `IBase` variable, as in
Free Pascal (`TA does not implement IBase at 24:17`) (1.1.15, P140; only
an assignment bound an object, an argument went as the object alone
and a call through it died, and the class's method ran, not the
override).

`TFoo = class(TParent);` declares a class with nothing of its own, the
parent's members and nothing else, as Object Pascal does; a family of
exception classes is written so (`EConvertError = class(Exception);`).
`TFoo = class;` and `IFoo = interface;` declare a class or an
interface forward, so that types can name each other: a later type
declaration in the same declarations (a program's, a routine's, or a
unit's interface part) declares it whole, and it is the same type.
Until then it can be named, as a field's, a parameter's or a result's
type, in `class of TFoo` and in `^TFoo`, but it is no parent and no
interface a class implements; declarations that end with one still
forward, a class declared forward and completed as an interface or as
a record, and a class that names itself as its parent are errors
(`forward type TFoo not resolved at 3:3`). The whole declaration may
come after a `var` or a routine, as Free Pascal allows (1.1.14, P139;
the short form was `class member`, and nothing could be declared
forward).

```pascal
type
  TNode = class;                  { forward: TList names it }
  TList = class
    First: TNode;
  end;
  TNode = class                   { the same type, whole }
    Next: TNode;
    Owner: TList;
  end;
  TMark = class(TNode);           { nothing of its own }
```

`is` never stops: of `nil` it is False for every class. `as` stops the
program when the object is not of the class named (`a` holding a `TC`,
`a as TB`), with `paslang: as failed` on standard error and exit
status 1, and no line is named; `nil as T` is `nil` and goes on. So a
cast that may fail asks `is` first, and a bare `as` says the object is
expected to be of that class.

Inside a method, `Self` is the object the method was called on: a field
is `FSide` or `Self.FSide`, and `Result := Self` gives the object back.
It is a hidden local of every method, so a local of that name is a
`duplicate identifier Self`.

`public`, `published`, `protected`, `private`, `strict protected` and
`strict private` begin sections of a class, and the compiler holds to
them (1.0.137; they restricted nothing before). A member before any
section is public. A `private` member is reached anywhere in the unit
(or program) that declares the class; a `strict private` one only
inside the methods of that class. A `protected` member is reached in
the declaring unit and inside the methods of the class's descendants,
in any unit; a `strict protected` one only inside those methods. The
rules hold for fields, methods, constructors, properties and method
values, through `Self` written or left out, through another instance of
the class, in nested routines and closures of a method, and in `with`.
A member out of reach is an error that names it: `FBalance is private
to TAccount at 12:9`. As before, a property declared after `private` or
`protected` has no run-time type information, and every other property
is published (below). A unit's `.pi` carries each member's section, and
a descendant declared in another unit keeps its parent's virtual
methods, interfaces and properties (1.0.137; they were lost, and a
descendant in another unit reused the parent's virtual slots).

A destructor is a method like the others: `destructor Destroy` runs
when it is called, `obj.Destroy`, and never on its own. `obj.Free`
calls `Destroy` when `obj` is not `nil` (1.0.137; it did nothing): the
class's own or an ancestor's, through the table when it is virtual;
`obj` is worked out once, so `List[Next].Free` reads the index once. A
class with no `Destroy` makes `Free` do nothing, and a class that
declares its own method named `Free` calls that. `pas obj.Free` runs the
destructor as a routine. `inherited Destroy`, `inherited Create` or a
bare `inherited` with no ancestor that has the method does nothing
(1.0.137; it was an error). An object's memory goes back when nothing
points to it any more (§19), destructor or not; there is no reference
counting.

### TObject, the root of every class

`Exception`, the root of every error class of the library, is the
core's, beside `TObject` (1.3.7, P660): its `Message`, `HelpContext`,
`Create(msg)` and `CreateHelp`, with SysUtils adding `CreateFmt` and
`CreateFmtHelp` by a helper; SysUtils' families, `ESqliteError`,
`EJsonError`, `ECurrencyError` and every unit's errors descend from it, so
`on E: Exception` takes any of them (`testdata/excroot`,
`scripts/check_error_roots.py`).

A class declared with no parent descends from `TObject`, which the
core unit `pasobject` declares (§16): every object has what it has.

| Member | What it does |
|---|---|
| `constructor Create` | makes the object; a class without a constructor of its own still has it |
| `destructor Destroy; virtual` | does nothing; a class overrides it, and `Free` calls it |
| `procedure AfterConstruction; virtual` | called on a new object when its constructor has run, when the class overrides it |
| `procedure BeforeDestruction; virtual` | called before `Destroy` when `Free` or an outermost `x.Destroy` ends the object; an `inherited Destroy` does not call it |
| `function Equals(Obj: TObject): Boolean; virtual` | `Obj` is the same object |
| `function GetHashCode: Int64; virtual` | the object's address |
| `function ToString: string; virtual` | the class's name |
| `ClassName` | the name of the object's class, as declared |
| `ClassNameIs(name)` | the name compared with ASCII letters in either case |
| `InstanceSize` | the bytes an object of the class takes |

The class words (`ClassName`, `ClassNameIs`, `InstanceSize`) read the
object's method table, which carries the class's name, as a string
literal lies (so `ClassName` gives it back without a copy), and the
size of an instance; inside a method they are `Self`'s. `TObject`'s own
`Create` and `AfterConstruction` do nothing, so no call is written for
them: a constructor costs what its own body costs. A method declared
again with the signature of an inherited virtual one overrides it, with
`override` written or not, so `destructor Destroy;` in any class is the
one `Free` runs. The memory of an object goes back to the collector
when nothing points to it, whatever the destructor does. An object of
any class can be raised (§9).

### Class methods, class references and class variables

A class can be worked with before any object exists (1.1.4):

`examples/registry.paslang`:

```pascal
{ Class methods and class references: a registry of shape classes
  that makes an object of whichever class a name picks, through a
  virtual constructor, and counts them in a class variable. }
program registry;

type
  TShape = class
  private
    class var FMade: Int64;           { one for the class and its descendants }
  public
    Size: Int64;
    constructor Create(ASize: Int64); virtual;
    class function Kind: string; virtual;   { Self is the class }
    class function Describe: string;
    class property Made: Int64 read FMade;
    function Area: Int64; virtual;
  end;

  TSquare = class(TShape)
    class function Kind: string; override;
    function Area: Int64; override;
  end;

  TTriangle = class(TShape)
    class function Kind: string; override;
    function Area: Int64; override;
  end;

  TShapeClass = class of TShape;      { holds TShape or a descendant }

constructor TShape.Create(ASize: Int64);
begin
  Size := ASize;
  FMade := FMade + 1;
end;

class function TShape.Kind: string;
begin
  Result := 'shape';
end;

class function TShape.Describe: string;
begin
  Result := ClassName + ' draws a ' + Kind;   { the class it was called for }
end;

function TShape.Area: Int64;
begin
  Result := 0;
end;

class function TSquare.Kind: string;
begin
  Result := 'square';
end;

function TSquare.Area: Int64;
begin
  Result := Size * Size;
end;

class function TTriangle.Kind: string;
begin
  Result := 'triangle';
end;

function TTriangle.Area: Int64;
begin
  Result := Size * Size div 2;
end;

var
  classes: array[0..2] of TShapeClass;

function Find(const Name: string): TShapeClass;
var
  i: Int64;
begin
  Result := nil;
  for i := 0 to 2 do
    if classes[i].Kind = Name then
      Result := classes[i];
end;

var
  c: TShapeClass;
  s: TShape;

begin
  classes[0] := TShape;               { a class is a value }
  classes[1] := TSquare;
  classes[2] := TTriangle;
  WriteLn(TSquare.Describe);
  c := Find('triangle');
  s := c.Create(6);                   { an object of the class c holds }
  WriteLn(s.ClassName, ' ', s.Area);
  s := Find('square').Create(5);
  WriteLn(s.ClassName, ' ', s.Area, ' ', Ord(s.InheritsFrom(TShape)));
  WriteLn(TShape.Made, ' made');
end.
```

prints

```
TSquare draws a square
TTriangle 18
TSquare 25 1
2 made
```

- `class function` and `class procedure` declare a class method; its
  body says `class` too (`class function TShape.Kind`). Inside it `Self`
  is the class, not an object: the class it was called for, so
  `ClassName` and a virtual class method answer for a descendant when a
  descendant's name, a descendant's object or a reference holding a
  descendant calls it. It reaches the class's class variables, class
  properties and other class methods, and makes objects with a
  constructor, of `Self`'s class; a field or an object's method is a
  compile error there. A class method can be `virtual`, overridden and
  `abstract`, and it takes a slot in the method table as an object's
  method does. `static` after one makes a routine in the class's name
  space with no `Self` at all.
- `class of T` is a class reference: one word, the address of a class's
  method table, that holds `T` or a class that descends from it (a
  compile error otherwise). A class's name where a value goes is the
  class; `TClass` is `class of TObject` and holds any class. Through a
  reference: its class methods, `ClassName`, `ClassNameIs`,
  `InstanceSize`, `ClassParent` and `InheritsFrom(C)`, and a
  constructor, which makes an object of the class it holds, of that
  class's size: a `virtual` constructor, overridden, runs the held
  class's own. `x.ClassType` is the class of object `x`; `=` and `<>`
  compare two references.
- `class var` starts class variables, and `x: T; static;` declares one:
  one variable for the class and all its descendants, a global the
  program or unit holds (the debugger shows it as `TShape.FMade`).
- `class property` reads and writes a class variable, or goes through a
  `static` class method.
- `class constructor` and `class destructor` (no parameters, one of
  each per class) run before the unit's `initialization` part, or the
  program's first statement, and after its `finalization`, or its last
  statement, last first.

A class method call costs what a method call costs: `Self` is the table
the class or the object already has, and a virtual one reads one slot.

### Helpers

A helper adds methods to a type that is already declared, a builtin one
too, without a descendant and without touching the type (1.1.9):
`type helper for T` for a simple type (a string, an integer, a real, a
Char, a Boolean, an enumeration, a set), `record helper for R` for a
record and `class helper for C` for a class.

`examples/helpers.paslang`:

```pascal
{ Helpers: methods added to string, to Integer and to a record without
  touching them. Self is the value, and a method may change it. }
program helpers;

type
  TTextHelper = type helper for string
    function Reversed: string;
    function Count(C: Char): Int64;
    procedure Surround(const L, R: string);
    function GetWide: Boolean;
    property Wide: Boolean read GetWide;
  end;

  TNumHelper = type helper for Int64
    function Digits: Int64;
    class function Biggest(A, B: Int64): Int64; static;
  end;

  TSpan = record
    First, Last: Int64;
  end;

  TSpanHelper = record helper for TSpan
    function Len: Int64;
    procedure Widen(By: Int64 = 1);
  end;

function TTextHelper.Reversed: string;
var
  i: Int64;
begin
  Result := '';
  for i := Length(Self) downto 1 do
    Result := Result + Self[i];
end;

function TTextHelper.Count(C: Char): Int64;
var
  i: Int64;
begin
  Result := 0;
  for i := 1 to Length(Self) do
    if Self[i] = C then
      Result := Result + 1;
end;

procedure TTextHelper.Surround(const L, R: string);
begin
  Self := L + Self + R;               { changes the caller's string }
end;

function TTextHelper.GetWide: Boolean;
begin
  Result := Length(Self) > 8;
end;

function TNumHelper.Digits: Int64;
var
  n: Int64;
begin
  Result := 1;
  n := Self;
  while n >= 10 do
  begin
    n := n div 10;
    Result := Result + 1;
  end;
end;

class function TNumHelper.Biggest(A, B: Int64): Int64;
begin
  if A > B then
    Result := A
  else
    Result := B;
end;

function TSpanHelper.Len: Int64;
begin
  Result := Last - First + 1;         { the record's fields, as Self's }
end;

procedure TSpanHelper.Widen(By: Int64);
begin
  First := First - By;
  Last := Last + By;
end;

var
  s: string;
  n: Int64;
  sp: TSpan;

begin
  s := 'paslang';
  WriteLn(s.Reversed, ' ', s.Count('a'), ' ', Ord(s.Wide));
  s.Surround('<', '>');
  WriteLn(s, ' ', Ord(s.Wide), ' ', 'level'.Reversed);
  n := 40961;
  WriteLn(n.Digits, ' ', Int64.Biggest(n, 7), ' ', n.Biggest(3, 9));
  sp.First := 10;
  sp.Last := 14;
  sp.Widen;
  sp.Widen(3);
  WriteLn(sp.First, '..', sp.Last, ' ', sp.Len);
end.
```

prints

```
gnalsap 2 0
<paslang> 1 level
5 40961 9
6..18 13
```

- A helper's methods are called on a value of the type, `s.Reversed`, a
  literal or a constant too (`'level'.Reversed`), and read one another
  and a record's fields without `Self.`. Inside one, `Self` is the
  value, by reference: a method that assigns `Self` or a field changes
  the caller's variable. On a value that is no variable (a literal, a
  result, a `const` parameter) it works on a copy.
- A `class function ... static;` is called through a value or through
  the type's name, `Int64.Biggest`, `string.Join`. A helper's class
  method is always static, and a helper has no fields and no virtual
  method.
- A type or record helper may declare a constructor. `T.Create(...)`
  returns a new zero-initialized value of the helped type;
  `v.Create(...)` runs it on `v`. Inside it, `Self` is that value by
  reference, just as in a record's constructor.
- A class helper may declare a constructor too (1.1.231), a
  constructor of the class: `TFoo.Make(5)` runs it on a new `TFoo` and
  then its `AfterConstruction`, `TBar.Make(5)` on a new `TBar`, a class
  reference's `c.Make(5)` on a new object of the class it holds, and
  `f.Make(5)` on `f`, as a method, with no new object. A static method
  of a class helper is called through the class's name too,
  `TFoo.Helped`; the helper's member of the name hides the class's, as
  on an object (`testdata/helpctor`, `testdata/units/helpctoruse`). A
  helper has no class constructor and no destructor.
- `property P: T read GetP write SetP;` reads and writes through the
  helper's methods, with an index in brackets as a class's does.
- `type helper(TBase) for string` descends from another helper for the
  same type and has its methods too. The helper in scope for a type is
  the last one declared or brought by `uses`, as in Free Pascal: a
  second helper for `Int64` hides the first unless it descends from it.
  `private` and `strict private` hold as in a class.
- A class's member is looked up from the value's class to its parents,
  at each class the helper for that class first and then the class's
  own members, as Free Pascal's compiler does (1.1.232): a helper for
  `TFoo` hides `TFoo`'s method of its name, but not a `TBar`'s own
  method, its override or its field of that name, and a helper for
  `TBar` leaves `TFoo`'s helper in reach for the names it does not
  have. A `TBar` held in a `TFoo` variable reaches `TFoo`'s helper; the
  class's name and a `with` look the same way (`testdata/helplevel`).
- A helper's method is a routine whose first parameter is `Self`; a call
  costs what a routine's call costs.

### Published properties

A published property that reads or writes a field can be reached by its
name while the program runs. The name is compared without regard to
case, and an object finds its parents' properties too. `o` is an object
and `name` a string:

| Word | What it does |
|---|---|
| `PropKind(o, name)` | the kind of the property, an `Integer`: 0 when `o` has no published property of that name, 1 an integer or another ordinal, 2 a `string`, 3 a method value |
| `GetPropInt(o, name)` | a kind-1 property's value as an `Integer`, read at its field's width and sign; 0 when there is none |
| `SetPropInt(o, name, v)` | writes `v` into a kind-1 property's field at its width (a `Word` keeps the low 16 bits); nothing for another kind |
| `GetPropStr(o, name)` | a kind-2 property's string; `''` when there is none |
| `SetPropStr(o, name, s)` | writes a kind-2 property |
| `SetPropMeth(o, name, m)` | stores the method value `m` in a kind-3 property |
| `CallProp(o, name)` | calls the method value a kind-3 property holds, with no arguments, and gives what it returns as an `Integer` |

```
type
  TBox = class
    FW: Word;
    FName: string;
    FOn: procedure of object;
    procedure Ping;
    property Width: Word read FW write FW;
    property Name: string read FName write FName;
    property OnPing: procedure of object read FOn write FOn;
  end;
...
SetPropInt(b, 'width', 70000);
WriteLn(GetPropInt(b, 'Width'));         { 4464: the Word's 16 bits }
SetPropStr(b, 'Name', 'crate');
SetPropMeth(b, 'OnPing', b.Ping);
CallProp(b, 'OnPing');                   { runs b.Ping }
WriteLn(PropKind(b, 'Name'), PropKind(b, 'Nope'));   { 20 }
```

The table is the class's: one entry per published property with a
field behind it (its name, kind, width and the field's offset), found
through the word before the method table. A property read or written
through methods has no entry.

`examples/properties.paslang` reads settings into an object by name:

```pascal
{ Published properties by name while the program runs: settings
  applied to an object, a method property called, a descendant's
  property found through a parent variable, and what has no entry. }
program properties;

type
  TDevice = class
    FName: string;
    FBaud: Word;
    FHits: Integer;
    FOnPoll: function: Integer of object;
    FSecret: Integer;
    function Poll: Integer;
    property Name: string read FName write FName;
    property Baud: Word read FBaud write FBaud;
    property Sample: Integer read Poll;         { through a method: no entry }
    property OnPoll: function: Integer of object read FOnPoll write FOnPoll;
  private
    property Secret: Integer read FSecret write FSecret;   { no entry either }
  end;

  TLamp = class(TDevice)
    FWatts: Integer;
    property Watts: Integer read FWatts write FWatts;
  end;

function TDevice.Poll: Integer;
begin
  FHits := FHits + 1;
  Result := FHits * 100;
end;

var
  lamp: TLamp;
  dev: TDevice;
  keys: array of string;
  vals: array of Integer;
  i: Integer;

begin
  lamp := TLamp.Create;
  dev := lamp;                            { the object's class is asked, not the variable's }
  keys := ['baud', 'watts', 'secret', 'sample', 'volts'];
  vals := [70000, 60, 7, 9, 12];
  for i := 0 to High(keys) do
    case PropKind(dev, keys[i]) of        { 1 integer, 2 string, 3 method, 0 none }
      1: SetPropInt(dev, keys[i], vals[i]);
      0: WriteLn('no property ', keys[i]);
    end;
  SetPropStr(dev, 'NAME', 'desk');        { the case of the name does not matter }
  WriteLn(GetPropStr(dev, 'name'), ' ', GetPropInt(dev, 'baud'), ' ', lamp.Watts);   { desk 4464 60 }
  SetPropMeth(dev, 'onpoll', @lamp.Poll);
  WriteLn(CallProp(dev, 'OnPoll'), ' ', CallProp(dev, 'OnPoll'), ' ', dev.FHits);   { 100 200 2 }
  WriteLn(PropKind(dev, 'sample'), PropKind(dev, 'secret'), PropKind(dev, 'watts'), PropKind(dev, 'onpoll'));   { 0013 }
end.
```

prints

```
no property secret
no property sample
no property volts
desk 4464 60
100 200 2
0013
```

The words ask the object's class, not the variable's: `dev` is a
`TDevice` that holds a `TLamp`, and `watts` is found. `PropKind` first:
a set word does nothing for a name that has no entry or holds another
kind (`SetPropStr` of a kind-1 property changes nothing), `GetPropInt`
and `GetPropStr` of such a name give 0 and `''`, `CallProp` gives 0,
and `GetPropInt` of a string property is not its string. The value
goes through the field's own width and sign: an `Int8` written -5
reads -5, a `Boolean` written 1 reads 1, and `Baud` above kept the low
16 bits of 70000. A property without a field behind it, `Sample` read
through `Poll`, and one declared after `private` or `protected`,
`Secret`, have no entry: for the words they are not there.

## 8. Generics

`examples/generics.paslang`:

```pascal
{ A generic record and two specializations of it. }
program generics;

type
  generic TPair<T> = record
    First, Second: T;
  end;
  TIntPair = specialize TPair<Integer>;
  TStrPair = specialize TPair<string>;

var
  ip: TIntPair;
  sp: TStrPair;

begin
  ip.First := 1;
  ip.Second := 2;
  sp.First := 'a';
  sp.Second := 'b';
  WriteLn(ip.First + ip.Second);     { 3 }
  WriteLn(sp.First + sp.Second);     { ab }
end.
```

prints

```
3
ab
```

`generic Name<T> = ...` declares a template and `specialize Name<Type>`
makes a concrete type from it. Its identity is the template declaration
and argument type, not a generated name. Repeating an instantiation,
using an alias for its argument, or importing it through another unit
still gives the same type. Different declarations remain different
even when their names and layouts match. Synthetic instance spellings
are not source declarations and cannot hide a user's names. Compiled
interfaces preserve every exported type alias, not just the first
spelling of a type (`genericlocal`, `units/genericuse`, `aliasuse`).

A generic is a record with one type parameter (1.0.146): `generic
TStack<T> = class` is refused, `generic record`, and `<K, V>` is a
syntax error at the comma. `T` goes wherever a type goes in the fields,
`Items: array of T` too, and the argument of `specialize` is any type:
`specialize TPair<array of Integer>`, or another specialization,
`specialize TPair<TIntPair>`, whose `First.First` is then a field of a
field.

## 9. Errors: raise, try, finally

`examples/errors.paslang`:

```pascal
{ Errors: raise, try except, try finally. A finally part runs on every
  way out of its block, including exit and an exception on its way up. }
program errors;

procedure Risky(Fail: Boolean);
begin
  try
    WriteLn('start');
    if Fail then
      raise;                      { unwinds to the nearest except }
    WriteLn('no failure');
  finally
    WriteLn('cleanup');           { runs either way }
  end;
  WriteLn('after');
end;

procedure Early;
begin
  try
    Exit;                         { leaves the routine }
  finally
    WriteLn('finally on exit');   { still runs }
  end;
end;

begin
  try
    Risky(True);
  except
    WriteLn('caught');
  end;
  Risky(False);
  Early;
end.
```

prints

```
start
cleanup
caught
start
no failure
cleanup
after
finally on exit
```

`raise` unwinds the current routine to the nearest `except` part, running
every `finally` on the way. A `finally` also runs when its block is left
with `exit`, `break` or `continue`. An exception with no handler ends the
routine that raised it; in the main routine that ends the program.
`raise` alone, as here, raises no object; `raise X` raises an object of
a class, which the handler reads (below).

`examples/cleanup.paslang` releases what each frame holds as a raise
goes up through three frames:

```pascal
{ finally across frames: each frame releases what it holds, innermost
  first, as a raise goes up to its handler; raise; in an except part
  hands the object on to the next handler up; a store the raise cut
  short is not made. }
program cleanup;

type
  ELoad = class                     { what a failed load raises }
    Reason: string;
    constructor Create(const AReason: string);
  end;

var
  open: Integer;                    { resources held right now }
  n: Integer;

constructor ELoad.Create(const AReason: string);
begin
  Reason := AReason;
end;

procedure Track(const What: string; Delta: Integer);
begin
  open := open + Delta;
  WriteLn(What, ', ', open, ' open');
end;

function Parse(const S: string): Integer;
begin
  Track('open parser', 1);
  try
    if S = '' then
      raise ELoad.Create('empty input');   { up through both finally parts }
    Result := Length(S);
  finally
    Track('close parser', -1);      { first }
  end;
end;

function Load(const S: string): Integer;
begin
  Track('open file', 1);
  try
    Result := Parse(S) * 10;        { when Parse raises: no * 10, no store }
  finally
    Track('close file', -1);        { second }
  end;
end;

begin
  try
    n := Load('abc');
    WriteLn('loaded ', n);          { 30 }
    n := Load('');                  { raises two frames down: n is not stored }
  except
    on E: ELoad do
      WriteLn('failed: ', E.Reason, ', n still ', n);   { third: the handler }
  end;
  try
    try
      Load('');
    except
      WriteLn('inner handler');
      raise;                        { the same object: to the next handler up }
    end;
  except
    WriteLn('outer handler');
  end;
end.
```

prints

```
open file, 1 open
open parser, 2 open
close parser, 1 open
close file, 0 open
loaded 30
open file, 1 open
open parser, 2 open
close parser, 1 open
close file, 0 open
failed: empty input, n still 30
open file, 1 open
open parser, 2 open
close parser, 1 open
close file, 0 open
inner handler
outer handler
```

The order is fixed: each `finally` runs as its frame is left, innermost
first, and the `except` part runs last, in the frame that has it; a
`raise` crosses any number of frames without a handler. What the
`raise` cut short stays undone: `Load('')` was to store `Parse(S) * 10`
in `Result` and the main routine `n := Load('')`, and neither store was
made, so `n` keeps its 30; a function that raises gives no value back.
A `raise` in an `except` part is a raise like any other: it leaves that
handler and goes on to the next `except` up, running the `finally`
parts between; `raise;` there hands on the object the handler took. A
`raise` that finds no handler in any frame of its
routine (a `pas` routine, or the main one) still runs the `finally`
parts of the frames it leaves, then ends the routine where it is
(`rt_raise` goes to `rt_goexit`), so a `wg.Done` in plain code after
the call is never reached, and one in a `finally` is. A `pas` routine so
ended says so on the error output and the program goes on (1.3.10,
P580): `paslang: uncaught raise in a routine, which ends alone: EOops,
raised at line 18`, the object's `ToString` and the raise's place, as
below, without the calls; before, it ended in silence and a dead worker
of a service left no trace. Concurrent uncaught raises keep each report
together on standard error, including its location and any traceback
(P685). The runtime owns that lock. A direct call to `PasUncaught` or
`PasUncaughtRoutine` just writes the description. In the main routine an uncaught `raise` ends the program: `paslang: uncaught raise
in the main routine` on the error output and exit status 1 (1.0.147;
before, the scheduler was left with nothing to run and said
`deadlock`). `testdata/fatal/mainraise` shows both. When the raise
carried an object, the line goes on with what the object's `ToString`
says, its class's name unless the class says more:
`paslang: uncaught raise in the main routine: EOops`
(`testdata/fatal/raiseobj`, 1.1.3). The line ends with where the raise
was (1.2.382, P578), as a failure of the runtime says its place:
`paslang: uncaught raise in the main routine: EOops, raised at line 29`,
and `raised at line 43 of unit RaiseU` when the raise is in a unit's
code. The place is the one the routine keeps for `ExceptAddr`: a
`raise;` in a handler, a handler of another class that lets the object
by and the `finally` parts on the way leave it the first raise's, and
`raise X at A` sets it to `A` (`testdata/units/raiseun`).

Then come the calls that led to the raise, a line each (1.2.383, P579):

```
paslang: uncaught raise in the main routine: EDeep, raised at line 33 of unit CallV
  called at line 29 of unit CallU
  called at line 49
```

The traceback lists calls still on the stack. A handler or a
`finally` block may already have unwound some frames. The runtime
skips its own frames and shows at most sixteen calls, then `  ...`.
An inlined routine has no separate frame. A procedure that forwards
global addresses can also return through the original caller's frame.

For example, if the only statement in a parameterless procedure
`Submit` is `Consume(@Buffer)` and `Buffer` is global, the compiler
can jump straight to `Consume` after the stack check. If `Consume`
raises, the traceback shows the raise and the call to `Submit`.
The transfer inside `Submit` has no return address. This works across
units. The addresses must fit in argument registers. A local buffer,
a nested procedure or a pending `finally` keeps the ordinary call.
Use `-debug` to retain each call site. The compiler also disables
this optimization with `-checkptr`. Setting `-inline 0` alone still
allows tail calls.

The runtime collects the traceback only when reporting an uncaught
exception. See `testdata/units/callun`, `callbad` and
`testdata/statictail.paslang`.

A failure of the runtime (an index out of range, a division by zero and
the others of §19) is raised the same way when SysUtils is in the program
and a `try` is on the routine's way (1.2.378), as an object of
`ERangeError`, `EDivByZero` and their kin; unlike a `raise` of the
program's, one that no handler takes ends the program from any routine,
with the runtime's line (`testdata/fatal/faultpas`).

### Exception objects

`raise X` raises the object `X`, of any class (1.1.3). An `except`
part with `on` handlers runs the first one whose class the object is
or descends from:

`examples/excobjects.paslang`:

```pascal
{ Exception objects: raise carries an object of any class; an except
  part runs the first on handler whose class the object is or descends
  from, with a name for the object in that handler alone; raise; in a
  handler hands the same object on to the next handler out. }
program excobjects;

type
  EParse = class                        { any class can be raised }
    Line: Integer;
    Text: string;
    constructor Create(ALine: Integer; const AText: string);
  end;

  EEmpty = class(EParse)                { a kind of EParse }
  end;

var
  total: Integer;

constructor EParse.Create(ALine: Integer; const AText: string);
begin
  Line := ALine;
  Text := AText;
end;

function Digits(const S: string; Line: Integer): Integer;
var
  i: Integer;
begin
  if S = '' then
    raise EEmpty.Create(Line, 'empty line');
  Result := 0;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
      raise EParse.Create(Line, 'not a digit: ' + S[i]);
    Result := Result * 10 + Ord(S[i]) - Ord('0');
  end;
end;

procedure Add(const S: string; Line: Integer);
begin
  try
    total := total + Digits(S, Line);   { no store when Digits raises }
  except
    on E: EEmpty do                     { the first handler that fits runs }
      WriteLn('line ', E.Line, ' skipped: ', E.Text);
    on E: EParse do
    begin
      WriteLn('line ', E.Line, ' refused: ', E.Text);
      if E.Line > 4 then
        raise;                          { the same object, to the handler out }
    end;
  end;
end;

begin
  total := 0;
  try
    Add('12', 1);
    Add('', 2);
    Add('7x', 3);
    Add('30', 4);
    Add('9z', 5);
    Add('100', 6);                      { not reached }
  except
    on E: EParse do
      WriteLn('stopped at line ', E.Line, ' by ', E.ClassName);
  else
    WriteLn('not an EParse');           { any other object, or none }
  end;
  WriteLn('total ', total);
end.
```

prints

```
line 2 skipped: empty line
line 3 refused: not a digit: x
line 5 refused: not a digit: z
stopped at line 5 by EParse
total 42
```

- `on E: T do statement` takes an object of class `T` or of a class
  that descends from it; `E` is a variable of type `T` that holds the
  object, seen by that handler's statement alone (it hides a variable
  of the routine with that name). `on T do statement` takes it without
  a name. Handlers are separated by `;` and tried in order, so a
  descendant's handler goes before its parent's.
- `else` and statements after the last handler run when none takes the
  object, and when the raise carried none. With no `else`, the raise
  goes on to the next `except` out, running the `finally` parts
  between: the handlers of an `except` part choose what they take.
- An `except` part with no `on` takes every raise, object or not.
- `raise;` anywhere inside an `except` part raises the object that
  part took again (outside one, it raises no object). `raise E` raises
  the object itself again too: the object is not freed when a handler
  ends, and a handler may keep it; the collector takes it back when
  nothing points to it.
- `raise X at A` says where the object was raised, `A` a pointer; with
  no `at`, it is the address the raising call returns to.
- The object belongs to the routine that raised it: a routine started
  with `pas` raises and handles its own, whatever the others do. It is
  held in the routine's record while a handler runs; when an `except`
  part ends, by its end, `exit`, `break` or `continue`, the routine
  holds again the object it held before the `try`, so `raise;` in an
  outer handler hands on that handler's object, and a `finally` part
  that handled a raise of its own lets the first one go on.

What it costs: `raise` is two stores and a jump to the handler; a
handler's test is `is`, a walk up the object's parents to the class
named; nothing is copied and nothing is allocated but the object.

### Classes and exceptions together

`examples/bank.paslang` puts both to work: methods that raise an
exception object, a descendant that adds a rule before deferring to
the inherited method,
a class that catches and counts, and a routine whose uncaught raise
ends only itself, with its line on the error output. In the main routine an uncaught `raise` ends the
program instead, with `paslang: uncaught raise in the main routine` on
the error output and exit status 1 (1.0.147):

```pascal
{ Classes and exceptions: a small bank.

  What the program does, step by step:
  1. Declares EBank, the object a refused operation raises: its Reason
     says why, and the handler that takes it reads it.
  2. Declares TAccount, an owner and a balance, and TSavings, a
     TAccount that must keep a minimum balance. TSavings overrides
     Withdraw and calls the inherited one when the rule holds.
  3. Declares TAudit, which applies operations to any account through
     the parent type and counts them: every attempt in a try/finally,
     every failure in a try/except, whose handler keeps the reason.
  4. Creates one account of each class through their constructors,
     applies six operations (deposits, withdrawals, one bad amount, one
     that breaks the minimum, one with no funds) and prints, for each,
     whether it went through and, if not, why.
  5. Shows is and as: the audit asks whether an account is a TSavings
     to print its minimum.
  6. Starts a routine with pas that raises with no handler: the raise
     runs the routine's finally part and ends only that routine; the
     main routine goes on. The waitgroup shows the finally ran.
  7. Prints the audit totals and the final balances.

  Routines:
  - EBank.Create(AReason): the reason.
  - TAccount.Create(AOwner, Start): sets the owner and the opening
    balance.
  - TAccount.Deposit(Amount): adds Amount; an amount below 1 raises an
    EBank that says bad amount.
  - TAccount.Withdraw(Amount): virtual; takes Amount; more than the
    balance raises an EBank that says insufficient funds.
  - TAccount.Balance: a property that reads the private balance.
  - TSavings.Create(AOwner, Start, AMinimum): the parent constructor,
    then the minimum.
  - TSavings.Withdraw(Amount): override; raises an EBank that says
    below minimum when the balance would drop under the minimum,
    otherwise defers to the inherited Withdraw.
  - TAudit.Apply(Acc, Op, Amount): runs Deposit or Withdraw by Op, d
    or w, inside try/except; returns True when it went through, else
    keeps the EBank's reason in LastReason. The finally part counts
    the attempt whether it raised or not.
  - Risky: raises with no except part; its finally calls wg.Done.
  - The main routine: steps 4 to 7. }
program bank;

type
  EBank = class                      { what a refused operation raises }
    Reason: string;
    constructor Create(const AReason: string);
  end;

  TAccount = class
    FOwner: string;
    FBalance: Integer;
    constructor Create(const AOwner: string; Start: Integer);
    procedure Deposit(Amount: Integer);
    procedure Withdraw(Amount: Integer); virtual;
    property Balance: Integer read FBalance;
  end;

  TSavings = class(TAccount)
    FMinimum: Integer;
    constructor Create(const AOwner: string; Start, AMinimum: Integer);
    procedure Withdraw(Amount: Integer); override;
  end;

  TAudit = class
    Attempts: Integer;
    Failures: Integer;
    LastReason: string;              { why the last refused operation was }
    function Apply(Acc: TAccount; const Op: string; Amount: Integer): Boolean;
  end;

constructor EBank.Create(const AReason: string);
begin
  Reason := AReason;
end;

constructor TAccount.Create(const AOwner: string; Start: Integer);
begin
  FOwner := AOwner;
  FBalance := Start;
end;

procedure TAccount.Deposit(Amount: Integer);
begin
  if Amount < 1 then
    raise EBank.Create('bad amount'); { unwinds to the nearest except }
  FBalance := FBalance + Amount;
end;

procedure TAccount.Withdraw(Amount: Integer);
begin
  if Amount > FBalance then
    raise EBank.Create('insufficient funds');
  FBalance := FBalance - Amount;
end;

constructor TSavings.Create(const AOwner: string; Start, AMinimum: Integer);
begin
  inherited Create(AOwner, Start);   { the parent constructor first }
  FMinimum := AMinimum;
end;

procedure TSavings.Withdraw(Amount: Integer);
begin
  if FBalance - Amount < FMinimum then
    raise EBank.Create('below minimum');
  inherited Withdraw(Amount);        { the parent's checks and the update }
end;

function TAudit.Apply(Acc: TAccount; const Op: string; Amount: Integer): Boolean;
begin
  Result := False;
  try
    try
      if Op = 'd' then
        Acc.Deposit(Amount)
      else
        Acc.Withdraw(Amount);        { the override runs for a TSavings }
      Result := True;
    except
      on E: EBank do                 { the raise from inside the method lands here }
      begin
        Failures := Failures + 1;
        LastReason := E.Reason;
      end;
    end;
  finally
    Attempts := Attempts + 1;        { counted either way }
  end;
end;

var
  wg: waitgroup;

procedure Risky;
begin
  try
    raise EBank.Create('risky');     { no except part in this routine }
  finally
    wg.Done;                         { still runs on the way out }
  end;
  WriteLn('never printed');          { the routine ended at the raise }
end;

var
  plain: TAccount;
  saving: TSavings;
  audit: TAudit;
  acc: TAccount;
  ops: array[0..5] of string;
  amounts: array[0..5] of Integer;
  i: Integer;

begin
  plain := TAccount.Create('ana', 100);
  saving := TSavings.Create('bo', 500, 200);
  audit := TAudit.Create;            { a class with no constructor of its own }
  ops[0] := 'd'; amounts[0] := 50;   { ana: 150 }
  ops[1] := 'w'; amounts[1] := 120;  { ana: 30 }
  ops[2] := 'w'; amounts[2] := 40;   { ana: insufficient funds }
  ops[3] := 'd'; amounts[3] := 0;    { ana: bad amount }
  ops[4] := 'w'; amounts[4] := 250;  { bo: 250 }
  ops[5] := 'w'; amounts[5] := 100;  { bo: below minimum }
  for i := 0 to 5 do
  begin
    if i < 4 then
      acc := plain
    else
      acc := saving;                 { a TSavings fits the parent type }
    if audit.Apply(acc, ops[i], amounts[i]) then
      WriteLn(acc.FOwner, ' ', ops[i], ' ', amounts[i], ' ok, balance ', acc.Balance)
    else
      WriteLn(acc.FOwner, ' ', ops[i], ' ', amounts[i], ' refused: ', audit.LastReason);
  end;
  if saving is TSavings then         { is asks the class at run time }
    WriteLn('minimum of ', saving.FOwner, ' is ', (saving as TSavings).FMinimum);
  wg.Add(1);
  pas Risky;                         { its raise ends only that routine }
  wg.Wait;
  WriteLn('risky ended, main goes on');
  WriteLn(audit.Attempts, ' attempts, ', audit.Failures, ' failures');
  WriteLn(plain.Balance, ' ', saving.Balance);
end.
```

prints

```
ana d 50 ok, balance 150
ana w 120 ok, balance 30
ana w 40 refused: insufficient funds
ana d 0 refused: bad amount
bo w 250 ok, balance 250
bo w 100 refused: below minimum
minimum of bo is 200
risky ended, main goes on
6 attempts, 3 failures
30 250
```

## 10. Routines that run concurrently: pas, channels, select

`examples/concurrent.paslang`:

```pascal
{ Routines: pas starts one, channels carry values between them, select
  waits on several arms, Sleep parks. A routine is a G on the scheduler,
  not an OS thread; waiting parks it and the thread stays free. }
program concurrent;

var
  c, done: chan of Integer;
  total, x, k: Integer;

procedure Producer(N: Integer);
var
  i: Integer;
begin
  for i := 1 to N do
    Send(c, i);                     { parks until the value is taken }
  Send(done, 0);
end;

begin
  c := MakeChan();
  done := MakeChan();
  pas Producer(5);                  { runs concurrently with the main routine }
  total := 0;
  k := 0;
  while k < 5 do
  begin
    x := Recv(c);                   { parks until a value arrives }
    total := total + x;
    k := k + 1;
  end;
  x := Recv(done);
  WriteLn(total);                   { 15 }
  select                            { the ready arm runs, else the else }
    Recv(c, x): WriteLn('value');
  else
    WriteLn('empty');
  end;
  Sleep(1);                         { milliseconds; parks, the thread stays free }
  WriteLn('done');
end.
```

prints

```
15
empty
done
```

`pas` starts a routine: a G, scheduled by the runtime over OS threads,
at most one running Pascal code for each CPU the program may use (§19). What follows `pas` is a call as a
statement writes it (1.0.135): `pas Name(a, b, c)` with any number of
arguments of any type, `pas f` or `pas f(a)` of a routine value or a
closure, `pas obj.M(a)` of a method (a class's or an interface's),
`pas m(a)` of a method value, or `pas procedure begin ... end`. As in
Go, the routine value or the object and every argument are worked out
when `pas` runs, so what the starting routine changes afterwards, or the
next pass of its loop, does not reach the new one; the body of `pas
procedure begin ... end` is a closure and shares the variables it names
(§5). A routine with a `var` parameter is refused, since the new
routine would point into a frame that goes on changing. Up to two
arguments of one word each (an integer, a pointer, an object) go
straight into the new routine's registers; anything else goes through a
closure the compiler makes, one heap cell an argument (a string or a
record went as its first word alone before 1.0.135). A channel, `chan of T` for
any `T` (a string, a record and an array travel as a copy the receiver
owns), is created with `MakeChan()`; `Send(c, v)` parks until a receiver takes the
value and `Recv(c)` parks until one arrives, so the channel is also the
synchronisation. `MakeChan(n)` (with `n` from 0 to 67108864, 2^26;
a constant outside is a compile error and a value outside stops the
program with `channel capacity N out of range at line 9`, 1.0.136, or
is an `ERangeError` where a `try` stands, §19) makes a
buffered channel, as Go's
`make(chan T, n)`: it keeps up to `n` values, a send parks only when the
buffer is full and a receive takes the oldest value first. `Close(c)`
ends a channel: a receive on a closed channel gives what its buffer
still holds, then the zero value at once. `Send`, `Recv` and `Close` require
a channel operand. In a `select`, a `Send(c, v):` arm converts its value
as ordinary `Send` does. A `Recv(c, x):` arm assigns the received value
as in `x := Recv(c)`. The destination can be a variable, field, indexed
element or pointer's target. The arms evaluate their channel, send value or
receive destination once in source order before the select waits. For example,
the index in `Recv(c, rows[Next()].Count)` runs even when a different arm
wins. Only the chosen receive stores a value. A map or tree destination
retains its container, key and subscripts across the wait and locates its
slot when it stores the value. The first ready arm runs. If none is ready,
the `else` arm runs when present, otherwise the pasroutine parks. `Sleep(ms)` parks
the routine for that many milliseconds. `Yield` (also `Gosched`) lets
other routines run. `Goid` (also `GId`) is 1 for the main routine. Each
routine started with `pas` or `pas background` gets its own number, even
when several routines start children at the same time. `NumGoroutine`
(also `GCount`) counts the live routines. When the main routine reaches
its `end.`, the program waits for every other routine to end and then exits with status 0, so
no routine is cut in the middle of what it does (Go and Rust cut every
other one when main returns). A routine started with `pas background
F(a)` is left out of that wait (1.3.17, P639): a loop that serves, ticks
or listens for ever does not keep the program alive, as a daemon thread
of Java or a background thread of .NET does not, and the program ends
when its main routine and every other routine have ended, with the
background ones where they are. A routine a background one starts is a
background one too, as a daemon thread's threads are in Java, so a
server run in the background takes its accept loops and connections
with it. `background` is no reserved word: it is that word only when a
routine's name follows it, and `pas background(5)` starts a routine
called `background`. `Halt(n)` ends the program at once, background or
not. `testdata/bgroutine` and `examples/twoservers` show both.
When every routine is asleep and nothing can wake any of them, the
program stops instead of waiting for ever (1.0.139, as Go does):

```
paslang: all routines are asleep: deadlock
```

on standard error, exit status 1. That is a `Recv` or a `Send` nobody
will serve (one on a nil channel included), a `wg.Wait` whose count never reaches zero, a mutex locked
twice, a `select` without `else` whose arms can never be ready, two
routines each waiting for the other, or, after the main routine has
ended, the routines left waiting on each other. A routine counts as
able to wake while a `Sleep` timer is pending, while it waits on a
socket, standard input or any descriptor (`WaitFd`, `WaitIo`, `WaitMs`,
pasnet), while it is in a system call, while another routine runs or
is in a queue to run, or while one is parked at a `Breakpoint` and
another still runs; a program whose routines are all at `Breakpoint`s
is dead, since only a routine can call `ContinueBreak`. `Halt(n)` ends
the program at once, whatever the other routines are doing (§4).

Standard output and standard error each have a lock of their own: a
`WriteLn` from one routine never interleaves inside a `WriteLn` from
another to the same stream, and one stuck on a full standard output
does not hold a `WriteLn(ErrOutput, ...)`. A `Write` or `WriteLn` whose
text fits in 4096 bytes goes out in one write, so lines to both streams
on one pipe (`2>&1`) stay whole too; a longer one goes out in order, in
pieces.

The standard streams keep the flags the program was given. Their open
file descriptions are shared with the shell and the programs before and
after it, so the runtime never makes them nonblocking: a `ReadLn` or a
`WriteLn` on a blocking one waits in its system call, and on one that
came nonblocking it parks until the descriptor is ready; either way the
other routines and the collector go on, on one CPU too. The message of
a runtime error waits for room on a full standard error, as it would on
a blocking one.

When an operation on a channel parks, in one line each: a `Send` on a
channel made with `MakeChan()` parks until a receiver takes the value,
and on a channel made with `MakeChan(n)` only while its `n` places are
full; a `Recv` parks while there is nothing to take, that is no value
in the buffer, no sender parked on the channel and the channel open. A
send meets a receiver already parked on the channel directly, without
passing through the buffer, and a receive takes the oldest value of
the buffer before it serves a parked sender, so a buffered channel
never reorders what went through it. `Close(c)` wakes every receiver
parked on `c`, each with the zero value, and every sender parked on it,
whose send fails; what the buffer held stays to be read. A `Send` on a
closed channel, plain or as an arm of a `select`, found closed or
closed while it waited, is a failure of the sender (`paslang: send on
closed channel at line 9`), and so is a second `Close` (`paslang: close
of closed channel at line 9`): each stops the program, or is an
`EInvalidOpException` where a `try` stands (§19), as Go panics on both.
Before 1.2.389 a `Close` with a sender waiting stopped the program at
the close. A channel that was never made is `nil`, and it is Go's nil
channel (1.3.12, P586): it is never ready. A `Send` or a `Recv` on it
parks for ever, so with nothing else that can run the program ends with
the deadlock message; an arm of a `select` on it is left out, as if it
were not written, so a `select` of nil arms alone runs its `else` or,
with none, parks for ever; and only its `Close` fails, `paslang: close
of nil channel at line 9`, an `EInvalidOpException` where a `try`
stands, as Go's `closechan` panics. Before 1.3.12 all four were
`paslang: nil channel at line 9`, an `EAccessViolation`. The zero value
is the only sign of a closed
channel a receiver gets, so a stream that ends by a `Close` must not
carry the zero value as data: `pipeline` below sends job numbers from 1.

### Waiting for results and failures

A `future of T` names the outcome of one function call. Declare the
handle with the function's exact result type. A `pas` assignment starts
the call and returns the handle. `Await` parks the calling routine until
the function finishes. It returns the value or raises the exception
from the function. For example, this program prints 42 twice.

```pascal
program answers;
function Twice(N: Integer): Integer;
begin
  Result := N * 2;
end;
var h: future of Integer;
begin
  h := pas Twice(21);
  WriteLn(Await(h));
  WriteLn(Await(h));
end.
```

As with an ordinary `pas`, the caller evaluates the arguments once
before launching the routine. Use value parameters. A copied handle
refers to the same call. Multiple readers can wait concurrently.
Each successful wait returns the stored value with normal Pascal
copy semantics. A record is copied and a pointer still refers to
the same object. The result remains reachable through the handle.
Replacing or dropping a handle leaves the launched work running.
An unassigned handle is `nil` and waiting on it raises `Exception`.
A routine or method already named `Await` keeps its meaning.

Use `TaskGroup` to start several procedures and check their completion
together. For example, this program prints `read failed` even though
the worker raises before returning.

```pascal
program reads;
var jobs: TaskGroup;
procedure ReadChunk;
begin
  raise Exception.Create('read failed');
end;
begin
  jobs.Run(@ReadChunk);
  jobs.Run(procedure begin Sleep(1); end);
  try
    jobs.Wait;
  except
    on e: Exception do WriteLn(e.Message);
  end;
end.
```

One owner submits the root tasks with `Run` before anyone calls `Wait`.
A task in that group can call `Run` on the same group before it returns,
even while the owner waits. For example, a disk reader can start row
tasks and the last row task can start the next stage. Each parent
remains counted through cleanup, including on a raise. The group counts
each child before launching it, so `Wait` joins all descendants. Never
wait on your own group or submit from outside the group once waiting
begins. Keep the group in place until the join completes.

Each argument must be a parameterless procedure. A closure can capture
inputs. A nil procedure raises immediately. An empty group returns
immediately.
The first worker to record a failure wins. The others keep running
and `Wait` joins them all before raising that failure. Repeated waits
report the same outcome. Use a fresh zero-initialized group for the
next batch. Leave the group's internal state to its methods.

A future, a group and a parallel loop preserve the winning exception
object, including its dynamic type and message. Treat it as shared
and read-only. The collector keeps it alive with the outcome. A bare
raise without an object is propagated as a bare raise. A parallel
loop can stop claiming new work after a failure. A group runs every
submitted task. An ordinary `waitgroup` (§13) still requires a matching
`Done` for each count, typically in a `finally` block.

### Parallel loops

Use `parallel for` when independent iterations share a result array.
Each iteration gets its own read-only index. A second name gives the
worker number. The caller runs slot zero and waits for every worker
before continuing. For example, each slot can own a scratch buffer or
a partial sum.

```pascal
program squares;
var
  partial: array[0..3] of Integer;
  total, j: Integer;
begin
  parallel for i, slot := 1 to 100 workers 4 chunk 8 spin 300 do
    Inc(partial[slot], i*i);
  for j := 0 to 3 do Inc(total, partial[j]);
  WriteLn(total);   { 338350 }
end.
```

The simple form is `parallel for i := lowIndex to highIndex do Work(i)`.
The names after `for` are local to the body, even when a variable of
the same name surrounds the loop. Each is an `Integer`. The two bounds
are inclusive. Use `downto` for decreasing indices. A reversed range
runs no iterations. The caller evaluates both bounds and the optional
arguments once. A loop can cover at most `High(Integer)` items.

The following clauses are optional and appear in this order.

* `workers N` limits the team to N members including the caller. The
  default (also zero) is the scheduler's processor count. The team
  never exceeds that count or the number of items. Worker numbers run
  from zero through the actual team size minus one. A slot belongs to
  one worker for the whole call, even if it parks and resumes on a
  different thread. Separate and nested loops have independent slots.
  Give each team its own scratch space.
* `chunk K` lets an available worker claim the next K items. The last
  group can be shorter. Omit the clause or use zero for contiguous
  partitions with at most one item of difference. Lower worker numbers
  get the extra items. Dynamic scheduling can change which slot handles
  an index between runs.
* `spin U` budgets up to U microseconds of active waiting for the next
  call after a worker finishes. The default is 300. Set zero for
  immediate parking. For a sequence of short loops, choose a budget
  that covers the work between them and measure the idle CPU cost.
  Other queued work can shorten the wait. Spinning is disabled for a
  single processor and for a team larger than the startup CPU count.
  A sleeping worker parks on a condition. A reused team can serve a
  different loop body. A competing or nested call can run with its
  own temporary group without waiting for the cached team.

A worker number identifies a slot in the loop. It does not reserve a
processor or an operating system thread. For example, a separate routine
blocked in a disk read through `Syscall` initially keeps its processor.
With competing work, the runtime monitor can give that processor to
another thread after seeing the same call on two scans (§19). The monitor
runs independently of `spin`. A 1500 µs budget gives no guarantee about
handoff time. If the read is inside the loop, the blocked body keeps its
slot until it resumes. With `chunk`, other workers can claim unstarted
chunks in the meantime.

In a server, each request can run its own `parallel for ... workers 2`
inside a pasroutine. Give each request its own output and scratch
buffers. Two teams can both have a worker numbered zero. The caller
runs slot zero and at most one helper joins it. The limit applies to
one loop. Bound active requests separately if needed. Start with
`spin 0` under contention and measure latency. A competing team uses
ordinary short-lived pasroutines without spinning.

A Pascal loop using vector words alone remains eligible for signal
preemption under the conditions in §19. The runtime saves the vector
registers. The 64 KiB limit in §19 bounds work in specific uninterrupted
assembly kernels. It imposes no size limit on a Pascal loop or its
input array. An inline `asm` block runs to completion.

Negative options and an interval too large to represent in nanoseconds
raise an exception. With one worker the caller runs the complete range.
A successful loop runs every index exactly once. Execution order between
workers is unspecified. Writes to the same location still need
synchronization. Do not rely on two iterations being runnable together.

The body is a closure (§5). It can be a single statement or a
`begin … end` block. `Exit` returns from the current invocation of that
body. A `break` or `continue` needs an ordinary loop inside it. A closure
created in the body can keep its own index and slot. The usual restrictions
on capturing a `var` parameter apply.

If a body raises, workers stop taking new work once they see the failure.
The caller waits for the other bodies, including their `finally` blocks,
and raises the first exception recorded, preserving the object. A bare
raise stays bare. Concurrent failures can arrive in either order. The
loop does not roll back completed writes or interrupt an iteration
blocked in user code.

### Fan-in with select

`examples/fanin.paslang` joins two producers into one select loop over
channels made with `MakeChan()`, which have no buffer, then
shows the non-blocking form, a send arm, and a closed channel:

```pascal
{ Channels and select: two producers, one select loop, a late consumer.

  What the program does, step by step:
  1. Creates four channels with MakeChan. odds and evens carry numbers,
     done carries one signal per finished producer, back carries the
     answer of the consumer. These channels have no buffer: Send parks the
     sender until a receiver takes the value.
  2. Starts Producer(1) and Producer(2) with pas. The first sends the
     odd numbers 1, 3, 5, 7, 9 on odds; the second sends 2, 4, 6, 8, 10
     on evens. Each one sends 1 on done after its last number.
  3. The main routine loops on a select with three receive arms until
     both producers have signalled done. The select parks until one of
     the channels has a value and runs that arm; the sums are the same
     whatever the order in which the values arrive.
  4. Prints the sum of the odd numbers, the sum of the even numbers and
     how many values arrived.
  5. Shows the non-blocking select: with an else branch, a receive on a
     channel nobody sends to, and a send on a channel nobody reads,
     both take the else at once instead of parking.
  6. Starts Consumer with pas and hands it one value through a select
     with a send arm and no else, which parks until the consumer takes
     the value. Then reads the consumer's answer from back.
  7. Closes odds. A receive on a closed channel returns the zero value
     at once, which is how a reader learns that a stream has ended.

  Routines:
  - Producer(First): sends First, First + 2, First + 4, ... up to 10 on
    odds when the number is odd and on evens when it is even, each Send
    parking until the main routine receives, then sends 1 on done.
  - Consumer: receives one number from evens, doubles it and sends the
    result on back.
  - The main routine: steps 1 to 7 above.

  The output is the same on every run: the select loop stops only after
  both done signals, and a producer sends done only after its last
  number was received. }
program fanin;

var
  odds, evens, done, back: chan of Integer;

procedure Producer(First: Integer);
var
  i: Integer;
begin
  i := First;
  while i <= 10 do
  begin
    if Odd(i) then
      Send(odds, i)                { parks until the main routine receives }
    else
      Send(evens, i);
    i := i + 2;
  end;
  Send(done, 1);                   { every number of this producer was taken }
end;

procedure Consumer;
var
  v: Integer;
begin
  v := Recv(evens);                { parks until the main routine sends }
  Send(back, v * 2);
end;

var
  x, sumOdd, sumEven, received, finished: Integer;

begin
  odds := MakeChan();
  evens := MakeChan();
  done := MakeChan();
  back := MakeChan();
  pas Producer(1);
  pas Producer(2);
  sumOdd := 0;
  sumEven := 0;
  received := 0;
  finished := 0;
  while finished < 2 do
    select                         { parks until one arm is ready }
      Recv(odds, x):
        begin
          sumOdd := sumOdd + x;
          received := received + 1;
        end;
      Recv(evens, x):
        begin
          sumEven := sumEven + x;
          received := received + 1;
        end;
      Recv(done, x): finished := finished + 1;
    end;
  WriteLn('odd sum ', sumOdd, ' even sum ', sumEven, ' values ', received);
  select                           { nobody sends on odds now: else runs at once }
    Recv(odds, x): WriteLn('unexpected value ', x);
  else
    WriteLn('nothing to receive');
  end;
  select                           { nobody receives on evens: else runs at once }
    Send(evens, 99): WriteLn('unexpected hand-off');
  else
    WriteLn('nobody receiving');
  end;
  pas Consumer;
  select                           { no else: parks until the consumer takes 21 }
    Send(evens, 21): WriteLn('handed 21');
  end;
  x := Recv(back);
  WriteLn('consumer answered ', x);
  Close(odds);
  x := Recv(odds);                 { a closed channel gives the zero value }
  WriteLn('closed channel gives ', x);
end.
```

prints

```
odd sum 25 even sum 30 values 10
nothing to receive
nobody receiving
handed 21
consumer answered 42
closed channel gives 0
```

A `select` arm can receive with `Recv(c, x): statement`, send with
`Send(c, v): statement` or set a deadline with `timeout(ms): statement`.
The statement may be a `begin ... end` block. With an `else` the select
runs the first ready channel arm or the `else` immediately. Without
one it may park until a channel pairs or the timeout expires.
Exactly one arm fires. Two
routines may select on the same channels from opposite sides and still
meet. A select has at most 16 arms. A blocking select with a single
send arm is the way to hand a value to a routine that may not be
waiting yet. An arm whose channel is `nil` is never ready (1.3.12,
P586), and setting a channel variable to `nil` is the way to turn its
arm off, as in Go: a loop that reads two channels until both have
closed sets each to `nil` when its close arrives and ends when both are
(`testdata/chanoff`).

### A timeout, and two arms ready at once

A select can have one `timeout(ms)` arm in place of `else`. It counts
towards the 16 arms. The runtime evaluates the integer milliseconds
once in source order and uses the monotonic clock. The maximum delay
is 2^40 milliseconds. Larger values use that limit. A nonpositive
delay checks all channels once and takes the timeout if none is ready.
A timeout can stand alone or alongside nil channels.

Ready channels have priority on the initial scan. Once the caller
parks, the first channel or timer to claim the wait wins. The runtime
removes the other waiters and cancels any outstanding timer before
entering the chosen statement. No helper routine is created. The
deadline limits this wait only. A producer can still try to send
later, so provide room for its result or arrange cancellation.

The following program is `examples/timeout.paslang`.

```pascal
{ The first select times out. The server answers the next request.
  When two channels are ready, the first written arm runs. }
program timeout;

var
  never, ask, reply, a, b: chan of Integer;
  x: Integer;

procedure Server;
var
  q: Integer;
begin
  q := Recv(ask);                  { parks until somebody asks }
  Send(reply, q * 2);
end;

begin
  never := MakeChan();
  ask := MakeChan();
  reply := MakeChan();
  pas Server;
  select
    Recv(never, x): WriteLn('answer ', x);
    timeout(20): WriteLn('no answer in 20 ms');
  end;
  Send(ask, 21);                   { the server wakes and answers }
  x := Recv(reply);
  WriteLn('answer ', x);           { answer 42 }
  a := MakeChan(1);
  b := MakeChan(1);
  Send(a, 1);                      { both buffers hold a value: both arms are ready }
  Send(b, 2);
  select
    Recv(a, x): WriteLn('a first, took ', x);   { the first arm written runs }
    Recv(b, x): WriteLn('b first, took ', x);
  end;
  Send(a, 1);
  select
    Recv(b, x): WriteLn('b first, took ', x);   { b first, took 2 }
    Recv(a, x): WriteLn('a first, took ', x);
  end;
  x := Recv(a);
  WriteLn('left in a: ', x);       { left in a: 1 }
end.
```

prints

```
no answer in 20 ms
answer 42
a first, took 1
b first, took 2
left in a: 1
```

The runtime tries the channels in source order. When both `a` and `b`
already hold a value, the arm written first wins. A loop can give a
rare event priority by checking its channel first. Before parking,
the runtime locks the channels in a fixed order and checks again
under the locks. This prevents a lost wakeup if a value arrived
between checks. A receive on a closed, drained channel returns the
zero value immediately.

### A worker pool

`examples/pipeline.paslang` is the shape of most concurrent work: a
channel of jobs, a fixed number of routines taking from it, a channel
of results and a waitgroup (§13) that says when the workers are done.

```pascal
{ A worker pool: three routines take jobs from one channel and put their
  results on another; a waitgroup says when all of them have finished. }
program pipeline;

const
  Workers = 3;
  NJobs = 8;

type
  TResult = record
    Job, Sum: Integer;
  end;

var
  jobs: chan of Integer;
  results: chan of TResult;
  wg: waitgroup;
  sums: array[1..NJobs] of Integer;
  r: TResult;
  i: Integer;

function Work(N: Integer): Integer;   { the job: 1 + 4 + 9 + ... + N * N }
begin
  Result := N * (N + 1) * (2 * N + 1) div 6;
end;

procedure Worker;
var
  n: Integer;
  res: TResult;
begin
  n := Recv(jobs);                 { parks while the channel is empty }
  while n <> 0 do                  { 0: the channel was closed and drained }
  begin
    res.Job := n;
    res.Sum := Work(n);
    Send(results, res);            { a record travels as a copy }
    n := Recv(jobs);
  end;
  wg.Done;                         { one worker less to wait for }
end;

begin
  jobs := MakeChan(NJobs);         { room for every job: no Send below parks }
  results := MakeChan(NJobs);
  wg.Add(Workers);                 { three Done calls are expected }
  for i := 1 to Workers do
    pas Worker;
  for i := 1 to NJobs do
    Send(jobs, i);                 { into the buffer; the workers take them }
  Close(jobs);                     { drained, the channel then gives 0 }
  wg.Wait;                         { parks until the three workers called Done }
  for i := 1 to NJobs do           { every result is in the buffer now }
  begin
    r := Recv(results);
    sums[r.Job] := r.Sum;
  end;
  for i := 1 to NJobs do
    WriteLn(i, ' -> ', sums[i]);   { 1 -> 1, 2 -> 5, ... 8 -> 204 }
end.
```

prints

```
1 -> 1
2 -> 5
3 -> 14
4 -> 30
5 -> 55
6 -> 91
7 -> 140
8 -> 204
```

The jobs channel has room for every job, so the main routine hands out
all of them without parking, and closing it is the signal that there
is no more work: a receive on a closed channel gives what the buffer
still holds and then the zero value, which is why the loop of `Worker`
stops at 0 and why a job is never numbered 0. A worker sends its last
result before it calls `Done`, so when `wg.Wait` returns every result
is in the buffer of `results`, and the main routine takes them out
without parking. They come out in the order the workers finished,
which is not the order of the jobs and differs from run to run; the
array indexed by job number puts them back in order, which is what
makes the output the same on every machine. The buffer of `results`
is not decoration: with `MakeChan()` the first worker to finish a job
would park at `Send` until the main routine received, the main routine
is parked at `wg.Wait`, and the program stops with `paslang: all
routines are asleep: deadlock`. A results channel without a buffer
needs a routine that receives while the workers run.

## 11. Maps

`examples/maps.paslang`:

```pascal
{ map[K] of V: an associative array. The key is an ordinal, a string, a
  pointer or a class; the value is any type. }
program maps;

type
  TPoint = record
    X, Y: Integer;
  end;

var
  age: map[string] of Integer;
  where: map[string] of TPoint;
  name, k: string;
  years, total: Integer;
  p: TPoint;

begin
  New(age);                          { a map starts nil; New creates it }
  age['ana'] := 41;
  age['bo'] := 7;
  age['ana'] := 42;                  { writing again replaces the value }
  WriteLn(Length(age));              { 2 }
  WriteLn(age['ana']);               { 42 }
  WriteLn(age['nadie']);             { a missing key reads as zero }
  if 'bo' in age then                { in tests membership }
    WriteLn('bo is here');
  if TryGet(age, 'ana', years) then  { read and test in one step }
    WriteLn(years);
  Delete(age, 'bo');
  WriteLn(Length(age), ' ', 'bo' in age);   { 1 0 }
  age['cy'] := 30;
  age['di'] := 20;
  total := 0;
  for name, years in age do          { key and value; the order is not specified }
    total := total + years;
  WriteLn(total);                    { 92 }
  for k in age do
    if age[k] < 25 then
      Delete(age, k);                { deleting inside the loop is allowed }
  WriteLn(Length(age));              { 2 }
  age['ana'] += 1;                   { m[k] op= e reads and writes the entry }
  Inc(age['ana']);
  WriteLn(age['ana']);               { 44 }
  Clear(age);
  WriteLn(Length(age));              { 0 }
  New(where);
  p.X := 1;
  p.Y := 2;
  where['home'] := p;                { a record value is copied in }
  p := where['home'];
  WriteLn(p.X, ' ', p.Y);            { 1 2 }
  p := where['office'];              { missing: all zero }
  WriteLn(p.X, ' ', p.Y);            { 0 0 }
  where['work'].X := 5;              { a field of a missing key: the entry is inserted }
  WriteLn(where['work'].X, ' ', where['nowhere'].Y, ' ', Length(where));   { 5 0 2 }
end.
```

prints

```
2
42
0
bo is here
42
1 False
92
2
44
0
1 2
0 0
5 0 2
```

`map[K] of V` is one pointer, `nil` until `New(m)` or `New(m, hint)`
creates the map; the hint is the number of entries to make room for.
The key is an ordinal, a string, a pointer or a class, and the value is
any type, records included. A read of a missing key, or of a `nil` map,
gives the zero value; a write to a `nil` map is a failure of the
runtime, `paslang: nil map at line 12` on standard error and exit status
1, or an `EAccessViolation` where a `try` stands (§19). `k in m` tests, `TryGet(m, k, v)` reads with a
Boolean into a `v` of type `V`, `Delete(m, k)` removes, `Clear(m)`
empties, `Length(m)` counts. `for k in m do` and `for k, v in m do` walk
the entries in no particular order; deleting the current key or
inserting during the walk is allowed, and an entry inserted during the
walk may or may not be visited.

The key of `m[k]`, `k in m`, `Delete(m, k)` and `TryGet(m, k, v)` is
converted as an argument of a call is (1.0.140): a `Char` where a
`string` key goes becomes a string, `'x'` where a `Char` key goes a
Char, a constant into a `Byte` key must fit, a wider integer variable
needs a conversion (`m[Byte(i)]`, as `b := i` does), and a key of
another kind is refused (`Integer does not go into string, the key of
map[string] of Integer`). In `for k in m` and `for k, v in m`, `k` is of
type `K`, or an `Integer` when `K` is an ordinal, or a wider integer type
when `K` is one; `v` is of type `V`. The map of a `for` loop is worked
out once, before the first pass, so `for k in Maps() do` calls `Maps`
once.

An entry is written through its place as a variable is: `m[k] += e` and
every `op=` form, `Inc(m[k])`, `Dec(m[k], n)`, `m[k].X := e` and
`m[k][i] := e` for a record or a static array held in the map, `with
m[k] do X := 1`, `SetLength(m[k], n)` for a slice held in the map, and
`m[k]` or `m[k].X` as a `var` argument. The key is inserted with a zero
value when it was missing, so `m[k] += 1` counts from zero and
`where['work'].X := 5` holds a record whose other fields are zero; the
map and the key are worked out once, so `Maps()[Key()] += 1` calls each
once. `m[k].X` of a missing key reads zero, as `m[k]` does. `@m[k]` is
refused: the slot moves when the map grows (a `var` argument holds it
for the call alone, so the routine called must not insert into the same
map). `Delete` and `Clear` zero the slots they empty, so a value or a
key that held a string, a slice or an object is freed by the collector
once nothing else holds it. A map goes only where its own map type goes,
`map[string] of Integer` into `map[string] of Integer` written anywhere,
in another unit too; a `nil` goes into any map.

The map is the Swiss table of Go's runtime: groups of eight slots with
a control byte per slot, quadratic probing and a load of 7/8, in a
directory of tables of at most 1024 slots each (1.0.59). A map of up to
eight keys is one group and nothing else, as Go's small map (1.1.139):
its group comes with its first key, its eight control bytes are read at
once with no probe, and its ninth key moves it into a table of sixteen
slots; a `map[string] of Integer` takes 32 bytes empty and 240 with one
to eight keys, where Go takes 48 and 256. A table doubles
until it has 1024 slots and then splits in two, so a growing map never
holds an old and a new copy of all of itself at once. Keys hash with
XXH3 (1.0.64): a string's bytes as `XxHash3` hashes them, an eight-byte
key through XXH3's path for 4 to 8 bytes, in line. Every map has a seed
of its own, mixed from one `getrandom` key per process and a count taken
atomically, so the order differs between runs and between two maps, even
two that two routines make at the same moment. A map is not safe for
two routines writing at once; the runtime stops the program with
`paslang: concurrent map writes` when it catches that. Use a mutex.

### Trees: the ordered map and set

`tree[K] of V` is a map whose keys are kept in order, and `tree of K`
a set: a B+ tree in memory (nodes of up to 32 keys, the values in the
leaves, the leaves linked), the core unit `pastree`. `K` is an ordinal,
a `string`, a pointer or a class, in the order `<` gives; `V` is any
type. Every word of the map works (`New`, `t[k]`, `t[k] := v`, `k in t`,
`TryGet`, `Delete`, `Clear`, `Length`, `for k in t`, `for k, v in t`),
and a walk goes in key order: `downto` walks it backwards and
`for k, v in t[a..b] do` walks the keys from `a` to `b`, both included.
The plain walk steps from slot to slot and leaf to leaf without a
call (1.1.1: a million keys walk in 4 ms). A walk that meets another
routine's write in progress stops the program (`paslang: tree walk
during a write`). The walking routine's own writes are not caught: a
walk that inserts or deletes may skip keys or see one twice, so collect
the keys first and change the tree after the walk.

`examples/trees.paslang`:

```pascal
{ An ordered map, a set, a heap, the hash words and the store. }
program trees;

var
  ages: tree[string] of Integer;
  seen: tree of Integer;
  todo: heap of Integer;
  name: string;
  age: Integer;
  db: store;

begin
  New(ages);
  ages['ana'] := 31;
  ages['luis'] := 27;
  ages['maria'] := 44;
  ages['jon'] := 27;
  for name, age in ages do
    WriteLn(name, ' ', age);                 { in key order: ana, jon, luis, maria }
  WriteLn(Low(ages), ' ', High(ages), ' ', Length(ages));   { ana maria 4 }
  WriteLn(Succ(ages, 'jon'), ' ', Pred(ages, 'jon'));       { luis ana }
  WriteLn(Floor(ages, 'k'), ' ', Ceil(ages, 'k'));          { jon luis }
  WriteLn(Rank(ages, 'luis'), ' ', KeyAt(ages, 0));         { 2 ana }
  for name, age in ages['b'..'m'] do
    Write(name, ' ');                        { jon luis }
  WriteLn;
  for name in ages downto do
    Write(name, ' ');                        { maria luis jon ana }
  WriteLn;
  if PopLow(ages, name, age) then
    WriteLn(name, ' ', age, ' ', Length(ages));   { ana 31 3 }

  New(seen);
  Include(seen, 7);
  seen[3] := True;
  Include(seen, 7);
  WriteLn(seen[3], ' ', seen[5], ' ', 7 in seen, ' ', Length(seen));   { 1 0 1 2 }

  New(todo);
  Push(todo, 30);
  Push(todo, 10);
  Push(todo, 20);
  WriteLn(Low(todo), ' ', Pop(todo), ' ', Pop(todo), ' ', Length(todo));   { 10 10 20 1 }

  WriteLn(Hex(Sha256('abc')));
  WriteLn(Hex(Md5('abc')), ' ', Crc32('abc'), ' ', Crc32c('abc'));
  WriteLn(Hex(HmacSha256('key', 'The quick brown fox jumps over the lazy dog')));

  db := StoreOpen(ParamStr(0) + '.store');   { beside the program }
  StorePut(db, 'greeting', 'hello');
  StorePut(db, 'count', '3');
  StoreDelete(db, 'count');
  WriteLn(StoreGet(db, 'greeting'), ' ', 'count' in db, ' ', 'greeting' in db);   { hello 0 1 }
  StoreClose(db);
end.
```

prints

```
ana 31
jon 27
luis 27
maria 44
ana maria 4
luis ana
jon luis
2 ana
jon luis 
maria luis jon ana 
ana 31 3
True False True 2
10 10 20 1
ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
900150983cd24fb0d6963f7d28e17f72 891568578 910901175
f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8
hello False True
```

The order words: `Low(t)` and `High(t)` are the first and the last
key; `Succ(t, k)` and `Pred(t, k)` the key after and before `k`
(`k` need not be in the tree); `Floor(t, k)` the greatest key not above
`k` and `Ceil(t, k)` the least not below. When there is none the
program stops (`paslang: empty tree at line 9`, `paslang: tree succ at
line 9`, …) or, where a `try` stands, takes an `ERangeError` (§19); ask
`Length`, `in` or `Rank` first. `Rank(t, k)` is how many keys lie
below `k`, `KeyAt(t, i)` the key of rank `i` (from 0), both counted
from the nodes, not walked. `PopLow(t, k, v)` and `PopHigh(t, k, v)`
take the least or the greatest entry out into `k` and `v` and say
whether there was one; a `tree of K` takes `PopLow(t, k)`.
`u := Split(t, k)` moves the keys from `k` up into a new tree `u`;
`Join(t, u)` moves every entry of `u` into `t`, `u`'s value winning
where both have a key, and leaves `u` empty.

A `tree of K` is a set: `t[k]` reads `True` or `False` (`k in t` too),
`Include(t, k)` and `t[k] := True` put `k` in, `Exclude(t, k)`,
`Delete(t, k)` and `t[k] := False` take it out; `t[k] += 1` and
`TryGet` are refused, since there is no value. `Include` and `Exclude`
on a `set` are refused with the spelling that works there,
`s := s + [x]`. A tree goes only into its own tree type; `nil` reads as
empty and writing to a `nil` tree stops the program. Two routines
writing at once, or a walk during a write, stop it too.

### Heaps

`heap of T` is a binary min-heap (Go's `container/heap` on an array):
`New(h)`, `Push(h, x)`, `Pop(h, x)` takes the least element into `x`
and says whether there was one, `Pop(h)` gives it and `Low(h)` shows it
(an empty heap stops the program with `paslang: empty heap at line 9`,
an `ERangeError` where a `try` stands, §19), and
`Length(h)` counts. `T` is an ordinal, a `string`, a `Double` or a
`Single` (a `Quad` is refused).

The order of the heap is the `<` of `T`: an ordinal as a signed number,
a `string` byte by byte as §14 has it, so `''` comes first and `'B'`
before `'a'`, and a real by value, `-0.0` and `0.0` being equal. A
push or a pop moves one element up or down the tree of the array,
about `Log2(n)` compares; the array starts with room for 16 elements
and doubles when it is full. `Length(h)` of a `nil` heap is 0 and
`Pop(h, x)` of one is `False`, but `Push` on a `nil` heap stops the
program with `paslang: nil heap at line 9` (an `EAccessViolation` where
a `try` stands): `New(h)` first. A heap kept at `k`
elements, one `Pop` after every `Push` past `k`, holds the `k` largest
seen so far, the least of them at `Low(h)`; `examples/sorting.paslang`
(§17) uses one as a priority queue of strings and one as a top three.

### The store

`store` is a key-value store on disk: `db := StoreOpen(path)` makes or
opens `path` and `path.wal`; `StorePut(db, k, v)`, `StoreGet(db, k)`
(`''` when the key is absent), `k in db`, `StoreDelete(db, k)`,
`StoreSync(db)` (the log written to the disk), `StoreClose(db)` (what
is in memory written as a run of the table, the files closed) and
`StoreAbandon(db)` (the files closed as a crash would leave them: the
log brings the writes back on the next open). Keys and values are
strings of any length. It is a log-structured merge store on the tree,
after LevelDB: every write goes to the log first, in a record with its
CRC32C, and a log torn by a crash is cut at its last whole record; past
a megabyte of log the memory table becomes a run of sorted blocks with
an index the store keeps in memory; past four runs they are merged into
one, written beside the table and renamed over it, so the space of the
old runs comes back. A read looks at memory, then at the runs, newest
first.

`examples/kvstore.paslang`:

```pascal
{ The store: a key-value database in two files, the table and its log.
  A put or a delete goes to the log first; StoreAbandon closes the files
  as a crash would leave them, and the next open replays the log. A
  json document is stored as its text, and the SHA-256 of its canonical
  form names it, whatever its spaces and the order of its members. }
program kvstore;

var
  Path: string;
  db: store;
  i: Integer;
  doc: json;

{ unlink(2) is 87 on amd64; arm64 has only unlinkat(2), 35. paslib's
  CString(Name) gives the same C string as a PChar (1.3.9, P666), and nil
  for a name with a NUL inside. }
procedure Remove(const Name: string);
var
  z: string;
begin
  z := Name + #0;
  if Amd64 = 1 then
    Syscall(87, Integer(@z[1]))
  else
    Syscall(35, -100, Integer(@z[1]), 0);
end;

begin
  Path := ParamStr(0) + '.kv';           { beside the program: two runs apart }
  Remove(Path);                          { start clean }
  Remove(Path + '.wal');
  db := StoreOpen(Path);                 { makes the table and the log }
  for i := 1 to 5 do
    StorePut(db, 'key' + Chr(Ord('0') + i), 'value ' + Chr(Ord('0') + i));
  StorePut(db, 'key3', 'three');         { the newest value wins }
  StorePut(db, 'empty', '');
  StoreDelete(db, 'key2');
  WriteLn(StoreGet(db, 'key3'), ' ', StoreGet(db, 'key2') = '', ' ', 'key2' in db);   { three 1 0 }
  WriteLn(StoreGet(db, 'empty') = '', ' ', 'empty' in db);   { 1 1: in tells an empty value from a missing key }
  StoreSync(db);                         { the log reaches the disk }
  StoreAbandon(db);                      { a crash: what was in memory is gone }
  db := StoreOpen(Path);                 { the log is replayed }
  WriteLn(StoreGet(db, 'key1'), ' ', StoreGet(db, 'key3'), ' ', 'key2' in db);   { value 1 three 0 }
  StorePut(db, 'key6', 'value 6');
  StoreClose(db);                        { memory becomes a run of the table; the log is emptied }
  db := StoreOpen(Path);
  WriteLn(StoreGet(db, 'key6'), ' ', 'key5' in db, ' ', 'key2' in db);   { value 6 1 0 }
  StoreDelete(db, 'key1');               { a delete of a key that lives in a run }
  StoreClose(db);
  db := StoreOpen(Path);
  WriteLn('key1' in db, ' ', StoreGet(db, 'key4'));   { 0 value 4 }
  StorePut(db, 'doc1', '{"b": [1, 2.50], "a": "x", "c": {"z": null, "y": true}}');
  StorePut(db, 'doc2', JsonEncode(JsonParse('{"a":"x","c":{"y":true,"z":null},"b":[1,2.5]}')));
  StoreClose(db);
  db := StoreOpen(Path);
  for i := 1 to 2 do
  begin
    doc := JsonParse(StoreGet(db, 'doc' + Chr(Ord('0') + i)));   { the text read back, a document again }
    WriteLn(Hex(Sha256(JsonEncode(doc, JsonCanonical))));      { RFC 8785: the same for both }
  end;
  WriteLn(JsonEncode(doc, JsonCanonical));   { its members in order, 2.50 as 2.5 }
  StoreClose(db);
  Remove(Path);                          { so the next run starts clean too }
  Remove(Path + '.wal');
end.
```

prints

```
three True False
True True
value 1 three False
value 6 True False
False value 4
27cb2199c3cb261001e8560a8d7b4c4d25daf66481fd0271c60c618aadd57bc4
27cb2199c3cb261001e8560a8d7b4c4d25daf66481fd0271c60c618aadd57bc4
{"a":"x","b":[1,2.5],"c":{"y":true,"z":null}}
```

The two files: `path` is the table, which begins with a header page of
4096 bytes (the magic `PLST`, the version, the bytes in use and the
list of runs, each one's place, length, index and number of keys) and
goes on with the runs; `path.wal` is the log. A new store is a table of
one header page and an empty log. Every `StorePut` and `StoreDelete`
appends one record to the log, eight bytes of head (the length and the
CRC32C) and a body of the operation, the key's and the value's lengths
as four bytes each, the key and the value, so a put of a one-byte key
and a one-byte value adds 19 bytes; the write goes to the kernel at
once and `StoreSync` (`fsync` of the log alone) makes it reach the
disk. So what survives: after the process dies, every put and delete
before it, `StoreSync` or not, since the kernel holds them; after a
power cut, those before the last `StoreSync` for sure and later ones
as far as the disk got. A record cut in the middle fails its length
or its CRC, the replay stops there and the log is cut back to the last
whole record; the runs are never in doubt, since the header that
names a run is written after the run's blocks were synced, and a
merge writes `path.new` whole and renames it over `path`. `StoreClose`
writes the memory table as a run, syncs, and empties the log: after
it, the log is 0 bytes and every entry is in the table, a data block
being 4 bytes of count and the entries, each with its two lengths,
one byte that marks a deleted key, the key and the value. The same
flush happens on its own once the log passes 1048576 bytes, so the
memory table holds at most about a megabyte of writes, and past four
runs the fifth flush merges them into one. Lengths are four bytes in
every record, so a key or a value goes up to 4 GiB; the memory table
is a `tree[string] of string` and holds copies of the strings given.
An empty value is a value: `'empty' in db` is `True` while `StoreGet`
gives `''` for it and for a missing key alike. The store takes no lock
of its own; two routines that use one at once must hold a mutex
(§13). `StorePut` and `StoreDelete` on a `store` that was never
opened stop the program with `paslang: nil store at line 9`, an
`EAccessViolation` where a `try` stands (a `StoreGet` gives
`''` and `k in db` `False`); a path that cannot be made stops it with
`paslang: store open <path>`, and a file that is not a table with
`paslang: store magic <path>`, leaving it as it was (an empty file is
a new store). `StoreAbandon` is for tests of the
recovery, as in the example; a program that is done with a store
closes it.

## 12. JSON

`json` is a word of the language (1.1.124): a value of a JSON document,
one word, the address of the value inside a document that never changes
once parsed, `nil` for `null`. The core unit `pasjson` is its runtime
and every program has it, with no `uses`. A document is read as Go's
`encoding/json/v2` reads one, strictly, and written in three forms; the
errors carry Go's reasons, offsets and JSON Pointers (RFC 6901).

### Reading

`JsonParse(s)` parses the text `s` and gives its value, or raises
`EJsonError`; `TryJsonParse(s, j, err)` gives `False` and the error in
`err` instead. Both take a `TJsonOptions` last. `JsonValid(s)` says
whether `s` is a document `JsonParse` takes, and makes nothing: the
scan's index and one pass over it, each object's names checked for a
twin in place (1.1.280); with options, their `MaxDepth` and
`MaxBytes`.

`examples/jsonread.paslang`:

```pascal
{ JSON read: a document parsed once, then read by name, by place, by
  JSON Pointer and by walking it; what is missing raises EJsonError
  with the pointer of what was asked, and TryGet asks without raising. }
program jsonread;

const
  Text = '{"store":"Corner","open":true,"rating":4.5,' +
    '"items":[{"name":"tea","price":3,"tags":["hot","green"]},' +
    '{"name":"cake","price":4.25,"tags":[]}],"owner":null}';

var
  doc, item, v: json;
  name: string;
  i: Integer;

begin
  doc := JsonParse(Text);
  Write(doc['store'].AsString, ' is ');
  if doc['open'].AsBoolean then
    Write('open')
  else
    Write('closed');
  WriteLn(', rated ', doc['rating'].AsFloat:0:1);
  WriteLn(doc['items'][0]['name'].AsString, ' costs ', doc.At('/items/0/price').AsInteger);
  Write(Length(doc['items']), ' items, ');
  if doc['owner'].IsNull then
    WriteLn('no owner');
  for item in doc['items'] do
  begin
    Write(item['name'].AsString, ':');
    for v in item['tags'] do
      Write(' ', v.AsString);
    WriteLn;
  end;
  for name, v in doc do
    if v.Kind = jkNumber then
      WriteLn(name, ' = ', v.AsNumber);
  for i, v in doc['items'] do
    WriteLn(i, ' ', v['price']);
  if TryGet(doc, 'phone', v) then
    WriteLn('phone ', v)
  else
    WriteLn('no phone');
  try
    WriteLn(doc['items'][1]['stock'].AsInteger);
  except
    on e: EJsonError do
      WriteLn(e.Message, ' | ', e.Path);
  end;
  WriteLn(doc['items'][0]);
end.
```

prints

```
Corner is open, rated 4.5
tea costs 3
2 items, no owner
tea: hot green
cake:
rating = 4.5
0 3
1 4.25
no phone
json: no member "stock" within "/items/1" | /items/1/stock
{"name":"tea","price":3,"tags":["hot","green"]}
```

| Word | What it gives |
|---|---|
| `j['k']`, `j[i]`, `j['a', 0]` | the member `k` of an object, the element `i` of an array (from 0), one after the other; a missing member, a value of another kind and a place past the end raise `EJsonError` |
| `j.At('/a/0')` | the value the JSON Pointer names (RFC 6901: `~0` is `~`, `~1` is `/`; an element's token is its place, with no 0 before it) |
| `j.Find('k')` | the member `k`, or `nil` when `j` is no object or has none |
| `'k' in j` | whether `j` is an object with a member `k`; never raises |
| `TryGet(j, 'k', v)`, `TryGet(j, i, v)` | whether the member or the element is there, into `v`; never raises |
| `Length(j)` | the elements of an array or the members of an object |
| `j.Kind` | `jkNull`, `jkBoolean`, `jkNumber`, `jkString`, `jkArray` or `jkObject` (`TJsonKind`) |
| `j.IsNull` | whether `j` is `null` (or `nil`) |
| `j.AsBoolean`, `j.AsString` | the value of a Boolean, of a string |
| `j.AsInteger` | an integer literal that fits an `Integer`: `1.0` and `1e2` are no integers, as in Go's `v2` |
| `j.AsFloat` | the `Double` nearest the number, rounded once; one past the largest `Double` (`1e400`) is an error |
| `j.AsQuad` | the `Quad` nearest the number's text, rounded once |
| `j.AsCurrency` | the number when it has at most four places and fits a `Currency`; never rounded |
| `j.AsNumber` | the number's text as the document has it |
| `j1 = j2`, `j1 <> j2` | equal as JSON values: the same kind, numbers of the same decimal value (`1 = 1.0 = 10e-1`, `-0 = 0`), strings of the same characters, arrays of equal elements in order, objects with the same names and equal values in any order |
| `Write(j)`, `Write(j:w)` | the value's compact text, padded as a string |

`for` walks a json in four forms: `for v in j` gives an array's elements
or an object's values (`v` a json), `for k in j` an object's names (`k`
a string), `for k, v in j` an object's members and `for i, v in j` an
array's elements with their places (`i` an `Integer`). A walk of another
kind of value raises; `downto` is refused. A json goes into a variable,
a field, an element of a slice, a value of a map, a channel; nothing
else goes into a json (`JsonParse` reads text) and a json goes into
nothing else (its members read it), and `j as T` sees its bytes.

A document is one block: its values in sixteen bytes each, in the
order of the text, then the characters of its strings and the text of
its numbers. `AsString` gives a string that is a view of those bytes,
with no copy (§6), and any value of a document keeps the whole document
alive: a value kept long after its document is better copied out
(`Copy(j['name'].AsString, 1)`). An object of many members is read in
O(1) through `JsonIndex(j)`, a `TJsonIndex` with `Get`, `Find`, `Has`,
`Item`, `Count` and `Doc`, made once and never changed.

### What a parse takes

The text must be I-JSON (RFC 7493), as Go's `v2` requires it by
default, and is refused at the first byte that is not, in the order of
the text:

- bytes that are not UTF-8 (RFC 3629), and a noncharacter (U+FDD0 to
  U+FDEF and the last two of every plane, RFC 7493 2.1), in the text or
  escaped (`\uFFFE`); Go takes the noncharacters, paslang does not;
- a surrogate escape that is not a high one followed by a low one;
- an object that names a member twice, the names compared unescaped
  (RFC 7493 2.3);
- what RFC 8259 does not take: comments, a comma before a closing
  bracket, `NaN` and `Infinity`, a `+` before a number, a 0 before
  another digit, a point with no digit after it, a control character
  in a string, a byte order mark, a second value after the first;
- a nesting deeper than `MaxDepth` (10000 by default, Go's) and a text
  longer than `MaxBytes` (any up to 4 GiB less a byte when 0).

Of JSONTestSuite's 35 `i_` files, whose verdict each parser chooses,
paslang takes the ten that hold numbers beyond a `Double` or an `Integer`
(they keep their text; `AsFloat` and `AsInteger` refuse them) and
`i_structure_500_nested_arrays`, and refuses the other 24: the surrogates
alone or in a wrong order, the bytes that are not UTF-8 (Latin-1,
overlong forms, past U+10FFFF, cut), UTF-16 with or without a byte
order mark, and the UTF-8 byte order mark before an object. Of its
`y_` files it refuses the two that name a member twice and the eight
that hold a noncharacter, as I-JSON says.

### Errors

`EJsonError` has the error's `Kind` (`TJsonErrorKind`: `jeSyntax`,
`jeEncoding`, `jeDuplicate`, `jeDepth`, `jeTooLarge` for a parse,
`jeMissing`, `jeType`, `jeRange` for a read, `jeUnknown` for a
decode's member no field takes, below, `jeTest` for a `JsonPatch`
test that found another value, and `jeIO` for a stream's read or write
that failed or passed its deadline), its `Offset` (the byte
from 0), `Line` and `Column` (from 1, the column in bytes), the `Path` of
the value it is about (a JSON Pointer; for a read, of what was asked),
its `Reason` and a `Message`:

```
json: invalid character ']' at start of value at 1:4 (byte 3) within "/1"
json: duplicate object member name "a" at 1:8 (byte 7)
json: no member "stock" within "/items/1"
json: 1.5 is not an integer within "/n"
```

A parse gives Go's `jsontext.SyntacticError` for the same text: the same
offset, the same pointer (the value an error is in, or the container
an error after a value is in) and the same reason, the characters in it
quoted as Go's `strconv.QuoteRune` quotes them; a pointer longer than
100 bytes is cut in the message as Go cuts it, and kept whole in
`Path`. `make check` holds paslang to Go's `v2` on every file of
JSONTestSuite, on Go's own corpus and on 20000 texts made from them
(`scripts/check_json.py`). The line and the column are counted only
when there is an error.

### Writing

`JsonEncode(j)` writes `j` on one line; `JsonEncode(j, opts)` as
`TJsonOptions` says: `Indent` a value a line, `Indent` once for each
level (`JsonPretty` takes two spaces), as Go's `jsontext` with
`WithIndent`; `Canonical` RFC 8785's form (`JsonCanonical`); and
`EscapeHtml` writes `<`, `>` and `&` as `\u003c`, `\u003e` and `\u0026`.
`RejectUnknown` and `Merge` say how `JsonDecode` reads (below).
`JsonDefaults` gives the options of a parse, a write and a decode with
none, and nothing about JSON is global.

`examples/jsonwrite.paslang`:

```pascal
{ JSON written: compact, a value a line, and in RFC 8785's canonical
  form, where names go in order and numbers in their shortest form, so
  two equal documents give the same bytes; = compares documents as JSON
  values, numbers by their value and objects as sets of members. }
program jsonwrite;

var
  a, b: json;
  o: TJsonOptions;

begin
  a := JsonParse('{"b": [1.50, 2e1, "x<y"], "a": {"z": null, "k": true}}');
  b := JsonParse('{"a":{"k":true,"z":null},"b":[1.5,20,"x<y"]}');
  WriteLn(JsonEncode(a));
  WriteLn(JsonEncode(a, JsonPretty));
  WriteLn(JsonEncode(a, JsonCanonical));
  WriteLn(JsonEncode(b, JsonCanonical));
  if a = b then
    WriteLn('equal as JSON values');
  o := JsonDefaults;
  o.EscapeHtml := True;
  WriteLn(JsonEncode(a['b'], o));
  WriteLn(a['a']:30, '|');
end.
```

prints

```
{"b":[1.50,2e1,"x<y"],"a":{"z":null,"k":true}}
{
  "b": [
    1.50,
    2e1,
    "x<y"
  ],
  "a": {
    "z": null,
    "k": true
  }
}
{"a":{"k":true,"z":null},"b":[1.5,20,"x<y"]}
{"a":{"k":true,"z":null},"b":[1.5,20,"x<y"]}
equal as JSON values
[1.50,2e1,"x\u003cy"]
           {"z":null,"k":true}|
```

A string is written with the fewest escapes (RFC 8785 3.2.2.2): `"`, `\`
and the control characters, `\b`, `\f`, `\n`, `\r`, `\t` where they have one and
`\u00xx` the others. A number is written as its text, but in the
canonical form as ECMAScript writes its `Double` (RFC 8785 3.2.2.3), as
Go's `jsonwire` does: an integer of fewer than 16 digits as it is, `-0`
as `0`; one past the largest `Double` (`1e400`) is an `EJsonError` of
kind `jeRange` (1.3.18, P646), since its `Double` is an infinity, which
RFC 8785 says must end the canonicalization with an error (Go saturates
it at the largest, and so did paslang before, which signed two texts as
one; `testdata/jsoncanonrange`); the names of an
object in the order of their UTF-16 code units (3.2.3). The examples of
RFC 8785, its sample, its names and Appendix B's numbers, are
`testdata/jsoncanon`.

### Sharing

A document never changes, so any number of routines read one at once
with no lock, and its `TJsonIndex` too; an error belongs to the routine
that raised it (§9). A parse works the text in windows of 64 KiB, and
the routine can be stopped between two and at its loop heads, so a long
parse holds no processor from the others (§19). `testdata/jsonshare`
reads one document from 64 routines, parses failing texts in 32 and
large ones in 8 while a ninth answers every millisecond.

### With the rest of the language

A `json` is one word, the address of a value in a document that never
changes, so whatever holds a value holds that word and nothing else: a
channel and a `select`, a `map` or a `tree` value, a field of a record
or a class, an element of an array, a generic's parameter, what a
closure keeps, an argument of a routine `pas` starts and a unit's
interface (its `.pi` names the type, kind 26). A `json` in a
`map[json]`, a `tree[json]` or a `heap of json` is refused with a
message: values have no order, and the text of the canonical form is
the key. `case j.Kind of` takes the kinds; a helper of the program's
own, `type helper(TJsonHelper) for json`, adds members and keeps the
core's, and one a used unit declares is in scope where the unit is
(1.1.130). An `array of const` takes a `json` as `vtJson` (20, its word
in `VJson`, paslang's as `vtQuad` is) and `Format`'s `%s` writes it as
`Write` does, with its width and precision; `Write(j:w)` pads it. A
`safe` routine walks one: it is no pointer to the program. The
debugger's `print` writes a `json` as `Write` does, the first 200 bytes
of a long one and its length (§19). `testdata/jsonlang`,
`testdata/units/jsonu` and `testdata/jsondbg` hold all of it on both
machines.

`examples/jsonlang.paslang`:

```pascal
{ JSON with the rest of the language: a json is one word, so a channel,
  a map, a record, a closure and a routine pas starts carry it and
  nothing else; a helper of the program's own adds to TJsonHelper, an
  array of const takes it and Format's %s writes it. }
program jsonlang;

uses
  sysutils;

type
  TOrder = record
    Id: Integer;
    Lines: json;
  end;

  TShop = type helper(TJsonHelper) for json
    function Cents: Integer;
  end;

function TShop.Cents: Integer;
var
  line: json;
begin
  Result := 0;
  for line in Self do
    Result := Result + line['price'].AsInteger * line['qty'].AsInteger;
end;

procedure Total(Order: TOrder; Into: chan of string);
begin
  Send(Into, Format('order %d: %d lines, %d cents', [Order.Id, Length(Order.Lines),
    Order.Lines.Cents]));
end;

var
  doc: json;
  orders: map[Integer] of TOrder;
  o: TOrder;
  done: chan of string;
  named: function(const Key: string): json;
  i: Integer;

begin
  doc := JsonParse('{"shop":"corner","orders":[' +
    '{"id":7,"lines":[{"item":"tea","price":250,"qty":2}]},' +
    '{"id":9,"lines":[{"item":"jam","price":420,"qty":1},{"item":"bread","price":180,"qty":3}]}]}');
  New(orders);
  for i := 0 to Length(doc['orders']) - 1 do
  begin
    o.Id := doc['orders'][i]['id'].AsInteger;
    o.Lines := doc['orders'][i]['lines'];
    orders[o.Id] := o;
  end;
  done := MakeChan();
  pas Total(orders[7], done);
  WriteLn(Recv(done));
  pas Total(orders[9], done);
  WriteLn(Recv(done));
  named := function(const Key: string): json begin Result := doc[Key]; end;
  WriteLn(Format('%s has %d orders; the first line: %s',
    [named('shop'), Length(named('orders')), orders[9].Lines[0]]));
  WriteLn('[', named('shop'):10, ']');
end.
```

prints

```
order 7: 1 lines, 500 cents
order 9: 2 lines, 960 cents
"corner" has 2 orders; the first line: {"item":"jam","price":420,"qty":1}
[  "corner"]
```

### Records, classes and any value: JsonEncode

`JsonEncode(x)` and `JsonEncode(x, opts)` write a value of any type
that has a JSON form, and `JsonOf(x)` makes it a `json` (1.1.131). The
compiler writes an encoder for each type it is given, Pascal it reads at
the end of the unit and links like any routine: no reflection, no table
read at run time. A member says how it is written with a `json`
directive after its type, the name first and the options after, as Go's
struct tags do (`encoding/json/v2`):

```pascal
Name: string json 'full_name' omitempty;
Count: Integer json quoted;
Base: TBase json embed;
Rest: json json unknown;
Secret: string json ignore;
property Title: string read FTitle write FTitle json 'title';
```

| Option | What it does | Go's tag |
|---|---|---|
| `'name'` | the member's name in JSON, any UTF-8 text | the name |
| `omitzero` | left out when it is its type's zero: 0, `''`, `False`, `nil`, an empty array, a record of zeros (a real is zero when its bits are, so `-0` is written) | `omitzero` |
| `omitempty` | left out when it is written as `null`, `""`, `{}` or `[]` | `omitempty` |
| `quoted` | a number written inside a string, `"12"` | `string` |
| `required` | when read, a member that must be in the text (`JsonDecode`) | |
| `ignore` | never written | `-` |
| `embed` | a record's members, or a pointer's to one, in place of its own | `embed` |
| `unknown` | a `json` object whose members are written after the others | `embed` on a `jsontext.Value` |
| `rfc3339` | a `TDateTime` written as RFC 3339 text in UTC, to the millisecond | |

A record writes its fields; a class its public fields and properties,
its ancestors' first, a property through what it reads; a member of any
visibility with a directive is written, and `json ignore` leaves any
out. The members go in the order they are declared, an embedded record's
in its place, the members `unknown` keeps last. A class is written by
its static type, `nil` as `null`. A type with no JSON form (a channel, a
mutex, a heap, a store, an untyped `Pointer`, a routine, an interface,
a field of a variant part) is a compile error that names the member and
says that `json ignore` leaves it out; a directive that does not fit its
member is one too.

| Type | JSON |
|---|---|
| integers, integer subranges | a number |
| `Boolean` | `true`, `false` |
| `Char` | a string of one byte (past 127 an error: alone it is no UTF-8) |
| `string` | a string, the fewest escapes; not UTF-8 or a noncharacter is an error |
| `Double`, `Single`, `Quad` | the shortest number that reads back as it; NaN and the infinities are errors |
| `Currency` | the number it is exactly, `12.34` |
| an enumeration | the member's name, `"Admin"` |
| a set | an array of its members in order |
| a record | an object |
| a static array | an array |
| `array of Byte`, `array[...] of Byte` | a string in base64 (RFC 4648), as Go writes `[]byte` |
| a dynamic array | an array, `[]` when empty |
| `map[K] of V` (K a string, an integer, a `Char`, a `Boolean` or an enumeration) | an object, its names in order, as Go's with `Deterministic`; `{}` when `nil` |
| `tree[K] of V` | an object in the tree's order |
| a class | an object, or `null` |
| `^T` | `T`, or `null` |
| `json` | the value as it is |

An error at run time raises `EJsonError` with the JSON Pointer of the
value: a string that is not UTF-8, NaN, a `Char` past 127, a value no
member of its enumeration, a `TDateTime` outside the years 1 to 9999,
`unknown` that holds no object, a level past `MaxDepth` (a cycle of
pointers ends there). `JsonPretty` writes a value a line, as a document
is written; `JsonCanonical` writes RFC 8785's form; `EscapeHtml` escapes
`<`, `>` and `&` in the names too. `scripts/jsonmodel.py` writes 150
random record types and values in what paslang and Go share and holds
every line, on one line and a value a line, to what Go's `v2` writes,
on both machines; `testdata/jsonbind1` holds the rest.

`examples/jsonbind.paslang`:

```pascal
{ JSON written from records and classes: a json directive after a
  member's type gives its name and options, json ignore leaves it out;
  JsonEncode writes a value of any type with a JSON form, JsonOf makes
  it a json. }
program jsonbind;

uses
  sysutils;

type
  TRole = (Reader, Writer, Admin);

  TAddress = record
    Street: string json 'street';
    Zip: Integer json 'zip' quoted;
  end;

  TUser = class
  private
    FName: string;
    FPassword: string;
  public
    Id: Integer json 'id';
    Roles: set of TRole json 'roles';
    Home: TAddress json embed;
    Phones: array of string json 'phones' omitempty;
    Joined: TDateTime json 'joined' rfc3339;
    Balance: Currency json 'balance';
    Note: string json 'note' omitzero;
    property Name: string read FName write FName json 'name';
    property Password: string read FPassword write FPassword json ignore;
  end;

var
  u: TUser;
  doc: json;

begin
  u := TUser.Create;
  u.Id := 7;
  u.Name := 'Ana';
  u.Password := 'secret';
  u.Roles := [Reader, Admin];
  u.Home.Street := 'Calle Mayor 1';
  u.Home.Zip := 3001;
  u.Joined := EncodeDate(2026, 10, 14) + EncodeTime(9, 30, 0, 0);
  u.Balance := 1234.5;
  WriteLn(JsonEncode(u));
  SetLength(u.Phones, 1);
  u.Phones[0] := '+34 600 000 000';
  WriteLn(JsonEncode(u, JsonPretty));
  doc := JsonOf(u);
  WriteLn(doc['roles'][1], ' ', doc['zip'].AsString, ' ', JsonEncode(u.Roles));
  u.Free;
end.
```

prints

```
{"id":7,"roles":["Reader","Admin"],"street":"Calle Mayor 1","zip":"3001","joined":"2026-10-14T09:30:00Z","balance":1234.5,"name":"Ana"}
{
  "id": 7,
  "roles": [
    "Reader",
    "Admin"
  ],
  "street": "Calle Mayor 1",
  "zip": "3001",
  "phones": [
    "+34 600 000 000"
  ],
  "joined": "2026-10-14T09:30:00Z",
  "balance": 1234.5,
  "name": "Ana"
}
"Admin" 3001 ["Reader","Admin"]
```

Writing typed values is as fast as the documents: 20000 records of an
integer, a string, an array of strings, a real, a Boolean, an array of
records and a map, written twenty times, take 0.79 of the time of Go's
`v2` with `Deterministic` and 0.80 of `v1` on one line, 0.74 and 0.70 a
value a line, with less memory (`scripts/bench/b35bind`).

### Reading records, classes and any value: JsonDecode

`JsonDecode(src, x)` and `JsonDecode(src, x, opts)` read JSON into a
variable of any type with a JSON form (1.1.133): `src` is the text, a
string, or a `json`; the compiler writes a decoder for `x`'s type as it
writes an encoder, so the directives above say how each member is read
too. `TryJsonDecode(src, x, err[, opts])` is its twin that gives the
error in `err` (`nil` when there is none) and returns whether it read.
Whatever fails, `x` is left as it was: the decode reads into a variable
of its own and puts it in `x` once, at the end, where Go's `v2` leaves
what it wrote before the error.

A member is matched by its name exactly, the next one in the order of
the fields first. What is read follows Go's `v2` (`Unmarshal`):

| Type | Reads |
|---|---|
| integers, integer subranges | a number with no point and no exponent (`1.0` and `1e2` are no integers), within the type's range; `-0` is 0 |
| `quoted` | the number inside a string, the whole string a JSON number |
| `Double`, `Single` | a number, rounded once to the type (`Single` from the text, never through a `Double`); past the largest finite one an error, below the smallest 0 |
| `Quad` | a number, rounded once from its text |
| `Currency` | a number that is exactly four places or fewer, within its range: never rounded |
| `Boolean` | `true` or `false` |
| `Char` | a string of one byte of seven bits |
| `string` | a string, copied, so the value keeps nothing of the text |
| an enumeration | the name of a member |
| a set | an array of its members, each once |
| a record | an object; a member it does not take is left out, or an error with `RejectUnknown`, or kept by its `unknown` member |
| a static array | an array of exactly its length |
| a dynamic array | an array, new |
| `array of Byte`, `array[...] of Byte` | base64 (RFC 4648 4, padded, no line breaks), the static one exactly its size |
| `map[K] of V`, `tree[K] of V` | an object; each name its key: a string as it is, a `Char` of one byte, an integer in its decimal digits (no `-0`, no `0` before a digit), an enumeration's member, `true` or `false` |
| a class | an object, into an object made with its `Create`, or `null` for `nil` |
| `^T` | `T` into a new one, or `null` for `nil` |
| `json` | any value, its own document (the root of one is shared) |
| `TDateTime` with `rfc3339` | RFC 3339 text (5.6, `T` and `Z` in capitals, seconds below 60, a fraction of any length, `Z` or `+hh:mm`), taken to UTC, years 1 to 9999 |

`null` is the type's zero (`Default(T)`), for every type; a member that
is not there stays zero, an object made by `Create` keeps what `Create`
gave it, and `required` makes its absence an error. A class is made
with the `Create` of the nearest class that declares one, `TObject`'s
at the root: one that takes arguments, or an abstract class, is a
compile error. A property is written through its `write`; one with none
is read and dropped.

With `opts.Merge`, the text is read into what `x` holds, as Go's `v2`
always reads: an object's members merge into a record or an object that
is there member by member, a map keeps its entries and reads a value
into the one it has, a pointer or an object that is there is read into;
strings, numbers, arrays and `json` are replaced. The whole text is
checked against the type first, writing nothing, so even then nothing
changes unless all of it reads. `opts.RejectUnknown` makes a member that
no field takes an error (`jeUnknown`).

Each error is an `EJsonError` with the JSON Pointer of the value and,
when it came from text, its line, column and byte: `jeType` for a kind
or a form the type does not take (`cannot decode "x" into Integer`),
`jeRange` past a range (`cannot decode 300 into Byte: out of range at
1:7 (byte 6) within "/B"`), `jeMissing`, `jeUnknown`, `jeDuplicate` for
a set's member twice; the text's own errors are a parse's (§12, Errors).

`for v in j` and `for k, v in j` decode each value into `v` when `v` is
no `json` (a `string` alone is still an object's names; `for i, s in j`
reads strings), and `TryGet(j, k, v)` and `TryGet(j, i, v)` say whether
the member or the element is there and reads into `v`, which changes
only then.

`examples/jsonunbind.paslang`:

```pascal
{ JSON read into records and classes: JsonDecode reads text or a json
  into a variable of any type with a JSON form, through what the json
  directives say; the variable changes only when all of it reads, and
  TryJsonDecode gives the error instead of raising it. }
program jsonunbind;

uses
  sysutils;

type
  TRole = (Reader, Writer, Admin);

  TAddress = record
    Street: string json 'street';
    Zip: Integer json 'zip' quoted;
  end;

  TUser = class
  public
    Id: Integer json 'id' required;
    Name: string json 'name';
    Roles: set of TRole json 'roles';
    Home: TAddress json embed;
    Joined: TDateTime json 'joined' rfc3339;
    Balance: Currency json 'balance';
    Extra: json json unknown;
  end;

const
  Text = '{"id": 7, "name": "Ana", "roles": ["Reader", "Admin"], ' +
    '"street": "Calle Mayor 1", "zip": "3001", "joined": "2026-10-14T11:30:00+02:00", ' +
    '"balance": 1234.5, "team": "blue"}';

var
  u: TUser;
  e: EJsonError;
  ports: array of Integer;
  opts: TJsonOptions;
  port: Integer;

begin
  JsonDecode(Text, u);
  WriteLn(u.Id, ' ', u.Name, ' ', Admin in u.Roles, ' ', u.Home.Zip, ' ',
    FormatDateTime('yyyy-mm-dd hh:nn', u.Joined), ' ', u.Balance, ' ', u.Extra);
  if not TryJsonDecode('{"id": 8, "roles": ["Owner"]}', u, e) then
    WriteLn(e.Message);
  WriteLn(u.Id);
  opts := JsonDefaults;
  opts.Merge := True;
  JsonDecode('{"id": 8, "balance": 99.99}', u, opts);
  WriteLn(u.Id, ' ', u.Name, ' ', u.Balance);
  JsonDecode('[8080, 8443]', ports);
  for port in JsonParse('{"http": 80, "https": 443}') do
    Write(port, ' ');
  WriteLn(Length(ports), ' ', ports[1]);
end.
```

prints

```
7 Ana True 3001 2026-10-14 09:30 1234.5 {"team":"blue"}
json: cannot decode "Owner" into TRole: no such member at 1:21 (byte 20) within "/roles/0"
7
8 Ana 99.99
80 443 2 8443
```

`scripts/jsonmodel.py` reads back each of its 150 types' text, reads a
second text into each value with `Merge` and refuses a text with a
member of another kind, as Go's `v2` does, line for line on both
machines; `testdata/jsonbind2` and `jsonbind3` hold the rest, among it a
list 5000 deep read in a new routine and one document read by 16 at
once.

Text is read a token at a time, as Go's `jsontext.Decoder` reads it,
with no document made (1.1.134): the same index as a parse, a window at
a time, the names of the open objects kept to tell a name twice, a
string with no escape taken where it lies in the text, an array
reserved at its length, counted on the index before it is read. Its
errors are a parse's, the first one in the text's order: `check_json`
reads each of its 20421 documents both ways and wants the same error,
place and pointer, or the same value. Reading 20000 records twenty times
takes 0.77 of the time of Go's `v2` and 0.70 of `v1`, 0.80 and 0.73
with `-cpu base` (`scripts/bench/b36unbind`); its peak is 55 MB against
Go's 40, from the size of the data itself (a map of three entries 400
bytes against 265, a short string a block of its own, a slice's
frontier), which P285 to P287 take on.

### Building and transforming

`JsonObject([name, value, ...])` and `JsonArray([value, ...])` make a
document of a list in brackets, an array of const as a call builds it
(1.1.235): an integer, a Boolean, a `Char`, a real, a string, a `Quad`,
a `Currency`, `nil` (null) and a `json` go in as they are, and any other
value with a JSON form (a record, an array, an enumeration, a set, an
object) as `JsonOf` writes it; a member's name is a string or a `Char`.
A list in brackets of strings or reals is no set, and has no type until
something takes it: `JsonEncode(['a', 'b'])` and `JsonOf(['a', 'b'])` are
refused when the program is compiled (1.1.297, P474; they used to stop at
run time, writing the list as a set), and a variable of an array type, or
`JsonEncode(JsonArray(['a', 'b']))`, is the way. A list of `Char`, `Byte` or
enumeration values is a set and is written as one.
`TJsonBuilder` writes one value by value:

```pascal
b := TJsonBuilder.Create;
b.BeginObject;
b.Name('list');
b.BeginArray;
b.Add(10); b.Add('x'); b.AddNull; b.AddNumber('1e3'); b.Add(j);
b.EndArray;
b.EndObject;
doc := b.Done;
```

`Add` takes a string, an integer, a `Double`, a `Boolean` or a `json`,
`AddNumber` a number's text, which is kept as written; `Done` reserves
the document once, at its size, and leaves the builder empty to start
again. A misuse raises `EJsonError`: a member's value with no name, a
name outside an object or after a name, a container closed by the other
kind, `Done` with one open or with no value, two values at the top
level, a name twice in an object (one by one up to 64 members, sorted
past them), a number's text that is no JSON number, a NaN or an
infinity, a string that is not UTF-8 or holds a noncharacter. A builder
is one routine's at a time: a call that finds another running in it
ends the program with `paslang: concurrent json builder use`, as a map
written by two does.

A document never changes, so these make a new one, and the old one is
still there for whoever reads it:

| Word | What it gives |
|---|---|
| `JsonSet(j, path, v)` | `j` with the value at the RFC 6901 pointer `path` made `v`, a `json`, a string, an integer, a `Double` or a `Boolean`: an object's member replaced, or added at its end when it has none; an array's element replaced, `-` appending; `''` the whole value |
| `JsonRemove(j, path)` | `j` without that member or element; the root is none |
| `JsonPatch(j, patch)` | `j` with the operations of the RFC 6902 patch done in turn (`add`, `remove`, `replace`, `move`, `copy`, `test`); one that fails raises `EJsonError` with its number and its place in the patch, `jeTest` for a test |
| `JsonMergePatch(j, patch)` | RFC 7396's merge of `patch` into `j`: a null takes a member out, an object merges, anything else replaces |
| `JsonClone(j)` | `j`'s value as a document of its own, which keeps the one it came from alive no longer |

When you replace a field with a `json` value, the edit copies that
value directly into the new document. It can come from the very field
being replaced. For example, `JsonSet(j, '/body', j['body'][0])` replaces
a nonempty array with its first element and leaves `j` unchanged.
The edit updates the counts and spans of the enclosing containers.
A merge uses a builder with an explicit stack. Both operations work
without recursion. See `testdata/jsonwindow`, `testdata/jsonbuild` and
the examples from RFC 6902 and RFC 7396 in `testdata/jsonmod`.

### Streams

A reader takes a stream's values one by one, and a writer writes them,
as Go's `jsontext.Decoder` and `Encoder` do (1.1.237):

```pascal
r := JsonReader(fd);          { or JsonReader(text), JsonReader(source) }
r.Lines := True;              { NDJSON: a value a line }
while JsonRead(r, rec) do     { rec of any type with a JSON form, or a json }
  Handle(rec);

w := JsonWriter(fd);          { or JsonWriter, of memory; JsonWriter(sink) }
JsonWrite(w, rec);            { the value and a line feed, out at once }
```

| Word | What it does |
|---|---|
| `JsonReader(text)`, `JsonReader(fd)`, `JsonReader(source)` | a reader of a string, of a descriptor, or of a routine value `function: string` that gives the next bytes, `''` at the end |
| `JsonRead(r, x)` | the next value into `x`, a `json` or a variable of any type with a JSON form (decoded as `JsonDecode` decodes); `False` after the last |
| `TryJsonRead(r, x, err)` | the same, its error in `err` instead of raised: `False` with `err` `nil` at the end |
| `r.Lines`, `r.Seq` | NDJSON, a value a line; an RFC 7464 sequence, a value after each RS |
| `r.Ms` | each read's deadline in milliseconds, 0 none: `jeIO` when it passes, and the read can be made again |
| `r.MaxValue` | the longest value a reader of a descriptor or a source keeps, 64 MiB by default: `jeTooLarge` past it |
| `r.Options` | the parse's options; `MaxBytes` is the most the whole stream gives |
| `r.Peek`, `r.Next` | the next token's kind (`jtkEnd`, `jtkNull` … `jtkBeginObject`, `jtkEndArray`), only looked at or read |
| `r.Token`, `r.AsString`, `r.AsNumber` | the scalar last read, as a `json`, a string (a name too), a number's text |
| `r.Value`, `r.Skip` | the next value whole, as a document, or read past |
| `r.Depth`, `r.Offset`, `r.Line`, `r.Column`, `r.Path` | where the reader is: the open containers, the next byte's place, its line and column, the JSON Pointer of the last member or element |
| `JsonWriter`, `JsonWriter(fd)`, `JsonWriter(sink)` | a writer of memory (`w.Text` takes what it wrote), of a descriptor, or of a routine value `function(const S: string): Boolean` that takes the bytes, `False` to stop |
| `JsonWrite(w, x)` | `x`, a `json` or a value of any type with a JSON form, written by its type's encoder straight into the writer's buffer: at the top level a value and a line feed, in a sequence (`w.Seq`) RS before it; inside an array the next element, inside an object the value of the name just written |
| `w.Token(r)` | the token `r` read last, written as it was read, as Go's `Encoder.WriteToken` writes a `Decoder`'s token (1.1.280): `while r.Next <> jtkEnd do w.Token(r)` writes a text again a token at a time; a token `r` read in place goes out as its bytes, and a name twice in an object raises `jeDuplicate` |
| `w.BeginObject`, `w.Name`, `w.Add`, `w.AddNull`, `w.AddNumber`, `w.EndArray`… | a value a token at a time, as `TJsonBuilder`'s words; a name twice in an object, a value with no name, a container closed by the other kind raise `EJsonError` and leave the writer as it was |
| `w.Members(keys, values)` | write pairs from two arrays of strings in order, as successive calls to `w.Name(keys[i])` and `w.Add(values[i])` |
| `w.TakeText(s)` | take the same bytes as `w.Text` into a string variable, reusing its storage when possible |
| `w.Buffered`, `w.Flush`, `w.Ms`, `w.Options` | the bytes out at `Flush` or when the buffer is three quarters full, instead of after each value; a deadline for each write; the indent, `EscapeHtml` and `Canonical` of what comes next |

A memory writer can produce many independent messages. Create it once,
then repeat the following steps for each message.

```pascal
w.BeginObject;
w.Members(['caller', 'callee'], [caller, callee]);
w.Name('duration');
w.Add(seconds);
w.EndObject;
w.TakeText(message);
```

`Members` requires equal lengths. A mismatch raises `jeSyntax` before
writing anything. Two empty arrays do nothing. The writer checks each
name against the whole current object, including names written through
`Name` and `Token`. On error it keeps every successful token. After
a duplicate name you can give another name. After an invalid string
value the name still stands, so use `Add` to supply a corrected value.
The same UTF-8 and I-JSON checks apply as for individual calls.

`TakeText` requires a memory writer with all containers closed. It
includes the final line feed and empties the buffer. A copy of the
previous message keeps its bytes even if the new message has the same
length. A failed call leaves the destination unchanged.

A read that waits parks its routine and leaves the thread to the others,
as any read of paslang's does; a reader of a regular file reads it
straight. Memory is what one value needs: the buffer grows only while a
value does not fit, never past `MaxValue`, and goes back to 64 KiB after
it. A value is given as soon as its last byte comes, so a request and its
answer go back and forth over one connection. The parser reads each
value where it lies, and an error carries its place in the stream: its
`Offset` from the stream's first byte, its line and column, and the
pointer inside the value; among tokens, in Go's Decoder's words, at
its offsets (`[tru]` is invalid character ']' in literal true
(expecting 'e'), `[1,2,]` the comma at the start of a value, 1.1.284).
In NDJSON an error leaves the reader at the
next line, and in a sequence at the next RS, so one bad line costs that
line; in a plain stream, or among tokens, the error stays and every read
raises it again, as Go's `Decoder` keeps its first. A typed read whose
value does not fit the type raises `jeType` (or `jeRange`, `jeMissing`)
at the value's place and goes on after it.

A writer flushes after each value at the top level, as Go's `Encoder`
does, or, `Buffered`, when its 64 KiB are three quarters full and at
`Flush`: one system call for many small values, as a Go `Encoder` over a
`bufio.Writer`. A write that fails raises `EJsonError` of kind `jeIO`,
and what was not written stays; a pipe or a socket whose reader has gone
is `write: broken pipe`, an error the program handles (1.1.236). Neither
a reader nor a writer closes its descriptor. Each is one routine's at a
time, and one that finds another inside it ends the program with
`paslang: concurrent json reader use` (or `writer`). `testdata/jsonstream`
reads texts, pipes and a source that gives a byte at a time, NDJSON and
sequences with their errors, tokens and typed elements, and writes in
every way; `testdata/jsonpark` reads while 32 routines parse, a byte at
a time from pipes and sockets, 2000 requests and answers over Unix
socket pairs and over TCP, a regular file, a reader handed through a
channel and one parked while the collector runs.

`examples/jsonstream.paslang`, a small NDJSON service:

```pascal
{ JSON streams: a service that answers requests over a connection, a
  request and its answer an NDJSON line each. The server reads each
  request into a record as it comes and writes its answer at once; the
  client writes a request and reads its answer; both park while they
  wait. A request that does not fit the record is answered with its
  error, and the server goes on at the next line. }
program jsonstream;

uses
  pasnet;

type
  TRequest = record
    Id: Integer json 'id';
    Op: string json 'op';
    Args: array of Double json 'args';
  end;

  TAnswer = record
    Id: Integer json 'id';
    Value: Double json 'value' omitzero;
    Error: string json 'error' omitempty;
  end;

var
  done: waitgroup;

procedure Serve(Fd: Integer);
var
  r: TJsonReader;
  w: TJsonWriter;
  q: TRequest;
  a: TAnswer;
  e: EJsonError;
  i: Integer;
begin
  r := JsonReader(Fd);
  r.Lines := True;
  w := JsonWriter(Fd);
  while True do
  begin
    q := Default(TRequest);
    a := Default(TAnswer);
    if TryJsonRead(r, q, e) then
    begin
      a.Id := q.Id;
      if q.Op = 'sum' then
        for i := 0 to High(q.Args) do
          a.Value := a.Value + q.Args[i]
      else if (q.Op = 'div') and (Length(q.Args) = 2) and (q.Args[1] <> 0) then
        a.Value := q.Args[0] / q.Args[1]
      else
        a.Error := 'cannot ' + q.Op;
    end
    else if e <> nil then
      a.Error := e.Message
    else
      Break;
    JsonWrite(w, a);
  end;
  TcpClose(Fd);
  done.Done;
end;

var
  client, server: Integer;
  r: TJsonReader;
  w: TJsonWriter;
  a: TAnswer;

procedure Ask(const Request: string);
begin
  JsonWrite(w, JsonParse(Request));
  if JsonRead(r, a) then
    WriteLn(Request, ' -> ', JsonEncode(a));
end;

begin
  if not UnixPair(client, server) then
    Halt(1);
  done.Add(1);
  pas Serve(server);
  w := JsonWriter(client);
  r := JsonReader(client);
  r.Lines := True;
  Ask('{"id":1,"op":"sum","args":[1,2,3.5]}');
  Ask('{"id":2,"op":"div","args":[1,8]}');
  Ask('{"id":3,"op":"div","args":[1,0]}');
  Ask('{"id":"four","op":"sum"}');
  Ask('{"id":5,"op":"sum","args":[]}');
  TcpClose(client);
  done.Wait;
end.
```

prints

```
{"id":1,"op":"sum","args":[1,2,3.5]} -> {"id":1,"value":6.5}
{"id":2,"op":"div","args":[1,8]} -> {"id":2,"value":0.125}
{"id":3,"op":"div","args":[1,0]} -> {"id":3,"error":"cannot div"}
{"id":"four","op":"sum"} -> {"id":0,"error":"json: cannot decode \"four\" into Integer at 4:7 (byte 109) within \"/id\""}
{"id":5,"op":"sum","args":[]} -> {"id":5}
```

### A JSON-RPC service

`examples/jsonrpc.paslang` serves JSON-RPC 2.0 over NDJSON on TCP, a
request and its answer a line each, as the specification says
(jsonrpc.org/specification, `docs/ref/json/jsonrpc-2.0-specification.html`):
one routine a connection reads each request into a record, calls the
method and writes the answer, a record too; a batch gets an array of
answers, a notification none, and the four errors the specification
names come where it says. Its self-test sends the specification's
examples of section 7 from 2000 connections at once and holds every
answer to the one the specification gives (both machines, in make
check):

```pascal
{ JSON-RPC 2.0 over NDJSON on TCP (P210), as its specification says
  (jsonrpc.org/specification): a request and its answer a line each.
  One routine a connection reads each line as it comes (a TJsonReader
  of the socket, Lines), decodes a request into a record, calls the
  method and writes the answer, a record too (a TJsonWriter of the
  socket); a batch, an array of requests, gets an array of answers in
  their order; a notification, a request with no id, none. The methods
  of the specification's examples: subtract, its params by position or
  by name, sum and get_data; its errors: -32700 for a line that is no
  JSON, -32600 for a request that is none, -32601 for a method that is
  not there, -32602 for params that do not fit.

    jsonrpc [port]          serve (4000 by default) until killed
    jsonrpc -selftest [n]   n client routines (2000 by default), each on
                            its own connection sending the examples of
                            the specification's section 7 and checking
                            every answer; prints the totals

  make check runs the self-test on both machines. }
program jsonrpc;

uses pasnet, paslib;

type
  TRequest = record
    Version: string json 'jsonrpc';
    Method: string json 'method';
    Params: json json 'params';
    Id: json json 'id';
  end;

  TNamed = record                 { subtract's params by name }
    Minuend: Double json 'minuend';
    Subtrahend: Double json 'subtrahend';
  end;

  TAnswer = record
    Version: string json 'jsonrpc';
    Value: json json 'result';
    Id: json json 'id';
  end;

  TError = record
    Code: Integer json 'code';
    Message: string json 'message';
  end;

  TFailure = record
    Version: string json 'jsonrpc';
    Error: TError json 'error';
    Id: json json 'id';
  end;

var
  calls, answers, bad: Integer;   { the counters, AtomicAdd from every routine }
  done: WaitGroup;

procedure Fail(var F: TFailure; Code: Integer; const Message: string; Id: json);
begin
  F.Version := '2.0';
  F.Error.Code := Code;
  F.Error.Message := Message;
  F.Id := Id;
end;

{ The answer to the request J: 0 none (a notification), 1 A, 2 F. }
function Respond(J: json; var A: TAnswer; var F: TFailure): Integer;
var
  q: TRequest;
  named: TNamed;
  nums: array of Double;
  e: EJsonError;
  v: json;
  x: Double;
  i: Integer;
  known, fits, notify: Boolean;
begin
  AtomicAdd(@calls, 1);
  if (J.Kind <> jkObject) or not TryJsonDecode(J, q, e) or (q.Version <> '2.0') or
    (q.Method = '') or not (('method' in J) and (J['method'].Kind = jkString)) then
  begin
    Fail(F, -32600, 'Invalid Request', nil);
    Result := 2;
    Exit;
  end;
  notify := not ('id' in J);
  known := True;
  fits := False;
  v := nil;
  if q.Method = 'subtract' then
  begin
    if (q.Params <> nil) and (q.Params.Kind = jkArray) and TryJsonDecode(q.Params, nums, e) and
      (Length(nums) = 2) then
    begin
      v := JsonOf(nums[0] - nums[1]);
      fits := True;
    end
    else if (q.Params <> nil) and (q.Params.Kind = jkObject) and ('minuend' in q.Params) and
      ('subtrahend' in q.Params) and TryJsonDecode(q.Params, named, e) then
    begin
      v := JsonOf(named.Minuend - named.Subtrahend);
      fits := True;
    end;
  end
  else if q.Method = 'sum' then
  begin
    if (q.Params <> nil) and (q.Params.Kind = jkArray) and TryJsonDecode(q.Params, nums, e) then
    begin
      x := 0;
      for i := 0 to High(nums) do
        x := x + nums[i];
      v := JsonOf(x);
      fits := True;
    end;
  end
  else if q.Method = 'get_data' then
  begin
    v := JsonArray(['hello', 5]);
    fits := True;
  end
  else
    known := False;
  if notify then
  begin
    Result := 0;
    Exit;
  end;
  if not known then
  begin
    Fail(F, -32601, 'Method not found', q.Id);
    Result := 2;
  end
  else if not fits then
  begin
    Fail(F, -32602, 'Invalid params', q.Id);
    Result := 2;
  end
  else
  begin
    A.Version := '2.0';
    A.Value := v;
    A.Id := q.Id;
    Result := 1;
  end;
end;

{ One connection: a line read, its answer written, until the peer
  closes. An answer is counted before it is written: its client reads
  it, ends and the self-test prints the totals, and a count after the
  write could come after the print. }
procedure Serve(C: Integer);
var
  r: TJsonReader;
  w: TJsonWriter;
  j: json;
  e: EJsonError;
  a: TAnswer;
  f: TFailure;
  replies: array of json;
  i, n: Integer;
begin
  r := JsonReader(C);
  r.Lines := True;
  w := JsonWriter(C);
  while True do
  begin
    if not TryJsonRead(r, j, e) then
    begin
      if (e = nil) or (e.Kind = jeIO) then
        Break;
      AtomicAdd(@calls, 1);
      Fail(f, -32700, 'Parse error', nil);
      AtomicAdd(@answers, 1);
      JsonWrite(w, f);
      Continue;
    end;
    if (j <> nil) and (j.Kind = jkArray) and (Length(j) > 0) then
    begin
      { a batch: its answers in an array, nothing when every one is a
        notification }
      replies := nil;
      n := 0;
      for i := 0 to Length(j) - 1 do
        case Respond(j[i], a, f) of
          1: begin SetLength(replies, n + 1); replies[n] := JsonOf(a); n := n + 1; end;
          2: begin SetLength(replies, n + 1); replies[n] := JsonOf(f); n := n + 1; end;
        end;
      if n > 0 then
      begin
        AtomicAdd(@answers, 1);
        w.BeginArray;
        for i := 0 to n - 1 do
          w.Add(replies[i]);
        w.EndArray;
      end;
    end
    else
      case Respond(j, a, f) of
        1: begin AtomicAdd(@answers, 1); JsonWrite(w, a); end;
        2: begin AtomicAdd(@answers, 1); JsonWrite(w, f); end;
      end;
  end;
  TcpClose(C);
end;

procedure Listen(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Serve(c);
  end;
end;

const
  { The specification's section 7, each line a request and the answer
    it gets, '' for none; a batch of several lines there is one line
    here, as NDJSON has it. }
  Script: array[0..15, 0..1] of string = (
    ('{"jsonrpc": "2.0", "method": "subtract", "params": [42, 23], "id": 1}',
     '{"jsonrpc": "2.0", "result": 19, "id": 1}'),
    ('{"jsonrpc": "2.0", "method": "subtract", "params": [23, 42], "id": 2}',
     '{"jsonrpc": "2.0", "result": -19, "id": 2}'),
    ('{"jsonrpc": "2.0", "method": "subtract", "params": {"subtrahend": 23, "minuend": 42}, "id": 3}',
     '{"jsonrpc": "2.0", "result": 19, "id": 3}'),
    ('{"jsonrpc": "2.0", "method": "subtract", "params": {"minuend": 42, "subtrahend": 23}, "id": 4}',
     '{"jsonrpc": "2.0", "result": 19, "id": 4}'),
    ('{"jsonrpc": "2.0", "method": "update", "params": [1,2,3,4,5]}', ''),
    ('{"jsonrpc": "2.0", "method": "foobar"}', ''),
    ('{"jsonrpc": "2.0", "method": "foobar", "id": "1"}',
     '{"jsonrpc": "2.0", "error": {"code": -32601, "message": "Method not found"}, "id": "1"}'),
    ('{"jsonrpc": "2.0", "method": "foobar, "params": "bar", "baz]',
     '{"jsonrpc": "2.0", "error": {"code": -32700, "message": "Parse error"}, "id": null}'),
    ('{"jsonrpc": "2.0", "method": 1, "params": "bar"}',
     '{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null}'),
    ('[{"jsonrpc": "2.0", "method": "sum", "params": [1,2,4], "id": "1"}, {"jsonrpc": "2.0", "method"]',
     '{"jsonrpc": "2.0", "error": {"code": -32700, "message": "Parse error"}, "id": null}'),
    ('[]', '{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null}'),
    ('[1]', '[{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null}]'),
    ('[1,2,3]', '[{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null},' +
     '{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null},' +
     '{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null}]'),
    ('[{"jsonrpc": "2.0", "method": "sum", "params": [1,2,4], "id": "1"}, ' +
     '{"jsonrpc": "2.0", "method": "notify_hello", "params": [7]}, ' +
     '{"jsonrpc": "2.0", "method": "subtract", "params": [42,23], "id": "2"}, {"foo": "boo"}, ' +
     '{"jsonrpc": "2.0", "method": "foo.get", "params": {"name": "myself"}, "id": "5"}, ' +
     '{"jsonrpc": "2.0", "method": "get_data", "id": "9"}]',
     '[{"jsonrpc": "2.0", "result": 7, "id": "1"}, {"jsonrpc": "2.0", "result": 19, "id": "2"}, ' +
     '{"jsonrpc": "2.0", "error": {"code": -32600, "message": "Invalid Request"}, "id": null}, ' +
     '{"jsonrpc": "2.0", "error": {"code": -32601, "message": "Method not found"}, "id": "5"}, ' +
     '{"jsonrpc": "2.0", "result": ["hello", 5], "id": "9"}]'),
    ('[{"jsonrpc": "2.0", "method": "notify_sum", "params": [1,2,4]}, ' +
     '{"jsonrpc": "2.0", "method": "notify_hello", "params": [7]}]', ''),
    ('{"jsonrpc": "2.0", "method": "sum", "params": [1.5, 2.5], "id": "last"}',
     '{"jsonrpc": "2.0", "result": 4, "id": "last"}'));

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

{ A client of the self-test: the script on one connection, each answer
  read and held to the one the specification gives, as a value. }
procedure Client(Port: Integer);
var
  c, k: Integer;
  r: TJsonReader;
  got: json;
begin
  c := TcpConnectTo('127.0.0.1', Port);
  if c < 0 then
  begin
    AtomicAdd(@bad, 1);
    done.Done;
    Exit;
  end;
  r := JsonReader(c);
  r.Lines := True;
  for k := 0 to High(Script) do
  begin
    if TcpWrite(c, Script[k, 0] + #10) < 0 then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
    if Script[k, 1] = '' then
      Continue;
    if not JsonRead(r, got) or (got <> JsonParse(Script[k, 1])) then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
  end;
  TcpClose(c);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, lim: Integer;
begin
  lim := RaiseFdLimit;
  if lim < 2 * N + 64 then
    N := (lim - 64) div 2;
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('jsonrpc: cannot listen');
    Halt(1);
  end;
  pas Listen(l);
  done.Add(N);
  for i := 1 to N do
    pas Client(TcpPort(l));
  done.Wait;
  WriteLn(N, ' clients, ', calls, ' calls, ', answers, ' answers, ', bad, ' bad');
  if bad <> 0 then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  port := 4000;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 4000);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('jsonrpc: cannot listen on port ', port);
    Halt(1);
  end;
  WriteLn('jsonrpc: listening on port ', TcpPort(l), ' (JSON-RPC 2.0, a request a line)');
  Listen(l);
end.
```

prints

```
2000 clients, 48000 calls, 26000 answers, 0 bad
```

`examples/httpd` answers `GET /stats.json` with its counters, `JsonOf`
of a record, and its self-test reads them back into the record;
`examples/kvstore` stores json documents as their text and names each
by the SHA-256 of its canonical form (§11).

### Constants

A typed constant of `json` is the text of its value, and the compiler
parses it when it compiles (1.1.238), with the parser `JsonParse` runs:
a constant the program can hold is one `JsonParse` takes, and one it
cannot is an error of the compile, with the parser's words, at its
line and column inside the literal:

```pascal
const
  Defaults: json = '{"retries":3,"hosts":["a","b"]}';
  Nothing: json = nil;                  { null }
```

```
paslangc: json constant: invalid character '}' at start of value within "/a" at 3:19 in prog.paslang
```

The value is made once, before the main block and its class
constructors run (in a unit, its initialization), and read as a
variable; a routine's constant is made once too. A text made of pieces
(`'a' + #10 + 'b'`) is one text, its error placed at the byte of it
when the pieces are not side by side. `JsonParse('...')` of a constant
string is the same: parsed when compiling, made once, the same document
each time it is read, one for each text in a unit; with options, or of
a text that varies, it is the call it was, and its error the program's
(`TryJsonParse` too). A unit's constant in its interface is a program's
through the unit, made by the unit. The compiler links `pasjson` for
this (Regla 15 took Free Pascal out of its build, so the core parser is
the compiler's too): `scripts/check_jsonconst.py` writes every document
of JSONTestSuite, of Go's corpus and of `check_json.py`'s cases as a
constant and holds what the compile takes, makes and refuses, and
where, to `JsonParse` (`testdata/jsonconst`, `testdata/jsonconstbad`,
`testdata/units/jsonconstu`).

### Speed

The text is scanned 64 bytes at a time by the kernel of the processor
(`PasJsonIndex`, P202: AVX2, SSE2 or NEON, §14 and `docs/KERNELS.md`), the
document reserved once at the size the scan counts, and filled a token
at a time, the common strings, integers and literals with no call.
`JsonValid` checks a text in the scan's pass and one more over its
index, with no document; a reader of a text reads a token where it lies
and a writer's `Token` copies such a token as its bytes; a typed decode
undoes a string's escapes in place (P211). A document is written in one
pass into a string that grows. RFC 8785's form sorts an object's names
only when they are not in order already and remembers the order of the
last eight shapes of object it sorted.

On an AMD Ryzen 7 4800H (Zen 2), `scripts/bench/b37json` does each
operation ten times on each file of Go's corpus, against Go 1.27's
`encoding/json/v2`, `jsontext` and `v1`; the median of fifteen
alternating rounds, paslang's time over Go's, from the file where
paslang does best to the one where it does least well (`make bench`
holds each file to its budget, and `scripts/bench/rounds.py b37json`
shows them all):

| Operation | Go's side | -cpu native | -cpu base |
|---|---|---|---|
| parse | v2's `Unmarshal` into `any`, walked | 0.28 to 0.61 | 0.30 to 0.66 |
| parse1 | v1's | 0.15 to 0.49 | 0.17 to 0.41 |
| valid | `jsontext.Value.IsValid` | 0.50 to 0.89 | 0.61 to 0.92 |
| valid1 | v1's `Valid` | 0.66 to 0.87 | 0.72 to 0.94 |
| decode | v2's `Unmarshal` into the file's types | 0.52 to 0.86 | 0.53 to 0.88 |
| decode1 | v1's | 0.42 to 0.73 | 0.42 to 0.74 |
| encode | v2's `Marshal` of them | 0.51 to 0.89 | 0.52 to 0.90 |
| encode1 | v1's | 0.49 to 0.87 | 0.53 to 0.89 |
| compact | v2's `Marshal` of the `any` | 0.24 to 0.50 | 0.24 to 0.54 |
| compact1 | v1's | 0.20 to 0.51 | 0.21 to 0.53 |
| pretty | v2's with `WithIndent` | 0.24 to 0.51 | 0.30 to 0.53 |
| pretty1 | v1's `MarshalIndent` | 0.21 to 0.44 | 0.23 to 0.43 |
| canonical | `jsontext.Value.Canonicalize` | 0.46 to 0.82 | 0.44 to 0.88 |
| build | `jsontext` `Decoder` tokens into an `Encoder` | 0.49 to 0.94 | 0.51 to 0.93 |

## 13. Sync: mutex, rwmutex, waitgroup, cond, once

`examples/sync.paslang`:

```pascal
{ Sync: a mutex with lock, a waitgroup, once, an rwmutex and a cond.
  These types belong to the language and start ready; no uses, no Create. }
program sync;

var
  mu: mutex;
  wg: waitgroup;
  rw: rwmutex;
  init: once;
  ready: cond;
  counter, shared, hits, go, i: Integer;

procedure Worker(K: Integer);
var
  j: Integer;
begin
  for j := 1 to 100 do
    lock mu do                       { held for the statement, then released }
      counter := counter + 1;
  wg.Done;                           { one less routine to wait for }
end;

procedure Setup;
begin
  hits := hits + 1;
end;

procedure Starter(K: Integer);
begin
  once init do                       { one routine runs Setup; the rest wait }
    Setup;
  wg.Done;
end;

procedure Reader(K: Integer);
var
  v: Integer;
begin
  lock rw read do                    { readers share the lock }
    v := shared;
  lock mu do
    counter := counter + v;
  wg.Done;
end;

procedure Waiter(K: Integer);
begin
  mu.Lock;                           { the explicit form of lock }
  while go = 0 do
    ready.Wait(mu);                  { releases mu while parked }
  counter := counter + 1;
  mu.Unlock;
  wg.Done;
end;

begin
  wg.Add(4);
  for i := 1 to 4 do
    pas Worker(i);
  wg.Wait;                           { parks until the four called Done }
  WriteLn(counter);                  { 400 }
  wg.Add(3);
  for i := 1 to 3 do
    pas Starter(i);
  wg.Wait;
  WriteLn(hits, ' ', init.Done);     { 1 1 }
  lock rw do                         { the writer holds it alone }
    shared := 10;
  counter := 0;
  wg.Add(3);
  for i := 1 to 3 do
    pas Reader(i);
  wg.Wait;
  WriteLn(counter);                  { 30 }
  counter := 0;
  wg.Add(2);
  pas Waiter(1);
  pas Waiter(2);
  Sleep(10);
  lock mu do
  begin
    go := 1;
    ready.Broadcast;                 { wake every waiter }
  end;
  wg.Wait;
  WriteLn(counter);                  { 2 }
end.
```

prints

```
400
1 True
30
2
```

The five sync types are reserved words. Their zero value is ready to
use: declare one where you need it, global, local or in a record, and
never create it.

| Type | Size | Methods | Statement |
|------|------|---------|-----------|
| `mutex` | 32 | `Lock`, `Unlock`, `TryLock` | `lock mu do stmt` |
| `rwmutex` | 88 | `Lock`, `Unlock`, `BeginRead`, `EndRead` | `lock rw do stmt`, `lock rw read do stmt` |
| `waitgroup` | 24 | `Add(n)`, `Done`, `Wait` | |
| `cond` | 40 | `Wait(mu)`, `Signal`, `Broadcast` | |
| `once` | 32 | `Done` | `once o do stmt` |

`lock mu do stmt` takes the mutex, runs the statement and releases it on
every way out: the end, `exit`, `break`, `continue` or a `raise`. A
locked routine that must wait parks; the thread goes on running other
routines.

An `rwmutex` admits concurrent readers or one writer. A writer takes
the internal writer mutex, closes reader admission and waits for the
admitted readers to finish. Readers that arrive while admission is
closed park. On `Unlock` the writer reopens admission and wakes parked
readers before releasing the writer mutex. Readers arriving before the
next writer closes admission can also enter. The next writer may enter
once the admitted readers have released their read locks. The scheduler
decides when the awakened routines run.

A `waitgroup` counts routines. Call `Add` before starting them and
`Done` in each. `Wait` parks until the count is zero. A `Done` that takes
the count below zero stops the program with a `paslang:` message and
exit status 1, or is an `ERangeError` where a `try` stands (§19). An
`Unlock` of a mutex
nobody holds always stops it, as in Go. `cond.Wait(mu)` releases the mutex,
parks until `Signal` wakes one waiter or `Broadcast` wakes all, and
takes the mutex again before returning, so always test the condition in
a loop. `Wait` takes a ticket, releases the mutex, and then checks
whether its ticket was notified before parking. `Signal` notifies the
oldest ticket. Rebuild units that contain condition variables with the
matching SDK because the record now has two counters and a queue tail
(P673). `once o do stmt` runs the statement the first time and never
again; routines that arrive while it runs wait for it to finish, and
`o.Done` tells whether it has run.

What a `waitgroup` counts is one `Integer`, moved by an atomic add:
`Add(n)` adds `n`, from any routine, before the routines it counts are
started (an `Add` inside the routine could run after the `Wait`);
`Done` is `Add(-1)`; `Wait` returns at once when the count is zero and
parks otherwise. The call that brings the count to zero wakes every
routine parked in `Wait`, so several may wait on one waitgroup, and a
waitgroup whose count came back to zero is reused with a new `Add`,
once every `Wait` of the use before has come back, as Go's. Before
1.2.388 a `Wait` of the new use could come back early, woken by the
last `Done` of the use before (P585).
The count going below zero, one `Done` too many, stops the program
with `paslang: negative waitgroup counter at line 9` (an `ERangeError`
where a `try` stands); the same for a mutex is `paslang: unlock of an
unlocked mutex at line 9`, which no `try` takes. A `mutex` is not reentrant:
`lock mu do` inside `lock mu do` parks the routine on itself, and with
nothing else to run the program stops with the deadlock message
(§10). `TryLock` never parks: it takes the mutex when it is free and
says whether it did. `examples/pipeline.paslang` (§10) counts the
workers of a pool with a waitgroup.

### A map and routines together

`examples/wordcount.paslang` counts the words of a text with four
routines writing into one shared map. The mutex keeps the writers
apart, the waitgroup ends the wait, and the keys are sorted before
printing because a map walk has no fixed order:

```pascal
{ Word frequencies: a map and pasroutines working together.

  What the program does, step by step:
  1. Fills a slice of six lines of text.
  2. Creates the map freq with New(freq, 64): word -> count, with room
     for 64 words before the table first grows.
  3. Tells the waitgroup wg to expect four Done calls, then starts four
     Worker routines with pas. Each worker takes every fourth line
     (worker K takes the lines K, K + 4, K + 8, ...).
  4. Every worker splits its lines into words and adds one to the count
     of each word in the shared map. The mutex mu lets one writer in at
     a time; a map is not safe for two routines writing at once.
  5. wg.Wait parks the main routine until the four workers have called
     Done. The thread is not blocked: it runs the workers meanwhile.
  6. Prints the number of distinct words, copies the keys into a slice,
     sorts them (a map walks its entries in no fixed order) and prints
     each word with its count.
  7. Reads one count with TryGet and tests one missing word with in.

  Routines:
  - Less(A, B): True when A sorts before B, comparing byte by byte and,
    on a common prefix, by length. Used by the sort; it gives the same
    order as < on strings.
  - CountLine(Line): walks the bytes of Line, cuts each run of non-space
    bytes with Copy, and under lock mu adds one to freq[word]. A missing
    key reads as 0, so the first occurrence needs no special case.
  - Worker(K): calls CountLine on the lines K, K + Workers, K + 2 *
    Workers, ... and then calls wg.Done to say it has finished.
  - The main routine: steps 1 to 7 above, including the insertion sort
    over the key slice.

  The output is the same on every run: the sums do not depend on which
  worker counted which line, and the printing order is the sorted one. }
program wordcount;

const
  Workers = 4;

var
  text: array of string;         { the lines to count }
  freq: map[string] of Integer;  { word -> count, shared by every worker }
  mu: mutex;                     { guards freq; ready without Create }
  wg: waitgroup;                 { counts the running workers }

{ True when A sorts before B, byte by byte. }
function Less(const A, B: string): Boolean;
var
  i, n: Integer;
begin
  n := Length(A);
  if Length(B) < n then
    n := Length(B);
  for i := 1 to n do
    if A[i] <> B[i] then
    begin
      Result := A[i] < B[i];
      Exit;
    end;
  Result := Length(A) < Length(B);
end;

{ Splits a line on spaces and counts each word in the shared map. }
procedure CountLine(const Line: string);
var
  i, start: Integer;
  w: string;
begin
  start := 1;
  for i := 1 to Length(Line) + 1 do
    if (i > Length(Line)) or (Line[i] = ' ') then
    begin
      if i > start then
      begin
        w := Copy(Line, start, i - start);
        lock mu do                { one writer at a time; released after the statement }
          freq[w] := freq[w] + 1; { a missing key reads as 0, so no test is needed }
      end;
      start := i + 1;
    end;
end;

{ Worker K takes the lines K, K + Workers, K + 2 * Workers, ... }
procedure Worker(K: Integer);
var
  i: Integer;
begin
  i := K;
  while i <= High(text) do
  begin
    CountLine(text[i]);
    i := i + Workers;
  end;
  wg.Done;                       { one worker less to wait for }
end;

var
  keys: array of string;
  k, tmp: string;
  i, j, n: Integer;

begin
  SetLength(text, 6);
  text[0] := 'the quick brown fox';
  text[1] := 'jumps over the lazy dog';
  text[2] := 'the dog sleeps';
  text[3] := 'the fox runs';
  text[4] := 'quick quick quick';
  text[5] := 'lazy dog lazy fox';
  New(freq, 64);                 { room for 64 words before the table grows }
  wg.Add(Workers);               { four Done calls are expected }
  for i := 0 to Workers - 1 do
    pas Worker(i);               { each worker is a routine on the scheduler }
  wg.Wait;                       { parks until the count is back to zero }
  WriteLn(Length(freq), ' distinct words');
  SetLength(keys, Length(freq)); { collect the keys, then sort them }
  n := 0;
  for k in freq do
  begin
    keys[n] := k;
    n := n + 1;
  end;
  for i := 1 to n - 1 do         { insertion sort on the key array }
  begin
    tmp := keys[i];
    j := i - 1;
    while (j >= 0) and Less(tmp, keys[j]) do
    begin
      keys[j + 1] := keys[j];
      j := j - 1;
    end;
    keys[j + 1] := tmp;
  end;
  for i := 0 to n - 1 do
    WriteLn(keys[i], ' ', freq[keys[i]]);
  if TryGet(freq, 'the', i) then { read and test in one step }
    WriteLn('the appears ', i, ' times');
  if not ('cat' in freq) then    { in tests membership without inserting }
    WriteLn('no cat');
end.
```

prints

```
10 distinct words
brown 1
dog 3
fox 3
jumps 1
lazy 3
over 1
quick 4
runs 1
sleeps 1
the 4
the appears 4 times
no cat
```

The hint in `New(freq, 64)` is the number of entries the map holds
before its first growth, not a raw slot count. A hint of up to 896
makes one table, which starts at 8 slots (7 entries) and doubles until
seven eighths of it hold the hint; a larger one makes as many tables of
1024 slots as hold it at half load. There is no way to fix a size in
the declaration, as in Go; `New` is the only place, and the map never
shrinks. `Less` in this example compares the bytes by hand; since
strings take `<` (§14), `A < B` gives the same order.

## 14. Strings and hashing

`examples/strings.paslang`:

```pascal
{ Strings are UTF-8 bytes with a 64-bit length: index by byte, walk by
  Unicode scalar, cut with Copy, hash with xxHash. }
program strings;

var
  s, t: string;
  i, n: Integer;
  r: Rune;

begin
  s := 'Pascal';
  WriteLn(Length(s), ' ', Ord(s[1]));            { 6 80: s[1] is the byte P }
  t := '';
  for i := Length(s) downto 1 do
    t := t + Copy(s, i, 1);                       { Copy(s, from, count) }
  WriteLn(t);                                     { lacsaP }
  WriteLn(Copy(s, 1, 3) + '-' + Copy(s, 4, 3));   { Pas-cal }
  s := 'niño';
  WriteLn(Length(s));                             { 5 bytes }
  n := 0;
  for r in s do                                   { 4 Unicode scalars }
    n := n + 1;
  WriteLn(n);
  WriteLn(XxHash32('abc'), ' ', XxHash64('abc', 7) <> 0);   { the reference vector, a seeded hash }
  s := '';
  SetLength(s, 3);                                { size a string, then write bytes }
  s[1] := 'a';
  s[2] := 'b';
  s[3] := 'c';
  WriteLn(s, ' ', s = 'abc');                     { abc 1 }
end.
```

prints

```
6 80
lacsaP
Pas-cal
5
4
852579327 True
abc True
```

A string is a pointer and a 64-bit byte length: no 255 limit, no length
byte in front, no required trailing zero. Assignment copies the pointer
and the length; concatenation allocates a new buffer, except that
`s := s + x` and `s += x` grow `s` where it is when no other variable
holds it: its block keeps room past its length, growing as Go's
`append` grows a slice, and a block past 32 KiB takes the free pages
right after it, so a string built a piece at a time copies itself now
and then, not at every piece (1.1.107; Go's `s += x` copies both every
time, and `strings.Builder` is its way to build one). A loop that adds
a character at a time keeps its counters and its other variables in
registers: the call that grows the block sits after the routine's
body, with the variables stored before it and loaded after it, and a
loop that clears with `FillChar` keeps them there too (1.1.152,
P301). The answer is
always the concatenation's, also when the routines `x` calls change
`s` first. `'ab'#10'c'` is one
string with a newline inside. `s[i]` is a byte, 1-based. `Length` counts
bytes and `for r in s do` walks Unicode scalars. `Copy(s, from, count)`
returns the requested substring. A write through an existing pointer into
the source leaves that copy intact. When a local destination has the same
length as the requested copy, the compiler can refill its existing storage
if it proves that the previous bytes have no remaining observer. Two counted
passes may also transfer an owned string to a private result array and
reuse the displaced buffer on a later pass. A retained string or a published
pointer into its characters keeps its original bytes across replacement.
Taking a character address from the current row of a counted pass still
allows other rows to reuse their buffers. If the row has already been
assigned to a result, taking its address detaches its characters from that
result. Repeated addresses into the same row then refer to that detached
buffer. An address taken before the assignment can still refer to the
bytes held by the result. The compiler preserves that buffer when its slot
is replaced.

When many fresh string copies have lengths near a page boundary, the
allocator can place several copies in one run of heap pages. Each has its
own slot. A pointer to a character keeps that copy alive, and `MemBase`,
`MemSize` and `MemEnd` describe the slot containing the character.
`Length` gives the number of bytes in the string itself.

`SetLength(s, n)` sizes the string.
A string no other variable holds keeps
its block when it gets shorter or keeps its length, as Go's `s[:n]`
does, while it fills more than half of the block, as FPC's
`SetLength` does: shorter, it moves to a block of its own, so a string
holds less than twice its size or 32 bytes (1.1.100). A longer one
gets a new block whose new bytes are zero; a string another variable
holds, a literal or a view is copied first, so the program may write
the result through a pointer (1.1.99). A string of one character made
from a character, by `Copy`, by `+`, by `IntToStr` of a digit or from
JSON takes no memory: it is the runtime's own string of that
character, shared as a literal is, so a write through it copies it first
(1.1.140, as Go's). Strings of fewer than 15 characters share blocks of
16 bytes, as Go's small objects do. `=` and
`<>` compare bytes, 64 at a
time on AVX2 or SSE2 (or NEON) as Go's `memequal` does. `<`, `<=`,
`>` and `>=` compare them byte by byte as well: the first byte that
differs decides, and when one string is a prefix of the other the
shorter one comes first, so a list of names sorts the way you expect.
`IntToStr` and `StrToInt64` of `uses paslib` convert (§16).

`paslib.IntToStrWithPrefix(prefix, value)` builds the prefix and the
signed decimal number in one result string. In optimized builds,
a nonempty literal followed by `+ paslib.IntToStr(value)` uses that
routine when the compiled unit supplies it. With `-inline 0`, the
expression makes the decimal string and then concatenates it.

Pascal's string words are there, as Free Pascal has them (1.1.10):
`Pos(sub, s)` and `Pos(sub, s, from)` give the place from 1 of `sub`
in `s`, 0 when it is not there (a `Char` too); `Insert(src, s, i)` puts
`src` before `s[i]`; `Delete(s, i, n)` takes `n` characters out from
`s[i]`; `Copy(s, i)` is the rest from `s[i]`; `Concat(a, b, ...)` is
`a + b + ...`; `UpCase` and `LowerCase` of a `Char` or of a string
change its ASCII letters; `StringOfChar(c, n)` is `n` times `c`;
`Str(x:w:d, s)` puts in `s` what `Write` would write (an
enumeration's member by its name, padded on the right); and `Val(s, v,
code)` reads a number into `v` (decimal, `$` or `0x` hexadecimal, `%`
binary, `&` octal, blanks first), a real or an enumeration's member,
`code` 0 or the place of the first character it could not read. An
integer is read into its own type: a number past it is an error at the
digit that goes past (`'300'` into a `Byte` is code 3), a minus into an
unsigned type is an error at its place, and a hexadecimal, octal or
binary number may fill the width's pattern (`'$FF'` into an `Int8` is
-1), as Free Pascal 3.3.1's `Val` reads; a subrange's bounds hold in
every base, and a number below a positive one's lowest value is an
error at its last digit. On an error the variable is 0, or its type's
lowest value when 0 is not one of them (Free Pascal leaves it
undefined). Free Pascal 3.2.2 kept the low bits, `'300'` into a `Byte`
44 with code 0, and so did paslang until 1.1.27 (P149). Into a `Single` it reads the nearest `Single`,
rounded once from the digits as Go's `ParseFloat` and paslang's
literals do (Free Pascal reads an `Extended` and rounds that again, so
a number just below the midpoint of two `Single`s can come out one
above); into a `Quad` all its 113 bits (1.1.21, P146; into a `Single` it
was refused, into a `Quad` it went through a `Double`). An
index out of the string does what Free Pascal does: `Insert` at 0
puts in front, `Delete` past the end does nothing, `Copy` from 0
starts at 1. `Pos` searches with the processor's vectors (AVX2, SSE2 or
NEON) for the first byte and compares the rest 64 bytes at a time, as
Go's `strings.Index` does (`docs/KERNELS.md`).

### Regular expressions

Use `RegExpr` to compile a UTF-8 pattern once. A successful
`CompileRegExpr(Pattern, Error)` returns a `TRegExpr` and clears
`Error`. A malformed pattern returns `nil` and an explanation.
The collector owns the expression. Pass it to any number of
pasroutines. Each search keeps its own cursor and captures.

```pascal
program tickets;
uses RegExpr;
var Re: TRegExpr; M: TRegMatch; S, Error: string;
begin
  Re := CompileRegExpr('(?i)^[-*•]\s+(?:ticket|issue)\s+(\d{1,6})$', Error);
  if Re = nil then Halt(1);
  S := '• Ticket 42';
  if Re.Find(S, M) then WriteLn(RegGroup(S, M, 1));
  WriteLn(Re.Replace(S, 'id=$1'));
end.
```

prints

```
42
id=42
```

Pascal passes a backslash through
unchanged. Group zero is the whole match. Each `TRegSpan` has a
one-based byte `Start` and a byte `Count` for `Copy`. A missing
group has `Start = 0`. An empty participating group has a positive
`Start` and `Count = 0`. For example, with `(a)?()` on an empty
string, group one is missing and group two starts at byte one.

| Method | Result |
|---|---|
| `Match(S)` | Boolean search anywhere. Use `\A` and `\z` to require the entire input. |
| `Find(S, M)` | The first start and the first successful alternative there. Returns False and clears M on failure. |
| `FindInto(S, M)` | Same result as `Find`. Reuses the caller’s `TRegMatch` storage when possible. |
| `FindLongest(S, M)` | The longest match at the first start. Ties follow pattern order. |
| `GroupIndex(Name)` | First group with this name, or −1. Use the index with the same expression's match. |
| `FindAll(S)` | A `TRegMatches` slice of nonoverlapping matches, including captures. |
| `Replace(S, Template)` | Replace all matches. Use `$0`, `$1`, `$name` or `${1}x` before a literal x. `$1x` reads the whole name 1x. Unknown or absent groups expand to the empty string. `$$` writes one dollar. |
| `SplitString(S)` | The `TRegStrings` slice between matches. Captured separators are omitted. The language reserves `Split` for trees. |

Each call to `Find` returns independent captures. To reuse a result
buffer in a loop, call `FindInto` with an exclusively owned variable.
Earlier aliases of that slice can see its contents change. Give each
pasroutine its own buffer. A failed search clears the result.

Repeated searches ignore an empty match immediately following a
match and advance a whole character after an empty result. Dot and
bracket classes consume one Unicode scalar. A malformed input byte
acts as U+FFFD. Malformed UTF-8 in the pattern is an error.

The grammar follows Go's `regexp`. It includes concatenation,
alternation, `(...)`, `(?:...)`, `(?P<name>...)` and `(?<name>...)`.
Use `*`, `+`, `?`, `{n}`, `{n,}` or `{n,m}`. Add `?` for a lazy
repeat. Counted bounds and nested count products cannot exceed
1,000. Options include Unicode simple case folding (`i`), line
anchors (`m`), dot including newline (`s`) and inverted greed (`U`).
Write `(?is)` to change options or `(?i-s:...)` to scope them.
By default `^` and `$` refer to the start and end of the text.

The word tests `\b` and `\B` use ASCII letters, digits and underscore.
`\d`, `\w`, `\s` and their uppercase complements follow Go's ASCII
definitions. In particular `\s` includes space, tab, LF, CR and form
feed. For non-ASCII letters use `\pL`. POSIX classes such as
`[[:digit:]]`, Unicode categories and scripts such as `\p{Greek}`
and `\P{Lu}`, hex and octal escapes and `\Q...\E` are supported.
Lookaround and backreferences are rejected at compilation.

For a fixed pattern the ordered automaton takes linear time in
the input plus the output size. Each instruction runs at most once
at a character boundary within one search. For overlapping failed
suffixes in repeated searches, a local bitmap avoids repeating
work after two input lengths. This can take one bit per byte per
instruction. A single search needs only the program's state queues
and capture storage. Limit input and output sizes when serving
untrusted data. See `testdata/regexprtest.paslang` for examples.

### String digests

The hash words take a string and give its digest as a string of bytes
(`Hex(s)` writes any string as lowercase hex): `Md5`, `Sha1`, `Sha224`,
`Sha256`, `Sha384`, `Sha512`, `Sha3_224`, `Sha3_256`, `Sha3_384` and
`Sha3_512`, and `HmacMd5(key, msg)`, `HmacSha1`, `HmacSha224`,
`HmacSha256`, `HmacSha384` and `HmacSha512` (RFC 2104). The checksums
give an `Integer`: `Crc32(s)` (Ethernet's and zlib's polynomial),
`Crc32c(s)` (Castagnoli), `Adler32(s)`, each with an optional second
argument, the value so far, to go on from (`Crc32(b, Crc32(a))` is
`Crc32(a + b)`; Adler-32 starts from 1); `Fnv1a32(s)` and `Fnv1a64(s)`;
`Murmur3(s)` and `Murmur3(s, seed)` (MurmurHash3, 32 bits); and
`SipHash(s, k0, k1)` (SipHash-2-4 under a 128-bit key in two words).
The 64-bit words print negative when their top bit is set, as `XxHash64`
does. `MerkleRoot(leaves)`, `MerkleProof(leaves, i)` and
`MerkleCheck(leaf, i, n, proof, root)` are the Merkle tree of RFC 9162
on `Sha256`. Each algorithm is written as its standard writes it, in
the core unit `pashash`, and SHA-1, SHA-256, SHA-512 and the CRCs also
have a body on the processor's own instructions (SHA-NI, SSE4.2's
`crc32`, PCLMULQDQ on amd64; FEAT_SHA1, FEAT_SHA256, FEAT_SHA512,
FEAT_CRC32 on arm64) that the program calls when it is compiled for a
processor that has them (`-cpu`, §22, and `docs/KERNELS.md`).

`examples/hashes.paslang`:

```pascal
{ The hash words on one text: digests as strings of bytes that Hex
  writes out, an HMAC under a key, the checksums in one piece and in
  two, a keyed SipHash, and a Merkle tree of five leaves with an
  inclusion proof that is checked, then refused for a changed leaf. }
program hashes;

var
  text, key, root, proof: string;
  leaves, one: array of string;
  i: Integer;

begin
  text := 'The quick brown fox jumps over the lazy dog';
  WriteLn(Hex(Sha256(text)));
  WriteLn(Hex(Sha1(text)), ' ', Length(Sha1(text)));      { 20 bytes, 40 hex digits }
  WriteLn(Hex(Md5(text)), ' ', Length(Md5(text)));        { 16 }
  WriteLn(Length(Sha512(text)), ' ', Length(Sha3_512(text)), ' ', Length(Hex(Sha384(text))));   { 64 64 96 }
  key := 'secret';
  WriteLn(Hex(HmacSha256(key, text)));
  WriteLn(Crc32(text), ' ', Crc32c(text), ' ', Adler32(text));
  WriteLn(Crc32(Copy(text, 21, 23), Crc32(Copy(text, 1, 20))) = Crc32(text), ' ',
    Adler32(Copy(text, 21, 23), Adler32(Copy(text, 1, 20))) = Adler32(text));   { 1 1: in two pieces }
  WriteLn(SipHash(text, $0706050403020100, $0f0e0d0c0b0a0908));   { under a 128-bit key }
  WriteLn(Fnv1a32(text), ' ', Murmur3(text, 42));
  SetLength(leaves, 5);
  for i := 0 to 4 do
    leaves[i] := 'entry ' + Chr(Ord('0') + i);
  root := MerkleRoot(leaves);
  WriteLn(Hex(root));
  proof := MerkleProof(leaves, 2);                          { the siblings from the leaf up }
  WriteLn(Length(proof) div 32);                            { 3 }
  WriteLn(MerkleCheck(leaves[2], 2, 5, proof, root), ' ',
    MerkleCheck('entry x', 2, 5, proof, root), ' ',
    MerkleCheck(leaves[2], 3, 5, proof, root));             { 1 0 0 }
  SetLength(one, 1);
  one[0] := leaves[0];
  WriteLn(Hex(MerkleRoot(one)) = Hex(Sha256(Char(0) + 'entry 0')));   { 1: a leaf is SHA-256 of 0x00 and the entry }
end.
```

prints

```
d7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592
2fd4e1c67a2d28fced849ee1bb76e7391b93eb12 20
9e107d9d372bb6826bd81d3542a419d6 16
64 64 96
54cd5b827c0ec938fa072a29b177469c843317b095591dc846767aa338bac600
1095738169 576848900 1541148634
True True
5919806912997584868
76545936 880582914
7caa345dbd892a66454d6c6512ea3c3ea3f0d3ec21be3fc2e2375705fd38f672
3
True False False
True
```

A digest is as long as its standard says: `Md5` 16 bytes, `Sha1` 20,
`Sha224` and `Sha3_224` 28, `Sha256` and `Sha3_256` 32, `Sha384` and
`Sha3_384` 48, `Sha512` and `Sha3_512` 64, and an HMAC as long as its
hash. `Hex` gives two lowercase digits per byte, so a `Sha256` prints
as 64 characters, and `Hex('')` is `''`.

Which body a word calls is fixed by `-cpu` through these features:
`Sha1` and `HmacSha1` by `sha1`; `Sha224`, `Sha256`, `HmacSha224`,
`HmacSha256` and the three Merkle words by `sha2` (on amd64 both are
SHA-NI's `sha`, and the SHA-NI rounds also use SSSE3 and SSE4.1, so
there they need `ssse3` and `sse41` too, as Go's gates say: `-cpu sha`
alone keeps the Pascal rounds); `Sha384`, `Sha512`, `HmacSha384` and `HmacSha512` by
`sha512`, which amd64 never has, so there the Pascal rounds serve;
`Crc32c` by `sse42` on amd64 and `crc32` on arm64; `Crc32` by `pclmul`
and `sse41` together on amd64 (the folding takes a message of 64 bytes
or more, sixteen at a time, and the table finishes the tail) and by
`crc32` on arm64. `Md5`, `HmacMd5`, the SHA-3 words, `Adler32`,
`Fnv1a32`, `Fnv1a64`, `Murmur3`, `SipHash` and `Hex` have one body.
`-cpu base`, and a program compiled across (arm64 from an amd64
machine) with no `-cpu`, call the Pascal bodies everywhere; the bytes are the same
either way (`make check` runs `testdata/hash1` both ways, on both
machines).

`SipHash`'s key is its 16 bytes as two little-endian words, so the
paper's key `00 01 … 0f` is `SipHash(s, $0706050403020100,
$0f0e0d0c0b0a0908)`.

The Merkle words are RFC 9162, 2.1, on `Sha256`: a leaf's hash is
`Sha256` of the byte 0 and the entry, a node's `Sha256` of the byte 1
and its two children, the left child covering the largest power of two
of leaves below the count, and the tree of no leaves is `Sha256('')`.
The leaves are a slice of strings. `MerkleProof(leaves, i)` is the
proof of leaf `i`: the hashes of the siblings from the leaf up, 32
bytes each, in one string (the proof of the only leaf is `''`); an `i`
outside the leaves stops the program with `paslang: merkle index at
line 9` (an `ERangeError` where a `try` stands, §19).
`MerkleCheck(leaf, i, n, proof, root)` walks the proof up from the leaf
(RFC 9162, 2.1.3.2) and is `False` for an `i` outside `0..n-1`, a proof
whose length is not a multiple of 32, or one that does not reach
`root`: the wrong entry and the wrong index both fail.

`XxHash32(s)`, `XxHash64(s)` and `XxHash3(s)` hash the bytes of a
string with xxHash; an optional second argument is the seed.
`XxHash32('abc')` is 852579327, the reference vector of the algorithm.
`XxHash3` is XXH3 with 64 bits, the reference's `XXH3_64bits_withSeed`
and the fastest of the three: a string of up to 16 bytes costs a read
or two and a multiply, a long one goes 64 bytes at a time through vector
registers (AVX2 when the program is compiled for it, SSE2 otherwise;
NEON on arm64), about 2.3 ns for 16 bytes and 75 GB/s for a megabyte on the
machine it was measured on. `XxHash64` and `XxHash3` return all 64 bits
in an `Integer`, so a hash with the top bit set prints negative.

### Hashing a byte range

Use `Crc32c(p, n [, crc])`, `XxHash3(p, n [, seed])` or
`XxHash64(p, n [, seed])` to read a buffer in place. These calls take
a `Pointer` or a typed pointer and an `Integer` count **in bytes**.
The optional initial value defaults to zero. Each result is the same
`Integer` as for a string containing exactly those bytes, including
embedded zeros. Only CRC-32C can continue a previous checksum. The
xxHash seed selects a new hash.

```pascal
program blockcheck;
var
  b: array[0..8] of Byte;
  i, crc: Integer;
begin
  for i := 0 to 8 do b[i] := Byte(49 + i);
  crc := Crc32c(@b[0], 4);
  crc := Crc32c(@b[4], 5, crc);
  WriteLn(crc, ' ', Crc32c(@b, 9));  { 3808858755 3808858755 }
  WriteLn(XxHash3(@b, 9, 7) = XxHash3('123456789', 7));
end.
```

The functions borrow the range only during the call. They require
no alignment, string header, preceding byte, terminator or input copy.
Read-only mappings are valid. Keep all `n` bytes readable and unchanged
until the call returns, including while another routine runs. Keep the
mapping open or the backing object alive. The caller must know its size.
A pointer alone cannot establish that an address is mapped.

A zero count reads nothing and permits `nil`. A negative count or a
range past the last machine address raises `ERangeError`. A positive
count with `nil` raises `EArgumentNilException`. Use `SysUtils` and
`try ... except` to catch these errors. The compiler rejects raw ranges
in `safe` code and constant reads beyond an object of known extent.

### The algorithms

All the words here accept string data. The three range forms above
use the same algorithms and processor selection. A digest
comes back as a string of raw bytes, a checksum or a fast hash as an
`Integer`. The words are reserved (§21): no routine or variable of a
program takes their names.

| Word | Algorithm | Gives | Takes | On the processor (`-cpu`) | Use it for |
|---|---|---|---|---|---|
| `Md5(s)` | MD5, RFC 1321: 64-byte blocks, 64 steps of 32-bit words | 16 bytes | a string | the Pascal rounds | fingerprints in old formats; never for security, collisions are cheap |
| `Sha1(s)` | SHA-1, FIPS 180-4: 64-byte blocks, 80 rounds | 20 bytes | a string | SHA-NI with SSSE3 and SSE4.1 (`sha1 ssse3 sse41`); FEAT_SHA1 | identifiers in the style of git; not for signatures, collisions have been made |
| `Sha224(s)`, `Sha256(s)` | SHA-2, FIPS 180-4: 64-byte blocks, 64 rounds | 28, 32 bytes | a string | SHA-NI with SSSE3 and SSE4.1 (`sha2 ssse3 sse41`); FEAT_SHA256 | the standard choice for integrity and signatures |
| `Sha384(s)`, `Sha512(s)` | SHA-2, FIPS 180-4: 128-byte blocks, 80 rounds of 64-bit words | 48, 64 bytes | a string | FEAT_SHA512 (`sha512`, arm64); Pascal on amd64 | the same, faster on long messages in software |
| `Sha3_224(s)` … `Sha3_512(s)` | SHA-3, FIPS 202: Keccak-f[1600], 24 rounds of a 200-byte sponge | 28 to 64 bytes | a string | the Pascal rounds | when a second family beside SHA-2 is wanted |
| `HmacMd5(key, msg)`, `HmacSha1`, `HmacSha224`, `HmacSha256`, `HmacSha384`, `HmacSha512` | HMAC, RFC 2104, over that hash | as long as its hash | two strings | as its hash | authenticating a message with a shared secret |
| `Pbkdf2HmacSha1(password, salt, iterations, keyLen)`, `Pbkdf2HmacSha256(...)` | PBKDF2, RFC 8018 §5.2, with explicit HMAC-SHA1 or HMAC-SHA256 | `keyLen` raw bytes, or an empty invalid result | two byte strings and two positive integers | as its hash | interoperable password-based key derivation |
| `Crc32(s)`, `Crc32(s, sofar)` | CRC-32 of IEEE 802.3, polynomial `$EDB88320` reflected; zlib, gzip, PNG | 0 to 2³²-1 | a string, the value so far | PCLMULQDQ folding from 64 bytes (`pclmul` and `sse41`); FEAT_CRC32 | detecting errors; the formats that use it |
| `Crc32c(s)`, `Crc32c(s, sofar)` | CRC-32C of Castagnoli, RFC 3720, polynomial `$82F63B78` reflected; iSCSI, ext4, the store's log | 0 to 2³²-1 | the same | SSE4.2 `crc32`, three chains at once (`sse42`); FEAT_CRC32 | detecting errors, fastest of the checksums (33 GB/s on a Ryzen 9 5950X) |
| `Adler32(s)`, `Adler32(s, sofar)` | Adler-32, RFC 1950 | 0 to 2³²-1 | the same, from 1 | eight bytes a step in 64-bit lanes, no instruction set (1.2.347) | zlib streams |
| `Fnv1a32(s)`, `Fnv1a64(s)` | FNV-1a, 32 and 64 bits | an `Integer`, all its bits | a string | the Pascal loop | small tables, short keys, no seed |
| `Murmur3(s)`, `Murmur3(s, seed)` | MurmurHash3, x86 variant, 32 bits | 0 to 2³²-1 | a string, a seed | the Pascal rounds | hashing that other systems must reproduce |
| `SipHash(s, k0, k1)` | SipHash-2-4, a 128-bit key in two words | 64 bits in an `Integer` | a string, the key | the Pascal rounds | hash tables that an attacker must not flood |
| `XxHash32(s)`, `XxHash64(s)`, `XxHash3(s)`, each with an optional seed | xxHash: XXH32, XXH64 and XXH3 with 64 bits | 32 or 64 bits in an `Integer` | a string, a seed | XXH3's long path in AVX2 or SSE2, NEON on arm64 (`avx2`) | the map's own hash; the fastest here |
| `MerkleRoot(leaves)`, `MerkleProof(leaves, i)`, `MerkleCheck(leaf, i, n, proof, root)` | the Merkle tree of RFC 9162 on SHA-256 | 32 bytes; the siblings, 32 bytes each; a `Boolean` | a slice of strings; an index | `sha2` | the integrity of a list and a proof that an entry is in it |
| `Hex(s)` | | two lowercase digits per byte | any string | | printing a digest or any bytes |

SHA-2, SHA-3 and an HMAC over them are cryptographic: nobody makes two
texts with one digest. MD5 and SHA-1 were, and are not any more; keep
them for the formats that need them. The checksums and the fast hashes
(CRC, Adler-32, FNV, MurmurHash3, xxHash) are for speed and error
detection alone: a single byte changed changes them, but a text with a
chosen value is easy to make. SipHash sits between: fast, and safe as a
table's hash while its key is secret. A word with a body on the
processor's instructions and one in Pascal gives the same bytes from
both (`make check` runs `testdata/hash1` both ways on both machines);
the choice is made when the program is compiled (`-cpu`, §22).

### Password-based derived keys

`Pbkdf2HmacSha1(password, salt, iterations, keyLen)` and
`Pbkdf2HmacSha256(password, salt, iterations, keyLen)` implement RFC 8018
§5.2 and return exactly `keyLen` raw bytes. Both inputs are byte strings:
empty strings, NUL and bytes outside UTF-8 are preserved, with no text
normalization or trailing-NUL convention. `Hex` displays a derived key.

An invalid parameter returns `''`, with no partial key: `iterations` and
`keyLen` must be positive, and the derived length cannot exceed
`(2^32-1)*20` for SHA-1 or `(2^32-1)*32` for SHA-256. These checks precede
allocation. The SHA message-length bounds also apply: the password may
have at most `2^61-1` bytes, and the salt at most `2^61-69`, accounting for
the 64-byte inner pad and four-byte block counter. Allocation failure
follows the runtime's allocation contract; it is not an invalid-parameter
result. The function does not change either input.

The iteration count has no additional policy ceiling within positive
`Integer`. It controls CPU work and is not a deadline or cancellation
argument. Applications select acceptable costs before accepting untrusted
parameters. The normalized HMAC key and both pad states are prepared once;
the derivation retains a salted inner state and uses bounded U/T storage.
Its SHA backend is selected at compile time using the same `-cpu` features
as `Sha1` or `Sha256`, including their base paths. No external runtime
library, global scratch state or extra scheduler is used. Returned keys
and temporary buffers are ordinary managed memory; secure erasure is not
promised.

### Hashing anything

The words take a string because a string is any bytes with a length.
The ways to get one:

- A text is one already, and `Char(65)` where a string goes is the
  one-byte string `'A'`, so `Sha1(Char(65))` is `Sha1('A')`.
- The bytes of a static array: `SetLength(s, n); Move(a, s[1], n)`; of
  a slice of bytes, `Move(sl[0], s[1], Length(sl))`.
- The bytes of a record: `SetLength(s, SizeOf(r))` and a loop over
  `PByte(@r)` into `s[i]`, padding included; the padding is zero, a
  local's as a global's, since every variable starts as zero (§3).
- A file: `ReadFile(path, data)` of `uses paslib` gives its whole
  content, `Sha256(data)` its digest; a file of hundreds of megabytes
  is one string, since a string is only bounded by memory.
- A stream in pieces: `Crc32`, `Crc32c` and `Adler32` go on from the
  value so far (`Crc32(part, crc)`), so a file read a block at a time
  gets the checksum of the whole. A digest goes in pieces too
  (1.1.259, P440): `Sha256Begin(st)` on a `THashState` variable,
  `Sha256Update(st, part)` for each piece of any size, `Sha256Final(st)`
  for the digest, which is the one `Sha256` gives the pieces joined; the
  same words for `Md5`, `Sha1`, `Sha224`, `Sha384` and `Sha512` (`Begin`,
  `Update`, `Final` after the name). A piece is held up to a block and
  the whole blocks go straight to the digest's kernel, so a file read
  4 KiB at a time is hashed in the memory of one block and costs what
  the whole-message word costs; `Begin` again starts another digest on
  the same variable. The state is a record of 216 bytes: copy it to
  fork a digest. HMAC and SHA-3 go in pieces the same way (1.2.302,
  P443): `HmacSha256Begin(st, key)` on a `THmacState` variable,
  `HmacSha256Update(st, part)` and `HmacSha256Final(st)` for the MAC,
  which is the one `HmacSha256(key, msg)` gives the pieces joined, and
  the same for `HmacMd5`, `HmacSha1`, `HmacSha224`, `HmacSha384` and
  `HmacSha512`; `Sha3_256Begin(st)` on a `TSha3State` variable,
  `Sha3_256Update` and `Sha3_256Final`, and the same for `Sha3_224`,
  `Sha3_384` and `Sha3_512`. `Final` leaves the state as it was, as Go's
  `Sum` does, so more can be fed after it; `Begin` again starts another.
  The key is read once, at `Begin`, and the state holds the key's two
  pads, a record of 352 bytes; the SHA-3 state is 360 bytes.
- A key: `HmacSha256(key, msg)` for authentication, `SipHash(s, k0,
  k1)` for a table; a seed: `Murmur3(s, seed)`, `XxHash3(s, seed)`.

Compare two digests with `=`, keep one as the string it is, print it
with `Hex`. A digest of the same bytes is the same on both machines,
compiled for any processor.

`examples/digest.paslang`:

```pascal
{ Hashing anything: a text and one character, the bytes of an array
  and of a record, a file, a checksum carried on in pieces, a keyed
  hash, the seeded fast hashes, and digests compared with published
  vectors. }
program digest;

uses paslib;

type
  THeader = record
    Magic: Int32;
    Kind: Byte;
  end;

var
  a: array[0..3] of Byte;
  h: THeader;                        { a global: its padding bytes are zero }
  s, part, data: string;
  i, crc: Integer;
  p: PByte;

begin
  WriteLn(Hex(Sha256('abc')));       { the FIPS 180-4 vector }
  WriteLn(Hex(Md5('')), ' ', Sha1(Char(65)) = Sha1('A'));
  a[0] := 1;
  a[1] := 2;
  a[2] := 3;
  a[3] := 4;
  SetLength(s, 4);
  Move(a, s[1], 4);                  { the array's bytes as a string }
  WriteLn(Hex(s), ' ', Crc32(s) = Crc32(#1#2#3#4));
  h.Magic := $50534C50;
  h.Kind := 6;
  SetLength(s, SizeOf(h));
  p := PByte(@h);
  for i := 1 to SizeOf(h) do
    s[i] := Char(p[i - 1]);          { a record's bytes, padding included }
  WriteLn(SizeOf(h), ' ', Hex(s), ' ', Hex(Sha256(s)));
  WriteFile(ParamStr(0) + '.txt', 'The quick brown fox jumps over the lazy dog');
  if ReadFile(ParamStr(0) + '.txt', data) then
    WriteLn(Length(data), ' ', Hex(Sha1(data)));   { the classic SHA-1 vector }
  crc := 0;                          { a stream in pieces: the value so far goes on }
  for i := 1 to 4 do
  begin
    part := Copy(data, (i - 1) * 11 + 1, 11);
    crc := Crc32(part, crc);
  end;
  WriteLn(crc = Crc32(data), ' ', Adler32('dog', Adler32(Copy(data, 1, 40))) = Adler32(data));
  WriteLn(Hex(HmacSha256('key', data)));            { the RFC 2104 example everyone quotes }
  WriteLn(XxHash3(data), ' ', XxHash3(data, 42), ' ', Murmur3(data, 42), ' ', Fnv1a32(data));
  WriteLn(Sha256(data) = Sha256(Copy(data, 1, 20) + Copy(data, 21, 100)), ' ', Length(Sha3_512(data)));
end.
```

prints

```
ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
d41d8cd98f00b204e9800998ecf8427e True
01020304 True
8 504c535006000000 ac351f88495f7ba75c401072992ff57efcad618790b0a30ac0a0e788bc2fa3af
43 2fd4e1c67a2d28fced849ee1bb76e7391b93eb12
True True
f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8
-3567667132247329947 -5430228705035387610 880582914 76545936
True 64
```

The numbers printed are the published vectors: `Sha256('abc')` and
`Md5('')` of FIPS 180-4 and RFC 1321, the SHA-1 of the fox and the
HMAC-SHA256 under `key` of RFC 2104's examples.

### How the words are made

The algorithms live in the core unit `pashash` (the xxHash words are
the runtime's own, in assembly, since the map hashes with XXH3), which
every program links without `uses` (§16). `scripts/hashgen.py` writes that unit from
one template: each algorithm in Pascal with its rounds written out (the
only loop is over the blocks), and for SHA-1, SHA-256, SHA-512 and the
CRCs a second body in `asm amd64` and `asm arm64` after Go's assembly
and the processor manuals. A word with a kernel is exported twice,
`XxxCpu` and `XxxBase`; the compiler calls one of them by the processor
the program is compiled for, and the program tests nothing at run time
(`docs/KERNELS.md`). The reserved names are the parser's
(`InitReserved` in `src/compiler/pasparse.paslang`), and
`testdata/hash1` checks every digest, HMAC and checksum word against
Python's `hashlib`, `hmac` and `zlib` and the reference definitions
(`scripts/hashmodel.py`), `testdata/tree1` the Merkle words, and
`testdata/xxh32`, `xxh64` and `xxh3` the xxHash ones.
Adding an algorithm is the recipe in `docs/KERNELS.md`.

## 15. Reals and the calculation set

`examples/maths.paslang`:

```pascal
{ Real numbers and the calculation set. }
program maths;

var
  x: Real;

begin
  x := 2;
  WriteLn(Sqrt(x));                  { 1.414214 }
  WriteLn(Sin(0), ' ', Cos(0));      { 0.0 1.0 }
  WriteLn(Exp(0), ' ', Ln(1));       { 1.0 0.0 }
  WriteLn(Exp(1));                   { 2.718282 }
  WriteLn(Power(2, 10));             { 1024.0 }
  WriteLn(Floor(2.7), ' ', Ceil(2.1), ' ', Round(2.5), ' ', Trunc(2.7));   { 2 3 2 2 }
  WriteLn(Min(3, 9), ' ', Max(3, 9));   { 3 9 }
  WriteLn(Pi);                       { 3.141593 }
  WriteLn(Hypot(3, 4));              { 5.0 }
  WriteLn(10 / 4, ' ', 10 div 4, ' ', 10 mod 4);   { 2.5 2 2 }
end.
```

prints

```
1.414214
0.0 1.0
1.0 0.0
2.718282
1024.0
2 3 2 2
3 9
3.141593
5.0
2.5 2 2
```

The calculation set is the FPC Math family. Each routine takes an
integer or a real where a real goes (the integer becomes that real) and
gives a `Double`, unless the table says otherwise; angles are radians.
A value outside a routine's domain stops the program with a message and
its line, `paslang: sqrt domain at line 4`, rather than returning NaN;
the last column names the message. A result too big for a `Double` is
an infinity (`Exp(1000)` is `+Inf`), not a stop. There is no `Random`;
`pasrand` has random numbers (§17).

`Sin`, `Cos`, `Exp`, `Ln` and `ArcTan` are computed as Go's `math` package
computes them (the core unit `pasmath`, P538): `Exp`, `Ln` and `ArcTan`
come within one unit in the last place of the correctly rounded value on
every argument tried (50,000 to 60,000 of each, against Python's `math`),
and so do `Sin` and `Cos` for an argument of magnitude below 2^29, about
5.4e8 (90,000 sines and 70,000 cosines tried below it). Past 2^29 the
reduction is
Go's Payne and Hanek, and a result near a zero of the function can be some
hundreds of units off (the worst seen is 1813). The series these
replaced were off by sixteen units or more for half of the sines and
cosines tried, by 701 units for `Exp(-689)`, by fifteen million for
`Ln(0.99994)`, and `Ln` of a number below 2.2e-308 stopped with
`ln domain`.

`Tan`, `Sinh`, `Cosh`, `Tanh`, `ArcSinh`, `ArcCosh`, `ArcTanh`, `LnXP1` and `Power` are Go's
algorithms too (P539: `tan.go`, `sinh.go`, `tanh.go`, `asinh.go`, `acosh.go`, `atanh.go`,
`log1p.go` and `pow.go`). `Tan`, `ArcSinh`, `ArcCosh`, `ArcTanh` and `LnXP1` give Go's bits; `Sinh`,
`Cosh`, `Tanh` and `Power` call `Exp`, and Go's `Exp` on amd64 is assembly, so they are within
a unit in the last place of Go's, and the bits of Go's on arm64. Each is within one unit of the
correctly rounded value on every argument tried (`Power`: within seven, as Go's is; `Tan` near
a pole of the tangent is off by what Go's is). What they replaced lost the digits of a small
argument: `Sinh(1e-10)` and `LnXP1(1e-10)` had eight digits right, `ArcTanh(1e-5)` ten, and
`Power(2, 0.5)` and its kin were off by up to 149 units. The arguments for which these stop
(`ArcCosh` below 1, `ArcTanh` of magnitude 1 or more, `LnXP1` of -1 or less, `Power` of a
base not above zero with an exponent that is not an integer) are the same, and
`Power(-0.0, 3)` is `-0.0`, as in Go.

| Routine | Gives | Stops on (message) |
|---|---|---|
| `Abs(x)`, `Sqr(x)` | the absolute value, the square: of an integer an `Integer`, which wraps (`Abs` of the lowest `Integer` is itself), of a real a real of its type | |
| `Sqrt(x)` | the square root; `Sqrt(-0)` is -0, of a NaN a NaN | below 0 (`sqrt domain`) |
| `Sin(x)`, `Cos(x)`, `Tan(x)` | sine, cosine, tangent; of an infinity or a NaN, a NaN (1.0.136; they gave 0.0) | |
| `Cot(x)`, `Sec(x)`, `Csc(x)` | 1/tan, 1/cos, 1/sin; an infinity where the divisor is 0 (`Cot(0)`, `Csc(0)`) | |
| `ArcSin(x)`, `ArcCos(x)` | in -π/2..π/2, in 0..π | outside -1..1 (`arcsin domain`, `arccos domain`) |
| `ArcTan(x)` | in -π/2..π/2 | |
| `ArcTan2(y, x)` | the angle of the point (x, y), in -π..π, in every quadrant; `ArcTan2(0, 0)` is 0 | |
| `ArcCot(x)` | π/2 - `ArcTan(x)` | |
| `ArcSec(x)`, `ArcCsc(x)` | `ArcCos(1/x)`, `ArcSin(1/x)` | \|x\| below 1 (`arcsec domain`, `arccsc domain`) |
| `Sinh(x)`, `Cosh(x)`, `Tanh(x)` | the hyperbolic functions; `Tanh` is ±1 from \|x\| ≥ 20 | |
| `ArcSinh(x)` | the inverse of `Sinh`, odd | |
| `ArcCosh(x)` | the inverse of `Cosh`, 0 or more | below 1 (`arccosh domain`) |
| `ArcTanh(x)` | the inverse of `Tanh` | outside -1 < x < 1 (`arctanh domain`) |
| `Ln(x)`, `Log10(x)`, `Log2(x)` | the logarithm to base e, 10, 2 | 0 or below (`ln domain`, `log domain`) |
| `LogN(base, x)` | the logarithm of `x` to `base` | a base or an `x` of 0 or below, a base of 1 (`log domain`) |
| `LnXP1(x)` | ln(1 + x), accurate for a small `x` | `1 + x` of 0 or below (`lnxp1 domain`) |
| `Exp(x)` | e to the `x` | |
| `Power(base, e)` | `base` to the `e`; `Power(x, 0)` is 1, `Power(0, -1)` +Inf, and a negative base with a whole exponent works (`Power(-2, 3)` is -8) | a negative base with an exponent that is not whole (`power domain`) |
| `Hypot(x, y)` | √(x² + y²) | |
| `Fma(a, b, c)` | `a * b + c` rounded once (IEEE 754 fusedMultiplyAdd), where `a * b + c` rounds the product and then the sum: `Fma(0.1, 10, -1)` is 2⁻⁵⁴ and `0.1 * 10 - 1` is 0. Three `Single`s give a `Single`, anything else a `Double` (an integer converts). One instruction (`VFMADD213SD` or `VFMADD213SS`, `FMADD`) where the compiled CPU target has it, which is every arm64 and amd64 with FMA; otherwise the exact portable kernel is selected while compiling, without a runtime feature test | |
| `Ldexp(x, p)` | x × 2^p; `p` is an `Integer`, a real is a compile error | |
| `Poly(x, a)` | a[0] + a[1]·x + a[2]·x² + …, by Horner; `a` is an `array of Real` | |
| `Int(x)`, `Frac(x)` | the whole part toward zero, and the rest with x's sign: `Int(-2.75)` is -2.0, `Frac(-2.75)` -0.75 | |
| `Trunc(x)`, `Round(x)`, `Floor(x)`, `Ceil(x)` | an `Integer`: toward zero, to the nearest with a tie to even, toward -∞, toward +∞ | a NaN, an infinity or a value no `Integer` holds (`real out of integer range`, §3) |
| `Min(a, b)`, `Max(a, b)` | the smaller, the larger: of two integers an `Integer`, of two reals a real; an integer with a real is a compile error | |
| `Odd(n)` | a `Boolean`, the low bit of an integer; a real is a compile error | |
| `IsNan(x)`, `IsInfinite(x)` | a `Boolean`: x is a NaN; x is +Inf or -Inf | |
| `Pi` | π, written `Pi` or `Pi()`; a constant that takes the real type it meets, all 113 bits in a `Quad` | |

`Fma` follows the CPU target at its source location, including `{$CPU}`
overrides. A local amd64 base call selects `PasFmaSoft` or `PasFmaSoftS`
even when other routines link an optimized core object. With `uses pasnum`,
ordinary calls and routine values of `PasFma` or `PasFmaS` follow the target
of the selected separately compiled unit object. Explicit `PasFmaSoft` and
`PasFmaSoftS` remain portable. The exact software and hardware paths preserve
round-to-nearest, ties-to-even fused results, including signed zero and
subnormal cases.

`Single` is IEEE binary32, 4 bytes, worked out in 32 bits like Go's
`float32`. A `Single` with a `Single` stays `Single`; with a `Double` it
widens, exactly, and the work is in `Double`. The type that is asked for
decides, as for integers: a `Single` variable, parameter or result wants
a `Single`. A `Double` becomes a `Single` only through `Single(x)`,
rounded to the nearest (a tie to even); `s := d` does not compile. A
constant rounds once, from its digits, and one out of `Single`'s range
is a compile error. `Abs`, `Sqr`, `Sqrt`, `Min` and `Max` of `Single`s
are `Single`s; the rest of the calculation set works in `Double`.

`examples/single.paslang`:

```pascal
{ Single is IEEE binary32: worked out in 32 bits, widened exactly with a
  Double, and made from a Double only through Single(x). }
program single;

var
  s, t: Single;
  d: Double;

begin
  s := 0.1;                         { the nearest binary32 to 0.1 }
  d := 0.1;                         { the nearest binary64 }
  WriteLn(s:0:10, ' ', d:0:10);
  t := s * 3;                       { Single work, rounded to 32 bits }
  WriteLn(t:0:10);
  d := s;                           { widening is exact }
  WriteLn(d:0:12);
  s := Single(1 / 3);               { a Double becomes a Single only when written }
  WriteLn(s:0:10, ' ', SizeOf(s), ' ', SizeOf(d));
  WriteLn(Sqrt(s):0:8, ' ', Abs(-s):0:8);
end.
```

prints

```
0.1000000015 0.1000000000
0.3000000119
0.100000001490
0.3333333433 4 8
0.57735026 0.33333334
```

`Quad` is IEEE binary128: 16 bytes, a 113-bit significand (about 34
decimal digits) and an exponent from about 6.5e-4966 to 1.19e4932. No
machine paslang runs on has it in hardware, so it is worked out in
software, with integer instructions only: a `Quad` gives the same bits
on amd64 and arm64, and costs a call for each operation. A `Quad` meets
any number: an `Integer`, a `Double` and a `Single` widen to it exactly,
and the work is in `Quad`; a context that wants a `Quad` works its
expression out in `Quad` (`q := d * d` multiplies the two doubles as
Quads). A literal is read from its digits, rounded once, and `Pi` gives
all 113 bits. A `Quad` becomes a `Double` or a `Single` only through
`Double(q)` or `Single(q)`, rounded once, and an `Integer` only through
`Trunc`, `Round`, `Floor` or `Ceil`, which stop the program on a value no
`Integer` holds. `+`, `-`, `*`, `/`, the comparisons (a NaN is ordered
with nothing), `Abs`, `Sqr`, `Sqrt` (below 0 it stops), `Int`, `Frac`,
`Min`, `Max`, `Inc` and `Dec` take a `Quad`; the rest of the calculation
set does not, and says so: write `Double(q)` for it. `WriteLn`
prints a `Quad` exactly, with `q:w:d` for more decimals than six. A
named constant is worked out in `Quad` too, so `const Third = 1 / 3`
has all 113 bits when a `Quad` takes it, in its unit or in another; a
typed constant and a default value can be `Quad`; a `Quad` field lies on
16 bytes, as C's `_Float128` does, and gdb shows a `Quad` local by its
value. An operation is a call into `pasquad`: about 70 cycles for a
sum, 60 for a product, 200 for a quotient and 1,300 for a square root on
the machine they were measured on (1.0.122), where a `Double` takes a
few (docs/QUAD.md).

`examples/quad.paslang`:

```pascal
{ Quad is IEEE binary128: 113 bits of significand, about 34 digits, the
  same bits on every machine. A literal is read from its digits, a
  Double or an integer widens exactly, and a Quad becomes a Double only
  through Double(x). }
program quad;

var
  q, third: Quad;
  d: Double;

begin
  q := 0.1;                          { the nearest binary128 to 0.1 }
  d := 0.1;                          { the nearest binary64 }
  WriteLn(q:0:40);
  WriteLn(d:0:40);
  third := Quad(1) / 3;
  WriteLn(third:0:36);
  WriteLn(Sqrt(Quad(2)):0:34);
  WriteLn(Quad(Pi):0:34);            { Pi to all 113 bits }
  q := 9223372036854775807;
  WriteLn(q + 1:0:0);                { past Integer, still exact }
  d := Double(third);                { rounded once, to 53 bits }
  WriteLn(d:0:20);
  WriteLn(Trunc(third * 100), ' ', Round(Quad(2.5)), ' ', third < 0.34);
  WriteLn(SizeOf(Quad));
end.
```

prints

```
0.1000000000000000000000000000000000048148
0.1000000000000000055511151231257827021182
0.333333333333333333333333333333333317
1.4142135623730950488016887242096980
3.1415926535897932384626433832795028
9223372036854775808
0.33333333333333331483
33 2 True
16
```

## 16. The core library and pasnet

Eleven units, the core, are compiled into `build/` (and `build/a64/`
for arm64) by `make`, for the base processor (`-cpu base`, so the
installed units serve a program compiled for any processor) and again
for a level (P143), and installed beside the compiler by `make
install`. Every program links them without `uses`:

- `pasobject` declares `TObject`, the root of every class, and the
  routines the class words call: the name, the parent and the size a
  class's method table carries (§7); `PasUncaught` writes the line of
  an exception object nobody handled (§9).
- `pasroutines` implements `mutex`, `rwmutex`, `waitgroup`, `cond` and
  `once`, the `lock` and `once` statements, `Goid`, `NumGoroutine`,
  `Yield` and `ReadLn`. It is Pascal over the park and wake words of the
  scheduler (§19).
- `pasnum` reads and writes numbers as text (P200). One scanner reads
  a number with Pascal's grammar or JSON's (RFC 8259), eight digits at a
  time where eight are there; its value is the nearest `Double` or
  `Single`, rounded once, by Go's conversion (the unrounded scaling of
  `internal/strconv`, and an exact decimal of 800 digits when more than
  19 digits matter), or, for an integer literal, an `Int64` or a
  `QWord`, exact or refused. It writes the fewest digits that read back
  as a real, in JSON's and ECMAScript's form (`1e+21`, `1.5e-7`, `-0`),
  and an integer, two digits at a time, into a buffer the caller gives.
  It allocates nothing and reads nothing past the text it is given.
  `Val`, `StrToFloat`, the compiler's real literals and `pasfmt` go
  through it.
- `pasfmt` writes and reads reals for `Write`, `WriteLn` and `x:w:d`
  (1.0.79): a real printed exactly, a literal read as the nearest double.
- `passtr` is the string words (§14): `Pos`, `Insert`, `Delete`,
  `UpCase`, `StringOfChar`, `Val`'s reading of a number, with their
  kernels.
- `pasmap` implements `map[K] of V`: a Swiss table in Pascal, a
  directory of tables of at most 1024 slots that split (§11).
- `pashash` is the hash words (§14): every algorithm in Pascal with its
  rounds written out and, for SHA-1, SHA-256, SHA-512 and the CRCs, a
  second body on the processor's instructions; `Hex`; the Merkle words.
- `pastree` implements `tree[K] of V`, `tree of K`, `heap of T` and
  the `store` (§11); it names `pashash` for the log's CRC.
- `pasheap` is the heap's slow paths and the collector (§19).
- `pasquad` is the arithmetic of `Quad`, in software (§15).
- `pasjson` is JSON's scans (P202), the first part of JSON in the
  language: the structural scan of a text, 64 bytes a block after
  simdjson's stage 1, which writes the index of the places a parser
  reads (every quote, every comma, colon, bracket and brace and the
  first byte of every other scalar outside a string, every escaping
  backslash and control byte inside one) and counts what the document
  holds; and the escape finder, the first byte of a string that JSON
  writes escaped. Each has a kernel per machine (AVX2, SSE2, NEON) and
  its Pascal body, chosen when the unit is built (docs/KERNELS.md).

The names of `pasobject`, `pasroutines`, `pasfmt`, `passtr`, `pashash`
and `pastree` are every program's, as those of a unit in `uses` are;
`pasnum`, `pasmap`, `pasheap`, `pasquad` and `pasjson` are only linked
(`uses pasnum`, `uses pasquad` or `uses pasjson` brings its names in).
Their
routines are there for the compiler, and a program may call them too:

| Unit | Routine | What it does |
|---|---|---|
| `pasroutines` | `PasMutexLock(m)`, `PasMutexUnlock(m)`, `PasMutexTryLock(m): Boolean` | `m.Lock`, `m.Unlock`, `m.TryLock` of a `mutex`, whose record is `TPasMutex` |
| `pasroutines` | `PasRWLock(r)`, `PasRWUnlock(r)`, `PasRWBeginRead(r)`, `PasRWEndRead(r)` | the methods of an `rwmutex` (`TPasRWMutex`) |
| `pasroutines` | `PasWaitGroupAdd(w, n)`, `PasWaitGroupDone(w)`, `PasWaitGroupWait(w)` | those of a `waitgroup` (`TPasWaitGroup`) |
| `pasroutines` | `PasCondWait(c, m)`, `PasCondSignal(c)`, `PasCondBroadcast(c)` | those of a `cond` (`TPasCond`) |
| `pasroutines` | `PasOnceBegin(o): Boolean`, `PasOnceEnd(o)`, `PasOnceDone(o): Boolean` | `once o do stmt` is `if PasOnceBegin(o) then` the statement, then `PasOnceEnd(o)`; `PasOnceDone` is `o.Done` (`TPasOnce`) |
| `pasroutines` | `PasReadLn(Dest: Pointer)`, `PasReadLnFed(line, fed)`, `PasEof: Boolean` | `ReadLn(s)`: one line of standard input into the string at `Dest`; `ReadLn(s, fed)`; `Eof` |
| `pasroutines` | `PasIoRetry(answer, fd, ev, deadline): Boolean`, `PasIoDeadline(ms)`, `PasIoRead(fd, buf, n, deadline)`, `PasIoWrite(fd, buf, n, deadline)` | the one loop of I/O that parks: whether to make a system call again after its answer (EINTR at once, EAGAIN after parking until `fd` is ready or the deadline passes), a deadline `ms` from now, one read and one write through it. On the first EAGAIN a read without a deadline may give queued work one turn and try once more before parking. |
| `pasroutines` | `PasNetRead(fd, max, dest)`, `PasNetWrite(fd, p, n)` | `NetRead(fd, max, s)` and `NetWrite(fd, s)` |
| `pasfmt` | `PasFmtReal(x, w, d): string` | `x:w:d` as text, `d` decimals padded to `w` columns; a `d` below 0 is `WriteLn`'s own form, up to 6 decimals |
| `pasfmt` | `PasFmtInt(v, w): string`, `PasFmtStr(s, w): string` | an integer, a string, padded to `w` columns |
| `pasfmt` | `PasParseReal(s, out bits): Boolean` | the double nearest the text `s`, its 64 bits into the `Int64` `bits`; `False` when `s` is not a number |
| `pasfmt` | `PasParseSingle(s, out bits): Boolean` | the single nearest the text, its bits in the low 32 |
| `pasfmt` | `PasF64ToF32(b)`, `PasF32ToF64(b)` | the bits of a double rounded to the nearest single, of a single widened to a double |
| `pasfmt` | `PasParseQuad(s, out lo, hi): Boolean`, `PasFmtQuad(lo, hi, w, d): string` | a `Quad`'s two words from text, and to text as `PasFmtReal` |
| `pasnum` | `PasNumScan(p, n, json, out sc): Boolean` | reads the number at the start of the `n` bytes at `p`, with Pascal's grammar or, with `json`, RFC 8259's, into a `TPasNumScan`: its first 19 significant digits (`Mant`), their power of ten (`Exp10`), how many significant digits it has, whether one past the 19th was dropped, its sign, whether it is an integer literal, and the bytes it takes (`Len`); `False` when the text does not start with a number, `Len` then the offset of the byte that stops it |
| `pasnum` | `PasNumF64(p, sc, out bits): Boolean`, `PasNumF32` | the double or single nearest the number `sc` read from the text at `p`, rounded once; `False` past the largest, `bits` then the infinity of its sign |
| `pasnum` | `PasNumI64(p, sc, out v): Boolean`, `PasNumU64` | an integer literal as an `Int64` or a `QWord` (in the `Int64`'s bits); `False` for `1.0`, `1e2` or a value that does not fit |
| `pasnum` | `PasNumAppendF64(p, bits): Integer`, `PasNumAppendF32`, `PasNumAppendInt(p, v)`, `PasNumAppendUint` | writes at `p` (`PasNumTextMax`, 32 bytes, are enough) the fewest digits that read back as the double or single with those bits, as JSON and ECMAScript lay them out, or the integer; the bytes written |
| `passtr` | `PasStrView(p, n): string` | the `n` bytes at `p` as a string with no copy, after a byte with the shared mark (§6) |
| `passtr` | `PasFindByteCpu(p, n, c): Integer`, `PasFindByteBase`, `PasCompareByteCpu(a, b, n): Integer`, `PasCompareByteBase` | `IndexByte` and `CompareByte` on each processor's kernels (`PasIndexByteCpu`, `PasCmpByteCpu` and their base bodies, which take any length in one call), given at most 64 KiB a call, so the routine can be stopped between two; a shorter run goes to the kernel at once (1.1.120, P270) |
| `passtr` | `PasUtf8Valid(p, n, ijson): Integer` | whether the `n` bytes at `p` are UTF-8 (RFC 3629): -1 when they are, else the place from 0 of the first byte of the first sequence that is not, as Python's strict decoder gives it; with `ijson` a noncharacter is refused too (U+FDD0 to U+FDEF and the last two of each plane, I-JSON, RFC 7493 2.1). AVX2 or NEON 64 bytes at a time by simdjson's lookup4, the base SSE2's ASCII skip with Go's automaton (1.1.117, P201); nothing past `p[n-1]` is read, and the kernel gets at most 64 KiB a call, so a routine validating a large text can be stopped between two (1.1.119, P269) |
| `passtr` | `PasUtf8Start(st, ijson)`, `PasUtf8Feed(st, p, n): Integer`, `PasUtf8End(st): Integer` | the same in pieces, a sequence a piece cuts waiting for the next: `Feed` -1 while all is right, else the place in the whole; `End` the place of a sequence left open |
| `passtr` | `PasUtf8Plain(p, n, ijson, out pend)`, `PasUtf8BlocksCpu`, `PasUtf8BlocksBase` | the reference byte by byte (a sequence the end cuts is `pend` bytes, not an error) and the two kernels over blocks of 64 bytes, which take any number of blocks in one call where `PasUtf8Valid` and `PasUtf8Feed` give them 1024 at most (64 KiB); the tests hold them to the reference |
| `pasjson` | `PasJsonScanStart(st)`, `PasJsonIndex(p, n, st, idx, off): Integer` | the structural scan of the `n` bytes at `p`, whose first is at `off` in the text: the places from the start of the text, as `UInt32`, of every quote, of every comma, colon, bracket and brace and the first byte of every other scalar outside a string, and of every escaping backslash and control byte inside one, into `idx` (room for `n + 8`), and how many; the `TPasJsonScan` `st` carries whether the next byte is escaped, whether a string is open and whether a scalar goes on, and counts the values and member names (`Nodes`), the scalars that are not strings (`Scalars`) and the bytes of the strings from their opening quote and of the other scalars (`Bytes`). The text ends as if spaces followed it; nothing past `p[n-1]` is read (1.1.118, P202) |
| `pasjson` | `PasJsonIndexBlocks(p, nblocks, st, idx, off)`, `PasJsonIndexCpu`, `PasJsonIndexBase`, `PasJsonIndexPlain(p, n, st, idx, off)` | the same over whole blocks of 64 bytes, for a text that goes on (room for `64 * nblocks + 8`); the two kernels, which take any number of blocks in one call where `PasJsonIndexBlocks` gives them 1024 at most (64 KiB), so the routine can be stopped between two; and the reference byte by byte, which the tests hold them to |
| `pasjson` | `PasJsonEscIndex(p, n, html): Integer`, `PasJsonEscIndexCpu`, `PasJsonEscIndexBase`, `PasJsonEscIndexPlain` | the place from 0 of the first of the `n` bytes at `p` that JSON writes escaped (a quote, a backslash, a byte below 20h and, with `html`, `&`, `<` and `>`), -1 when there is none; the kernels read aligned blocks, which never cross a page, and `PasJsonEscIndex` gives them at most 64 KiB a call (1.1.120, P270) |
| `pashash` | `PasHex(s)`, `PasMd5(s)`, `PasSha3(s, bits)`, `PasAdler32(s, adler)`, `PasFnv1a32(s)`, `PasFnv1a64(s)`, `PasMurmur3(s, seed)`, `PasSipHash(s, k0, k1)` | the bodies of `Hex`, `Md5`, `Sha3_*`, `Adler32`, `Fnv1a32`, `Fnv1a64`, `Murmur3` and `SipHash`, one each |
| `pashash` | `PasSha1Cpu(s)`, `PasSha1Base(s)`, and the same pairs for `Sha224`, `Sha256`, `Sha384`, `Sha512`; `PasHmacCpu(alg, key, msg)`, `PasHmacBase` (alg 0 MD5, 1 SHA-1, 2 SHA-224, 3 SHA-256, 4 SHA-384, 5 SHA-512); `PasCrc32Cpu(s, crc)`, `PasCrc32Base`, `PasCrc32cCpu`, `PasCrc32cBase`; `PasMerkleRootCpu(leaves)`, `PasMerkleRootBase`, `PasMerkleProofCpu(leaves, i)`, `PasMerkleProofBase`, `PasMerkleCheckCpu(leaf, i, n, proof, root)`, `PasMerkleCheckBase` | the two bodies of each word, the `Cpu` one on the processor's instructions and the `Base` one in Pascal; the compiler calls one by `-cpu` (§22), a program that calls `Cpu` itself answers for the processor it runs on |
| `pastree` | `PasTreeNew`, `PasTreeGet`, `PasTreePut`, `PasTreeDelete`, `PasTreeClear`, `PasTreeStep`, `PasTreeBound`, `PasTreeRank`, `PasTreeKeyAt`, `PasTreePop`, `PasTreeSplit`, `PasTreeJoin`, `PasHeapNew`, `PasHeapPush`, `PasHeapPop`, `PasHeapLow`, `PasHeapEmpty` | the tree and heap words, taking the compiler's descriptor of the type (key kind and sizes) and keys by address: written for the compiler, not for a program, which has `t[k]`, `Push` and the rest |
| `pastree` | `PasStoreOpen(path): Pointer`, `PasStorePut(db, k, v)`, `PasStoreGet(db, k): string`, `PasStoreHas(db, k): Boolean`, `PasStoreDelete(db, k)`, `PasStoreSync(db)`, `PasStoreClose(db)`, `PasStoreAbandon(db)` | the store words; `k in db` is `PasStoreHas` |

```
ok := PasParseReal('0.5', bits);       { True; bits = $3FE0000000000000 }
s := PasFmtReal(3.14159, 8, 2);        { '    3.14' }
```

With `uses pasnum`, a number is read where it lies and written into a
buffer, as a JSON reader and writer do:

```
t := '[1.5e-7,42]';
if PasNumScan(@t[2], Length(t) - 1, True, sc) then   { sc.Len = 6: the comma ends it }
  if PasNumF64(@t[2], sc, bits) then                  { bits = 1.5e-7's, in range }
    n := PasNumAppendF64(@buf[0], bits);               { buf = '1.5e-7', n = 6 }
```

With `uses pasjson`, a text is scanned for the places of its values:

```
t := '{"a":[1,"x\"y"]}';
PasJsonScanStart(st);
k := PasJsonIndex(@t[1], Length(t), st, @idx[0], 0);
{ k = 12: 0 1 3 4 5 6 7 8 10 13 14 15, the brace, the quotes of "a",
  the colon, the bracket, the 1, the comma, the quotes of the string and
  its backslash, the closing bracket and brace; st.Nodes = 5 (the
  object, "a", the array, 1 and the string), st.Bytes = 8 }
```

A missing core unit stops the compile with a message that names it:
`the core unit pasheap is missing (build/pasheap.pi)` for every program,
`map needs the core unit pasmap (build/pasmap.pi)`, `sync types need the
core unit pasroutines (build/pasroutines.pi)` and `Write of a real or a
width needs the core unit pasfmt`.

### Sockets with pasnet

`uses pasnet` gives sockets, in Pascal over `Syscall` and the epoll
parking of the runtime:

```
TcpListen(port)  TcpPort(fd)  TcpAccept(fd)  TcpConnect(host, port)
TcpRead(fd, max)  TcpWrite(fd, data)  TcpClose(fd)
TcpListen6  TcpConnect6  TcpAccept6  TcpReadDeadline(fd, max, ms)
UdpBind  UdpPort  UdpSend  UdpRecv  UdpClose
```

Port 0 asks the kernel for a free port and `TcpPort` tells which one.
`TcpConnect` and `UdpSend` read their host as `TcpConnectTo` and
`UdpSendTo` do, a dotted quad, an IPv6 literal or a name, and answer -1
for one they cannot use (1.1.300); they ended the program on anything
but digits and dots.
`TcpReadDeadline` returns an empty string when the timer fires first.
`TcpRead` and `TcpReadDeadline` give up to `max` bytes in one call, all
that have come when fewer have, into the string's own block (1.3.8, P629:
they stopped at 65536 and 512, bounds they did not say); 1 GiB at most,
as every read. `UdpRecv` gives one datagram, 65536 bytes at most. A
routine that waits on a socket parks; the thread serves other routines.
The bytes `TcpRead` gives are an ordinary string, which the collector
gives back when nothing holds it.

**Servers (1.1.1).** A host is a dotted quad, an IPv6 literal (`::1`,
`fe80::1`, `::ffff:1.2.3.4`, with or without brackets) or a name,
which `Resolve(name)` turns into a dotted quad by /etc/hosts and then
the first nameserver of /etc/resolv.conf over UDP (`localhost` is
`127.0.0.1`; `''` when nothing knows it). It asks as Go's resolver does
(1.1.299): each question takes an id from the kernel's randomness, goes
over a socket connected to the nameserver, and every datagram that is
not the response to it (its id, its question's type, class and name,
the letters without regard to case) is ignored until the try's two
seconds run out; a response, with an answer or with none, ends it. A
host that is no domain name (letters, digits, hyphens and underscores
in labels of 1 to 63, not digits and dots alone) is no host and goes to
no nameserver, as in Go. `ResolveVia(name, server, port, ms)` asks the
nameserver it names,
within `ms` milliseconds. `HostToV4(s, ip)`,
`HostToV6(s, a)` (16 bytes), `V4ToStr`, `V6ToStr` (the longest run of
zeros as `::`, a mapped address as `::ffff:a.b.c.d`) and `IsV6Text`
read and write them.

| Word | What it does |
|---|---|
| `TcpListenAt(host, port, backlog)` | a listener at `host` of either family (`''`, `0.0.0.0` or `::` for every address; on `::` IPv4 connections come too), `SO_REUSEADDR` and `TCP_NODELAY` set, the backlog 4096 when 0 or less; `NetAccept` and `TcpAccept` park on it |
| `TcpReserve(fd, count)` | Ask Linux to grow the process descriptor table through slot `fd + count` before starting workers. Keep the listener open during the call. A temporary close-on-exec duplicate is closed immediately. No slot stays occupied and the open-file limit stays unchanged. Returns zero or a negative errno. On failure the server can still accept connections within its limits. |
| `TcpConnectTo(host, port)` | a connection to a literal of either family or a name, parking while it is made as Go's `connect` waits: a spurious wake or an interrupted call waits on, a refused or unreachable one fails; -1 when it fails |
| `TcpConnectToMs(host, port, ms)` | the same within `ms` milliseconds of the call, the name's resolution included, as Go's `Dialer.Timeout` bounds both, else -1; 0 or less is a deadline already past, as `WaitMs` takes it (Go's `Timeout` of 0 is no limit, which here is `TcpConnectTo`) (1.1.102) |
| `TcpPeer(fd)`, `TcpLocal(fd)` | the two ends as `host:port`, `[host]:port` for IPv6; `''` on an error |
| `TcpShutdown(fd, how)` | no more reading (0), no more writing (1: the peer reads the end of the stream), both (2) |
| `TcpKeepAlive(fd, on)` | the kernel's keep-alive probes |
| `TcpTuneKeepAlive(fd, idleSec, intervalSec, count)` | set idle time and interval (1 to 32767 seconds each), probe count (1 to 127), then enable keepalive on this socket. Returns 0 or a negative errno. Earlier options can remain set on failure |
| `TcpOutQueue(fd)` | Linux SIOCOUTQ on an established TCP socket, in bytes, or a negative errno |
| `SockBuffers(fd, recv, send)` | the kernel's buffers of a socket, TCP or UDP, 0 leaves one alone; a datagram server under load wants megabytes |
| `TcpReadLineDeadline(fd, ms, buf, line)` | Read a line as below with one deadline for all waits. Zero or negative milliseconds allow only immediately available input. A timeout returns False, moves any partial line into `line` and clears `buf`. Subsequent reads have their own deadlines. |
| `TcpReadLine(fd, buf, line)` | a line without its LF and a CR before it, from the string `buf` the caller keeps for the connection, reading more into it as needed; False at the end of the stream with what was left in `line` |
| `TcpReadN(fd, n, buf, data)` | exactly `n` bytes, from `buf` first; False at the end of the stream |
| `UdpBindAt(host, port)` | a datagram socket at `host` of either family |
| `UdpSendTo(fd, host, port, data)` | a datagram of up to 65507 bytes to a literal or a name |
| `UdpDestination(host, port, dest)` | fill a `TUdpDestination` once for a fixed peer. Use it only on success. Resolve again to pick up address changes |
| `UdpSendPacket(fd, dest, data)` | send to a prepared destination. Returns the byte count or a negative error. Rejects more than 65507 bytes with -90 |
| `UdpRecvInto(fd, buf, capacity, ms)` | receive into caller storage and return the original datagram length, even when it exceeds capacity. Poll once for `ms <= 0`. Returns -110 on timeout or another negative error on failure |
| `UdpRecvFrom(fd, max, host, port)` | a datagram and its sender, parking until one comes: `host` a dotted quad or an IPv6 address without brackets, an empty datagram `''` with its sender; `UdpSend` and `UdpRecv` take datagrams of up to 65536 bytes too |
| `UdpRecvFromMs(fd, max, ms, host, port)` | the same within `ms` milliseconds, else `''` with `host` `''`: a client of a lossy protocol asks again (one body with `UdpRecvFrom` since 1.1.101) |
| `RaiseFdLimit` | the descriptor limit raised to what the system allows (the hard limit): the new soft limit. A server of tens of thousands of connections calls it first |
| `DnsQueryA(name, id)`, `DnsAnswerA(msg, id)` | a question for an A record and the first A of its answer as a dotted quad (`''` when none or the id differs) |
| `DnsQuestionName(msg)`, `DnsReplyA(query, ip4, ttl)`, `DnsReplyNx(query)` | what a server needs: the name asked, an answer with one A record, no such name |

**Unix-domain sockets (1.1.1).** A path, or an abstract name when it
starts with `@` (no file is made). The runtime's words serve a Unix
stream socket as they serve TCP: `NetAccept`, `NetRead`, `NetWrite`,
`TcpRead`, `TcpWrite`, `TcpReadLine`, `TcpReadN`, `TcpShutdown` and
`TcpClose` take its descriptor.

| Word | What it does |
|---|---|
| `UnixListen(path)` | a listening stream socket at `path`, the file there removed first; `UnixAccept(fd)` (or `TcpAccept`) parks for a connection |
| `UnixConnect(path)` | a connection to the socket at `path`; while the listener's backlog is full the routine parks a moment and tries again |
| `UnixConnectMs(path, ms)` | attempt a connection and bound backlog retries in milliseconds. Returns a descriptor or -1 |
| `UnixBind(path)`, `UnixSendTo(fd, path, data)`, `UnixRecvFrom(fd, max, from)` | datagrams: a socket at `path` (`''` for one without a name), a datagram to a path, a datagram with its sender's name |
| `UnixPair(a, b)` | two stream sockets joined to each other in this process, a routine at each end |
| `UnixPeer(fd, pid, uid, group)` | the process, user and group at the other end of a stream socket (`SO_PEERCRED`) |
| `UnixSendFd(fd, passed, data)`, `UnixRecvFd(fd, max, passed)` | a descriptor along with a message (`SCM_RIGHTS`): the receiver gets its own descriptor for the same open file |
| `UnixClose(fd)`, `UnixUnlink(path)` | the descriptor closed as `NetClose` closes it, its waiters woken; the socket file removed |
| `WaitAny(fds, ev, ms)` | the first of the slice `fds` ready for `ev` (1 to read, 4 to write) within `ms` milliseconds, as an index, or -1; the routine parks. -9 (`EBADF`) when one of them is closed while it waits (1.3.55): which one is not said, since its number may be another file's by then |

`testdata/unixsock` runs every one of them on both machines, and
`termd -unix path` serves the terminal on a Unix socket, its client
connecting with `termd -connect path`.

**Datagram limits and slow subscribers.** Use a nonblocking socket from
`UdpBindAt` and keep the writable buffer alive until the call returns.
`UdpRecvInto` uses Linux MSG_TRUNC and allocates no string per packet.
A zero result means an empty packet. If the result exceeds the capacity,
the kernel has consumed the packet and may have copied a prefix. Discard
that prefix before passing any data to the parser.

```
n := UdpRecvInto(fd, @buf[0], SizeOf(buf), 5000);
if n > SizeOf(buf) then Inc(oversize)
else if n >= 0 then HandlePacket(@buf[0], n)
else if n <> -110 then HandleError(n);
```

`TcpOutQueue` includes unsent data and bytes awaiting acknowledgement.
An acknowledgement only tells you that the peer's TCP stack received
the data. The remote application may still have the whole message in
its receive buffer. Treat the result as a sample for backpressure.
Check for a negative result before comparing it with a byte limit.
See [Linux tcp(7)](https://man7.org/linux/man-pages/man7/tcp.7.html)
and [recv(2)](https://man7.org/linux/man-pages/man2/recv.2.html).

### Shared memory with passhm

For an anonymous buffer, use `passhm` with `paslinux`. Each process
can map the same Linux file at a different address. The following
program keeps its view after closing the descriptor.

```pascal
program shared;
uses passhm, paslinux;
var fd, status: Integer; p: Pointer;
begin
  fd := SharedCreate(4097);
  if fd < 0 then Halt(1);
  p := SharedMap(fd, 4097);
  status := OsClose(fd);
  if p = nil then Halt(2);
  PByte(p)[4096] := 77;
  WriteLn(PByte(p)[4096]);
  if SharedUnmap(p, 4097) <> 0 then Halt(3);
  if status <> 0 then Halt(4);
end.
```

* `SharedCreate(bytes)` returns a new read/write descriptor or a
  negative errno. Zero is a valid descriptor. Linux creates a memfd
  with close-on-exec and no executable file mode. The unit calls
  `ftruncate` and seals the size against growth and shrinkage before
  returning. The bytes initially read as zero. Creation reserves no
  name in `/dev/shm`. On failure the unit closes any new descriptor.
* `SharedMap(fd, bytes)` returns a page-aligned `Pointer` or nil.
  `TrySharedMap(fd, bytes, p)` returns zero on success or a negative
  errno with `p = nil` on failure. Supply a free output variable.
  Both map the entire regular file from byte zero with read and write
  permission and `MAP_SHARED`. A final optional Boolean, True, requests
  `MAP_POPULATE` for a caller about to touch the full range. Linux may
  populate only some pages. The default is demand paging.
* `SharedUnmap(p, bytes)` returns zero on success or a negative errno.
  Supply the original base and exact byte count. A failed unmap leaves
  the live view owned by the caller. A successful unmap invalidates
  every pointer into that view immediately. Discard all of them. A new
  mapping may reuse the same address.

Use a positive size at most `High(Integer) - 65535` to leave space
for page rounding. The last page may be partial. Stay within the
requested byte count. The kernel can impose lower limits. For example,
exceeding the file size resource limit can raise SIGXFSZ. Invalid
lengths, a size mismatch or a nonregular file give -22. A descriptor
outside 0 through 2147483647 or a closed descriptor gives -9. Mapping
a read-only descriptor for writing fails with -13.

The mapping call borrows the descriptor. Keep it open and stable
through the call. For a file from another source, prevent resizing
from before the size check until the last view is gone. Give each
descriptor one owner who calls `paslinux.OsClose` once. To share
across exec, arrange explicit descriptor transfer. Closing a descriptor
or exiting a process leaves the other live views intact. Linux releases
the anonymous file after the last descriptor and view are gone.

Exchange offsets and plain bytes. Use aligned release and acquire
operations to publish data between processes. A live external pointer
stays at the same address when the pasroutine stack moves. The collector
neither scans nor releases the external bytes. Never put managed
references there. Stop all local users before unmapping, including
routines waiting to resume. See [memfd_create(2)](https://man7.org/linux/man-pages/man2/memfd_create.2.html),
[file seals](https://man7.org/linux/man-pages/man2/F_GET_SEALS.2const.html)
and [mmap(2)](https://man7.org/linux/man-pages/man2/mmap.2.html).

For a named file under `/dev/shm`, supply a single name,
optionally starting with one slash. The functions below return zero
on success and a negative errno on failure.

| Call | Effect |
|---|---|
| `ShmCreate(name, size, mode, mapping)` | exclusively create a new file, set its size and map it read/write. Use 384 for octal 0600. The process umask applies |
| `ShmOpen(name, size, readOnly, mapping)` | map an existing regular file of exactly this size. Pass True for an independent read-only reader |
| `ShmClose(mapping)` | unmap the full view and clear the record on success |
| `ShmUnlink(name)` | remove the name. Existing mappings remain valid |

Pass an empty `TShmView` for the output. The descriptor closes after
mapping. The view owns `Size` bytes at `Data` and uses MAP_SHARED. Give
one routine responsibility for closing it. Never truncate a file under
a live view. A `Pointer` into an external mapping survives stack growth
and collection. The collector ignores addresses outside its heap and
does not keep the mapping open. Stop all users, including routines
that might resume after waiting, before unmapping. Keep managed values
and process addresses out of the file.

Use byte offsets for a packed format. Check that the entire field lies
within the view before using a memory word. For a signed little-endian
32-bit field at byte 18 of a 23-byte record, read
`Int32(LoadLE32(PByte(p) + 18))`. The unaligned load is ordinary.
For a length byte followed by `capacity` bytes, use
`ShmGetString(p, capacity, value)` and `ShmPutString(p, capacity, value)`.
Both require space for the whole field, including the length byte.
They return False for a capacity outside 0 through 255 or a length
larger than the capacity. The writer preserves unused trailing bytes.
Initialize them explicitly when the format requires zero padding.

For repeated access to an array of 64-bit words, call
`ShmWords64(mapping, offset, count)` once. The offset is in bytes and
the count is in words. The result is a borrowed `PInteger` to the first
word. It is nil for an empty view, negative offset, empty or oversized
range, or misaligned address. The check covers the entire range without
multiplying an unchecked count. Use only a live, unmodified view. The
pointer does not keep the mapping open or change its protection.

For example, after checking that `p := ShmWords64(mapping, 8, 4)`
succeeded, use `AtomicStore(p[2], value)` in a writer and
`AtomicLoad(p[2])` in a reader. Only indices 0 through 3 are valid.
Each process obtains its own pointer. The caller must enforce the
index range and use a writable view for updates. `AtomicAdd(p + 2, 1)`
returns the new value. The raw-address fetch-add below returns the
previous value. These operations synchronize individual words. A
multiword snapshot needs a separate publication protocol.

For an aligned word at a raw address, `ShmLoad32` and `ShmStore32`
use acquire and release ordering. `ShmFetchAdd32(p, delta)` returns
the previous value and adds modulo 2 to the power 32.
`ShmCas32(p, expected, desired)` returns True on replacement.
The 32-bit words use `UInt32`. The same four operations ending in
`64` use `Integer`. A nil or misaligned address raises
`EArgumentException`. Align each word to its own width in bytes and
keep the storage valid for the entire operation.

A sequence counter can live in process memory alongside a mapping.
One writer increments it before and after the update. A reader loads
the counter, retries if odd, copies the fields, calls `ShmReadFence`
and loads the counter again. Accept the copy only if both readings
match and the counter cannot have wrapped during the copy. A reader
in another process has no access to this private counter and may see
an update in progress. See `testdata/shmviews.paslang`.

### Waiting for another process

A routine can wait for a word that another process writes, and parks
without keeping a thread. Each direction of each slot has one aligned
`UInt32` in the shared mapping, zero at first, and one eventfd that both
processes hold.

```pascal
{ the one who asks }
Request^ := value;
if ShmPublish(ToServer, @Asked^, k) <> 0 then Halt(1);
if ShmWait(FromServer, @Answered^, k, Nanotime + 1000000000, 2000) <> 0 then Halt(2);
WriteLn(Reply^);
```

| Call | Effect |
|---|---|
| `ShmEvent` | a new eventfd, nonblocking and close-on-exec, or a negative errno. Arrange its transfer to the other process explicitly |
| `ShmPublish(fd, p, ticket)` | put `ticket` in the word and wake the one who waits for it. 0 on success |
| `ShmWait(fd, p, ticket, deadline, spins)` | wait until the word holds `ticket`. 0 on success |
| `ShmCancel(fd, p)` | end the word for good and wake its waiter. 0 on success |

**Order.** Tickets go from 1 to 2147483647, one after another. Write the
data first and publish its ticket then. Publication is a release and a
successful wait an acquire, so the waiter sees all that was written
before. One routine publishes a word and one waits for it. Wait for each
ticket before the next one is published. For several requests at once use
a slot for each, with its own words and eventfds. After the last ticket,
start again with new zeroed words once both sides have finished.

**Time.** `deadline` is a value of `Nanotime`, in nanoseconds, not a
length. Zero only looks at the word. A wait that fails with a timeout
leaves the word as it was, and the same ticket can be waited for again. A
publication that comes at the same time wins over the timeout.

**Results.** Every call gives 0 or a negative errno:

| Result | Meaning |
|---|---|
| -9 | the descriptor is not between 0 and 2147483647, or it is closed |
| -16 | a routine is already parked on this word |
| -22 | a ticket, a deadline or a number of spins out of range |
| -110 | the deadline passed |
| -116 | the word holds another ticket, so this one is old or out of order |
| -125 | the word was cancelled |

A nil or misaligned address raises `EArgumentException`.

**What happens below.** A publication that finds nobody waiting is one
compare-and-swap with no system call. A waiter marks the word and then
parks on the eventfd through the poller, as a socket read does, so its
thread runs other routines even with one processor. The word carries the
publication and the eventfd only ends the wait. Signals, old or repeated
events and a full counter change nothing: the waiter reads the word again
with the deadline it had. The eventfd counts in the usual mode, and a read
takes all the events together. Its registration with the poller lasts
until it is closed with `OsClose`.

**Spinning.** `spins`, zero by default and at most 4096, is how many times
a waiter looks at the word, with a pause between looks, before it parks.
It keeps its processor meanwhile, and the other routines of that processor
wait. Use it when the answer takes less than a few microseconds and each
side has a processor of its own. When the answers are regular the waiter
learns how long they take and waits half a microsecond at most without
looking, since each early look slows the writer down. Parked routines use
no processor time. `ShmWait` and `parallel for` do not share their
budgets: `spin U` counts microseconds of a team's workers between two
loops, and `spins` counts looks of one routine. Both compete for the same
processors. In a process that runs both, leave one processor free for
each routine that spins, or use zero.

**Ending.** The death of the other process does not wake anybody, so give
each wait a deadline and watch the process apart, for example with
`WaitFd` on its pidfd. A process that dies while parked leaves its word
marked, so a new one starts with new zeroed words. To end a wait from the same process or the other,
call `ShmCancel`. All later calls on that word give -125. Then join every
local routine that uses the words before closing the eventfds and
unmapping the memory. Closing or unmapping under a waiter is an error of
the program. See `testdata/shmnotify.paslang` and the
[comparison with C, Rust and Go](../scripts/bench/notify/README.md).

### Service notifications

For an application with a small INI file, `testdata/servicefiles.paslang`
shows section and key lookup with a fallback, whole-line comments and
literal values. The last matching key wins. Its logging routine opens
the replacement path with `paslib.FileAppend` (O_APPEND) after rotation.
It closes the old descriptor only if opening the new one succeeded.
Send the reload request to the routine that owns the descriptor.

**Telling systemd (1.2.370, P560).** `uses passystemd` is `sd_notify(3)`
and `sd_watchdog_enabled(3)` over the datagram words above: a service
of `Type=notify` says when it is ready, one with `WatchdogSec=` says
that it is alive, and systemd restarts it when the pings stop.

| Word | What it does |
|---|---|
| `SdNotify(state)` | one datagram with `state`, a list of assignments one to a line (`READY=1`, `WATCHDOG=1`, `STATUS=text`, `STOPPING=1`, `MAINPID=n`; a last line feed is implied), to the socket `$NOTIFY_SOCKET` names, a path or `@name` for an abstract one: `True` when it was sent, `False` when the variable is unset or starts with anything else (`vsock:` is not served), when `state` is empty or when nobody listens |
| `SdNotifyTo(address, state)` | the same to the socket `address` |
| `SdWatchdogUsec` | the microseconds of `$WATCHDOG_USEC` when they are for this process (`$WATCHDOG_PID` unset or this process's number), else 0: unset, zero, not decimal digits, above `Int64`, or for another process |
| `SdWatchdogOf(usec, havepid, pid, self)` | the same from the two texts and this process's number |
| `SdJournalStderr` | whether the live standard error socket's device and inode match the decimal identity in `JOURNAL_STREAM` |

For your own lines to that socket, `passystemd` provides the string
prefixes `SD_EMERG`, `SD_ALERT`, `SD_CRIT`, `SD_ERR`, `SD_WARNING`,
`SD_NOTICE`, `SD_INFO` and `SD_DEBUG` (`<0>` through `<7>`).

A service that waits for work pings from the loop that does the work,
at least every half of the time `SdWatchdogUsec` gives, so that a worker
that hangs is not reported alive by a routine of its own:

```pascal
  half := SdWatchdogUsec div 2000;      { milliseconds; 0: no watchdog }
  SdNotify('READY=1' + #10 + 'STATUS=waiting');
  while Working do
  begin
    WaitForWork(half);                  { at most half of the watchdog time }
    SdNotify('WATCHDOG=1' + #10 + 'STATUS=' + Status);
  end;
  SdNotify('STOPPING=1');
```

The send is a socket with no name, three system calls and no wait, as
libsystemd's is; the kernel gives systemd the process behind it, so
`NotifyAccess=main` (the default of `Type=notify`) takes it from the
main process. The environment is read once, at the start, so there is
no `unset_environment`; file descriptors (`FDSTORE=1`) and
`sd_notify_barrier` are not here. `testdata/sdnotify` sends to an
abstract name and to a path it listens at, and `make check` runs it with
chosen `NOTIFY_SOCKET`, `WATCHDOG_USEC` and `WATCHDOG_PID` on both machines.

### Testing network servers

The following eight servers each have a `-selftest n` that runs `n`
client routines in the same process and checks every answer (`make
check` runs them with 2000 on amd64 and 300 under qemu): `examples/httpd`
(HTTP/1.1 with keep-alive, a routine per connection), `examples/dnsd`
(A records from a table over UDP), `examples/termd` (a line
protocol with sessions that talk to each other, and its client), and
after them `examples/ftpd`, `examples/ntpd`, `examples/wsd`,
`examples/chat` and `examples/proxy`. A
routine per connection costs a few kilobytes of stack and nothing
else: ten thousand clients make thirty thousand requests of `httpd`
in about a second, in one process with the clients.

A burst of connections larger than the kernel's SYN backlog
(`net.ipv4.tcp_max_syn_backlog`, 2048 by default) is answered with SYN
cookies, and a connection whose last ACK meets a full accept queue is
dropped with nothing kept to retry it: the client believes it is
connected and the server never heard of it. Where the client speaks
first, as in HTTP, its first bytes bring the connection back. Where the
server speaks first, with a greeting, as `termd`, `ftpd` and `chat` do,
a client reads the greeting with a deadline and
connects again when it does not come, as their self-tests do; a server
that expects such bursts can also raise the backlog. A write to a peer
that has gone away fails (`TcpWrite` below 0) and the program goes on:
socket writes never raise `SIGPIPE`.

Any write to a pipe or a socket whose other end has gone away answers
`EPIPE` (-32) and the program goes on (1.1.236): every paslang program
has a handler for `SIGPIPE` that does nothing, as a Go program has, so
the kernel's signal ends nothing, and a program it starts gets the
default action back at `exec`, which ignoring the signal would not
give. The standard output and error are the exception, as `os.Stdout`
and `os.Stderr` are in Go: `Write` and `WriteLn` to a pipe whose reader
has gone end the program by `SIGPIPE` (141 in the shell), as `cat`
ends, so `prog | head` stops `prog` (`testdata/brokenpipe`).

### HTTP server example

`examples/httpd.paslang`:

```pascal
{ An HTTP/1.1 server on routines (P114): one routine per connection,
  parked on the runtime's poller while it waits, so ten thousand open
  connections are ten thousand small stacks and no threads. Keep-alive
  by default, as the protocol says; GET / is a page, GET /hello a
  greeting, GET /stats the counters, GET /stats.json the same as JSON,
  JsonOf of a record (P210), anything else 404.

    httpd [port]            serve (8080 by default) until killed
    httpd -selftest [n]     n client routines (2000 by default), three
                            requests each on one kept-alive connection,
                            in this same process, then /stats.json read
                            back into the record; prints the totals

  make check runs the self-test on both machines. }
program httpd;

uses pasnet, paslib;

const
  Requests = 3;

type
  TStats = record
    Connections: Integer json 'connections';
    Requests: Integer json 'requests';
    Bad: Integer json 'bad';
  end;

var
  served, opened, bad: Integer;   { the counters, AtomicAdd from every routine }
  done: WaitGroup;

{ The code and reason are fixed for each response, as in Go
  net/http/status.go. Carry them together through the write. }
function Header(const Status, Body: string; KeepAlive: Boolean;
  const Kind: string = 'text/plain'): string;
const
  Prefix = 'HTTP/1.1 ';
  Media = #13#10 + 'Content-Type: ';
  SizeField = '; charset=utf-8' + #13#10 + 'Content-Length: ';
var
  sizeText, connection: string;
  cursor: Integer;

  procedure Put(const S: string);
  begin
    if Length(S) = 0 then Exit;
    Move(S[1], Result[cursor], Length(S));
    Inc(cursor, Length(S));
  end;

begin
  sizeText := IntToStr(Length(Body));
  if KeepAlive then connection := 'Connection: keep-alive' + #13#10#13#10
  else connection := 'Connection: close' + #13#10#13#10;
  { Reserve the complete response once as Go strings.Join does. }
  SetLength(Result, Length(Prefix) + Length(Status) +
    Length(Media) + Length(Kind) + Length(SizeField) + Length(sizeText) +
    2 + Length(connection) + Length(Body));
  cursor := 1;
  Put(Prefix);
  Put(Status);
  Put(Media);
  Put(Kind);
  Put(SizeField);
  Put(sizeText);
  Put(#13#10);
  Put(connection);
  Put(Body);
end;

{ The word from position I of S up to the next space, I moved past it. }
function Token(const S: string; var I: Integer): string;
var
  j: Integer;
begin
  j := I;
  while (j <= Length(S)) and (S[j] <> ' ') do
    j := j + 1;
  Result := Copy(S, I, j - I);
  I := j;
  while (I <= Length(S)) and (S[I] = ' ') do
    I := I + 1;
end;

function Answer(const Method, Path: string; KeepAlive: Boolean): string;
var
  body: string;
  st: TStats;
begin
  if Method <> 'GET' then
  begin
    Result := Header('405 Method Not Allowed', 'only GET' + #10, KeepAlive);
    Exit;
  end;
  if Path = '/' then
    body := 'paslang httpd: a routine per connection, parked between requests.' + #10 +
      'Try /hello, /stats and /stats.json.' + #10
  else if Path = '/hello' then
    body := 'hello' + #10
  else if Path = '/stats' then
    body := 'connections ' + IntToStr(opened) + #10 + 'requests ' + IntToStr(served) + #10 +
      'bad ' + IntToStr(bad) + #10
  else if Path = '/stats.json' then
  begin
    st.Connections := opened;
    st.Requests := served;
    st.Bad := bad;
    Result := Header('200 OK', JsonEncode(JsonOf(st)) + #10, KeepAlive, 'application/json');
    Exit;
  end
  else
  begin
    Result := Header('404 Not Found', 'no ' + Path + #10, KeepAlive);
    Exit;
  end;
  Result := Header('200 OK', body, KeepAlive);
end;

{ One connection: requests until the peer closes or asks to. }
procedure Serve(C: Integer);
var
  buf, line, method, path, version, key: string;
  i: Integer;
  keep, more: Boolean;
begin
  AtomicAdd(@opened, 1);
  buf := '';
  more := True;
  while more do
  begin
    if not TcpReadLine(C, buf, line) then
      Break;
    if line = '' then
      Continue;                       { a stray empty line between requests }
    i := 1;
    method := Token(line, i);
    path := Token(line, i);
    version := Token(line, i);
    keep := version <> 'HTTP/1.0';
    { the headers up to the empty line; Connection may change keep }
    while TcpReadLine(C, buf, line) and (line <> '') do
    begin
      i := 1;
      key := Token(line, i);
      if (key = 'Connection:') or (key = 'connection:') then
        keep := Token(line, i) <> 'close';
    end;
    if (method = '') or (path = '') then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
    AtomicAdd(@served, 1);            { counted before the answer leaves: its client can end, and
                                        the self-test read the count, before this routine runs again }
    if TcpWrite(C, Answer(method, path, keep)) < 0 then
    begin
      AtomicAdd(@served, -1);
      Break;
    end;
    more := keep;
  end;
  TcpClose(C);
end;

procedure AcceptLoop(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Serve(c);
  end;
end;

{ Four acceptors share the runtime's poller and the same listener.
  Reserve before starting any clients or acceptors. Failure to grow
  the table in advance leaves ordinary descriptor allocation intact. }
procedure Listen(L: Integer);
var
  i: Integer;
begin
  for i := 1 to 3 do
    pas AcceptLoop(L);
  AcceptLoop(L);
end;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

{ The body of the answer to GET Path on a new connection, '' when it
  fails. }
function Fetch(Port: Integer; const Path: string): string;
var
  c, i, n: Integer;
  buf, line, body: string;
begin
  Result := '';
  c := TcpConnectTo('127.0.0.1', Port);
  if c < 0 then
    Exit;
  buf := '';
  n := -1;
  if (TcpWrite(c, 'GET ' + Path + ' HTTP/1.1' + #13#10 + 'Connection: close' + #13#10 + #13#10) >= 0) and
    TcpReadLine(c, buf, line) and (line = 'HTTP/1.1 200 OK') then
  begin
    while TcpReadLine(c, buf, line) and (line <> '') do
    begin
      i := 1;
      if Token(line, i) = 'Content-Length:' then
        n := StrToIntDef(Token(line, i), -1);
    end;
    if (n >= 0) and TcpReadN(c, n, buf, body) then
      Result := body;
  end;
  TcpClose(c);
end;

{ A client of the self-test: one connection, Requests requests, each
  answer checked. }
procedure Client(Port, Id: Integer);
var
  c, k, i, n: Integer;
  buf, line, body: string;
  ok: Boolean;
begin
  c := TcpConnectTo('127.0.0.1', Port);
  if c < 0 then
  begin
    AtomicAdd(@bad, 1);
    done.Done;
    Exit;
  end;
  buf := '';
  for k := 1 to Requests do
  begin
    if TcpWrite(c, 'GET /hello HTTP/1.1' + #13#10 + 'Host: self' + #13#10 + #13#10) < 0 then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
    ok := TcpReadLine(c, buf, line) and (line = 'HTTP/1.1 200 OK');
    n := -1;
    while ok and TcpReadLine(c, buf, line) and (line <> '') do
    begin
      i := 1;
      if Token(line, i) = 'Content-Length:' then
        n := StrToIntDef(Token(line, i), -1);
    end;
    if ok and (n >= 0) then
      ok := TcpReadN(c, n, buf, body) and (body = 'hello' + #10)
    else
      ok := False;
    if not ok then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
  end;
  TcpClose(c);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, lim, port: Integer;
  st: TStats;
  e: EJsonError;
begin
  lim := RaiseFdLimit;
  if lim < 2 * N + 64 then
    N := (lim - 64) div 2;
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('httpd: cannot listen');
    Halt(1);
  end;
  TcpReserve(l, 4096);
  port := TcpPort(l);
  pas Listen(l);
  done.Add(N);
  for i := 1 to N do
    pas Client(port, i);
  done.Wait;
  WriteLn(N, ' clients, ', N * Requests, ' requests, ', served, ' served, ', bad, ' bad');
  if (served <> N * Requests) or (bad <> 0) then
    Halt(1);
  { the counters as JSON, read back into the record: this request is
    the last one served and its connection the last opened }
  if not TryJsonDecode(Fetch(port, '/stats.json'), st, e) then
  begin
    WriteLn('httpd: /stats.json: ', e.Message);
    Halt(1);
  end;
  WriteLn('stats.json: ', st.Connections, ' connections, ', st.Requests, ' requests, ', st.Bad, ' bad');
  if (st.Connections <> N + 1) or (st.Requests <> N * Requests + 1) or (st.Bad <> 0) then
    Halt(1);
  Halt(0);                { the acceptors stay parked until process exit }
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  port := 8080;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 8080);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('httpd: cannot listen on port ', port);
    Halt(1);
  end;
  TcpReserve(l, 4096);
  WriteLn('httpd: listening on port ', TcpPort(l), ' (GET /, /hello, /stats, /stats.json)');
  Listen(l);
end.
```

### DNS server example

`examples/dnsd.paslang`:

```pascal
{ A DNS server over UDP on routines (P114): a table of names and IPv4
  addresses, an A answer for each, NXDOMAIN for the rest, the question
  echoed as the protocol asks (RFC 1035). One routine reads datagrams
  and answers; the peer's address comes with each datagram.

    dnsd [port]             serve (5353 by default) until killed; try
                            dig @127.0.0.1 -p 5353 one.example
    dnsd -selftest [n]      n client routines (2000 by default) ask a
                            name each and check the answer

  The names served: one.example 10.0.0.1, two.example 10.0.0.2, and
  n.example for any number n up to 65535 as 10.(n div 256).(n mod 256)
  with a leading 10.0. }
program dnsd;

uses pasnet, paslib;

var
  answered, missed, bad: Integer;
  done: WaitGroup;

{ The address of a name, 0 when the table has none. }
function Lookup(const Name: string): Integer;
var
  n: string;
  v, i: Integer;
begin
  Result := 0;
  n := Name;
  if (Length(n) > 0) and (n[Length(n)] = '.') then
    n := Copy(n, 1, Length(n) - 1);
  if n = 'one.example' then
    Result := $0A000001
  else if n = 'two.example' then
    Result := $0A000002
  else if (Length(n) > 8) and (Copy(n, Length(n) - 7, 8) = '.example') then
  begin
    v := 0;
    for i := 1 to Length(n) - 8 do
    begin
      if (n[i] < '0') or (n[i] > '9') then
        Exit;
      v := v * 10 + Ord(n[i]) - 48;
      if v > 65535 then
        Exit;
    end;
    Result := $0A000000 + v;
  end;
end;

procedure Serve(Fd: Integer);
var
  q, host, name, reply: string;
  port, ip: Integer;
begin
  while True do
  begin
    q := UdpRecvFrom(Fd, 512, host, port);
    if q = '' then
      Break;
    name := DnsQuestionName(q);
    if name = '' then
    begin
      AtomicAdd(@bad, 1);
      Continue;
    end;
    ip := Lookup(name);
    if ip = 0 then
    begin
      reply := DnsReplyNx(q);
      AtomicAdd(@missed, 1);
    end
    else
    begin
      reply := DnsReplyA(q, ip, 60);
      AtomicAdd(@answered, 1);
    end;
    UdpSendTo(Fd, host, port, reply);
  end;
end;

{ A client of the self-test: asks for Id.example, expects 10.x.y. }
procedure Client(Port, Id: Integer);
var
  fd, n, p, ip: Integer;
  q, m, host, got, want: string;
begin
  fd := UdpBindAt('', 0);
  if fd < 0 then
  begin
    AtomicAdd(@bad, 1);
    done.Done;
    Exit;
  end;
  q := DnsQueryA(IntToStr(Id) + '.example', Id and 65535);
  got := '';
  { a datagram may be lost: three tries, two seconds each, as a
    resolver does }
  for n := 1 to 3 do
  begin
    if UdpSendTo(fd, '127.0.0.1', Port, q) < 0 then
      Break;
    m := UdpRecvFromMs(fd, 512, 2000, host, p);
    got := DnsAnswerA(m, Id and 65535);
    if got <> '' then
      Break;
  end;
  want := '10.0.' + IntToStr(Id shr 8) + '.' + IntToStr(Id and 255);
  if got <> want then
    AtomicAdd(@bad, 1);
  UdpClose(fd);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  s, i, port: Integer;
begin
  RaiseFdLimit;
  s := UdpBindAt('', 0);
  if s < 0 then
  begin
    WriteLn('dnsd: cannot bind');
    Halt(1);
  end;
  SockBuffers(s, 8388608, 0);   { the queries of thousands of clients at once }
  port := UdpPort(s);
  pas Serve(s);
  done.Add(N);
  for i := 1 to N do
    pas Client(port, i);
  done.Wait;
  WriteLn(N, ' clients, ', answered, ' answered, ', missed, ' missed, ', bad, ' bad');
  if (answered <> N) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

var
  port, s: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  port := 5353;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 5353);
  s := UdpBindAt('', port);
  if s < 0 then
  begin
    WriteLn('dnsd: cannot bind port ', port);
    Halt(1);
  end;
  SockBuffers(s, 8388608, 0);
  WriteLn('dnsd: serving one.example, two.example and <n>.example on UDP port ', UdpPort(s));
  Serve(s);
end.
```

### Terminal server example

`examples/termd.paslang`:

```pascal
{ A terminal server and its client (P114): a line protocol over TCP,
  one routine per session, the sessions in a map guarded by a mutex,
  and say broadcasts to every other session through its writer.
  Each writer runs only while it has output to send.

    termd [port]            serve (2323 by default) until killed
    termd -unix path        serve on a Unix-domain socket at path
                            (@name for an abstract one) and the client
                            connects with -connect path
    termd -connect host port   a client: your lines go up, its answers
                            come down, until quit, an empty line or
                            the end of the input
    termd -selftest [n]     n sessions (2000 by default) run the
                            commands and check every answer

  The commands: help, name <yours>, who, echo <text>, say <text>,
  count, quit. }
program termd;

uses pasnet, paslib;

type
  PSession = ^TSession;
  TSession = record
    Fd: Integer;
    Name: string;
    First: string;
    OutputLock: Mutex;
    Pending: Integer;         { includes the line in the writer }
    Out: chan of string;      { up to 64 more while the writer is busy }
  end;

var
  sessions: map[Integer] of PSession;
  guard: Mutex;
  nextId, quitCount, bad: Integer;
  done: WaitGroup;
  { A bounded cache as in Go sync.Pool, protected here by the
    session mutex. Only busy writers need a channel. }
  spare: array[0..63] of PSession;
  available: Integer;

{ One writer owns the socket until its last write finishes. An idle
  session keeps no writer stack. Like a Rust Future returning Pending,
  it needs only the state required to resume on the next message. }
procedure Writer(S: PSession);
var
  line: string;
begin
  line := S^.First;
  S^.First := '';
  { Only the two close messages contain LF. A normal echo of bye
    must keep the session open. }
  while (line <> #10) and (line <> 'bye' + #10) do
  begin
    TcpWrite(S^.Fd, line + #10);
    S^.OutputLock.Lock;
    Dec(S^.Pending);
    if S^.Pending = 0 then
    begin
      S^.OutputLock.Unlock;
      Exit;
    end;
    S^.OutputLock.Unlock;
    line := Recv(S^.Out);
  end;
  if line <> #10 then
    TcpWrite(S^.Fd, line);
  TcpClose(S^.Fd);
  { Session removes S under guard before sending the final LF.
    Broadcast holds guard through Queue, so no sender can still
    have work for this writer. Only the writer returns S. }
  S^.Pending := 0;
  S^.Name := '';
  guard.Lock;
  if available < Length(spare) then
  begin
    spare[available] := S;
    Inc(available);
  end;
  guard.Unlock;
end;

{ Hand the first line straight to the writer. Like the direct handoff
  in Go runtime/chan.go, this needs no buffer. Reserve a pending line
  under the lock before sending so the writer cannot retire. A sender
  waiting on a full channel must leave the lock free for the reader. }
procedure Queue(S: PSession; const Line: string);
begin
  S^.OutputLock.Lock;
  Inc(S^.Pending);
  if S^.Pending = 1 then
  begin
    S^.First := Line;
    S^.OutputLock.Unlock;
    pas Writer(S);
    Exit;
  end;
  if S^.Out = nil then
    S^.Out := MakeChan(64);
  S^.OutputLock.Unlock;
  Send(S^.Out, Line);
end;

procedure Broadcast(From: PSession; const Text: string);
var
  id: Integer;
  s: PSession;
begin
  guard.Lock;
  for id, s in sessions do
    if s <> From then
      Queue(s, '[' + From^.Name + '] ' + Text);
  guard.Unlock;
end;

function Who: string;
var
  id: Integer;
  s: PSession;
begin
  Result := '';
  guard.Lock;
  for id, s in sessions do
    Result := Result + s^.Name + ' ';
  guard.Unlock;
end;

procedure Session(Fd: Integer);
var
  s: PSession;
  buf, line, cmd, arg: string;
  i, id: Integer;
begin
  guard.Lock;
  if available > 0 then
  begin
    Dec(available);
    s := spare[available];
    spare[available] := nil;
  end
  else
    New(s);
  s^.Fd := Fd;
  nextId := nextId + 1;
  id := nextId;
  s^.Name := IntToStrWithPrefix('guest', id);
  { Reserve the greeting before a broadcaster can find this guest. }
  s^.Pending := 1;
  sessions[id] := s;
  guard.Unlock;
  s^.First := 'welcome ' + s^.Name + ', type help';
  pas Writer(s);
  buf := '';
  while TcpReadLine(Fd, buf, line) do
  begin
    { Split at the first space as in Go strings.Cut. }
    i := Pos(' ', line);
    if i = 0 then
    begin
      cmd := line;
      arg := '';
    end
    else
    begin
      cmd := Copy(line, 1, i - 1);
      arg := Copy(line, i + 1, Length(line) - i);
    end;
    if cmd = 'help' then
      Queue(s, 'help name who echo say count quit')
    else if cmd = 'name' then
    begin
      if arg <> '' then
      begin
        guard.Lock;
        s^.Name := arg;
        guard.Unlock;
      end;
      Queue(s, 'you are ' + s^.Name);
    end
    else if cmd = 'who' then
      Queue(s, Who)
    else if cmd = 'echo' then
      Queue(s, arg)
    else if cmd = 'say' then
    begin
      Broadcast(s, arg);
      Queue(s, 'said');
    end
    else if cmd = 'count' then
    begin
      guard.Lock;
      i := Length(sessions);
      guard.Unlock;
      Queue(s, IntToStr(i));
    end
    else if cmd = 'quit' then
    begin
      { the session is over before bye goes out, so a client that has
        read bye finds the count updated }
      guard.Lock;
      Delete(sessions, id);
      quitCount := quitCount + 1;
      guard.Unlock;
      Queue(s, 'bye' + #10);
      Exit;
    end
    else
      Queue(s, 'what? ' + cmd);
  end;
  { the peer went without quit: not counted as one }
  guard.Lock;
  Delete(sessions, id);
  guard.Unlock;
  Queue(s, #10);        { the writer closes the socket }
end;

procedure Listen(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Session(c);
  end;
end;

{ The TCP listener and the runtime poller are shared. Unix sockets
  still use a single acceptor. }
procedure ListenTcp(L: Integer);
var
  i: Integer;
begin
  for i := 1 to 3 do
    pas Listen(L);
  Listen(L);
end;

function Expect(C: Integer; var Buf: string; const Cmd, Want: string): Boolean;
var
  line: string;
begin
  Result := False;
  if TcpWrite(C, Cmd + #10) < 0 then
    Exit;
  if not TcpReadLine(C, Buf, line) then
    Exit;
  Result := line = Want;
end;

{ A connection that has said welcome, or -1: the greeting is read with
  a deadline and a new connection tried when it does not come. A burst
  of connections past the kernel's SYN backlog is answered with SYN
  cookies, and one whose last ACK meets a full accept queue is dropped
  with nothing kept to retry it: the client holds a connection the
  server never had, and where the server speaks first both would wait
  for ever. }
function Greeted(Port: Integer; var Buf: string): Integer;
var
  k, c: Integer;
  line: string;
begin
  Result := -1;
  for k := 1 to 5 do
  begin
    c := TcpConnectTo('127.0.0.1', Port);
    if c >= 0 then
    begin
      Buf := '';
      if TcpReadLineDeadline(c, 3000, Buf, line) and (Copy(line, 1, 8) = 'welcome ') then
      begin
        Result := c;
        Exit;
      end;
      TcpClose(c);
    end;
  end;
end;

{ A client of the self-test: the commands, every answer checked. }
procedure Client(Port, Id: Integer);
var
  c: Integer;
  buf: string;
  ok: Boolean;
begin
  buf := '';
  c := Greeted(Port, buf);
  if c < 0 then
  begin
    AtomicAdd(@bad, 1);
    done.Done;
    Exit;
  end;
  ok := Expect(c, buf, 'name user' + IntToStr(Id), 'you are user' + IntToStr(Id));
  ok := ok and Expect(c, buf, 'echo hello ' + IntToStr(Id), 'hello ' + IntToStr(Id));
  ok := ok and Expect(c, buf, 'nothing', 'what? nothing');
  ok := ok and Expect(c, buf, 'quit', 'bye');
  if not ok then
    AtomicAdd(@bad, 1);
  TcpClose(c);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, port: Integer;
begin
  RaiseFdLimit;
  New(sessions);
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('termd: cannot listen');
    Halt(1);
  end;
  TcpReserve(l, 4096);
  port := TcpPort(l);
  pas ListenTcp(l);
  done.Add(N);
  for i := 1 to N do
    pas Client(port, i);
  done.Wait;
  WriteLn(N, ' sessions, ', quitCount, ' quit, ', bad, ' bad');
  if (quitCount <> N) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

{ The client: stdin up, the answers down, in two routines. }
procedure Down(C: Integer);
var
  buf, line: string;
begin
  buf := '';
  while TcpReadLine(C, buf, line) do
    WriteLn(line);
  done.Done;
end;

procedure Connect(const Host: string; Port: Integer);
var
  c: Integer;
  line: string;
begin
  if (Host <> '') and ((Host[1] = '/') or (Host[1] = '@')) then
    c := UnixConnect(Host)          { a Unix-domain socket: the path alone }
  else
    c := TcpConnectTo(Host, Port);
  if c < 0 then
  begin
    WriteLn('termd: cannot connect to ', Host, ':', Port);
    Halt(1);
  end;
  done.Add(1);
  pas Down(c);
  while True do
  begin
    if Eof then                   { the end of the input, never an empty line }
      line := 'quit'
    else
      ReadLn(line);
    if TcpWrite(c, line + #10) < 0 then
      Break;
    if line = 'quit' then
      Break;
  end;
  done.Wait;
  TcpClose(c);
end;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '-connect') then
  begin
    if ParamCount >= 3 then
      Connect(ParamStr(2), StrToIntDef(ParamStr(3), 2323))
    else
      Connect(ParamStr(2), 2323);
    Exit;
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '-unix') then
  begin
    New(sessions);
    RaiseFdLimit;
    l := UnixListen(ParamStr(2));
    if l < 0 then
    begin
      WriteLn('termd: cannot listen at ', ParamStr(2));
      Halt(1);
    end;
    WriteLn('termd: listening at ', ParamStr(2), '; termd -connect ', ParamStr(2));
    Listen(l);
    Exit;
  end;
  New(sessions);
  port := 2323;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 2323);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('termd: cannot listen on port ', port);
    Halt(1);
  end;
  TcpReserve(l, 4096);
  port := TcpPort(l);
  WriteLn('termd: listening on port ', port, '; termd -connect 127.0.0.1 ', port);
  ListenTcp(l);
end.
```

### FTP server example

An FTP server, RFC 959, with its client in the same program: the
control connection is a line protocol, and each listing or transfer
opens a passive data connection (`PASV`, or `EPSV` for either family)
from a listener on a port the kernel picks, accepted by the command
that follows. The files are under the directory the server is given
and a path never leaves it. `ftpd -client host port user pass ls`
lists, `cat name` prints a file, `get name` fetches it, `put name`
sends one; a real client (`lftp`, `curl ftp://...`) works the same.
The self-test's sessions each make a directory of their own, store a
file, list it, fetch it back and remove both.

`examples/ftpd.paslang`:

```pascal
{ An FTP server and its client (P119): RFC 959 over TCP, the control
  connection a line protocol and a passive data connection for each
  listing or transfer, a routine per session, the files under the
  directory it is given. Any user name and password are accepted.

    ftpd [port] [dir]        serve (2121, the current directory) until killed
    ftpd -client host port user pass ls | cat name | get name | put name
                             a client: a listing, a file printed, a
                             file fetched into the current directory,
                             a file sent
    ftpd -selftest [n]       n client sessions (2000 by default) in this
                             process over a temporary directory: each
                             logs in, makes a directory of its own,
                             sends a file there, lists it, fetches it
                             back and checks it, removes both, quits

  The commands: USER, PASS, SYST, TYPE, PWD, CWD, CDUP, MKD, RMD, PASV,
  EPSV, LIST, NLST, RETR, STOR, DELE, SIZE, NOOP, QUIT. make check runs
  the self-test on both machines.

  Passive mode opens a listening port and a connection for every
  listing or transfer, and a closed connection keeps its port for a
  minute (TIME_WAIT): on one address the kernel's ephemeral ports
  (32768 to 60999) hold about five thousand sessions at once, not ten;
  a server for more gives each address its own range. }
program ftpd;

uses pasnet, paslib;

type
  PSession = ^TSession;
  TSession = record
    Fd: Integer;
    Root: string;             { the directory served }
    Cwd: string;              { the current directory under it, '' for the root }
    User: string;
    LoggedIn: Boolean;
    DataL: Integer;           { the listener of PASV, 0 for none }
  end;

var
  stored, fetched, bad: Integer;   { the counters of the self-test }
  done: WaitGroup;

{ ---- small words ---- }

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

function UpperOf(const S: string): string;
var
  i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if (Result[i] >= 'a') and (Result[i] <= 'z') then
      Result[i] := Chr(Ord(Result[i]) - 32);
end;

{ The line without its CR: the protocol ends lines in CRLF. }
function Trimmed(const S: string): string;
begin
  Result := S;
  while (Result <> '') and ((Result[Length(Result)] = #13) or (Result[Length(Result)] = ' ')) do
    SetLength(Result, Length(Result) - 1);
end;

{ The first word of S and the rest after the space. }
procedure HeadRest(const S: string; out Head, Rest: string);
var
  i: Integer;
begin
  i := 1;
  while (i <= Length(S)) and (S[i] <> ' ') do
    i := i + 1;
  Head := Copy(S, 1, i - 1);
  while (i <= Length(S)) and (S[i] = ' ') do
    i := i + 1;
  Rest := Copy(S, i, Length(S) - i + 1);
end;

{ Whether Sub occurs in S. }
function Has(const S, Sub: string): Boolean;
var
  i, j: Integer;
begin
  Result := False;
  if (Sub = '') or (Length(Sub) > Length(S)) then
    Exit;
  for i := 1 to Length(S) - Length(Sub) + 1 do
  begin
    j := 1;
    while (j <= Length(Sub)) and (S[i + j - 1] = Sub[j]) do
      j := j + 1;
    if j > Length(Sub) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function IsDir(const Path: string): Boolean;
begin
  Result := FileExists(Path + '/.');
end;

{ A path under the root from the client's word: absolute from the root
  or relative to the current directory, . and .. resolved, never above
  the root. '' is the root itself. }
function Under(S: PSession; const Arg: string): string;
var
  parts: array of string;
  p, piece: string;
  i, n: Integer;
begin
  if (Arg <> '') and (Arg[1] = '/') then
    p := Arg
  else if S^.Cwd = '' then
    p := Arg
  else
    p := S^.Cwd + '/' + Arg;
  parts := nil;
  piece := '';
  for i := 1 to Length(p) + 1 do
  begin
    if (i > Length(p)) or (p[i] = '/') then
    begin
      if piece = '..' then
      begin
        if Length(parts) > 0 then
          SetLength(parts, Length(parts) - 1);
      end
      else if (piece <> '') and (piece <> '.') then
      begin
        SetLength(parts, Length(parts) + 1);
        parts[High(parts)] := piece;
      end;
      piece := '';
    end
    else
      piece := piece + p[i];
  end;
  Result := '';
  n := Length(parts);
  for i := 0 to n - 1 do
    if i = 0 then
      Result := parts[i]
    else
      Result := Result + '/' + parts[i];
end;

function RealPath(S: PSession; const Rel: string): string;
begin
  if Rel = '' then
    Result := S^.Root
  else
    Result := S^.Root + '/' + Rel;
end;

procedure RemoveFile(const Path: string);
var
  z: string;
begin
  z := Path + #0;
  if Amd64 = 1 then
    Syscall(87, Integer(@z[1]))
  else
    Syscall(35, -100, Integer(@z[1]), 0);
end;

procedure RemoveDir(const Path: string);
var
  z: string;
begin
  z := Path + #0;
  if Amd64 = 1 then
    Syscall(84, Integer(@z[1]))
  else
    Syscall(35, -100, Integer(@z[1]), 512);
end;

{ Everything a data connection brings until its end. }
function ReadAll(D: Integer): string;
var
  piece: string;
begin
  Result := '';
  while True do
  begin
    piece := TcpRead(D, 65536);
    if piece = '' then
      Break;
    Result := Result + piece;
  end;
end;

{ ---- the server ---- }

procedure Reply(S: PSession; const Text: string);
begin
  TcpWrite(S^.Fd, Text + #13#10);
end;

{ A listing in the form clients expect, one file a line. The lines are
  gathered and joined once: a directory of thousands of files listed by
  thousands of sessions must not copy a growing string for each. }
function Listing(S: PSession; const Rel: string; NamesOnly: Boolean): string;
var
  names, name, full, dir: string;
  lines: array of string;
  i, j, n, total: Integer;
begin
  Result := '';
  dir := RealPath(S, Rel);
  names := ListDir(dir);
  lines := nil;
  total := 0;
  i := 1;
  while i <= Length(names) do
  begin
    j := i;
    while (j <= Length(names)) and (names[j] <> #10) do
      j := j + 1;
    name := Copy(names, i, j - i);
    i := j + 1;
    if name = '' then
      Continue;
    if NamesOnly then
      name := name + #13#10
    else
    begin
      full := dir + '/' + name;
      if IsDir(full) then
        name := 'drwxr-xr-x 1 paslang paslang        0 Jan  1 00:00 ' + name + #13#10
      else
        name := '-rw-r--r-- 1 paslang paslang ' + IntToStr(FileSize(full)) +
          ' Jan  1 00:00 ' + name + #13#10;
    end;
    SetLength(lines, Length(lines) + 1);
    lines[High(lines)] := name;
    total := total + Length(name);
  end;
  SetLength(Result, total);
  n := 1;
  for i := 0 to High(lines) do
  begin
    Move(lines[i][1], Result[n], Length(lines[i]));
    n := n + Length(lines[i]);
  end;
end;

{ The passive data connection: a listener on a port the kernel picks,
  told to the client in the form the command asks for; the transfer
  command that follows accepts the one connection. }
procedure Passive(S: PSession; Epsv: Boolean);
var
  host, local: string;
  port, i: Integer;
begin
  if S^.DataL > 0 then
    TcpClose(S^.DataL);
  S^.DataL := TcpListenAt('', 0, 1);
  if S^.DataL < 0 then
  begin
    S^.DataL := 0;
    Reply(S, '425 cannot open a data port');
    Exit;
  end;
  port := TcpPort(S^.DataL);
  if Epsv then
  begin
    Reply(S, '229 Entering Extended Passive Mode (|||' + IntToStr(port) + '|)');
    Exit;
  end;
  { the address the client reached us at, in the dotted form }
  local := TcpLocal(S^.Fd);
  i := Length(local);
  while (i > 0) and (local[i] <> ':') do
    i := i - 1;
  host := Copy(local, 1, i - 1);
  if (host = '') or (host[1] = '[') then
    host := '127.0.0.1';
  for i := 1 to Length(host) do
    if host[i] = '.' then
      host[i] := ',';
  Reply(S, '227 Entering Passive Mode (' + host + ',' + IntToStr(port div 256) + ',' +
    IntToStr(port mod 256) + ')');
end;

{ The connection of the transfer, or 0 with the refusal sent. }
function DataConn(S: PSession): Integer;
begin
  if S^.DataL = 0 then
  begin
    Reply(S, '425 use PASV first');
    Result := 0;
    Exit;
  end;
  Reply(S, '150 opening the data connection');
  Result := TcpAccept(S^.DataL);
  TcpClose(S^.DataL);
  S^.DataL := 0;
  if Result < 0 then
  begin
    Reply(S, '425 no data connection');
    Result := 0;
  end;
end;

procedure Session(C: Integer; const Root: string);
var
  s: TSession;
  buf, line, cmd, arg, rel, data: string;
  d: Integer;
begin
  s.Fd := C;
  s.Root := Root;
  s.Cwd := '';
  s.User := '';
  s.LoggedIn := False;
  s.DataL := 0;
  buf := '';
  Reply(@s, '220 paslang ftpd ready');
  while TcpReadLine(C, buf, line) do
  begin
    HeadRest(Trimmed(line), cmd, arg);
    cmd := UpperOf(cmd);
    if cmd = 'USER' then
    begin
      s.User := arg;
      Reply(@s, '331 password, please');
    end
    else if cmd = 'PASS' then
    begin
      s.LoggedIn := True;
      Reply(@s, '230 logged in as ' + s.User);
    end
    else if cmd = 'QUIT' then
    begin
      Reply(@s, '221 bye');
      Break;
    end
    else if cmd = 'NOOP' then
      Reply(@s, '200 ok')
    else if cmd = 'SYST' then
      Reply(@s, '215 UNIX Type: L8')
    else if not s.LoggedIn then
      Reply(@s, '530 log in first')
    else if cmd = 'TYPE' then
      Reply(@s, '200 type ' + arg)
    else if cmd = 'PWD' then
      Reply(@s, '257 "/' + s.Cwd + '" is the current directory')
    else if (cmd = 'CWD') or (cmd = 'CDUP') then
    begin
      if cmd = 'CDUP' then
        rel := Under(@s, '..')
      else
        rel := Under(@s, arg);
      if IsDir(RealPath(@s, rel)) then
      begin
        s.Cwd := rel;
        Reply(@s, '250 now in /' + rel);
      end
      else
        Reply(@s, '550 no such directory');
    end
    else if cmd = 'PASV' then
      Passive(@s, False)
    else if cmd = 'EPSV' then
      Passive(@s, True)
    else if (cmd = 'LIST') or (cmd = 'NLST') then
    begin
      rel := Under(@s, arg);
      if not IsDir(RealPath(@s, rel)) then
        Reply(@s, '550 no such directory')
      else
      begin
        d := DataConn(@s);
        if d > 0 then
        begin
          TcpWrite(d, Listing(@s, rel, cmd = 'NLST'));
          TcpClose(d);
          Reply(@s, '226 listing sent');
        end;
      end;
    end
    else if cmd = 'RETR' then
    begin
      rel := Under(@s, arg);
      if (rel = '') or not ReadFile(RealPath(@s, rel), data) then
        Reply(@s, '550 no such file')
      else
      begin
        d := DataConn(@s);
        if d > 0 then
        begin
          TcpWrite(d, data);
          TcpClose(d);
          Reply(@s, '226 file sent');
        end;
      end;
    end
    else if cmd = 'STOR' then
    begin
      rel := Under(@s, arg);
      if rel = '' then
        Reply(@s, '553 a file name, please')
      else
      begin
        d := DataConn(@s);
        if d > 0 then
        begin
          data := ReadAll(d);
          TcpClose(d);
          if WriteFile(RealPath(@s, rel), data) then
            Reply(@s, '226 file stored')
          else
            Reply(@s, '550 cannot write ' + arg);
        end;
      end;
    end
    else if cmd = 'MKD' then
    begin
      rel := Under(@s, arg);
      if (rel = '') or IsDir(RealPath(@s, rel)) then
        Reply(@s, '550 cannot make ' + arg)
      else if EnsureDir(RealPath(@s, rel)) then
        Reply(@s, '257 "/' + rel + '" made')
      else
        Reply(@s, '550 cannot make ' + arg);
    end
    else if cmd = 'RMD' then
    begin
      rel := Under(@s, arg);
      if (rel = '') or not IsDir(RealPath(@s, rel)) then
        Reply(@s, '550 no such directory')
      else
      begin
        RemoveDir(RealPath(@s, rel));
        if IsDir(RealPath(@s, rel)) then
          Reply(@s, '550 not empty')
        else
          Reply(@s, '250 removed');
      end;
    end
    else if cmd = 'DELE' then
    begin
      rel := Under(@s, arg);
      if (rel = '') or not FileExists(RealPath(@s, rel)) then
        Reply(@s, '550 no such file')
      else
      begin
        RemoveFile(RealPath(@s, rel));
        Reply(@s, '250 deleted');
      end;
    end
    else if cmd = 'SIZE' then
    begin
      rel := Under(@s, arg);
      if (rel = '') or not FileExists(RealPath(@s, rel)) then
        Reply(@s, '550 no such file')
      else
        Reply(@s, '213 ' + IntToStr(FileSize(RealPath(@s, rel))));
    end
    else
      Reply(@s, '502 ' + cmd + ' is not a command here');
  end;
  if s.DataL > 0 then
    TcpClose(s.DataL);
  TcpClose(C);
end;

procedure Listen(L: Integer; const Root: string);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Session(c, Root);
  end;
end;

{ ---- the client ---- }

{ The reply to a command: its lines up to the last one of the code,
  the code given back; 0 when the connection ends. }
function Answer(C: Integer; var Buf: string; out Text: string): Integer;
var
  line: string;
begin
  Result := 0;
  Text := '';
  while TcpReadLine(C, Buf, line) do
  begin
    line := Trimmed(line);
    Text := Text + line + #10;
    if (Length(line) >= 4) and (line[4] = ' ') then
    begin
      Result := StrToIntDef(Copy(line, 1, 3), 0);
      Exit;
    end;
  end;
end;

function Ask(C: Integer; var Buf: string; const Cmd: string; out Text: string): Integer;
begin
  TcpWrite(C, Cmd + #13#10);
  Result := Answer(C, Buf, Text);
end;

{ PASV, and a connection to the port its reply names: h1,h2,h3,h4,p1,p2. }
function OpenData(C: Integer; var Buf: string; const Host: string): Integer;
var
  text, num: string;
  i, k, port: Integer;
  parts: array[0..5] of Integer;
begin
  Result := -1;
  if Ask(C, Buf, 'PASV', text) <> 227 then
    Exit;
  i := 1;
  while (i <= Length(text)) and (text[i] <> '(') do
    i := i + 1;
  i := i + 1;
  for k := 0 to 5 do
  begin
    num := '';
    while (i <= Length(text)) and (text[i] >= '0') and (text[i] <= '9') do
    begin
      num := num + text[i];
      i := i + 1;
    end;
    parts[k] := StrToIntDef(num, 0);
    i := i + 1;
  end;
  port := parts[4] * 256 + parts[5];
  Result := TcpConnectTo(Host, port);
end;

{ The client of the command line: prints every reply. }
procedure Client(const Host: string; Port: Integer; const User, Pass, Cmd, Name: string);
var
  c, d, code: Integer;
  buf, text, data: string;
begin
  c := TcpConnectTo(Host, Port);
  if c < 0 then
  begin
    WriteLn('ftpd: cannot connect to ', Host, ' port ', Port);
    Halt(1);
  end;
  buf := '';
  Answer(c, buf, text);
  Write(text);
  Ask(c, buf, 'USER ' + User, text);
  Write(text);
  if Ask(c, buf, 'PASS ' + Pass, text) <> 230 then
  begin
    Write(text);
    Halt(1);
  end;
  Write(text);
  if (Cmd = 'ls') or (Cmd = 'cat') or (Cmd = 'get') then
  begin
    d := OpenData(c, buf, Host);
    if d < 0 then
    begin
      WriteLn('ftpd: no data connection');
      Halt(1);
    end;
    if Cmd = 'ls' then
      code := Ask(c, buf, 'LIST', text)
    else
      code := Ask(c, buf, 'RETR ' + Name, text);
    Write(text);
    if code <> 150 then
      Halt(1);
    data := ReadAll(d);
    TcpClose(d);
    if Cmd = 'get' then
    begin
      if WriteFile(BaseName(Name), data) then
        WriteLn(Length(data), ' bytes into ', BaseName(Name))
      else
        WriteLn('ftpd: cannot write ', BaseName(Name));
    end
    else
      Write(data);
    Answer(c, buf, text);
    Write(text);
  end
  else if Cmd = 'put' then
  begin
    if not ReadFile(Name, data) then
    begin
      WriteLn('ftpd: cannot read ', Name);
      Halt(1);
    end;
    d := OpenData(c, buf, Host);
    if d < 0 then
    begin
      WriteLn('ftpd: no data connection');
      Halt(1);
    end;
    code := Ask(c, buf, 'STOR ' + BaseName(Name), text);
    Write(text);
    if code <> 150 then
      Halt(1);
    TcpWrite(d, data);
    TcpClose(d);
    Answer(c, buf, text);
    Write(text);
  end
  else
    WriteLn('ftpd: ls, cat name, get name or put name');
  Ask(c, buf, 'QUIT', text);
  Write(text);
  TcpClose(c);
end;

{ ---- the self-test ---- }

{ A connection that has said its greeting, or -1: the greeting is read
  with a deadline and a new connection tried when it does not come. A
  burst of connections past the kernel's SYN backlog is answered with
  SYN cookies, and one whose last ACK meets a full accept queue is
  dropped with nothing kept to retry it: the client holds a connection
  the server never had, and where the server speaks first both would
  wait for ever (termd has the same). }
function Greeted(Port: Integer; var Buf: string): Integer;
var
  k, c: Integer;
  text: string;
begin
  Result := -1;
  for k := 1 to 5 do
  begin
    c := TcpConnectTo('127.0.0.1', Port);
    if c >= 0 then
    begin
      Buf := TcpReadDeadline(c, 512, 3000);
      if (Buf <> '') and (Answer(c, Buf, text) = 220) then
      begin
        Result := c;
        Exit;
      end;
      TcpClose(c);
    end;
  end;
end;

{ One session: log in, make a directory and go there, store a file,
  list, fetch it back and compare, remove the file and the directory. }
procedure TestClient(Port, Id: Integer);
var
  c, d: Integer;
  buf, text, name, sub, body, back: string;
  ok: Boolean;
begin
  ok := False;
  buf := '';
  c := Greeted(Port, buf);
  if c >= 0 then
  begin
    name := 'f' + IntToStr(Id) + '.txt';
    sub := 'd' + IntToStr(Id);
    body := 'hello from session ' + IntToStr(Id) + #10;
    body := body + body + body + body;
    ok := (Ask(c, buf, 'USER test', text) = 331) and
      (Ask(c, buf, 'PASS x', text) = 230) and (Ask(c, buf, 'MKD ' + sub, text) = 257) and
      (Ask(c, buf, 'CWD ' + sub, text) = 250) and
      (Ask(c, buf, 'PWD', text) = 257) and (Copy(text, 1, 6 + Length(sub)) = '257 "/' + sub);
    if ok then
    begin
      d := OpenData(c, buf, '127.0.0.1');
      ok := (d >= 0) and (Ask(c, buf, 'STOR ' + name, text) = 150);
      if ok then
      begin
        TcpWrite(d, body);
        TcpClose(d);
        ok := Answer(c, buf, text) = 226;
      end;
    end;
    if ok then
      AtomicAdd(@stored, 1);
    if ok then
    begin
      d := OpenData(c, buf, '127.0.0.1');
      ok := (d >= 0) and (Ask(c, buf, 'NLST', text) = 150);
      if ok then
      begin
        back := ReadAll(d);
        TcpClose(d);
        ok := (Answer(c, buf, text) = 226) and Has(back, name + #13#10);
      end;
    end;
    if ok then
    begin
      d := OpenData(c, buf, '127.0.0.1');
      ok := (d >= 0) and (Ask(c, buf, 'RETR ' + name, text) = 150);
      if ok then
      begin
        back := ReadAll(d);
        TcpClose(d);
        ok := (Answer(c, buf, text) = 226) and (back = body);
      end;
    end;
    if ok then
      AtomicAdd(@fetched, 1);
    if ok then
      ok := (Ask(c, buf, 'DELE ' + name, text) = 250) and (Ask(c, buf, 'CDUP', text) = 250) and
        (Ask(c, buf, 'RMD ' + sub, text) = 250);
    Ask(c, buf, 'QUIT', text);
    TcpClose(c);
  end;
  if not ok then
    AtomicAdd(@bad, 1);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, lim: Integer;
  dir: string;
begin
  lim := RaiseFdLimit;
  if lim < 8 * N + 64 then
    N := (lim - 64) div 8;
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('ftpd: cannot listen');
    Halt(1);
  end;
  dir := '/tmp/paslang-ftpd-' + IntToStr(TcpPort(l));
  if not EnsureDir(dir) then
  begin
    WriteLn('ftpd: cannot make ', dir);
    Halt(1);
  end;
  pas Listen(l, dir);
  done.Add(N);
  for i := 1 to N do
    pas TestClient(TcpPort(l), i);
  done.Wait;
  RemoveDir(dir);
  WriteLn(N, ' sessions, ', stored, ' stored, ', fetched, ' fetched, ', bad, ' bad');
  if (stored <> N) or (fetched <> N) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

var
  port, l: Integer;
  root: string;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if (ParamCount >= 6) and (ParamStr(1) = '-client') then
  begin
    if ParamCount >= 7 then
      Client(ParamStr(2), StrToIntDef(ParamStr(3), 21), ParamStr(4), ParamStr(5), ParamStr(6), ParamStr(7))
    else
      Client(ParamStr(2), StrToIntDef(ParamStr(3), 21), ParamStr(4), ParamStr(5), ParamStr(6), '');
    Exit;
  end;
  port := 2121;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 2121);
  root := '.';
  if ParamCount >= 2 then
    root := ParamStr(2);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('ftpd: cannot listen on port ', port);
    Halt(1);
  end;
  WriteLn('ftpd: listening on port ', TcpPort(l), ', serving ', root);
  Listen(l, root);
end.
```

### NTP server example

An NTP server, SNTP after RFC 4330 over UDP, with its client: a
48-byte packet with timestamps as seconds since 1900 and a binary
fraction of a second; the server gives back the client's transmit time
and adds its own clock at receipt and at answer, and the client works
out the offset of the server's clock from its own and the round trip
from the four times. `ntpd -query host [port]` asks any server, `ntpd
[port]` serves the clock of this machine (port 123 needs root), and
`ntpdate -q` or `chronyc` can ask it.

`examples/ntpd.paslang`:

```pascal
{ An NTP time server and its client (P119): SNTP, RFC 4330, over UDP.
  A request is a 48-byte packet in client mode; the answer carries the
  server's clock as it received the request and as it answers, so the
  client works out its offset from the server and the round trip.

    ntpd [port]              serve (123 needs root; 1123 by default) until killed
    ntpd -query host [port]  ask a server once: the offset and the delay
    ntpd -selftest [n]       n client routines (2000 by default) ask this
                             process's own server and check the answer

  make check runs the self-test on both machines. }
program ntpd;

uses pasnet, paslib, pastime;

const
  Era = 2208988800;         { seconds from 1900 to 1970: NTP time is since 1900 }

var
  answered, missed, bad: Integer;
  done: WaitGroup;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

{ An NTP timestamp, 64 bits: seconds since 1900 above, the fraction of
  a second in 1/2^32 below; and back to nanoseconds since 1970. }
function NtpOf(Ns: Int64): Int64;
var
  secs, fr: Int64;
begin
  secs := Ns div 1000000000 + Era;
  fr := ((Ns mod 1000000000) shl 32) div 1000000000;
  Result := (secs shl 32) or fr;
end;

function NsOf(T: Int64): Int64;
var
  secs, fr: Int64;
begin
  secs := (T shr 32) - Era;
  fr := T and $FFFFFFFF;
  Result := secs * 1000000000 + (fr * 1000000000) shr 32;
end;

{ The eight bytes of a timestamp at position P of a packet, big-endian. }
procedure PutStamp(var Pk: string; P: Integer; T: Int64);
var
  i: Integer;
begin
  for i := 0 to 7 do
    Pk[P + i] := Chr((T shr (56 - 8 * i)) and 255);
end;

function GetStamp(const Pk: string; P: Integer): Int64;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to 7 do
    Result := (Result shl 8) or Ord(Pk[P + i]);
end;

{ The answer to a request: the version the client spoke, mode 4 (a
  server), stratum 1 (this clock), the request's transmit time given
  back as its originate time, and our clock at receipt and at answer. }
function Answer(const Req: string; Received: Int64): string;
var
  pk: string;
  i: Integer;
begin
  SetLength(pk, 48);
  for i := 1 to 48 do
    pk[i] := #0;
  pk[1] := Chr((Ord(Req[1]) and $38) or 4);     { LI 0, the version, mode 4 }
  pk[2] := #1;                                  { stratum 1 }
  pk[3] := Req[3];                              { the poll interval, as asked }
  pk[4] := Chr(256 - 20);                       { precision 2^-20 s }
  pk[13] := 'L';                                { the reference: LOCL }
  pk[14] := 'O';
  pk[15] := 'C';
  pk[16] := 'L';
  PutStamp(pk, 17, NtpOf(Received));            { the reference time }
  for i := 0 to 7 do
    pk[25 + i] := Req[41 + i];                  { originate: the client's transmit }
  PutStamp(pk, 33, NtpOf(Received));            { receive }
  PutStamp(pk, 41, NtpOf(NowNanos));            { transmit }
  Result := pk;
end;

procedure Serve(Fd: Integer);
var
  req, host: string;
  port: Integer;
begin
  while True do
  begin
    req := UdpRecvFrom(Fd, 512, host, port);
    if (Length(req) >= 48) and ((Ord(req[1]) and 7) = 3) then
      UdpSendTo(Fd, host, port, Answer(req, NowNanos));
  end;
end;

{ A request: version 4, mode 3, our clock as the transmit time. }
function Request(T1: Int64): string;
var
  i: Integer;
begin
  SetLength(Result, 48);
  for i := 1 to 48 do
    Result[i] := #0;
  Result[1] := Chr((4 shl 3) or 3);
  PutStamp(Result, 41, NtpOf(T1));
end;

{ One exchange: the offset of the server's clock from ours and the
  round trip, both in nanoseconds; False when no answer comes in Ms. }
function Query(const Host: string; Port, Ms: Integer; out Offset, Delay: Int64): Boolean;
var
  fd, p: Integer;
  t1, t2, t3, t4: Int64;
  rep, from: string;
begin
  Result := False;
  fd := UdpBindAt('', 0);
  if fd < 0 then
    Exit;
  t1 := NowNanos;
  if UdpSendTo(fd, Host, Port, Request(t1)) < 0 then
  begin
    UdpClose(fd);
    Exit;
  end;
  rep := UdpRecvFromMs(fd, 512, Ms, from, p);
  t4 := NowNanos;
  UdpClose(fd);
  if (Length(rep) < 48) or ((Ord(rep[1]) and 7) <> 4) then
    Exit;
  if GetStamp(rep, 25) <> NtpOf(t1) then
    Exit;                    { not the answer to this request }
  t2 := NsOf(GetStamp(rep, 33));
  t3 := NsOf(GetStamp(rep, 41));
  Offset := ((t2 - t1) + (t3 - t4)) div 2;
  Delay := (t4 - t1) - (t3 - t2);
  Result := True;
end;

procedure Client(Port, Id: Integer);
var
  off, del: Int64;
begin
  if not Query('127.0.0.1', Port, 5000, off, del) then
    AtomicAdd(@missed, 1)
  else if (off > 1000000000) or (off < -1000000000) or (del < 0) or (del > 5000000000) then
    AtomicAdd(@bad, 1)
  else
    AtomicAdd(@answered, 1);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  fd, i, lim: Integer;
begin
  lim := RaiseFdLimit;
  if lim < N + 64 then
    N := lim - 64;
  fd := UdpBindAt('127.0.0.1', 0);
  if fd < 0 then
  begin
    WriteLn('ntpd: cannot bind');
    Halt(1);
  end;
  SockBuffers(fd, 4 * 1024 * 1024, 4 * 1024 * 1024);
  pas Serve(fd);
  done.Add(N);
  for i := 1 to N do
    pas Client(UdpPort(fd), i);
  done.Wait;
  WriteLn(N, ' queries, ', answered, ' answered, ', missed, ' missed, ', bad, ' bad');
  if (answered <> N) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

var
  port, fd: Integer;
  off, del: Int64;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '-query') then
  begin
    port := 123;
    if ParamCount >= 3 then
      port := StrToIntDef(ParamStr(3), 123);
    if Query(ParamStr(2), port, 3000, off, del) then
      WriteLn('offset ', off div 1000000, ' ms, delay ', del div 1000000, ' ms, server time ',
        StampStr((NowNanos + off) div 1000000000))
    else
    begin
      WriteLn('ntpd: no answer from ', ParamStr(2));
      Halt(1);
    end;
    Exit;
  end;
  port := 1123;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 1123);
  fd := UdpBindAt('', port);
  if fd < 0 then
  begin
    WriteLn('ntpd: cannot bind port ', port);
    Halt(1);
  end;
  WriteLn('ntpd: serving time on port ', UdpPort(fd));
  Serve(fd);
end.
```

### WebSocket server example

A WebSocket server, RFC 6455: the HTTP handshake with the accept
key from `Sha1` and a base64 written in the program, then frames read
by their header (the length in one of three forms, the mask the client
must send), unmasked; text back to the sender on `/echo`, to every
other connection on `/chat` through a channel per connection and one
writer routine, `ping` answered by `pong`, `close` by `close`. A
browser reaches it with `new WebSocket('ws://host:8081/echo')`; `wsd
-send host port path text` is a client for one frame.

`examples/wsd.paslang`:

```pascal
{ A WebSocket server (P119): RFC 6455 over the HTTP handshake, the
  accept key from Sha1 and base64, frames masked by the client and
  unmasked by the server, ping answered by pong, close by close. A
  connection to /echo gets every text frame back; one to /chat gets
  what every other connection there sends, through a channel per
  connection and one writer routine, as termd does.

    wsd [port]               serve (8081 by default) until killed
    wsd -send host port path text
                             a client: the handshake, one text frame,
                             the frame that comes back, printed
    wsd -selftest [n]        n client routines (2000 by default) on
                             /echo, three frames each, every echo
                             checked, in this same process

  A browser reaches it with new WebSocket('ws://host:8081/echo').
  make check runs the self-test on both machines. }
program wsd;

uses pasnet, paslib;

const
  Guid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
  Frames = 3;

type
  PConn = ^TConn;
  TConn = record
    Fd: Integer;
    Out: chan of string;      { frames to write; '' tells the writer to close }
  end;

var
  echoed, opened, bad: Integer;
  chatters: map[Integer] of PConn;
  guard: Mutex;
  done: WaitGroup;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

{ The word from position I of S up to the next space, I moved past it. }
function Token(const S: string; var I: Integer): string;
var
  j: Integer;
begin
  j := I;
  while (j <= Length(S)) and (S[j] <> ' ') do
    j := j + 1;
  Result := Copy(S, I, j - I);
  I := j;
  while (I <= Length(S)) and (S[I] = ' ') do
    I := I + 1;
end;

function Trimmed(const S: string): string;
begin
  Result := S;
  while (Result <> '') and ((Result[Length(Result)] = #13) or (Result[Length(Result)] = ' ')) do
    SetLength(Result, Length(Result) - 1);
end;

function ToLowerStr(const S: string): string;
var
  i: Integer;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if (Result[i] >= 'A') and (Result[i] <= 'Z') then
      Result[i] := Chr(Ord(Result[i]) + 32);
end;

{ Base64 of any string, RFC 4648, with the = padding. }
function Base64(const S: string): string;
const
  Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  i, n, v: Integer;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    n := Length(S) - i + 1;
    if n > 3 then
      n := 3;
    v := Ord(S[i]) shl 16;
    if n >= 2 then
      v := v or (Ord(S[i + 1]) shl 8);
    if n = 3 then
      v := v or Ord(S[i + 2]);
    Result := Result + Alphabet[((v shr 18) and 63) + 1] + Alphabet[((v shr 12) and 63) + 1];
    if n >= 2 then
      Result := Result + Alphabet[((v shr 6) and 63) + 1]
    else
      Result := Result + '=';
    if n = 3 then
      Result := Result + Alphabet[(v and 63) + 1]
    else
      Result := Result + '=';
    i := i + 3;
  end;
end;

{ The accept key of a handshake: base64 of the SHA-1 of the client's
  key and the GUID of the protocol. }
function AcceptKey(const Key: string): string;
begin
  Result := Base64(Sha1(Key + Guid));
end;

{ A frame to write: FIN set, the opcode, the length in its form, the
  payload; masked with the four bytes when the sender is a client. }
function Frame(Opcode: Integer; const Payload: string; Masked: Boolean; Mask: Integer): string;
var
  n, i: Integer;
  m: array[0..3] of Char;
  data: string;
begin
  n := Length(Payload);
  Result := Chr($80 or Opcode);
  if Masked then
    i := $80
  else
    i := 0;
  if n < 126 then
    Result := Result + Chr(i or n)
  else if n < 65536 then
    Result := Result + Chr(i or 126) + Chr(n shr 8) + Chr(n and 255)
  else
    Result := Result + Chr(i or 127) + #0#0#0#0 + Chr((n shr 24) and 255) + Chr((n shr 16) and 255) +
      Chr((n shr 8) and 255) + Chr(n and 255);
  if not Masked then
  begin
    Result := Result + Payload;
    Exit;
  end;
  m[0] := Chr((Mask shr 24) and 255);
  m[1] := Chr((Mask shr 16) and 255);
  m[2] := Chr((Mask shr 8) and 255);
  m[3] := Chr(Mask and 255);
  data := Payload;
  for i := 1 to n do
    data[i] := Chr(Ord(data[i]) xor Ord(m[(i - 1) and 3]));
  Result := Result + m[0] + m[1] + m[2] + m[3] + data;
end;

{ The next frame from a connection: its opcode and payload, unmasked;
  False at the end of the stream or on a malformed frame. }
function ReadFrame(Fd: Integer; var Buf: string; out Opcode: Integer; out Payload: string): Boolean;
var
  head, ext, mask: string;
  n, i: Integer;
  masked: Boolean;
begin
  Result := False;
  Opcode := 0;
  Payload := '';
  if not TcpReadN(Fd, 2, Buf, head) then
    Exit;
  Opcode := Ord(head[1]) and 15;
  masked := (Ord(head[2]) and $80) <> 0;
  n := Ord(head[2]) and 127;
  if n = 126 then
  begin
    if not TcpReadN(Fd, 2, Buf, ext) then
      Exit;
    n := (Ord(ext[1]) shl 8) or Ord(ext[2]);
  end
  else if n = 127 then
  begin
    if not TcpReadN(Fd, 8, Buf, ext) then
      Exit;
    n := 0;
    for i := 1 to 8 do
      n := (n shl 8) or Ord(ext[i]);
    if n > 16 * 1024 * 1024 then
      Exit;
  end;
  if masked then
    if not TcpReadN(Fd, 4, Buf, mask) then
      Exit;
  if n > 0 then
    if not TcpReadN(Fd, n, Buf, Payload) then
      Exit;
  if masked then
    for i := 1 to n do
      Payload[i] := Chr(Ord(Payload[i]) xor Ord(mask[((i - 1) and 3) + 1]));
  Result := True;
end;

{ ---- the server ---- }

{ The writer of a connection: frames from its channel to the socket. }
procedure Writer(C: PConn);
var
  f: string;
begin
  while True do
  begin
    f := Recv(C^.Out);
    if f = '' then
      Break;
    if TcpWrite(C^.Fd, f) < 0 then
      Break;
  end;
  TcpClose(C^.Fd);
end;

procedure Broadcast(From: PConn; const Text: string);
var
  id: Integer;
  c: PConn;
  f: string;
begin
  f := Frame(1, Text, False, 0);
  guard.Lock;
  for id, c in chatters do
    if c <> From then
      Send(c^.Out, f);
  guard.Unlock;
end;

{ The handshake, then the frames: text back on /echo, to the others on
  /chat, pong for ping, close for close. }
procedure Serve(Fd: Integer);
var
  buf, line, method, path, key, name, payload: string;
  i, op: Integer;
  c: PConn;
  chat: Boolean;
begin
  AtomicAdd(@opened, 1);
  buf := '';
  key := '';
  if not TcpReadLine(Fd, buf, line) then
  begin
    TcpClose(Fd);
    Exit;
  end;
  i := 1;
  method := Token(Trimmed(line), i);
  path := Token(Trimmed(line), i);
  while TcpReadLine(Fd, buf, line) and (Trimmed(line) <> '') do
  begin
    i := 1;
    name := ToLowerStr(Token(Trimmed(line), i));
    if name = 'sec-websocket-key:' then
      key := Token(Trimmed(line), i);
  end;
  if (method <> 'GET') or (key = '') then
  begin
    TcpWrite(Fd, 'HTTP/1.1 400 Bad Request' + #13#10 + 'Content-Length: 0' + #13#10 + #13#10);
    TcpClose(Fd);
    AtomicAdd(@bad, 1);
    Exit;
  end;
  TcpWrite(Fd, 'HTTP/1.1 101 Switching Protocols' + #13#10 + 'Upgrade: websocket' + #13#10 +
    'Connection: Upgrade' + #13#10 + 'Sec-WebSocket-Accept: ' + AcceptKey(key) + #13#10 + #13#10);
  chat := path = '/chat';
  New(c);
  c^.Fd := Fd;
  c^.Out := MakeChan(64);
  if chat then
  begin
    guard.Lock;
    chatters[Fd] := c;
    guard.Unlock;
  end;
  pas Writer(c);
  while ReadFrame(Fd, buf, op, payload) do
  begin
    if op = 8 then
    begin
      Send(c^.Out, Frame(8, payload, False, 0));
      Break;
    end
    else if op = 9 then
      Send(c^.Out, Frame(10, payload, False, 0))
    else if (op = 1) or (op = 2) then
    begin
      if chat then
        Broadcast(c, payload)
      else
      begin
        AtomicAdd(@echoed, 1);        { counted before the echo leaves: its client can end first }
        Send(c^.Out, Frame(op, payload, False, 0));
      end;
    end;
  end;
  if chat then
  begin
    guard.Lock;
    chatters[Fd] := nil;
    Delete(chatters, Fd);
    guard.Unlock;
  end;
  Send(c^.Out, '');
end;

procedure Listen(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Serve(c);
  end;
end;

{ ---- the client ---- }

{ The handshake from the client's side: the key from Seed, the accept
  checked. The connection, or -1. }
function Open(const Host: string; Port: Integer; const Path: string; Seed: Integer;
  var Buf: string): Integer;
var
  key, line, name, accept: string;
  i: Integer;
  raw: string;
begin
  Result := -1;
  SetLength(raw, 16);
  for i := 1 to 16 do
    raw[i] := Chr((Seed * 7919 + i * 104729) and 255);
  key := Base64(raw);
  Result := TcpConnectTo(Host, Port);
  if Result < 0 then
    Exit;
  TcpWrite(Result, 'GET ' + Path + ' HTTP/1.1' + #13#10 + 'Host: ' + Host + #13#10 +
    'Upgrade: websocket' + #13#10 + 'Connection: Upgrade' + #13#10 +
    'Sec-WebSocket-Key: ' + key + #13#10 + 'Sec-WebSocket-Version: 13' + #13#10 + #13#10);
  Buf := '';
  accept := '';
  if not TcpReadLine(Result, Buf, line) or (Copy(line, 1, 12) <> 'HTTP/1.1 101') then
  begin
    TcpClose(Result);
    Result := -1;
    Exit;
  end;
  while TcpReadLine(Result, Buf, line) and (Trimmed(line) <> '') do
  begin
    i := 1;
    name := ToLowerStr(Token(Trimmed(line), i));
    if name = 'sec-websocket-accept:' then
      accept := Token(Trimmed(line), i);
  end;
  if accept <> AcceptKey(key) then
  begin
    TcpClose(Result);
    Result := -1;
  end;
end;

procedure SendText(const Host: string; Port: Integer; const Path, Text: string);
var
  c, op: Integer;
  buf, payload: string;
begin
  c := Open(Host, Port, Path, 1, buf);
  if c < 0 then
  begin
    WriteLn('wsd: no WebSocket at ', Host, ':', Port, Path);
    Halt(1);
  end;
  TcpWrite(c, Frame(1, Text, True, $12345678));
  if ReadFrame(c, buf, op, payload) then
    WriteLn(payload)
  else
    WriteLn('wsd: no frame came back');
  TcpWrite(c, Frame(8, '', True, $12345678));
  TcpClose(c);
end;

{ A client of the self-test: Frames texts, each echo checked. }
procedure Client(Port, Id: Integer);
var
  c, k, op: Integer;
  buf, text, payload: string;
  ok: Boolean;
begin
  ok := False;
  buf := '';
  c := Open('127.0.0.1', Port, '/echo', Id, buf);
  if c >= 0 then
  begin
    ok := True;
    for k := 1 to Frames do
    begin
      text := 'hello ' + IntToStr(Id) + ' ' + IntToStr(k);
      if TcpWrite(c, Frame(1, text, True, Id * 2654435761 + k)) < 0 then
        ok := False
      else
        ok := ReadFrame(c, buf, op, payload) and (op = 1) and (payload = text);
      if not ok then
        Break;
    end;
    TcpWrite(c, Frame(8, '', True, 1));
    TcpClose(c);
  end;
  if not ok then
    AtomicAdd(@bad, 1);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, lim: Integer;
begin
  lim := RaiseFdLimit;
  if lim < 2 * N + 64 then
    N := (lim - 64) div 2;
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('wsd: cannot listen');
    Halt(1);
  end;
  pas Listen(l);
  done.Add(N);
  for i := 1 to N do
    pas Client(TcpPort(l), i);
  done.Wait;
  WriteLn(N, ' clients, ', N * Frames, ' frames, ', echoed, ' echoed, ', bad, ' bad');
  if (echoed <> N * Frames) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if (ParamCount >= 5) and (ParamStr(1) = '-send') then
  begin
    SendText(ParamStr(2), StrToIntDef(ParamStr(3), 8081), ParamStr(4), ParamStr(5));
    Exit;
  end;
  port := 8081;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 8081);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('wsd: cannot listen on port ', port);
    Halt(1);
  end;
  WriteLn('wsd: WebSocket on port ', TcpPort(l), ' (/echo, /chat)');
  Listen(l);
end.
```

### Chat server example

A chat: rooms over a line protocol, a reader routine per client and
a writer routine on a `select` of the client's channel and a stop
channel, so the reader's end ends the writer without a sentinel line.
A line said goes to every other member of the room through their
channels, and a slow reader holds nobody up beyond the size of its
channel. `chat -connect host port` is the client.

`examples/chat.paslang`:

```pascal
{ A chat server (P119): rooms over TCP, a line protocol. A routine
  reads each client's lines; a second routine writes to it what its
  channel brings, and a select on that channel and a stop channel ends
  the writer when the reader is gone. A line said in a room goes to
  every other member through their channels, so no two routines write
  to one socket at once and a slow reader holds nobody else up beyond
  the size of its channel.

    chat [port]              serve (2324 by default) until killed
    chat -connect host port  a client: your lines go up, the room's
                             come down, until quit or the end of input
    chat -selftest [n]       n clients (2000 by default) in rooms of
                             ten, each says one line and reads the
                             other nine, in this same process

  The commands: name <yours>, join <room>, who, quit; any other line
  is said to the room. }
program chat;

uses pasnet, paslib;

const
  RoomSize = 10;

type
  PClient = ^TClient;
  TClient = record
    Fd: Integer;
    Name, Room: string;
    Out: chan of string;
    Stop: chan of Integer;
  end;
  PRoom = ^TRoom;
  TRoom = record
    Members: map[Integer] of PClient;
  end;

var
  rooms: map[string] of PRoom;
  guard: Mutex;
  nextId, said, delivered, bad: Integer;
  joined, done: WaitGroup;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

{ The first word of S and the rest after the space. }
procedure HeadRest(const S: string; out Head, Rest: string);
var
  i: Integer;
begin
  i := 1;
  while (i <= Length(S)) and (S[i] <> ' ') do
    i := i + 1;
  Head := Copy(S, 1, i - 1);
  while (i <= Length(S)) and (S[i] = ' ') do
    i := i + 1;
  Rest := Copy(S, i, Length(S) - i + 1);
end;

{ ---- the server ---- }

{ The writer: lines from the channel to the socket, until the stop. }
procedure Writer(C: PClient);
var
  line: string;
  x: Integer;
  more: Boolean;
begin
  more := True;
  while more do
    select
      Recv(C^.Out, line):
        if TcpWrite(C^.Fd, line + #10) < 0 then
          more := False;
      Recv(C^.Stop, x):
        more := False;
    end;
  TcpClose(C^.Fd);
end;

{ Under the guard: the client out of its room, the room gone when empty. }
procedure Leave(C: PClient);
var
  r: PRoom;
begin
  if C^.Room = '' then
    Exit;
  r := rooms[C^.Room];
  if r <> nil then
  begin
    Delete(r^.Members, C^.Fd);
    if Length(r^.Members) = 0 then
      Delete(rooms, C^.Room);
  end;
  C^.Room := '';
end;

procedure Enter(C: PClient; const Name: string);
var
  r: PRoom;
begin
  guard.Lock;
  Leave(C);
  r := rooms[Name];
  if r = nil then
  begin
    New(r);
    New(r^.Members);
    rooms[Name] := r;
  end;
  r^.Members[C^.Fd] := C;
  C^.Room := Name;
  guard.Unlock;
end;

{ The line to every other member of the client's room. }
procedure Say(C: PClient; const Text: string);
var
  r: PRoom;
  id: Integer;
  m: PClient;
begin
  guard.Lock;
  r := nil;
  if C^.Room <> '' then
    r := rooms[C^.Room];
  if r <> nil then
    for id, m in r^.Members do
      if m <> C then
        Send(m^.Out, '[' + C^.Name + '] ' + Text);
  guard.Unlock;
end;

function Who(C: PClient): string;
var
  r: PRoom;
  id: Integer;
  m: PClient;
begin
  Result := '';
  guard.Lock;
  r := nil;
  if C^.Room <> '' then
    r := rooms[C^.Room];
  if r <> nil then
    for id, m in r^.Members do
      if Result = '' then
        Result := m^.Name
      else
        Result := Result + ' ' + m^.Name;
  guard.Unlock;
  if Result = '' then
    Result := 'nobody: join a room first';
end;

{ The reader of a client: its lines, the commands, the rest said. }
procedure Serve(Fd: Integer);
var
  c: PClient;
  buf, line, cmd, arg: string;
begin
  New(c);
  c^.Fd := Fd;
  c^.Name := 'guest' + IntToStr(AtomicAdd(@nextId, 1));
  c^.Room := '';
  c^.Out := MakeChan(256);
  c^.Stop := MakeChan(1);
  pas Writer(c);
  Send(c^.Out, 'welcome ' + c^.Name + ': name <yours>, join <room>, who, quit; anything else is said');
  buf := '';
  while TcpReadLine(Fd, buf, line) do
  begin
    HeadRest(line, cmd, arg);
    if cmd = 'quit' then
      Break
    else if (cmd = 'name') and (arg <> '') then
    begin
      c^.Name := arg;
      Send(c^.Out, 'you are ' + arg);
    end
    else if (cmd = 'join') and (arg <> '') then
    begin
      Enter(c, arg);
      Send(c^.Out, 'in ' + arg + ' with ' + Who(c));
    end
    else if cmd = 'who' then
      Send(c^.Out, Who(c))
    else if line <> '' then
    begin
      AtomicAdd(@said, 1);            { counted before the line leaves: the clients can end first }
      Say(c, line);
    end;
  end;
  guard.Lock;
  Leave(c);
  guard.Unlock;
  Send(c^.Stop, 1);
end;

procedure Listen(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Serve(c);
  end;
end;

{ ---- the client ---- }

procedure Down(C: Integer);
var
  buf, line: string;
begin
  buf := '';
  while TcpReadLine(C, buf, line) do
    WriteLn(line);
  Halt(0);
end;

procedure Connect(const Host: string; Port: Integer);
var
  c: Integer;
  line: string;
begin
  c := TcpConnectTo(Host, Port);
  if c < 0 then
  begin
    WriteLn('chat: cannot connect to ', Host, ' port ', Port);
    Halt(1);
  end;
  pas Down(c);
  while True do
  begin
    if Eof then                   { the end of the input, never an empty line }
      line := 'quit'
    else
      ReadLn(line);
    if TcpWrite(c, line + #10) < 0 then
      Break;
    if line = 'quit' then
      Break;
  end;
  Sleep(100);
  TcpClose(c);
end;

{ ---- the self-test ---- }

{ A connection that has said its greeting, or -1: the greeting is read
  with a deadline and a new connection tried when it does not come. A
  burst of connections past the kernel's SYN backlog is answered with
  SYN cookies, and one whose last ACK meets a full accept queue is
  dropped with nothing kept to retry it: the client holds a connection
  the server never had, and where the server speaks first both would
  wait for ever (termd has the same). }
function Greeted(Port: Integer; var Buf: string): Integer;
var
  k, c: Integer;
  line: string;
begin
  Result := -1;
  for k := 1 to 5 do
  begin
    c := TcpConnectTo('127.0.0.1', Port);
    if c >= 0 then
    begin
      Buf := TcpReadDeadline(c, 512, 3000);
      if (Buf <> '') and TcpReadLine(c, Buf, line) and (Copy(line, 1, 8) = 'welcome ') then
      begin
        Result := c;
        Exit;
      end;
      TcpClose(c);
    end;
  end;
end;

{ A client: named, in its room, then (everyone in) one line said and
  the others' lines read. The room of client i is i div RoomSize. }
procedure TestClient(Port, Id, Expect: Integer);
var
  c, got: Integer;
  buf, line: string;
  ok: Boolean;
begin
  ok := False;
  got := 0;
  buf := '';
  c := Greeted(Port, buf);
  if c >= 0 then
  begin
    ok := True;
    if ok then
    begin
      TcpWrite(c, 'name c' + IntToStr(Id) + #10);
      ok := TcpReadLine(c, buf, line) and (line = 'you are c' + IntToStr(Id));
    end;
    if ok then
    begin
      TcpWrite(c, 'join room' + IntToStr(Id div RoomSize) + #10);
      ok := TcpReadLine(c, buf, line) and (Copy(line, 1, 3) = 'in ');
    end;
    joined.Done;
    joined.Wait;                      { everyone is in before anyone speaks }
    if ok then
    begin
      TcpWrite(c, 'hi from c' + IntToStr(Id) + #10);
      while (got < Expect) and TcpReadLine(c, buf, line) do
        if (Copy(line, 1, 2) = '[c') and (Copy(line, Length(line) - 7, 8) = 'hi from ') or
          (Length(line) > 10) and (Copy(line, 1, 2) = '[c') then
          got := got + 1
        else
        begin
          ok := False;
          Break;
        end;
      ok := ok and (got = Expect);
    end;
    TcpWrite(c, 'quit' + #10);
    TcpClose(c);
  end
  else
    joined.Done;
  AtomicAdd(@delivered, got);
  if not ok then
    AtomicAdd(@bad, 1);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  l, i, lim, size, expect: Integer;
begin
  lim := RaiseFdLimit;
  if lim < 2 * N + 64 then
    N := (lim - 64) div 2;
  l := TcpListen(0);
  if l < 0 then
  begin
    WriteLn('chat: cannot listen');
    Halt(1);
  end;
  New(rooms);
  pas Listen(l);
  done.Add(N);
  joined.Add(N);
  expect := 0;
  for i := 0 to N - 1 do
  begin
    size := N - (i div RoomSize) * RoomSize;
    if size > RoomSize then
      size := RoomSize;
    expect := expect + size - 1;
    pas TestClient(TcpPort(l), i, size - 1);
  end;
  done.Wait;
  WriteLn(N, ' clients, ', said, ' said, ', delivered, ' delivered of ', expect, ', ', bad, ' bad');
  if (said <> N) or (delivered <> expect) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routine parks for ever: end without waiting for it }
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if (ParamCount >= 3) and (ParamStr(1) = '-connect') then
  begin
    Connect(ParamStr(2), StrToIntDef(ParamStr(3), 2324));
    Exit;
  end;
  port := 2324;
  if ParamCount >= 1 then
    port := StrToIntDef(ParamStr(1), 2324);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('chat: cannot listen on port ', port);
    Halt(1);
  end;
  WriteLn('chat: rooms on port ', TcpPort(l));
  New(rooms);
  Listen(l);
end.
```

### TCP proxy example

A reverse proxy at the level of TCP: every connection accepted is
joined to a new connection to the backend, and two routines copy the
bytes, one each way, until each side ends; a direction that ends
shuts the write side of the other socket (`TcpShutdown`) so the peer
sees the end, and the last of the two routines closes both. Anything
over TCP goes through as it is. The self-test puts a small HTTP
backend behind it.

`examples/proxy.paslang`:

```pascal
{ A reverse proxy (P119): every connection accepted is joined to a new
  connection to the backend, and two routines copy the bytes, one each
  way, until each side ends; the proxy sees no protocol, so HTTP,
  WebSocket or anything over TCP goes through as it is. Ten thousand
  connections are twenty thousand parked routines.

    proxy [port] host backendport   listen (8082 by default) and forward
                                    to host:backendport until killed
    proxy -selftest [n]             a small HTTP backend, the proxy in
                                    front, n clients (2000 by default)
                                    through it with three requests each
                                    on a kept-alive connection, every
                                    answer checked, in this same process

  make check runs the self-test on both machines. }
program proxy;

uses pasnet, paslib;

const
  Requests = 3;

var
  forwarded, served, bad: Integer;
  done: WaitGroup;

function StrToIntDef(const S: string; Def: Integer): Integer;
var
  v, i: Integer;
begin
  v := 0;
  if S = '' then
  begin
    Result := Def;
    Exit;
  end;
  for i := 1 to Length(S) do
  begin
    if (S[i] < '0') or (S[i] > '9') then
    begin
      Result := Def;
      Exit;
    end;
    v := v * 10 + Ord(S[i]) - 48;
  end;
  Result := v;
end;

function Token(const S: string; var I: Integer): string;
var
  j: Integer;
begin
  j := I;
  while (j <= Length(S)) and (S[j] <> ' ') do
    j := j + 1;
  Result := Copy(S, I, j - I);
  I := j;
  while (I <= Length(S)) and (S[I] = ' ') do
    I := I + 1;
end;

{ ---- the proxy ---- }

{ One direction: what comes from A goes to B until A ends, then B is
  told there is no more (its write side shut); the last of the two
  routines to end closes both. }
procedure Copy1(A, B: Integer; Left: PInteger);
var
  data: string;
begin
  while True do
  begin
    data := TcpRead(A, 65536);
    if data = '' then
      Break;
    if TcpWrite(B, data) < 0 then
      Break;
  end;
  TcpShutdown(B, 1);
  if AtomicAdd(Left, -1) = 0 then
  begin
    TcpClose(A);
    TcpClose(B);
    FreeMem(Left);
  end;
end;

procedure Relay(C: Integer; const Host: string; Port: Integer);
var
  b: Integer;
  left: PInteger;
begin
  b := TcpConnectTo(Host, Port);
  if b < 0 then
  begin
    TcpClose(C);
    AtomicAdd(@bad, 1);
    Exit;
  end;
  AtomicAdd(@forwarded, 1);
  GetMem(left, 8);
  left^ := 2;
  pas Copy1(C, b, left);
  Copy1(b, C, left);
end;

procedure Listen(L: Integer; const Host: string; Port: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Relay(c, Host, Port);
  end;
end;

{ ---- the backend of the self-test: GET /hello, kept alive ---- }

procedure Backend(C: Integer);
var
  buf, line, method, path: string;
  i: Integer;
  body: string;
begin
  buf := '';
  while TcpReadLine(C, buf, line) do
  begin
    if line = '' then
      Continue;
    i := 1;
    method := Token(line, i);
    path := Token(line, i);
    while TcpReadLine(C, buf, line) and (line <> '') do
      ;
    if (method = 'GET') and (path = '/hello') then
      body := 'hello through the proxy' + #10
    else
      body := 'no' + #10;
    AtomicAdd(@served, 1);            { counted before the answer leaves: its client can end first }
    if TcpWrite(C, 'HTTP/1.1 200 OK' + #13#10 + 'Content-Length: ' + IntToStr(Length(body)) + #13#10 +
      'Connection: keep-alive' + #13#10 + #13#10 + body) < 0 then
    begin
      AtomicAdd(@served, -1);
      Break;
    end;
  end;
  TcpClose(C);
end;

procedure BackendListen(L: Integer);
var
  c: Integer;
begin
  while True do
  begin
    c := TcpAccept(L);
    if c < 0 then
      Break;
    pas Backend(c);
  end;
end;

{ A client through the proxy: Requests requests on one connection. }
procedure Client(Port, Id: Integer);
var
  c, k, i, n: Integer;
  buf, line, body: string;
  ok: Boolean;
begin
  c := TcpConnectTo('127.0.0.1', Port);
  if c < 0 then
  begin
    AtomicAdd(@bad, 1);
    done.Done;
    Exit;
  end;
  buf := '';
  for k := 1 to Requests do
  begin
    if TcpWrite(c, 'GET /hello HTTP/1.1' + #13#10 + 'Host: self' + #13#10 + #13#10) < 0 then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
    ok := TcpReadLine(c, buf, line) and (line = 'HTTP/1.1 200 OK');
    n := -1;
    while ok and TcpReadLine(c, buf, line) and (line <> '') do
    begin
      i := 1;
      if Token(line, i) = 'Content-Length:' then
        n := StrToIntDef(Token(line, i), -1);
    end;
    if ok and (n >= 0) then
      ok := TcpReadN(c, n, buf, body) and (body = 'hello through the proxy' + #10)
    else
      ok := False;
    if not ok then
    begin
      AtomicAdd(@bad, 1);
      Break;
    end;
  end;
  TcpClose(c);
  done.Done;
end;

procedure SelfTest(N: Integer);
var
  b, l, i, lim: Integer;
begin
  lim := RaiseFdLimit;
  if lim < 4 * N + 64 then
    N := (lim - 64) div 4;
  b := TcpListen(0);
  l := TcpListen(0);
  if (b < 0) or (l < 0) then
  begin
    WriteLn('proxy: cannot listen');
    Halt(1);
  end;
  pas BackendListen(b);
  pas Listen(l, '127.0.0.1', TcpPort(b));
  done.Add(N);
  for i := 1 to N do
    pas Client(TcpPort(l), i);
  done.Wait;
  WriteLn(N, ' clients, ', forwarded, ' forwarded, ', N * Requests, ' requests, ', served, ' served, ',
    bad, ' bad');
  if (forwarded <> N) or (served <> N * Requests) or (bad <> 0) then
    Halt(1);
  Halt(0);                { the server routines park for ever: end without waiting for them }
end;

var
  port, l: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '-selftest') then
  begin
    if ParamCount >= 2 then
      SelfTest(StrToIntDef(ParamStr(2), 2000))
    else
      SelfTest(2000);
    Exit;
  end;
  if ParamCount < 3 then
  begin
    WriteLn('proxy [port] host backendport, or proxy -selftest [n]');
    Halt(2);
  end;
  port := StrToIntDef(ParamStr(1), 8082);
  RaiseFdLimit;
  l := TcpListenAt('', port, 1024);
  if l < 0 then
  begin
    WriteLn('proxy: cannot listen on port ', port);
    Halt(1);
  end;
  WriteLn('proxy: port ', TcpPort(l), ' to ', ParamStr(2), ':', ParamStr(3));
  Listen(l, ParamStr(2), StrToIntDef(ParamStr(3), 80));
end.
```

### Waiting for network I/O

`pasnet` is written over the compiler's own network words, which every
program has without `uses`:

| Word | What it does |
|---|---|
| `NetListen(port)` | a TCP socket bound to `port` on every IPv4 address and listening, non-blocking, with `SO_REUSEADDR` and `TCP_NODELAY`: its descriptor, or a negative number when that fails |
| `NetPort(fd)` | the socket's local port; 0 when it cannot be read |
| `NetAccept(fd)` | the descriptor of the next connection, parking until one comes; a negative Linux error from accepting or from registering the wait, -9 (`EBADF`) when the listener is closed meanwhile; any number of routines may accept on one listener (1.3.55) |
| `NetConnect(ip4, port)` | a connection to the IPv4 address given as one `Integer` (`127.0.0.1` is `$7F000001`), parking until it is made as Go's `connect` waits (a spurious wake or an interrupted call waits on, 1.1.102): its descriptor, or -1 |
| `NetRead(fd, max, s)` | a procedure: parks until bytes come and puts up to `max` of them (1 to 65536) in the string variable `s`, which is empty at the end of the stream or on an error |
| `NetWrite(fd, s)` | writes all of `s`, parking while the socket is full: the count written, negative on an error |
| `NetClose(fd)` | a procedure: wakes the routines waiting on the descriptor, takes it off the poller and closes it |
| `WaitFd(fd)` | parks until `fd` can be read; 0 on wake, negative errno if registration fails, -9 (`EBADF`) when the descriptor is closed meanwhile |
| `WaitIo(fd, ev)` | parks until `fd` is ready for `ev`: 1 to read, 4 to write; 0 on wake, negative errno if registration fails, -9 (`EBADF`) when the descriptor is closed meanwhile |
| `WaitMs(fd, ev, ms)` | `WaitIo`, which also wakes after `ms` milliseconds; 0 or less does not wait and answers 0, the answer of a deadline that came, as Go answers a deadline already past. Failed registration returns negative errno and removes its deadline, and so does a close of the descriptor, with -9 |

A descriptor a wait has put in the epoll set leaves it before it is
closed, by `NetClose` and by any close made with `Syscall` (`OsClose`,
`FileClose`, `TcpClose`), as Go's poller takes a descriptor out before
it closes it (1.1.241): left in, a socket closed while the thread in
`epoll_wait` looked at it stayed open until that thread came back from
the kernel, and its peer waited for an end of the stream that did not
come. A fork's child closes its copies without touching the set, which
is its parent's.

A close wakes every routine waiting on the descriptor (1.3.55): an
accept, a read, a write, a connect on its way, a datagram, `WaitFd`,
`WaitIo`, `WaitMs` and `WaitAny`, whoever closes it and with whichever
word (`NetClose`, `TcpClose`, `UnixClose`, `UdpClose`, `FileClose`, a
close made with `Syscall`). The wait answers -9 (`EBADF`), the transfer
it belongs to gives that as its error (`NetRead` and `UdpRecvFrom` an
empty string, `NetAccept`, `NetWrite` and `PasIoRead` -9), and the
routine does not follow a descriptor number into a later open file.
A routine that receives its turn after queueing retains the original
generation. A reader also checks the generation after yielding to local work
before its first wait. `WaitAny` arms each member's close watcher when it adds
that member to its epoll set, so a close during setup also ends the wait. Go's close does the same
to the routines blocked on a file (`internal/poll`: "use of closed
file"). So a server ends by closing its listeners and its connections:
the routines parked on them come back and end. Before, they stayed
parked for ever, and a program that waited for them never ended. A
wait that begins while the close is under way waits for it to end, and
then finds the number closed, or the file that has it now. What the
runtime does not see is a close it does not make: `dup2` over a number
or `close_range` wake nobody, though the next wait for that number
finds the old one's registration gone and takes its place.

Any number of routines may wait on one descriptor, for the same
direction or for both (1.3.55): one at a time is registered with epoll
and the others wait their turn, which comes when the first leaves,
woken by the descriptor, by its deadline or by an error; epoll then
looks at the descriptor again, so what one routine left is the next
one's. Two routines reading one socket are both served, and so are five
accepting on one listener. Before, the second wait for a direction took
the first one's registration and the first was never woken.

The three `Wait` words park the routine on the runtime's epoll, one wake
per wait, and the thread goes on with other routines. After a wake the
caller tries its read or its write again. That loop is written once,
in `pasroutines` (1.1.94), as Go's `internal/poll` writes it:
`PasIoRetry(answer, fd, ev, deadline)` takes the answer of a system
call and says whether to make the call again: at once on EINTR (-4),
and on EAGAIN (-11) after the routine has parked until `fd` is ready
for `ev` or until `deadline` passes, a `Nanotime` (`PasIoDeadline(ms)`
is the one `ms` milliseconds from now, 0 or less now; a deadline of 0
is none). A wait that fails leaves its negative errno in `answer`, a
deadline that passed -110 (ETIMEDOUT), and a descriptor epoll does not
take, a file on disk or a directory, its -11, as Go's poller answers
for a descriptor it never registered. `PasIoRead(fd, buf, n,
deadline)` and `PasIoWrite` are one transfer each through it, at most
1 GiB, giving the count or a negative errno; `NetRead`, `NetWrite`,
`ReadLn`, SysUtils' file reads and writes and every word of `pasnet`
use them:

```
nr := 63;                                { read on arm64 }
if Amd64 = 1 then
  nr := 0;                               { read on amd64 }
repeat
  n := Syscall(nr, fd, @buf, 512);       { -4 EINTR, -11 EAGAIN }
until not PasIoRetry(n, fd, 1, 0);       { parks until fd can be read }
n := PasIoRead(fd, @buf, 512, PasIoDeadline(100));   { the same, or -110 after 100 ms }
```

One routine may wait to read a descriptor while another waits to write
it (1.3.1, P667): they are two waits, and each is woken by its own
event, as Go's poller keeps a reader and a writer for a descriptor.
It is the shape of a connection with a routine that reads and others
that write, and of a proxy's two routines. Before, a descriptor had one
registration in the epoll set: the second wait took the place of the
first, and a reader stayed parked for ever once a writer's bytes did
not fit the socket, unless its read had a deadline.
`testdata/twowait` holds both orders,
with deadlines and without, both ends reading and writing at once over
a pair of sockets and over TCP, and descriptors closed and their
numbers used again, on both machines. The waits for writing have an
epoll set of their own, which is a member of the first, so a wait
makes the same system call as before. Two routines that wait for the
same direction of one descriptor are still one wait, and the last to
park is the one woken: a descriptor read by several routines is given
to them in turn, with a mutex, as Go's `internal/poll` does for its
own.

### Files and processes with paslib

`uses paslib` gives files and processes: `ReadFile`, `WriteFile`,
`FileExists`, `ListDir`, `GetEnv`, `Run(exe, args)`, `RunCapture`,
`IntToStr`, `StrToInt64` and string helpers. `uses paslinux` gives the
raw system calls under Pascal names such as `OsOpen`, `OsRead`,
`OsWrite`, `OsFork` and `OsWait`.

The words of `paslib`, with their shapes: `ReadFile(path, out data)`
and `WriteFile(path, data)` take or write the whole of a file and say
whether they could, `ReadPrefix(path, n, out data)` the first `n`
bytes, `FileExists(path)`, `FileSize(path)`, `EnsureDir(path)`,
`CopyFile(src, dst)`, `ReadLink(path, out target)` and
`ListDir(path)`, the names of the entries joined by a newline (`''` for
a directory that cannot be read). A whole file is read into its string
where it stays, at the size the system gives for it and one byte more,
so a regular file takes one read and a second that finds the end, as
Go's `os.ReadFile` does; a pipe or a file of `/proc`, which give no
size, start at 512 bytes and double. For a regular file with a known
size, `ReadRegularFile(path, maxBytes, out data)` checks the open
descriptor and reads that many bytes at most. A negative budget,
a nonregular file, data beyond the budget or a change in size during
the read fails. It returns zero on success or a negative Linux error
number with empty data on failure. Every descriptor `paslib` opens,
and the pipe of `RunCapture`, closes on exec, as Go's do: a program
`Run` starts from another routine at the same moment does not inherit
it, and one meant for a child gets there by `dup2` to the number the
child expects. A piece at a time goes through a
descriptor, an `Int64` below zero when the open failed: `FileOpen`
opens to read, `FileCreate` makes or empties and opens to write,
`FileAppend` opens to add at the end, making the file when it is not
there, `FileEdit` opens to read and write keeping what is there;
`FileRead(fd, n)` gives up to `n` bytes from where the handle stands,
`''` at the end, `FileWrite(fd, data)` the count written,
`FileSeek(fd, off, whence)` moves it (0 from the start, 1 from where
it is, 2 from the end) and gives the new place, `FileTell` where it
is, `FileEnd` moves to the end, and `FileClose` closes. `Run(exe,
args)` runs a program with an `array of string` of arguments and waits
for it, giving the status it ended with; `RunCapture(exe, args, out
output)` also collects what it wrote to standard output and standard
error, read as a pipe is; `LookPath(exe)`
finds a name with no slash in `PATH`, as a shell does. `GetEnv(name)`
reads the environment, `LookupEnv(name, out value)` too and says
whether the name is set at all (`TZ=` is set and empty), `IntToStr`, `StrToInt64(s, out v)`,
`IntToHex2(b)`, `ToLower`, `HasSuffix`, `ChangeExt`, `BaseName`,
`DirName` and `JoinPath` shape strings and paths.

### Signals and file notifications

`uses passignal` gives signals as Go's `os/signal` does (1.1.256,
P439). `SignalNotify(c, [SIGTERM, SIGINT])` makes those signals, sent to
the program, no longer do their default action: each comes as its
number on the `chan of Integer` `c`, and on every other channel that
asked for it. An empty list asks for every signal a program may catch,
and a second call with the same channel adds to its signals. A signal
is sent on without waiting for a receiver, so `c` is made with room
(`MakeChan(1)` is enough for one kind of signal): a channel that is
full misses it, and many of one kind that come together may arrive as
one, as in Go. `SignalStop(c)` returns when no signal can reach `c` any
more. `SignalReset(sigs)` gives each signal the disposition it had
before the program first changed it (an empty list: every one), and
`SignalIgnore(sigs)` has the kernel drop them; neither sends them on any
channel after. `SignalIgnored(sig)` says whether `sig` is dropped,
`SignalRaise(sig)` sends it to the program itself, and `SignalName(sig)`
gives `'SIGTERM'` for 15 and `'SIGRTMIN+3'` for 35. The constants
`SIGHUP` to `SIGSYS`, `SIGRTMIN` and `SIGRTMAX` are Linux's, the same
on both machines. A program may catch every signal from 1 to 64 but the
faults its own instructions raise (`SIGILL`, `SIGTRAP`, `SIGBUS`,
`SIGFPE`, `SIGSEGV`, `SIGSYS`), the two no program catches (`SIGKILL`,
`SIGSTOP`) and the two the runtime keeps (`SIGPIPE`, `SIGURG`):
`SignalNotify`, `SignalReset` and `SignalIgnore` answer `False` for a
list that names one of them, and change nothing.

The kernel's handler only marks the signal and writes to an eventfd;
one routine of the unit, parked on that eventfd, sends it on. So a
routine that waits on the channel parks like any other wait, and while
the unit's routine waits for a signal no program is reported as
deadlocked, as in Go after `signal.Notify`: a signal may still come.
The dispatcher starts as a background routine and can keep waiting
for signals when the program ends. A program it starts (`ExecuteProcess`, `Run`) takes each caught
signal's default action and keeps each ignored one ignored, as the
runtime resets caught handlers before `exec`. `testdata/signals` checks
all of it on both machines.

`uses pasinotify` watches the files of a directory from a routine
(1.3.22, P663), Linux's inotify as an object, with the system call
numbers of both machines inside it: `w := TInotify.Create` (`Valid`,
`Error`), `w.Add(path, kinds)` gives a watch's number (-1 and `Error`
when it fails), `w.Remove(watch)`, and `w.Next(ev, ms)` parks the routine
until an event comes, `ms` passes (below 0 for no limit) or another
routine calls `w.Dispose`, which ends the wait at once and every `Next`
after it. An event (`TInotifyEvent`) is its `Watch`, its `Kinds` as a set
of `TInotifyKind` (`ikCreate`, `ikModify`, `ikCloseWrite`, `ikMovedFrom`,
`ikMovedTo`, `ikDelete`, `ikIsDir` and the rest of inotify's), the
`Cookie` that pairs a rename's two halves and the entry's `Name`. A queue
that overflowed is an event of kind `ikOverflow`, never hidden: events
were lost and the program must look again, as Go's fsnotify says; a
watch removed, by `Remove` or because its file went, gives `ikIgnored`.
The waiting routine parks on an epoll set of the watcher's own that
holds its descriptor and an eventfd, so `Dispose` wakes it as a signal
wakes passignal's routine. `InotifyKindsText(kinds)` names a set for a
log. `Add` rejects an embedded NUL with error 22 (EINVAL), without
watching a truncated path. Large positive timeouts saturate at the latest
representable deadline; events and `Dispose` still wake the routine.
On a valid watcher, `Next` clears a previous error even when it times out;
an invalid watcher preserves its construction error. A watcher freed
while a routine waits in `Next` ends that wait as `Dispose` does, with
`False` and no error (1.3.56): the close of its descriptors wakes the
routine (1.3.55), and that is the watcher's end, not an error of the
wait. After `Free` the watcher holds no descriptor: `Add` and `Remove`
answer error 9 (EBADF), and a second `Free` closes nothing, though its
numbers may be other files' by then. An error of the read or of the wait
ends `Next` at once, whatever time it had left. `testdata/inotify`,
`testdata/inotifylimits` and `testdata/inotifyerrors` check these
contracts on both machines, and `scripts/check_inotify_failures.py` the
failures of the watcher's creation and the arithmetic of its deadline.

```pascal
{ a service that stops cleanly when systemd sends SIGTERM }
stop := MakeChan(1);
SignalNotify(stop, [SIGTERM, SIGINT]);
pas Serve(listener);
sig := Recv(stop);
WriteLn('stopping on ', SignalName(sig));
```

### Routing HTTP requests

`uses httpserver` is an HTTP/1.1 server (1.1.257, P434), as Go's
`net/http` serves: one routine per connection, parked while it waits
for the network (§19), behind a proxy such as Nginx on a Unix socket,
on TCP, or on the sockets systemd passes. A `THttpRouter` takes routes
by method and path: `router.Handle('GET', '/api/items/:id', @GetItem)`
and `router.Handle('POST', '/upload', @Upload, 26214400)`, whose last
argument is the route's limit on a request body (the server's `MaxBody`
when it is left out). A segment `:name` takes one segment of the path
and `*name`, last, the rest of it; a literal segment wins over
`:name`, which wins over `*name`. A path no route takes is answered
404, and one whose routes take other methods 405 with `Allow` listing
them, sorted, `HEAD` with `GET`; a route for `GET` answers `HEAD` too,
with the head alone. A handler is a `procedure(Req: THttpRequest;
Resp: THttpResponse)`. `router.Use(m)` puts a middleware around every
route's handler, the first used outermost: a `THttpMiddleware` is a
`function(Next: THttpHandler): THttpHandler` that gives a closure
(§5), which may answer by itself (a check of a token) or call `Next`.
Routes and middleware are set before `Serve`.

`router.NotFound`, `router.MethodNotAllowed` and `router.Rejected` can
be assigned handlers before `Serve`. They receive the same request and
response types as a route, with `Resp.Status` initialized to the status
that selected the handler. `MethodNotAllowed` also receives the sorted
`Allow` response header. `Rejected` runs for a refusal before the matched
route handler and sees the validated portions of the request head. Its
request body reads as empty and the connection closes after its response.
Each handler can replace the response, redirect, or call `Resp.Abort`.
An unassigned hook uses the built-in response. Route middleware wraps
matched routes.

`Resp.Abort` closes the connection and unwinds the handler. A response
still buffered is discarded. Bytes already sent are followed by the end
of the stream, including when a chunked response is still in progress.
An abort is recorded with `Aborted` in `THttpAccessEntry` and with an
`aborted` suffix in the formatted access log. Its status is zero if the
response head had not gone out. It does not call the handler error log.

`THttpServer.Create(router)` makes a server whose settings are fields,
set before it serves:
- `MaxHeaderBytes` (16384) and `MaxHeaders` (100) bound the request
  line and the header lines, and either past its bound is answered 431;
- `MaxBody` (1 MiB) bounds a body, answered 413;
- `HeaderTimeoutMs` (10 s) is the time from a request's first byte to
  the end of its head, and from a new connection to its first byte.
  It also bounds the TLS handshake when `Tls` is set;
- `IdleTimeoutMs` (60 s) is the time a kept connection waits for its
  next request;
- `BodyTimeoutMs` (60 s) is the time from the end of the head to the
  end of the body;
- `WriteTimeoutMs` (60 s) is the time from the end of the head to the
  end of the answer;
- `ShutdownTimeoutMs` (10 s), below;
- `Tls` accepts TLS on every listener when assigned a loaded
  `TTlsServerConfig` from `pastls`. The default is `nil` for clear HTTP;
- `AccessLog` (on) writes `ip method route status bytes Nms` for each
  served request. The route column contains the registered pattern or
  `-` when no route matched. The IP column uses the socket peer by
  default and `-` when it has no IP address. The line goes to `LogTo`
  when assigned, or to standard output.
- `AccessLogTo` can handle an access entry in place of the formatted
  line. Its `THttpAccessEntry` has `Method`, `Pattern`, `Path` (the raw
  path without its query), `Status`, `Bytes`, `Milliseconds`, `Peer`
  (the socket address with its port), `Forwarded` (the accepted address,
  or an empty string) and `Aborted`. It runs only when `AccessLog` is on.
- A handler exception goes to `ErrorLog` if assigned. The hook receives
  the method, the route pattern and the exception, borrowed for the call.
  The default error line uses the method, route pattern and exception
  class. Default logs omit request paths, queries and exception messages.
- Set `TrustProxy` (off by default) and `TrustedProxies` before `Serve`.
  List exact IPv4 or IPv6 literals for TCP peers, or an exact Unix
  listener path prefixed with `unix:` (for example,
  `unix:/run/app/proxy.sock`). Use the path given to `ListenUnix` or
  bound by systemd for `ListenSystemd`. Restrict access to each listed
  Unix socket with filesystem permissions. Abstract sockets are
  ineligible. The trusted proxy must replace the incoming client header.
  One valid `X-Real-IP` from a trusted proxy supplies `Req.RealIP`,
  `Forwarded` and the formatted IP column. `Req.RemoteAddr` reports the
  transport peer address, which is empty for Unix sockets.

`ListenUnix(path, mode, group)` listens on a Unix socket (a path, or an
abstract `@name`): the file there is removed first, then given `mode`
(`432` is 0660) and `group` (a name of `/etc/group` or a number). Go's
`UnixListener` removes it again when it stops. `ListenTcp(host, port)`
listens on TCP, port 0 asking the kernel for one (`Port`).
On Linux it asks for descriptor table space for one backlog by briefly
duplicating the listening socket into a free close-on-exec slot. It
leaves the process limit unchanged. A failed reservation has no effect
on the listener. Under a burst of TCP connections up to three extra
routines help accept them. Each returns as soon as the queue runs dry.
Only the owner waits on the listener and closes it after all helpers
have returned.
`ListenSystemd` takes the sockets systemd passes for socket activation
(`LISTEN_PID`, `LISTEN_FDS`, from descriptor 3). `Serve` serves until
`Shutdown`, which:
- stops accepting, waking its acceptors through the poller (1.2.377): a
  listening socket is only closed, never shut down, so one systemd passed
  goes on listening for the next start, and a Unix socket whose file
  someone removed stops like any other (`testdata/httpstop`);
- ends the idle connections at once;
- lets the requests in flight finish, with `Connection: close`, within
  `ShutdownTimeoutMs`, and then cuts what is left.
`ServeUntilSignal` serves until SIGTERM or SIGINT (`uses passignal`),
then shuts down and gives the signal, so a service under systemd
stops cleanly. `Active` counts the connections open.

What keeps a service alive is every routine it started with `pas`: the
program ends when its main routine has ended and they have (§10). A
second server, or any loop that runs for ever, started with plain `pas`
keeps the program running after `ServeUntilSignal` has returned, and a
service that wrote that it stopped stays, where systemd waits for it to
end. Start such a loop with `pas background` (1.3.17), and main's end
after `ServeUntilSignal` ends the program; or stop it yourself (its
server's `Shutdown`, a channel it watches) before main ends; `Halt(0)`
ends at once and cuts what is in flight. `examples/twoservers` serves a
public and an admin server, the admin one in the background, and ends
on SIGTERM within its shutdown time (`scripts/check_twoservers.py`, both
machines):

```pascal
  pas background RunAdmin(admin);
  WriteLn('stopped on ', SignalName(pub.ServeUntilSignal));
```

A request (RFC 9110, 9112):
- comes on HTTP/1.1, kept alive unless it says `Connection: close`, or
  on HTTP/1.0, kept alive when it says `Connection: keep-alive`;
- has its body by `Content-Length` or chunked, the trailers read and
  dropped, `Expect: 100-continue` answered as the body is first read;
- answered 400 when it is malformed: a malformed request line, no
  `Host` on HTTP/1.1, a space before a header's colon, a folded line, a
  control byte in a value, two `Content-Length`s that differ,
  `Transfer-Encoding` beside `Content-Length` or on HTTP/1.0, a bad
  escape or a `.` or `..` segment in the path;
- answered 501 for a transfer coding other than chunked, 505 for a
  version other than 1.0 and 1.1, and 417 for an expectation other than
  100-continue;
- after one of these, has its connection closed, as Go does.
A body the handler leaves unread is read and dropped up to 256 KiB, so
the connection is kept; past that it is closed.

`THttpRequest` holds:
- `Method`, `Target` (as sent), `RawPath` and `Path` (percent-decoded),
  `RawQuery` and `Proto`;
- `Header` (a `THttpHeaders`: `Get`, `Values`, `Has`, `Count`, `NameAt`,
  `ValueAt`, names compared without case). The first two fields live
  in the header object. Each validated name and its value share one owned
  block of bytes. A saved string remains valid when another request
  reuses the connection buffer or the connection closes;
- `ContentLength` (-1 when chunked), `RemoteAddr` (the socket peer),
  and `RealIP` (the accepted `X-Real-IP` from a trusted proxy, or an
  empty string);
- `Param(name)`, the route's `:name` or `*name`;
- `Query(name)`, `QueryValues(name)` and `HasQuery(name)`, the query
  decoded as Go's `url.ParseQuery` decodes it (`+` a space, a pair with
  a `;` or a bad escape dropped);
- `Form(name)`, `FormValues(name)` and `HasForm(name)`, the fields of an
  `application/x-www-form-urlencoded` body, read whole within the
  route's limit and decoded as the query is (Go's `PostFormValue`);
- `Cookie(name)` and `HasCookie(name)`, the `Cookie` lines read as Go's
  `readCookies` reads them;
- `ReadBody(n)`, up to `n` bytes of the body, `''` at its end;
  `ReadAllBody`, the whole of it; `ReadJson(depth)`, the body as a
  `json` within the route's limit and a nesting of `depth` (64 by
  default), 400 with the parser's words when it is no JSON;
- `Multipart`, the parts of a `multipart/form-data` body (RFC 7578,
  2046) as a `THttpMultipart`. Its `Next` gives each `THttpPart` in turn
  (`nil` after the last) with its `Name`, its `FileName` (the last
  element of the path the client sent, and the RFC 8187 `filename*`
  when there is one), its `ContentType` and its `Header`. `ReadData(n)`
  gives the part's bytes a piece at a time, so an upload of tens of
  megabytes is never held whole, and `ReadAllData(limit)` gives them
  all.
A read past the route's limit raises `EHttpError` with 413, past
`BodyTimeoutMs` with 408, and on a body that breaks the protocol with
400.

`THttpResponse` holds:
- `Header` (with `Add`, `Put` and `Remove` too), `SetStatus(code)` and
  `Status`;
- `WriteData(s)`: a piece of the body. Up to 16 KiB is held, so a small
  answer goes whole with its `Content-Length` in one write; past that
  the head goes first, chunked unless the handler put a
  `Content-Length`;
- `Flush` (1.3.14, P661): what was written goes out now, so a response
  can be a stream, server-sent events or a long answer in pieces: the
  head first when it has not gone, chunked on HTTP/1.1 unless the
  handler put a `Content-Length`, then the bytes held. The write
  deadline starts again at each flush (`WriteTimeoutMs`), so a stream
  lives as long as it flushes, and `Flush` gives `False` when the
  client is no longer there (a write failed; later writes are dropped),
  as Go's `http.Flusher` and `ResponseController.Flush` do; a handler
  that streams stops at that `False`. `SetWriteDeadline(ms)` sets the
  answer's write deadline to `ms` from now, 0 for none, as Go's
  `ResponseController.SetWriteDeadline`, and a flush keeps it from then
  on. `testdata/httpflush` reads
  each event of a stream while its handler still waits;
- `Reply(code, contentType, body)`; `ReplyText` (text/plain;
  charset=utf-8); `ReplyJson(code, j)` (application/json;
  charset=utf-8); `ReplyError(code, message)`, as Go's `http.Error`;
  `Redirect(code, location)`;
- `SetCookie(c)`: a `THttpCookie` with `Name`, `Value`, `Path`,
  `Domain`, `MaxAge` (0 none, below 0 `Max-Age=0`), `Secure`,
  `HttpOnly` and `SameSite`, written as Go's `Cookie.String` writes it;
- `ServeFile(path, contentType, downloadName)`: a regular file by
  sendfile(2) with its `Content-Length` and, with a name,
  `Content-Disposition: attachment; filename="..."; filename*=UTF-8''...`
  (RFC 6266, RFC 8187). It answers 404 and gives `False` when the file
  is not there.
The server sends `Date` itself and never guesses a `Content-Type`: the
handler names it.

An exception the handler raises answers that request alone, and every
other routine and connection goes on: an `EHttpError` answers its
`Status` with its message as text; any other exception answers 500 and
writes a line on the error output. A checked failure of the runtime in
the handler (an index out of range, a division by zero: §19) is such an
exception since 1.2.378, so it answers 500 too and the server goes on,
as Go's `net/http` recovers a handler's panic (`testdata/httpfault`); a
nil pointer still ends the program. When
the head has already gone, the connection is closed instead.
`ConstantTimeEqual(a, b)` compares two strings in a time that depends
on their length alone, as Go's `crypto/subtle`, for tokens and MACs.
`HttpStatusText`, `HttpDate`, `HttpEscape` and `HttpUnescape` are the
helpers it uses.

The server speaks HTTP/1.1 with optional TLS. A front proxy can
provide HTTP/2, compression and range requests. To let nginx forward
a stream immediately, send `X-Accel-Buffering: no` from the handler
or configure `proxy_buffering off`.

`testdata/httpsrv` checks every limit, deadline,
error and feature above on both machines, the sockets systemd passes
included (`scripts/check_httpsystemd.py`).
`testdata/httpburst` checks queued connections, retained header
fields, a reused input buffer and shutdown. `examples/apisrv` is a
JSON API with a loopback self-test. `scripts/bench/servers.py` compares
it with Go's `net/http`. The Rust implementation and the three-language
comparison are in `scripts/bench/servers/apisrv-rust/`.

```
procedure GetItem(Req: THttpRequest; Resp: THttpResponse);
begin
  Resp.ReplyJson(200, JsonObject(['id', StrToInt(Req.Param('id'))]));
end;

router := THttpRouter.Create;
router.Handle('GET', '/api/items/:id', @GetItem);
srv := THttpServer.Create(router);
srv.ListenUnix('/run/app/app.sock', 432, 'www-data');
srv.ServeUntilSignal;
```

### Password hashing with Argon2

`uses argon2` hashes passwords with Argon2 (RFC 9106; 1.1.258, P438), on
BLAKE2b (RFC 7693), as Go's `golang.org/x/crypto/argon2` computes it.
Each lane runs in its own routine for a slice. Every lane finishes
that slice before the next one starts (P455, P585).
`Argon2idHash(password)` gives the string a users table keeps,
`$argon2id$v=19$m=65536,t=3,p=4$<salt>$<tag>`: RFC 9106's second
recommended option (64 MiB of memory, 3 passes, 4 lanes), a 16-byte
salt from the kernel (`RandomBytes`) and a 32-byte tag, the salt and the
tag in base64 with no padding, as the PHC string format says.
`Argon2idVerify(password, phc)` computes the tag again with the
parameters the string names and compares in a time that depends on the
lengths alone; it answers `False` for a string that is not an
`$argon2id$` string of version 19. `Argon2idHashWith(password, salt, t,
m, p, tagLen)` takes its own parameters, and `Argon2idParse(phc, out t,
m, p, salt, tag)` reads a string without computing. `Argon2idKey`,
`Argon2iKey` and `Argon2dKey(password, salt, t, m, p, tagLen)` give the
raw tag of each type, and `Argon2Raw(mode, password, salt, secret,
data, t, m, p, tagLen)` takes RFC 9106's secret K and associated data X
too; `''` for a parameter outside its range (a salt under 8 bytes, a
tag under 4, no pass, no lane, more than 255 lanes, less than 8 KiB a
lane). A hash of the default parameters holds 64 MiB while it runs and
takes about a tenth of a second on this machine: a login burst of N
users holds N times that, which is the point of the function.

`Blake2b(s, size, key)` is BLAKE2b of 1 to 64 bytes, keyed with up to 64
bytes or `''`; `TBlake2b` with `Blake2bInit`, `Blake2bUpdate` and
`Blake2bFinal` takes a message in pieces. `Base64NoPad(s)` and
`Base64NoPadDecode(s, out r)` are RFC 4648's base64 without padding;
the decoder refuses a byte outside the alphabet, a length of 1 mod 4
and nonzero bits left over. `testdata/argon2kat` checks the reference
implementation's vectors of the three types with a secret and
associated data, RFC 7693's vectors, the PHC string written, parsed and
verified, and the refusals, on both machines.

```
phc := Argon2idHash(password);                 { stored at sign-up }
if Argon2idVerify(password, phc) then ...      { at login }
```

### Ciphers and certificates

`uses pascipher` has the ciphers TLS needs, in pure paslang (1.1.290,
P428), following Go's `crypto/aes`, `crypto/cipher` and
`golang.org/x/crypto`'s `chacha20` and `poly1305` routine by routine.
Keys, nonces, messages and tags are strings of bytes.
- `AesInit(a, key)` makes a `TAes` of a 16, 24 or 32-byte key (FIPS 197)
  and `False` for another size; `AesEncrypt(a, block)` and
  `AesDecrypt(a, block)` take a block of 16 bytes, and
  `AesEncryptBlock(a, src, dst)` and `AesDecryptBlock` two pointers.
  `AesCtr(a, iv, s)` is counter mode over the whole 16-byte counter, as
  Go's `cipher.NewCTR`.
- `GcmInit(g, key)` makes a `TGcm` (SP 800-38D); `GcmSeal(g, nonce,
  plain, ad)` gives the ciphertext followed by its 16-byte tag, and
  `GcmOpen(g, nonce, sealed, ad, plain)` gives `False`, with `plain`
  empty, when the tag does not match. The nonce is 12 bytes in TLS and
  any length but empty otherwise. `GcmSealInto(g, nonce, ad, src, n,
  dst, capacity)` writes the ciphertext and its 16-byte tag into a caller
  buffer of at least `n + 16` bytes. The source can equal the destination
  for in-place sealing or be nil for empty plaintext. The written range
  must otherwise be disjoint from the source and associated data. An
  invalid size, empty nonce or overlapping range returns `False` before
  writing. TLS seals into its reusable record buffer.
- `ChaChaPolySeal(key, nonce, plain, ad)` and `ChaChaPolyOpen(key,
  nonce, sealed, ad, plain)` are RFC 8439's AEAD (a 32-byte key, a
  12-byte nonce); `ChaCha20Xor(key, nonce, counter, s)` and
  `Poly1305Tag(key, s)` its parts.
- `HkdfExtract(hash, salt, ikm)` and `HkdfExpand(hash, prk, info, n)`
  are RFC 5869's, `Tls12Prf(hash, secret, label, seed, n)` RFC 5246's
  P_hash, and `CipherHmac(hash, key, s)` the HMAC they use, on
  `CipherSha256`, `CipherSha384` or `CipherSha512`.

None of them branches on a secret or reads a table with one. AES and
GHASH have a kernel on each machine (AES-NI and PCLMULQDQ, FEAT_AES and
FEAT_PMULL, docs/KERNELS.md) that `-cpu` chooses; the base path works
the S-box out in GF(2^8) eight bytes at a time and multiplies GHASH's
blocks with integer products, so it holds no table either.
`testdata/cipherkat` checks Go's own known answers (FIPS 197, Go's GCM
table, x/crypto's ChaCha20-Poly1305 and Poly1305 tables, RFC 5869),
RFC 8439's examples and SP 800-38A's counter mode, and
`testdata/cipherwyche` Wycheproof's 893 vectors of AES-GCM,
ChaCha20-Poly1305 and HKDF, through the kernels and the base path, on
both machines.

```
g: TGcm;
GcmInit(g, key);                           { 16 or 32 bytes }
sealed := GcmSeal(g, nonce, 'text', ad);   { 4 bytes, then the 16 of the tag }
if GcmOpen(g, nonce, sealed, ad, plain) then ...
```

The public-key units are written in pure paslang, following Go's
cryptographic implementations:
- `uses pasx25519` is X25519 (RFC 7748, Go's `crypto/ecdh` and the
  field of `edwards25519`): `X25519(scalar, u)` is the function itself,
  `X25519PublicKey(priv)` the scalar times the base point using the shared
  Edwards25519 table and the RFC 7748 map to Montgomery coordinates, and
  `X25519Shared(priv, peer, out shared)` the shared secret, `False` for a
  low-order peer whose result is all zeros, as Go refuses it.
- `uses pased25519` provides pure Ed25519 (RFC 8032). `Ed25519PublicKey(seed)`
  derives the 32-byte public key and `Ed25519Sign(seed, message)` returns
  the deterministic 64-byte signature. The seed is a 32-byte binary
  string. An invalid seed length returns an empty result. `Ed25519Keygen`
  obtains a new seed from the kernel CSPRNG and raises on entropy failure.
  Supply distinct variables for its two outputs. Signing uses a shared
  fixed-base table and reads every entry of the selected row for each
  secret digit. For repeated signatures, call
  `Ed25519PrepareSigningKey(seed, out key)` and pass the prepared
  `TEd25519SigningKey` to `Ed25519SignPrepared(key, message)`.
  `Ed25519PreparedPublicKey(key)` returns its public key. A prepared key
  holds private key material and can be shared across pasroutines while
  it is kept unmodified. A wrong seed length clears the prepared key and
  returns `False`. A default key gives empty results.
  `Ed25519Verify(key, message, signature)` uses public width-5 and width-8
  signed digits together in one doubling loop and initializes the reusable
  base table once. It requires `S < L`, canonical encodings of both `A`
  and `R`, and rejects points of small order. It uses the uncofactored
  equation `[S]B - [k]A = R` with `k = SHA512(R || A || message) mod L`,
  matching the strict verifier profile. A mixed-order point can pass when
  this equation holds. `testdata/ed25519kat` checks the
  RFC vectors, the Wycheproof vectors, and simultaneous first use.

- `uses pasnist` is P-256 and P-384 (`NistP256`, `NistP384`; Go's
  `nistec`, its fiat-crypto field code translated by
  `scripts/fiat2pas.py`): `NistPublicKey(curve, priv)` the uncompressed
  point of a private scalar (`''` outside [1, n-1]), `NistEcdh(curve,
  priv, peer, out shared)` the x-coordinate of the product, refusing a
  point off the curve, and `NistEcdsaVerify(curve, pub, hash, r, s)` and
  `NistEcdsaVerifyAsn1(curve, pub, hash, der)` ECDSA verification as
  Go's `crypto/ecdsa` checks it, the DER parsed as strictly.
  `NistEcdsaSign(curve, priv, hash, out r, out s)` signs a precomputed
  SHA-256 digest with P-256 or a SHA-384 digest with P-384. The private
  scalar and digest must be exactly 32 or 48 bytes respectively, and
  the scalar must be in [1, n-1]. Nonces follow RFC 6979, with HMAC
  over the private scalar and reduced digest, and rejection of
  out-of-range candidates. Secret order arithmetic uses fixed public
  loop bounds and mask-based reduction. Each call has its own nonce
  state and returns the same signature for the same inputs.
  On success, `r` and `s` are exactly 32 or 48 big-endian bytes,
  including leading zeros. Their concatenation is the raw ES256 or
  ES384 signature of RFC 7518 §3.4; there is no DER encoding or low-S
  rewriting. `False` clears both outputs. Inputs may alias outputs,
  but `r` and `s` must name distinct variables.
  `NistGenerateKey(curve)` obtains a private scalar from Linux's
  kernel CSPRNG with rejection sampling. It returns `''` on an
  unsupported curve or entropy error, and never falls back to a weak
  generator. Entropy waits use the shared syscall scheduler.
  Generator multiples are compiled constants: the first operation
  performs no table construction or initialization lock. P-256 keeps
  43 affine windows; P-384 keeps 96 affine windows and reconstructs
  the selected point's Z with a mask, reading every entry. Its table
  occupies 138,240 bytes instead of 207,360 bytes of projective points.
  `scripts/nist_tables.py --check` regenerates all constants from
  SEC 1's group law. `make check` independently recomputes every
  point with the library's point operations, checks every P-384
  selection, and detects corrupted limbs and selector defects.
  For VAPID, hash the JWS signing input with SHA-256 and base64url
  encode `r + s`; the signing key must differ from the payload's ECDH
  key (RFC 8292 §3). The application constructs the JWT claims and
  HTTP request. [`signatures`](../examples/signatures.paslang) shows
  key generation, signing and verification.
- `uses pasrsa` is RSA verification (RFC 8017; Go's `bigmod` and
  `fips140/rsa`): `RsaVerifyPkcs1v15(n, e, hash, hashed, sig)` and
  `RsaVerifyPss(n, e, hash, hashed, sig, saltLen)` (`-1` finds the salt
  length) on `RsaSha256`, `RsaSha384`, `RsaSha512` and the rest, with
  Go's checks of the key (1024 bits or more, e odd and below 2^31);
  `RsaPublicKeyInit` makes a key ready once for many checks. `TNat` and
  `TModulus` are Go's `bigmod`, its Montgomery products and
  exponentiations.
- `pasrsa` signs too (1.3.0, P616). A `TRsaPrivateKey` is made by
  `RsaPrivateKeyInit(key, n, e, d, p, q, err)` or, with the three
  Chinese remainder values a key file holds,
  `RsaPrivateKeyInitCrt(key, n, e, d, p, q, dp, dq, qinv, err)`, and is
  refused with its reason in `err` when its parts disagree: `p * q` is
  not `n` (the whole product is compared, where Go takes a multiple),
  a remainder value that does not match, a `d` that disagrees with
  them, primes closer than Fermat's method allows, a modulus under
  1024 bits. `RsaSignPkcs1v15(key, hash, hashed, sig)` is
  RSASSA-PKCS1-v1_5, one signature for a key and a message: JWT's RS256
  is `RsaSignPkcs1v15(key, RsaSha256, Sha256(signingInput), sig)`.
  `RsaSignPss(key, hash, hashed, saltLen, sig)` is RSASSA-PSS with a
  salt from the kernel's generator: `RsaPssSaltEqualsHash` is the
  digest's size (TLS 1.3, JWT's PS256), `RsaPssSaltAuto` the longest the
  key takes, a number that many bytes; `RsaSignPssSalt` takes the salt
  itself, for test vectors. Each gives `False` and an empty signature
  when the key was never made, the digest is not the hash's or the key
  is too short. The private operation is the Chinese remainder form on
  the constant-time arithmetic above, and its result is raised to `e`
  and compared with what was signed before it leaves, so a fault in
  the computation never gives the key's factors away; there is no
  blinding, as there is none in Go's, since nothing in it takes a time
  that depends on the key. A key once made is only read, and any number
  of routines sign with it at once. A key that is refused holds nothing
  afterwards; `RsaPrivateKeyClear(key)` zeroes the secret numbers of a
  key that is no longer needed (a copy made with `:=` shares them and
  is zeroed with it). Keys of more than two primes are not taken.

What touches a secret (the X25519 ladder, the scalar products of ECDH,
the field inversions, signing's order arithmetic and RSA's private
operation) uses constant-time algorithms. Input validity, unbiased nonce rejection and degenerate
signature checks remain explicit. Verification works on public values
and may not be constant time, as Go's. `testdata/nistsign` checks the
literal RFC 6979 P-256/SHA-256 and P-384/SHA-384 signatures, strict
inputs, aliases, scalar boundaries, key generation and concurrent
calls through collection and stack growth. `testdata/x25519kat` checks RFC 7748's
vectors, and `x25519wyche`, `nistwyche` and `rsawyche` Wycheproof's
(518 X25519, 1,530 ECDSA, 1,145 ECDH, 1,394 RSA), on both machines.

The signing gates in `make check` also compare 90 deterministic signatures
with Go's recorded results, model order arithmetic with Python integers,
force nonce/entropy rejection and error paths, and analyze the production
parser's scalar-arithmetic AST for secret-dependent control and addressing.
Compiled arithmetic and nonce mutants must be detected. These checks and
emitted-code review support the constant-time implementation; they are not
a formal proof or cryptographic certification.

RSA's signing is checked in `make check` by `testdata/rsasign` and
`testdata/rsasigwyche` on both machines: with fixed keys of 2048, 3072
and 4096 bits, and two of 2049 and 2050 whose moduli are not whole
octets, its 44 PKCS #1 v1.5 signatures are OpenSSL's byte for byte and
its 44 PSS ones those of an independent model with their salts written
down (`scripts/rsasign_vectors.py`, which works every vector out again);
NIST CAVP's 160 signature generation vectors (FIPS 186-4) and
Wycheproof's 158 come out equal; 54 defective key files are each
refused for their own reason and leave nothing in the key, among them
primes and a private exponent just at their limits, beside good keys
just past them; salts are read back from signatures, whole and
different; eight routines sign with one key at once.
`scripts/check_rsa_faults.py` writes a fault into each half of the
private operation and finds no signature leaving, and with the last
comparison taken out, a signature that factors the modulus; it also
answers for the kernel's generator (an interrupted call, short reads,
an error) and checks whether the signing operation obtained the full
salt. `make check` follows the compiler's parsed private operation and
its callees on amd64 and arm64. It checks branches, memory indices, loop
bounds, division and shift counts. Negative controls insert a branch,
index or bound derived from a limb. The final validity decisions for a
faulted result or an integer that overflows its output bytes are
observable through the operation's success or failure.

On arm64, a program compiled for a processor with `dit` enables
`PSTATE.DIT` for the private RSA operation, secret NIST and X25519 work,
and the AEAD operations in `pascipher`. Each scope restores the
enclosing scope's setting on return or exception. The scheduler applies
the setting of the routine it resumes, including after it parks or
moves to another thread. A new pasroutine begins outside the caller's
scope. See Arm DDI 0487, B1.5.6 and the [kernel catalogue](KERNELS.md).

`uses pasx509` reads and checks certificates as Go's `crypto/x509` does
(1.1.293, P430), routine by routine:
- `X509Parse(der, out cert, out err)` is Go's `ParseCertificate`: a
  `TX509Cert` with its raw parts, validity, public key (`RsaN`, `RsaE`,
  `EcCurve`, `EcPoint`), names, constraints, key usages, extensions and
  `UnhandledCriticalExtensions`; `err` in Go's words.
- `X509VerifyServer(chain, host, now, roots, out err)` checks a chain as
  TLS gets it (DER, the leaf first, the rest intermediates) for a server
  name at a Unix time against `roots` (`nil`: the system's): Go's
  `Verify` with its chain building and limits, validity, name
  constraints, path lengths, key usages, the server-auth EKU and
  `VerifyHostname`, and `err` as Go writes it (`x509: certificate signed
  by unknown authority`, `x509: certificate is valid for a, b, not c`).
  `X509Verify(cert, opts, ...)` takes Go's options in full.
- `TX509Pool` (`AppendCertsFromPEM`, `AddCert`) is a pool of roots;
  `X509SystemRoots(err)` loads the system's once, as Go's
  `SystemCertPool` (`SSL_CERT_FILE`, `SSL_CERT_DIR`, the first of Go's
  files for GNU/Linux, then its directories), and routines may share a pool
  they only read. `PemDecode` and `PemDecodeAll` are `encoding/pem`'s.
- `X509ParsePemRsaKey(pem, out key, out err)` reads an RSA private key
  (1.3.0, P616) from the first block of `pem` that is a private key:
  `PRIVATE KEY`, which is PKCS #8, what OpenSSL writes and what a Google
  service account's JSON holds, or `RSA PRIVATE KEY`, which is PKCS #1.
  `X509ParsePkcs8RsaKey(der, ...)` and `X509ParsePkcs1RsaKey(der, ...)`
  take the DER. They read as Go's `ParsePKCS8PrivateKey` and
  `ParsePKCS1PrivateKey` and are stricter: nothing may follow the key,
  inside its structure or after it, the versions are checked, and the
  three Chinese remainder values come together or not at all (a key
  without them has them worked out). An encrypted key and a key that is
  not RSA are refused by name. The key is then checked whole by
  `pasrsa`, whose reason `err` carries.

Signatures are checked by `pasnist` (ECDSA on P-256 and P-384),
`pasrsa` (PKCS #1 v1.5 and PSS on SHA-256, SHA-384, SHA-512), and
`pased25519` (pure Ed25519, RFC 8410). SHA-1 and MD5 are refused as
Go refuses them. ML-DSA and DSA keys are read and their signatures
give Go's `algorithm unimplemented`.
`testdata/x509verify` gives Go's verdict and text on 1,237 cases (PKIs
made by `CreateCertificate`, Go's own tables, NIST's PKITS, the chains of
two real servers at fixed times), `x509pem` on 522 PEM texts, and
`x509conc` has eight routines share one pool.

### TLS clients and servers

`uses pastls` is a TLS client (1.1.294, P431), Go's `crypto/tls` routine
by routine: TLS 1.3 (RFC 8446) with AES-128-GCM, AES-256-GCM and
ChaCha20-Poly1305 over X25519, P-256 or P-384 (a HelloRetryRequest when
the server wants another group, KeyUpdate both ways) and TLS 1.2 with
ECDHE and the same ciphers (RFC 5289, RFC 7905), the extended master
secret (RFC 7627) and the downgrade sentinel; SNI, ALPN, an empty
certificate when the server asks for one. `pasx509` checks the server's
chain against the trusted roots and verifies its name. `pasnist`,
`pasrsa` and `pased25519` check its handshake signatures in TLS 1.2
and TLS 1.3. Ed25519 uses signature scheme `0x0807` (RFC 8422 and
RFC 8446). AES-GCM comes first when the unit is compiled
for a processor with AES, ChaCha20 first without, as Go orders them. A
program that uses it has `pasconn`'s `TlsDialer` and `TlsUpgrader` set,
so `ImapDial(host, 993, ImapImplicit, ms)`, SMTPS and `https` work with
nothing more. `TlsDial(host, port, ms, config, out err)` and
`TlsClient(stream, config, host, deadline, out err)` give a
`TTlsStream` (a `TNetStream`: `ReadSome`, `WriteAll`, `Dispose` sends
close_notify), with `Version`, `CipherSuite`, `Protocol`,
`PeerCertificates` and `LastError`; `TTlsConfig` has `ServerName`,
`Alpn`, `MinVersion`, `MaxVersion`, `RootsPem` (roots of one's own
instead of the system's), `NowUnix` and Go's `InsecureSkipVerify`, for
tests only. Errors are Go's texts (`tls: failed to verify certificate:
x509: ...`, `remote error: tls: handshake failure`). Every wait parks
the routine until its deadline.

A TLS application read that reaches its deadline returns `-110`. The
next read resumes the same record with its own deadline, including when
the first call received only part of the header or encrypted payload.
Plaintext becomes available after the whole record is authenticated.
A transport EOF inside a record or a connection error breaks the stream.
A deadline during the initial handshake still fails that handshake.

```
uses pasimap, pastls;
c := ImapDial('correo.example.com', 993, ImapImplicit, 15000);   { IMAPS }
```

`TTlsConfig` is a class, as Go's `*tls.Config` is a pointer: `nil` given
to `TlsDial` or `TlsClient` asks for Go's defaults (the host dialed is
the name checked, the system's roots, TLS 1.2 and 1.3, no ALPN), and one
made with `TTlsConfig.Create` has those same defaults until a field is
set (1.2.301, P473). This program sets four of them and is
`testdata/tlsdoc`, which make check compiles and runs against Go's
`crypto/tls` on both machines (`scripts/check_tlsdoc.py` has the manual
show it word for word):

```
program tlsdoc;

uses
  sysutils, paslib, pastls;

var
  cfg: TTlsConfig;
  s: TTlsStream;
  roots, err, got, data: string;
  n, dl: Integer;

begin
  { TTlsConfig is a class: nil asks for Go's defaults, a made one sets what
    it names; the host is checked against ServerName, the roots are
    RootsPem's instead of the system's, NowUnix is the time the
    certificates are checked at (0 is now) }
  cfg := TTlsConfig.Create;
  cfg.ServerName := 'localhost';
  if not ReadFile(ParamStr(3), roots) then
    Halt(1);
  cfg.RootsPem := roots;
  cfg.NowUnix := 1811808000;
  SetLength(cfg.Alpn, 1);
  cfg.Alpn[0] := 'http/1.1';
  s := TlsDial(ParamStr(1), StrToInt(ParamStr(2)), 10000, cfg, err);
  if s = nil then
  begin
    WriteLn('handshake failed: ', err);
    Halt(1);
  end;
  dl := Nanotime + 10000000000;
  s.WriteAll('hello pastls'#10, dl);
  got := '';
  while Pos(#10, got) = 0 do
  begin
    n := s.ReadSome(65536, dl, data);
    if n <= 0 then
      Break;
    got := got + data;
  end;
  Write('TLS ', IntToHex(s.Version, 4), ' ', s.Protocol, ' ', got);
  s.Dispose;
end.
```

`scripts/tls_interop.sh` runs `testdata/tlsinterop` against Go's
`crypto/tls` (25 cases: every version, suite, group and key, the
HelloRetryRequest, ALPN, a certificate request, a MiB each way, wrong
names refused, eight routines at once) and `openssl s_server` (17
cases), on both machines, in make check when Go and openssl are there.

`pastls` also serves TLS 1.3 with a certificate (P628). Load PEM text
with `TTlsServerConfig.LoadKeyPair(certPem, keyPem, out err)` before
serving. Put the leaf first in the chain, followed by intermediates.
An unencrypted PKCS #1 RSA, SEC 1 EC or PKCS #8 key is accepted when
its public key matches the leaf. RSA requires at least 2048 bits.
The server supports RSA-PSS,
P-256 and P-384 ECDSA, and Ed25519 identities. Key establishment uses
X25519, P-256 or P-384 and can retry when a client's first key share
uses another group. The ciphers are AES-128-GCM, AES-256-GCM and
ChaCha20-Poly1305. [RFC 9846](https://www.rfc-editor.org/info/rfc9846)

```
uses paslib, httpserver, pastls;

{ router is configured and certPem and keyPem contain the PEM files. }
config := TTlsServerConfig.Create;
if not config.LoadKeyPair(certPem, keyPem, err) then
begin
  WriteLn(err);
  Halt(1);
end;
server := THttpServer.Create(router);
server.Tls := config;
if not server.ListenTcp('0.0.0.0', 8443) then
  Halt(1);
server.ServeUntilSignal;
```

The HTTP server chooses `http/1.1` when a client offers ALPN. It accepts
HTTP/1.1 from clients that omit ALPN. Keep the loaded config alive and
its fields fixed while serving. For another TCP protocol, use
`TlsServer(raw, config, deadline, out err)`. It owns `raw` on both
success and failure. A standalone server can set `config.Alpn` in
preference order and read `RequestedServerName` and `Protocol` from
the resulting stream. The configuration serves one identity.
TLS 1.3 rotates its traffic keys before reaching the record limit.

To renew a certificate, load a fresh `TTlsServerConfig` and publish
it under a lock only after `LoadKeyPair` succeeds. Take the same lock
to copy the reference for each accepted connection. Release it before
the handshake. Keep the old configuration alive and unchanged for
handshakes and streams using it. One routine may read while another
writes an established `TTlsStream`. Coordinate shutdown and wait for
both routines to finish before `Dispose`. See `testdata/tlsrenew.paslang`.

To measure the server on your machine, compile that example as
`build/tlsrenew` and run the following from the source directory.

```
PASLANG_MAXPROCS=4 TLS_IDLE_COUNT=2048 python3 -IB scripts/check_tlsrenew.py build/tlsrenew
```

The test holds three connections as a baseline and measures the
additional live heap and resident bytes per TLS 1.3 connection, first
idle and then after traffic. It uses separate clients, disables
tickets and collects before sampling. RSS includes allocator and
stack costs. Kernel socket buffers are outside these figures.

Set `config.SessionTickets := True` to enable session resumption. The
config holds up to 1024 resumable sessions, each valid for up to an hour.
Both versions check the SNI and negotiated ALPN against the saved session. TLS 1.3
uses a fresh ephemeral key exchange and matches the cipher suite's KDF
hash. Each connection can issue one single-use ticket after verifying the
client's Finished. Early application data is discarded.
[RFC 9846](https://www.rfc-editor.org/rfc/rfc9846.html#section-4.7.1)

Set `config.MinVersion := TlsVersion12` before serving to also accept
TLS 1.2. The default requires TLS 1.3. A client that offers both gets
TLS 1.3. TLS 1.2 requires the extended main secret extension and uses
ECDHE with the same AEAD ciphers. It also accepts RSA PKCS #1 signatures
with SHA-256, SHA-384 or SHA-512. Each TLS 1.2 connection uses fresh
record keys and ends at its record limit. Renegotiation is disabled.
TLS 1.2 issues a ticket to clients that offer tickets and a session ID
to other clients. Both come from a full handshake with the extended main
secret. Abbreviated handshakes preserve the original cipher suite and
expiry and derive fresh record keys from the new client and server randoms.
[RFC 5077](https://www.rfc-editor.org/info/rfc5077), [RFC 7627](https://www.rfc-editor.org/info/rfc7627), [RFC 9325](https://www.rfc-editor.org/info/rfc9325)

### Streams and HTTP/2

`uses pasconn` gives TCP and Unix streams the same reads and writes used by
the protocol clients. `ReadSome(MaxN, Deadline, out Data)` returns the
bytes read, zero for a nonpositive limit or end of stream, and a negative
errno on failure. `Data` contains its own bytes and can be kept across reads.
`TTcpStream` reuses scratch space for reads up to 64 KiB and reads larger
requests into the result's storage. `ReadInto` reads into a caller's buffer.

Use a zero-initialized `TNetReadBuffer` with `ReadLineFrom` and
`ReadExactFrom` to reuse storage and advance through pending bytes by
position. `Reset` clears the buffer or gives it bytes already read.
`Pending` gives the unread byte count and `TakePending` returns and
consumes those bytes. Both functions still accept a string buffer.
SMTP and IMAP use the positioned buffer across calls. HTTP/1.1 reads
unframed response body data into the returned part's storage when the
remaining framing permits it. `THttpClientResponse.ReadInto(P, MaxN)`
uses the caller's storage and returns zero at body EOF. It can be mixed
with `ReadChunk` and observes the same decoding, limits and deadlines
(P656).

`uses pashttp2` is an HTTP/2 client (1.3.3, P617): RFC 9113 over a TLS
connection whose ALPN chose `h2`, or over TCP for a server known to
speak it there, and HPACK (RFC 7541) whole, following Go's client
(`net/http/internal/http2` and its `hpack`) where it does not say
otherwise. It is made for the service that keeps one connection open
and sends it many requests, as Apple's and Google's push services ask.

- `Http2Dial(host, port, connectMs, config, options, out err)` makes the
  TLS connection, asks for `h2` and gives a `THttp2Conn`, or `nil` with
  the reason: a server that chooses another protocol is an error, never
  a connection in HTTP/1.1. `Http2DialPlain(host, port, connectMs,
  options, out err)` is the same on TCP alone (prior knowledge, RFC 9113
  3.3), and `THttp2Conn.Create(stream, scheme, authority, options)` takes
  any `TNetStream`. `config` is `pastls`'s `TTlsConfig` or `nil`. The
  two calls write `:authority` as `Http2Authority(host, port, tls)`
  gives it: the port left out when it is the scheme's own, 443 with TLS
  and 80 without, and an IPv6 address in its brackets.
- `c.Request(method, path, headers, body, timeoutMs, maxBody, out resp,
  out err)` sends one request and parks until its response is whole.
  Any number of routines call it at once on one connection: each request
  is a stream of its own and none waits for another's write. `headers`
  are the fields after the four pseudo-header fields the call writes,
  their names in lower case; `content-length` is written from `body`; a
  field of an HTTP/1.1 connection (`connection`, `host`,
  `transfer-encoding`, `upgrade`, `keep-alive`) is refused with its
  reason, for HTTP/2 has no place for it. `True` is a response whatever
  its status (a redirect is not followed): `resp.Status`, `resp.Fields`
  (without `:status`; `Http2Get(resp.Fields, 'name')` reads one),
  `resp.Body` whole and `resp.Trailers`.
- Everything has a limit. `timeoutMs` is the deadline of the whole
  exchange (0 is none) and `maxBody` the octets its content may take (0
  is the connection's `MaxBodyBytes`); `THttp2Options` sets
  `MaxHeaderBytes` (1 MiB), `MaxBodyBytes` (64 MiB), `WriteTimeoutMs`
  (30000), `PingTimeoutMs` (15000) and `ReadIdleMs` (0, never: with a
  value, a PING asks whether the peer is there when nothing came for
  that long, and the connection ends when no answer comes; set it on a
  connection kept for hours). `Default(THttp2Options)` is all of them at
  their defaults.
- A request that fails says what can be done about it:
  `resp.NotProcessed` when it never reached the server's handling (the
  connection ended or was going away before it, or the server refused
  the stream), so that it can be sent again whatever its method (RFC
  9113 8.7); `resp.TimedOut` at its deadline; `resp.ErrorCode` with the
  code of the server's `RST_STREAM` or `GOAWAY` (`Http2ErrorName(code)`
  names it), -1 when it sent neither. `err` is the reason in words, and
  carries what a server wrote in its `GOAWAY` (`c.GoAwayData`), where
  APNs says why it ends a connection.
- `Http2Field(name, value)` is a field; a credential (`authorization`,
  `proxy-authorization`, `cookie`, `set-cookie`) is kept out of the
  compression's table and marked never to enter one (RFC 7541 7.1.3).
  `Http2FieldIndexed` puts any field in the table: a token sent with
  every request on a connection all of whose requests are one's own is
  then one octet from the second request on. `Http2FieldOnce` is for a
  value that is not said again (an identifier made for one request),
  which would only push out of the table what is.
- `c.Ping(timeoutMs)` is a PING and its answer; `c.Alive` says whether
  the connection takes new requests; `c.Streams` and `c.PeerMaxStreams`
  the requests on their way and how many the server lets be at once (a
  request past that number waits its turn, within its deadline);
  `c.LastError` why the connection ended. `c.Dispose` sends GOAWAY, ends
  the connection and waits for its routines to give back their descriptors.
  It also waits for teardown when the connection has begun closing on its own.
- `THttp2Client.Create(host, port, config, options)` keeps one
  connection to a server and makes another when that one has ended or is
  going away; its `Request` takes the same arguments and sends a request
  the server did not act on once more. `Plain` set makes it TCP without
  TLS; `Dials` counts the connections it has made.

This program is `testdata/http2doc`, which make check runs against Go's
`net/http` on both machines (`scripts/check_tlsdoc.py` has the manual
show it word for word):

```
program http2doc;

uses
  sysutils, paslib, pastls, pashttp2;

var
  cfg: TTlsConfig;
  c: THttp2Conn;
  resp: THttp2Response;
  headers: THpackFields;
  roots, err: string;

begin
  { the server's certificate is checked against the roots of a file, as
    testdata/tlsdoc does; nil in cfg's place asks for the system's }
  cfg := TTlsConfig.Create;
  cfg.ServerName := 'localhost';
  if not ReadFile(ParamStr(3), roots) then
    Halt(1);
  cfg.RootsPem := roots;
  { one connection, to keep: h2 is asked for by ALPN, and a server that
    does not choose it is an error here, not an HTTP/1.1 connection }
  c := Http2Dial(ParamStr(1), StrToInt(ParamStr(2)), 10000, cfg, Default(THttp2Options), err);
  if c = nil then
  begin
    WriteLn('no connection: ', err);
    Halt(1);
  end;
  { a field that says the same on every request enters the compression's
    table and is one octet from then on; one made for this request alone
    stays out of it; Http2Field keeps a credential out and marks it so }
  SetLength(headers, 3);
  headers[0] := Http2FieldIndexed('authorization', 'bearer a-token-that-lasts-an-hour');
  headers[1] := Http2Field('content-type', 'application/json');
  headers[2] := Http2FieldOnce('x-request-id', '7f1c2a');
  { five seconds for the whole exchange, 64 KiB of answer at most }
  if c.Request('POST', '/echo', headers, '{"aps":{"alert":"hello"}}', 5000, 65536, resp, err) then
    WriteLn(resp.Status, ' ', Http2Get(resp.Fields, 'x-proto'), ' ', Http2Get(resp.Fields, 'content-type'))
  else if resp.NotProcessed then
    WriteLn('not taken, it can be sent again: ', err)
  else
    WriteLn('failed: ', err);
  c.Dispose;
end.
```

The client sends what a server may rely on and refuses what a server
must not send: a malformed response (RFC 9113 8.1, 8.2: a field name in
upper case, a field of an HTTP/1.1 connection, a `content-length` that
is not the content's length) ends its request with `RST_STREAM` and the
connection goes on; a fault of the connection (a frame out of place, a
window overrun, a block that is not HPACK) sends `GOAWAY` with the
RFC's code and fails its pending requests. The client allows up to one
second to send the error GOAWAY. It then closes the writing side, sending
TLS `close_notify` first over HTTPS, and discards at most 64 KiB of
additional transport bytes. The drain ends at transport EOF or after one
second. `testdata/http2fake` plays the peer frame by frame over a pair of sockets, 575 checks on both machines (among them
a field block of 600 KiB whose write waits for the peer while eight
other routines send, each frame whole and the streams in order, and a
client that makes its connection again, over TCP with the test as its
server), and
`scripts/check_http2_variants.py` builds the unit with other constants
to reach the last stream number and the windows' edges;
`scripts/http2_interop.sh` runs `testdata/http2go` against Go's server
over TLS and in the clear: every size of request and response, two
thousand requests of fifty routines on one connection, a limit of four
streams, a server that goes away and a client that makes its connection
again, and six thousand requests ended, given up at their deadlines and
cut by `Dispose` at once. Against Go's own client on the same server,
small requests take about two thirds to three quarters of its time,
a large download without TLS two thirds and a large upload nine tenths
(a request alone on its connection sends frames as large as Go's, 512
KiB, and frames of 64 KiB when others share it); over TLS large
transfers are behind it by what `pascipher`'s AES-GCM is behind Go's.

`pasconn`'s `TNetStream` has three methods more for it, which any
connection may use (1.3.3): `ReadInto(p, maxN, deadline)` and
`WriteFrom(p, n, deadline)` read and write memory of the caller's with
nothing copied on the way, and `Shutdown(how)` ends the reading (0), the
writing (1) or both (2) of a connection without giving it back, which
brings back a routine parked on it in `ReadSome` or `WriteAll`, as
`Dispose` from another routine does not. A `TTlsStream` may now be read
by one routine while others write: every record written, the alerts and
key updates of the reading side among them, goes in turn.

### Text codecs and time zones

`uses pascodec` has the text codecs a service needs (1.1.260, P435), as
Go's packages give them, checked against Go's own output
(`testdata/codec`, with `scripts/codec_oracle.go`):
- `Base64Encode(s, url, pad)` and `Base64Decode(s, url, pad, out r)`:
  the standard alphabet, or with `url` the one with `-` and `_`, with
  `pad` the `=` at the end. The decoder reads as `DecodeString` does: CR
  and LF are skipped anywhere, nothing but the alphabet is let by, and
  the padding must be there with `pad` and must not be without it;
  `False` for what it refuses.
- `UrlQueryEscape` and `UrlPathEscape` are `url.QueryEscape` (a space is
  `+`, all but letters, digits and `-_.~` is `%XX`) and `url.PathEscape`
  (a path segment, which keeps `$&+=:@`); `UrlQueryUnescape(s, out r)`
  and `UrlPathUnescape` read them back, `False` for a `%` not followed
  by two hex digits.
- `TCsvReader.Create(text)` reads records as `csv.Reader` does:
  `ReadRecord(out fields)` gives the next record, `False` at the end, and
  raises `ECsvError` (`Kind` 1 for a bare quote, 2 for an extraneous or
  missing quote, 3 for a wrong number of fields, `StartLine`, `Line`,
  `Column`) for a bad one. A line ends at LF or CRLF, a CRLF in a quoted
  field is read as LF, empty lines and the lines that start with
  `Comment` are skipped, a UTF-8 byte order mark at the start is dropped
  (Go keeps it), and the settings are fields: `Comma` and `Comment` (one
  byte each), `FieldsPerRecord` (0: the first record's count, above 0:
  that count, below 0: any), `LazyQuotes` and `TrimLeadingSpace`.
  `CsvLine(fields, comma, crlf)` writes one record as `csv.Writer` does.
- `FoldAccents(s)` takes the marks off the letters of Latin-1 and Latin
  Extended-A for a search key that ignores accents (`é` is `e`, `ñ` is
  `n`, `ç` is `c`; `ß` is `ss`, `æ` is `ae`, `œ` is `oe`, `ø` is `o`,
  `ł` is `l`, `þ` is `th`), and `UpperText` and `LowerText` map the code
  points U+0000 to U+017F as Go's `strings.ToUpper` and `ToLower` do
  (`ñ` to `Ñ`, `ÿ` to `Ÿ`; `ß` stays). Other code points, and bytes that
  are not UTF-8, pass as they are.
- **Windows-1252 and UTF-8 (1.2.372, P562).** `Windows1252ToUtf8(s)` turns
  the bytes of a Windows-1252 text (the CSV Excel exports, the mail of
  Windows programs) into UTF-8 by the index of the WHATWG Encoding
  Standard: the 123 bytes above 127 that Microsoft's `CP1252.TXT`
  defines, and the five it leaves undefined (81 8D 8F 90 9D) as the C1
  controls of the same number, as browsers and mail readers take them.
  `Utf8ToWindows1252(s, out r)` is the way back, `False` when a code
  point has no byte or a sequence is not UTF-8, with `r` holding the
  bytes written up to there. `Utf8Valid(s)` says whether `s` is UTF-8
  throughout (no overlong form, no surrogate, nothing past U+10FFFF, no
  sequence the end cuts) and `Utf8BadAt(s)` is the index of the first byte
  that breaks it, 0 when none does; both are passtr's kernel, the one
  `json` validates with. `pasmime` decodes `windows-1252` and `pasx509`
  and `paszip` validate UTF-8 through these words. `testdata/codec1252`
  is checked line by line against Python's codecs by
  `scripts/cp1252_check.py`.

`LoadZone(name)` of `uses pastime` (1.1.260) gives a `TZone` for a zone of
the system's zoneinfo, whatever `TZ` is: `LoadZone('Europe/Madrid')`.
It is Go's `time.LoadLocation`: `''` and `'UTC'` are UTC, `'Local'` the
local clock, a name a file under `/usr/share/zoneinfo` (and the other
directories the local zone looks in), and `nil` for a name that names no
zone or that has `..` in it or starts with `/` or a backslash. A `TZone`
is read once and never changes, so any number of routines may use one.
`z.OffsetAt(t)`, `z.AbbrevAt(t)` and `z.IsDstAt(t)` say what the zone is
at the Unix second `t`; `z.ToDate(t)` is the date its clock shows;
`z.ToUnix(y, m, d, hh, mm, ss)` is the moment its clock shows that
reading, one of the two when the clock skipped or showed it twice, as
`time.Date` does; `z.Name` is the name it was loaded by. A service that
cuts off at 13:00 in Madrid asks `LoadZone('Europe/Madrid')` once and
needs no `TZ=Europe/Madrid` in its environment.

### Reading and writing XML

`uses pasxml` reads, edits and writes XML (1.1.263, P426): a reader that
refuses what XML 1.0 (Fifth Edition) and Namespaces in XML 1.0 (Third
Edition) call not well-formed, with the line and column; a tree that keeps
the bytes of every node it read, so a document edited and written back
differs from the original only where it was edited; a writer; escaping.
It is made for the parts of a spreadsheet, a feed or a configuration, and
it is checked three ways: `testdata/xmlcorpus` reads 4,165 documents (one
for each production of the two recommendations, the declarations of a
DOCTYPE, and the same with bytes changed, inserted and removed) with and
without namespaces and gets what expat gets (`scripts/xml_corpus.py` has pyexpat make the expected lines);
the W3C conformance suite (`scripts/xmlconf.py`, with the suite from
w3.org) runs 1,494 cases that apply to a processor that reads the internal
subset and no external entity, and the cases it does not pass are listed in
ENGINEERING (with `--ext` the reader has a resolver and reads the 20 valid
cases that refer to an external general entity too); `testdata/xmldom` reads each of those documents and writes it
back byte for byte, and makes six edits on up to a dozen elements of each,
each edit leaving every byte outside the edited element as it was.

```pascal
d := XmlParse(Text);                  { EXmlError (Offset, Line, Column, Reason) when not well-formed }
sheet := d.Root.Find('sheetData');    { children by local name, joined with / }
for each row in sheet.Elems('row') ...
c := row.Item(0);                     { all kinds: elements, text, CDATA, comments, PIs }
c.Attr('r'); c.Find('is/t').Text;     { an attribute; all the text under an element }
c.Find('is/t').SetText('new & "text"');  { escaped on writing }
row.SetAttr('ht', '20'); row.RemoveAttr('spans');
sheet.AppendXml('<row r="3"><c r="A3"><v>1</v></c></row>');   { read in sheet's namespace scope }
Out := d.Xml;                         { the document written; Text itself when nothing changed }
```
- **What is kept.** A node that was read knows its bytes. Writing copies an
  untouched node as it was: its attribute order, quotes, white space,
  entity and character references (`&#169;`, `&amp;`), CDATA sections,
  comments, the XML declaration, the DOCTYPE, the line ends (CRLF as CRLF)
  and a byte order mark; the nodes read from an entity's text have no bytes
  of the document, but those at the level of the reference are a group that
  knows the bytes of it (1.2.328, P478): when an ancestor is edited the
  reference `&e;` is written again where every node of the group is there,
  in its order and untouched, and their text where one was changed, removed,
  added among them or moved (`TXmlNode.FromEntity` is the entity a node was
  read from, '' for any other, and `TXmlDoc.EntitiesExpanded` says whether
  writing the document now would write a reference as the nodes it gave); an
  entity with no text gives an empty text node, that its reference be kept.
  An edited element is written again as far as it
  changed: a changed attribute is written `name="value"` (keeping its quote
  character) in its place, the others as they were; a new attribute goes
  after the last with one space; text you set is escaped (`&`, `<`, `>`,
  CR) and every character XML does not allow becomes U+FFFD. `<a/>` given
  a child becomes `<a>..</a>`, and an element emptied keeps its end tag.
  A document read as UTF-16 or ISO-8859-1 is written as UTF-8 with its
  declaration saying so.
- **Reading.** Names are XML Names (the Fifth Edition's characters);
  attributes are unique, with their prefixes expanded too; `]]>` is not
  text; `--` is not in a comment; the XML declaration is only at the start
  and its version, encoding and standalone are checked; text before or
  after the root, a second root, a second DOCTYPE and an unbound prefix are
  refused. The DOCTYPE's internal subset is read for its syntax: element,
  attribute-list and notation declarations, comments and processing
  instructions, and entities. Entities are the five of XML, character
  references and the internal general entities, expanded in text and in
  attribute values; a loop, more than `MaxExpansion` bytes (16 MiB), or
  more than 20 levels is refused, so a billion-laughs document is. What the
  internal subset declares is applied, as XML 1.0 5.1 asks of a processor
  that reads it (1.2.303, P446): an entity whose text holds markup is read
  where it is referenced, as content in the scope of the element it is in
  (its elements must close inside it; one in an attribute value is
  refused); an attribute declared with a default value is on the start tags
  that do not give it, marked `Defaulted` and not written back; the value of
  an attribute declared with a type other than CDATA has its spaces
  trimmed and collapsed. The parameter entities of the internal subset are
  read where a declaration may stand (1.2.329, P511): their text is read as
  declarations and what it declares is used, and one inside a declaration
  of the internal subset is refused. Past a reference to a parameter entity
  that is not read, and when `standalone` is not `yes`, the declarations
  are not used, since the entity may have overridden them, and a reference
  to an entity not declared, in a document with an external subset or with
  a reference to a parameter entity, is skipped and not refused. **Left
  out:** the DOCTYPE's external subset and the external parameter entities
  are not read unless the program gives a resolver and sets `LoadSubset`
  (below); an external general entity is read only through a resolver the
  program gives (`TXmlReader.Resolver`, below), and a reference to one is
  refused when there is none, in an attribute value and when the entity is
  unparsed (it has NDATA); names in the namespace are not checked as URIs. UTF-16 is taken with a byte order mark or when
  it starts `<?`, ISO-8859-1 when the declaration says so, and any other
  declared encoding is refused, as Go's decoder refuses it without a
  `CharsetReader`.
- **The tree.** `TXmlNode`: `Kind` (`xkElement`, `xkText`, `xkCData`,
  `xkComment`, `xkPI`, `xkDoctype`, `xkDecl`), `Name` as written, `Prefix`,
  `Local`, `URI`, `Parent`; `Count`/`Item(i)`, `Elem(name)`/`Elems(name)`
  (a name with a colon is the qualified name, else the local name),
  `ElemNS(uri, local)`/`ElemsNS`, `Find('a/b/c')`; `Attr`, `HasAttr`,
  `AttrNS(uri, local)`, `AttrCount`/`AttrAt(i)` (name, prefix, local, URI,
  value, `IsNs` for a declaration, `Defaulted` for a default value the
  DOCTYPE gave), `SetAttr`, `RemoveAttr`; `Text`,
  `SetText`, `Value` (text, CDATA, comment and PI data, readable and
  writable); `AddElem(name)` (made, appended and returned), `AddChild`,
  `InsertChild(i, n)`, `RemoveAt`, `Detach`, `AppendText`, `AppendXml(s)` and
  `InsertXml(i, s)` (content in XML text, read in the scope of the element,
  its namespace declarations included); `OuterXml`, `InnerXml`; `Offset` and
  `ByteLength` in the text it was read from (`Offset` is -1 for a node read
  from an entity's text). `TXmlDoc`: `Root`,
  `Count`/`Item(i)` for the top level (the declaration, comments, the
  DOCTYPE and the white space between them), `CreateElement`, `CreateText`,
  `CreateCData`, `CreateComment`, `CreatePI`, `AddTop`, `Xml`, and the
  declaration's `Encoding`, `Standalone` and `Version`. A node made with
  `CreateElement('r:id')` gets its namespace from the prefixes in scope
  where it is put. A node has one parent; `Detach` it to move it. An edit
  that cannot be made (a name that is no name, a second root, a node put
  inside itself) raises `EXmlError` with `Offset` -1.
- **The pull reader.** `TXmlReader.Create(text)` and `Next(tok)` give the
  tokens one at a time (`xtStart` with `Attrs`, `Trail` and the places of
  its bytes, `xtEnd` (a tag `<a/>` gives both, the end with `Synth`),
  `xtText`, `xtCData`, `xtComment`, `xtPI`, `xtDecl`, `xtDoctype`),
  checking the document as it goes, so a part of any size is read in memory
  that grows with its depth and its longest token. `SkipElement`,
  `OpenCount`, `LineColumn`, and the options `Namespaces`, `MaxDepth`
  (10,000) and `MaxExpansion`. `TXmlReader.CreateFragment(text)` with
  `Bind(prefix, uri)` reads content, as `AppendXml` does.
  `Resolver` (1.2.327, P477) is a `function(const PublicId, SystemId: string):
  string` the program gives to read an external parsed entity: it is asked
  once for each entity that is referred to, with the identifiers the
  DOCTYPE wrote (the public one with its white space made single spaces),
  and returns the bytes; where they are, relative to what and whether they
  may be read at all is the program's to say, and an exception refuses the
  entity and the read with it. The bytes are taken as an external parsed
  entity: a byte order mark skipped, UTF-16 and, when the text declaration
  says so, ISO-8859-1 turned into UTF-8, the text declaration read and left
  out, and the rest entered as the text of an internal entity that holds
  markup is, with the same limits. `XmlParseWith(text, resolver,
  namespaces)` reads a document with one. With no resolver, the default, a
  reference to an external entity is refused as before. `LoadSubset`
  (1.2.329, P511), false by default, makes the reader ask the resolver also
  for the external subset the DOCTYPE names, after the internal subset
  (whose declarations bind first), and for the external parameter entities:
  their text is read as declarations (XML 1.0 4.4.8), a parameter entity
  reference may stand inside a declaration and in an entity value there,
  the conditional sections `<![INCLUDE[` and `<![IGNORE[` are read, a
  system identifier met in the text of an entity is relative to that
  entity's (the resolver is given it joined, the document's own being
  the program's to place), and in a standalone document what is declared
  there is not used (WFC Entity Declared). `XmlParseDtd(text, resolver,
  namespaces)` reads a document with it set. `scripts/xmlconf.py --dtd`
  runs the W3C suite so: all 1,494 cases but one of the Second Edition's
  are as the suite says, and `testdata/xmlcorpus` has expat read the
  parameter entities of its documents too.
  On a 91 MB sheet the reader takes 1.7 times less than Go's
  `xml.Decoder.Token` (`scripts/bench/b37xml`).
- **The writer.** `TXmlWriter`: `Decl`, `Start(name)`, `Attr(name, value)`,
  `Text`, `CData`, `Comment`, `ProcInst`, `Raw`, `Element(name, text)`,
  `EndElement` and `Output`; an element with nothing in it is `<a/>`,
  `Indent` puts each element on a line of its own where no text has been
  written, and `Raw` XML and text suppress the indentation of their parent.
  `XmlEscapeText`, `XmlEscapeAttr`, `XmlIsName` and `XmlIsNCName` stand
  alone.
- **Routines.** A document that is not edited may be read by any number of
  routines at once; an edit needs one routine that owns the tree, as a map
  written does. A reader belongs to the routine that uses it.

### Compression and archives

`uses pasflate` reads and writes DEFLATE (RFC 1951), zlib (RFC 1950) and
gzip (RFC 1952) streams, and `uses paszip` ZIP archives (PKWARE's APPNOTE
6.3.10), in paslang (1.1.264, P427). They are made for a workbook or a
package taken apart, one part edited and the file written back with every
other part as it was, and they are checked against zlib and Go on 1,893
streams read whole and in pieces (`testdata/flate`), a writer of
twelve shapes of data at the eleven levels, round trip and byte for byte
against Go's compress/flate (`testdata/flatec`, `scripts/flate_gocheck.py`;
its output read by zlib, gzip and Go through `scripts/flate_verify.py`) and
189 archives against Python's zipfile and Go's archive/zip (`testdata/zip`).

```pascal
Text := ZlibDecode(Bytes);                 { EFlateError (Offset, Message) when the stream is wrong }
Bytes := GzipEncode(Text, 6);              { levels 0 (stored) to 9; -1 is 6, -2 codes the bytes alone }
z := TInflater.Create(flGzip);             { or flRaw, flZlib }
z.MaxOutput := 64 shl 20;                  { more than this is an error, before it is made }
while Read(piece) do begin z.Feed(piece); Out := Out + z.Take; end;
Out := Out + z.Finish;                     { raises if the stream has not ended }
r := TZipReader.Create(Archive);
i := r.Find('xl/worksheets/sheet1.xml');   { -1 when absent }
Sheet := r.Extract(i);                     { inflated, its size and CRC-32 checked }
w := TZipWriter.Create;
for k := 0 to r.Count - 1 do
  if k = i then w.Add(r.Entry(k).Name, NewSheet)
  else w.AddRaw(r.Entry(k), r.Raw(k));     { the entry as it was: bytes, method, CRC, times }
Archive := w.Finish;
```
- **Streams.** `TInflater.Create(kind)` with `Feed(s)`, `Take` (the output
  made so far), `Done`, `Finish`, `Unused` (the input after the stream),
  `Consumed`, `Total`, `MaxOutput` (0 is no limit) and, for gzip,
  `Multistream` (on: a file of several members is read on, as gzip(1) does)
  and the header's `HeaderName`, `HeaderComment`, `HeaderMTime`,
  `HeaderOS`, `HeaderExtra`. Set a positive `MaxOutput` before feeding
  input to bound cumulative decoded bytes, including across `Take` calls
  and gzip members. An over-budget operation raises before making the
  excess bytes; an error may leave a shorter prefix instead of filling
  the budget. The bound does not cap reserved buffers or process memory.
  A piece may end anywhere, even inside a symbol. `FlateInflate(s, start, used)`, `ZlibDecode(s)` and
  `GzipDecode(s)` do it in one call. `TDeflater.Create(kind, level)` with
  `Feed`, `Take`, `Flush` (ends the block so what was fed can be read;
  zlib's Z_SYNC_FLUSH) and `Finish`, and the gzip header's name, comment
  and time; `FlateDeflate`, `ZlibEncode`, `GzipEncode` in one call. The
  writer is the compressor of Go's `compress/flate` (1.2.355, P449): at
  every level, -2 (the bytes coded alone) and 0 to 9, it writes the bytes
  that package writes, for one write and for pieces with flushes between
  (`scripts/flate_gocheck.py` compares them with Go's; levels 1 to 6 are
  Go's fast encoders and 7 to 9 its lazy matching on hash chains), 1 %
  more than zlib's streams on large data at level 6 and up to 14 % more
  on a file of a few kilobytes; what it writes is deterministic, the same
  bytes on both machines. Its memory follows its input: a stream of a few
  hundred bytes holds 4 KB. Refused: a preset dictionary, a method that
  is not deflate, a reserved flag, a bad checksum or length, a code table
  that is not a prefix code, a distance before the start. An error says the
  byte of the input it was found at.
- **Archives.** `TZipReader.Create(bytes)`: `Count`, `Entry(i)` (a
  `TZipEntry`: `Name`, `Comment`, wire `Method` 0 stored, 8 deflated or
  99 WinZip AES, `Flags`, `DosTime`, `DosDate`, `Crc`, `CompSize`, `Size`,
  `ExternalAttr`, `Extra`, `LocalExtra`, `HeaderOffset`), `Find(name)`,
  `Extract(i)`, `Extract(i, password)`, `Raw(i)`, `IsDir(i)`, `Comment`,
  `MaxEntrySize`. The directory is authoritative, as Go's is, so archives
  written to a stream (sizes after the data) and self-extractors read.
  Passwords are explicit raw byte strings, including empty, NUL and bytes
  outside UTF-8. Omitting the password differs from supplying `''`.
  A plain entry ignores the supplied password; mixed archives can use a
  different password for each entry. No password is remembered by a reader.
  Pasroutines may share a reader while its archive bytes and
  `MaxEntrySize` stay fixed. A writer belongs to one caller at a time.
- **Encrypted entries.** WinZip AES AE-1 and AE-2 support 128-, 192- and
  256-bit keys, and traditional ZipCrypto supports its modern one-byte
  header check. Stored and deflated payloads are read, including empty
  encrypted files and directories. AES checks its verifier and complete
  ciphertext authentication code before decryption or inflation; AE-1
  also checks the final CRC, while AE-2 requires CRC zero. Local/directory
  metadata, bounded extra fields, descriptor CRC and both sizes, complete
  deflate consumption and exact decoded length are checked. Unknown AES
  extension tails are retained. A required version of 51 is not imposed
  on WinZip AES. ZIP64, PKWARE strong/masked encryption, other compression
  methods and contradictory/duplicate AES metadata are refused. Physical
  local-header/data overlaps, including shared local offsets, are refused;
  duplicate names with separate entries remain allowed and `Find` takes
  the first directory entry. Creation/listing/`Raw` needs no password.
- **Errors and limits.** `EZipError` retains its message and `Offset`
  (zero-based archive byte, or -1), and adds `EntryIndex` (-1 when absent)
  and `Stage: TZipErrorStage`: `zesStructure`, `zesUnsupported`,
  `zesPasswordRequired`, `zesPasswordCheck`, `zesAuthentication`,
  `zesInflate`, `zesSize`, `zesCrc`, `zesLimit`, `zesWriter`, `zesInternal`.
  `CreateAt` remains available; `CreateStageAt` sets the explicit stage.
  A verifier/header or authentication failure does not distinguish a bad
  password from damaged bytes; callers may retry either. ZipCrypto has no
  cryptographic authentication, and a wrong password that passes a header
  collision can even pass all checks for an empty entry. CRC alone does
  not prove a password. No partial plaintext is returned on an exception;
  archive bytes and wire entry metadata remain unchanged. A positive
  `MaxEntrySize` rejects an excessive declared size before password work,
  and decoded output is bounded and checked independently of its CRC.
  This is a logical output bound, rather than an RSS or reserved-capacity cap.
- **Writing.** `TZipWriter`: `Add(name, data)` (deflated at `Level`,
  stored when that is not smaller, UTF-8 flag when the name needs it),
  `AddRaw(entry, raw)`, `Replace(entry, data)`, `Comment`, `DosDate`,
  `DosTime` (1980-01-01 00:00 unless set) and `Finish`. Plain archive
  bytes retain their deterministic filled-local-header format. Encrypted
  `AddRaw` preserves the opaque raw body, method, flags, times and extras;
  it neither checks a password nor authenticates those bytes. If bit3 was
  set, the copy retains it, writes zero local CRC/sizes and appends one
  signed descriptor. `CompSize` and `Raw` always include encryption
  overhead and exclude the descriptor. Encrypted `Replace` is refused
  before writer mutation; `Add` explicitly creates a new plain entry.
  Encrypted creation/password changes are not provided. Raw length,
  field widths and complete entry/archive bounds are checked before an
  entry changes writer state. `ZipDosFromUnix(secs, date, time)`,
  `ZipUnixFromDos(date, time)` (UTC) and `ZipNameIsSafe(name)` (no `..`,
  not absolute, no drive, no NUL) stand alone.
- **Speed.** On an 11 MB worksheet inflate takes 18 ms against zlib's 30
  and Go's 40; deflate at level 6 takes 56 ms against zlib's 105 and Go's
  48 (it took 190 before P449), and a gzip file of 2 KB from a new writer
  135 us against Go's 290, since the writer holds only what its input
  needs. What is left of the gap to Go is the compiler's spills in the
  loops of the encoders (P546). `scripts/bench/b39flate` measures all
  three.
- **Routines.** A reader or a writer belongs to the routine that uses it;
  any number of routines may each have one, and an archive's bytes may be
  read by any number of readers at once.

### Spreadsheets

`uses pasxlsx` fills XLSX workbooks (1.1.265, P436): a book is opened from
its bytes, cells are read and written, and the book is saved with everything
that was not written exactly as it was. It is made for a template that a
service fills each day: the sheets, styles, hidden sheets, validations,
merged cells, defined names, document properties and the archive's other
entries are the template's own, byte for byte, and Excel and LibreOffice
open the result. It is checked on two templates written by
`scripts/xlsx_make.py` (one laid out as Excel writes a file, one
pretty-printed, in the 1904 date system, with cells that have no `r`)
by `testdata/xlsx`, which shows every changed part and checks that every
other entry is the entry it was (its compressed bytes, CRC-32, times and
attributes), and by `scripts/xlsx_verify.py`, which has openpyxl and
LibreOffice read what is saved; nine workbooks that other programs wrote
(an options model, budgets, a calendar, a tracker, a pipeline, forecasts and
two valuation models of up to 16 sheets) were filled and read the same way.

```pascal
b := TXlsxBook.Open(Template);           { EXlsxError: not a workbook, a part missing }
s := b.SheetByName('Datos');             { nil when there is none; the name is compared without case }
s.SetText('A2', '007');                  { an inline string: zeros, spaces and codes stay as written }
s.SetNumber('B2', '1234.50');            { the number as its text; SetInteger, SetBool }
s.SetDate('C2', 2024, 10, 24);           { days since the book's epoch; the cell wants a date style }
s.SetFormula('D2', 'B2*2');
s.SetStyle('E2', 4);  s.Blank('F2');     { a style index of the template's; a cell emptied keeps its style }
x := s.GetText('A1');                    { a shared or inline string resolved, a number as stored }
Out := b.Save;                           { the workbook as an archive }
```
- **What a write does.** The cell element is changed where it is: its
  `r` and style `s` stay, its type is set (`inlineStr` for text, none for a
  number, `b`), its old value and formula go, its value metadata (`vm`,
  `cm`) goes. A cell that is not there is added in the row, in its column's
  place, and the row's `spans` widens if it must; a row that is not there is
  added in its place among the rows; the sheet's `dimension` takes in the
  cells added. White space between the cells, the order of attributes, the
  cells and rows around are kept (the sheet is read and written by pasxml).
  A text with a space at either end or a line end is written
  `xml:space="preserve"`; characters XML does not allow become U+FFFD. The
  shared strings table is not touched unless a text is written as a shared
  string or a cell that was one is written over (see the next point).
- **Shared strings (1.1.268, P454).** `SetSharedText(ref, s)` writes the cell
  as a shared string, `t="s"`, the form Vodafone's lots have, and `b.TextAsShared := True`
  makes `SetText` do it. The text goes at the end of `xl/sharedStrings.xml` as
  `<si><t xml:space="preserve">text</t></si>`, the existing items and their indices are
  kept, an item that is only that text (no runs) is used again when the text is equal
  (the item with runs is never taken), and a book with no table gets the part, its
  relationship and its content type. When the book is saved with the table touched,
  `count` is the number of cells of the book that are shared strings, counted again
  (a file whose own count was wrong comes out right), and `uniqueCount` the number
  of items; a cell that was a shared string and is written over is no longer
  counted. `CopyRowAttrs(from, to)` gives row `to` (made if need be) the `ht`,
  `customHeight`, `s` and `customFormat` of row `from`, False when `from` has no
  record: a row made for a template that had none is a bare `<row r="n">`.
  `testdata/xlsxsst` checks it on both templates and on 2,000 references to 500
  texts, and `scripts/xlsx_sst_verify.py` has openpyxl and LibreOffice read the books.
- **Formulas.** Writing a formula, or writing over one, drops the
  calculation chain (`xl/calcChain.xml`, its relationship and its content
  type), which an application builds again, and sets `fullCalcOnLoad` in
  the workbook so Excel calculates every formula when it opens the file.
  The values other formulas had stay until then: LibreOffice by default
  does not recalculate a file it did not write, so a formula that depends
  on a cell written keeps its old value there.
  `RecalcOnLoad` sets the flag without a formula.
- **Reading.** `Sheet(i)`, `SheetCount`, `Name`, `State` (visible, hidden,
  veryHidden), `Path`; `GetText`, `CellType` (`s`, `inlineStr`, `str`, `b`,
  `e`, `n`), `HasCell`, `HasFormula`, `Formula`, `StyleOf`, `LastRow`,
  `LastColumn`; `SharedString(i)`, `SharedCount` (the text of a rich string
  is its runs', a phonetic run is left out); `Date1904`. The workbook is
  found through the package's relationships, as the Open Packaging
  Conventions say, so a sheet at any path or an absolute target is found.
- **Numbers and dates (1.2.371, P563).** `GetNumber(ref, out v)` is the
  number of a numeric cell (no `t`, or `t="n"`): `False` for text, a
  Boolean, an error, a cell that is not there or a value that is not a
  finite number. `GetDate(ref, out y, m, d)`, `GetDateTime(ref, out y, m,
  d, h, mi, s)`, `DateText(ref)` (`YYYY-MM-DD`) and `DateTimeText(ref)`
  (`YYYY-MM-DD HH:MM:SS`) read the date a cell holds: a numeric cell as a
  serial of the book's date system (ECMA-376 Part 1, 18.17.4.1 and
  L.2.16.9.1): in the 1900 system the days of Excel's compatibility count,
  where 1 is 1 January 1900 and 60 the 29 February 1900 that never was,
  the count `SetDate` writes (the standard's own 1900 base, 30 December
  1899 as 0, differs from it only before 1 March 1900); with `Date1904`,
  the days since 1 January 1904; the fraction of the day is the time,
  rounded to the second; or a
  `t="d"` cell as the ISO 8601 text it has (`2024-10-24`,
  `2024-10-24T13:45:30`; a fraction of a second is dropped, a `Z` or an
  offset is read and left alone). `False`, and `''`, for a cell that is
  neither, for a serial below 0, for 60 in the 1900 system and for a day
  past 9999-12-31. A date is not told from a number by its style, so any
  number reads as a date when asked. `XlsxSerialToDate(serial, date1904,
  out y, m, d, h, mi, s)` and `XlsxParseIsoDate(text, out y, m, d, h, mi,
  s)` are the same from the values. `testdata/xlsxdate` reads both
  templates and is checked line by line against Python's `datetime` by
  `scripts/xlsxdate_check.py`.
- **The package.** `HasPart`, `ReadPart(name)` and `SetPart(name, data)`
  reach any part (a part set is written in its place in the archive with the
  times and attributes it had, or added at the end). `XlsxParseRef`,
  `XlsxColumnName` and `XlsxCellRef` turn `A1` into column and row and back
  (columns up to XFD, rows up to 1048576).
- **Left out.** A table (`xl/tables`) is not widened when cells are written
  below it; a chart sheet is not a sheet to write to; adding a sheet is not
  done; a cell's rich text cannot be written (inline strings are plain).
- **Routines.** A book belongs to the routine that edits it.

### PDF documents and forms

`uses paspdf` reads PDF files (1.2.313, P476): their objects, their pages and
the text on them. It was asked for by the portal, to look into a customer's
invoice for a phone number. The file is held in a string, as the other readers
of this chapter take theirs, and what comes out is UTF-8.

```pascal
d := TPdfDoc.Create(Data);         { EPdfError: not a PDF, encrypted, no catalog }
n := d.PageCount;                  { the pages of the page tree }
t := d.PageText(0);                { page 1 in lines, from the top down, in reading order }
r := d.PageTextRaw(0);             { the same in the order the content stream shows it }
all := d.Text;                     { every page, a form feed after each }
p := d.Info('Producer');           { the document information, as UTF-8 }
s := PdfText(Data);                { one call for the text of a file }
for i := 0 to d.WarningCount - 1 do WriteLn(d.WarningAt(i));   { what was read round }
```
- **Reading order (P519).** `PageText`, `Text` and `PdfText` infer the
  reading order of horizontal right-to-left text from glyph placement
  and Unicode bidirectional classes. Digits and left-to-right words keep
  their internal order. A glyph's Unicode sequence and a marked span's
  `ActualText` keep their internal character order. `PageTextRaw` follows
  the content stream. Visual order can be ambiguous when the PDF omits
  logical ordering information.
- **Page bounds (P515).** The default region is `ptrAllText`. Use
  `PdfText(Data, ptrVisiblePage)` or set
  `d.TextRegion := ptrVisiblePage` before calling `PageText`, `PageTextRaw`
  or `Text`. A glyph is included when its baseline segment, after the text
  and graphics transforms, meets the inherited `CropBox` within the
  inherited `MediaBox` (ISO 32000-1 §§7.7.3 and 14.11.2). A glyph that
  touches the edge is retained whole. A single valid box supplies the
  bounds when the other is absent or invalid. With neither valid box, the
  page's text is extracted in full. This option applies page bounds to
  the extraction geometry, including form and widget text. Use
  `ptrAllText` to extract text past the bounds.
- **What it reads.** The cross-reference tables and streams of ISO 32000-1 7.5
  (a table, a stream, a hybrid of both, any number of incremental updates), the
  object streams of PDF 1.5, the filters of 7.4 (Flate and LZW with their TIFF
  and PNG predictors, ASCII85, ASCIIHex, RunLength) and the page tree with the
  Resources the pages inherit. A page's content streams are read as 7.8 and 9.4
  have them: `Tj TJ ' "` and the operators that move the text (`Td TD Tm T*`), the
  text state (`Tc Tw Tz TL Tf Tr Ts`), `q Q cm`, form XObjects (`Do`, with their
  matrix and their own resources) and inline images (left out). Whatever
  an operator needs and does not have is left alone.
- **Fonts.** A simple font by its Encoding (WinAnsi, MacRoman, Standard) and the
  Differences array, whose glyph names are read through the Adobe Glyph List
  (`uniXXXX`, `uXXXXXX`, `f_i`, `A.sc` as the specification of the list reads
  them); a Type0 font by Identity-H and -V, by the Unicode CMaps (UCS2, UTF16)
  and by an embedded CMap with its code space (one and two bytes together). The
  font's ToUnicode map wins where there is one: bfchar and bfrange, with the
  array form, surrogate pairs and a target of several characters. The widths of
  Widths and W (and DW) place the strings, so the spaces between them are found.
  The 14 standard fonts need no Widths array and have Adobe's widths without one
  (1.2.330, P495), by the glyph's name where a Differences array names it; with no
  Encoding they are in StandardEncoding, and Symbol and ZapfDingbats in their own
  built-in encodings (the Greek letters and the dingbats, as the AFM files have
  them; an Encoding the file names is honoured, as pdftotext honours it).
  A TrueType font program in the file (FontFile2, or an OpenType FontFile3) says
  what its glyphs are when the file does not (1.2.331, P512): a Type0 font whose
  descendant is a CIDFontType2, with no ToUnicode map, gives each CID's glyph (by
  the CIDToGIDMap, Identity if none) the character the font's Unicode subtables
  map to it, else the Adobe Glyph List's reading of its name in the `post` table;
  a symbolic simple font that names no encoding is read by its (3,0) or (1,0)
  subtable as ISO 32000-1 9.6.6.4 asks, and then the same way. `uses pasfonttt`
  gives the reader of those tables, `TTrueType.Create(Data)`: `Valid`,
  `NumGlyphs`, the subtables of `cmap` (formats 0, 4, 6, 12) with `CmapGlyph`,
  `GlyphOfCode`, `GlyphUnicode` (the inverse of the Unicode subtables, the best
  first, the lowest code where several map to one glyph) and `GlyphName` (`post`
  formats 1 and 2); a damaged font gives nothing and is never a fault.
  A CFF program (FontFile3 with Subtype Type1C or CIDFontType0C, or the CFF table
  of an OpenType font) and a Type 1 program (FontFile) say what their glyphs are
  in the same way (1.2.332, P513): a simple font that names no base encoding is
  read by the program's own encoding (a CFF's, with its charset's names and its
  strings; a Type 1's `/Encoding`, whose clear text is all that is read), with
  Differences over it; a CIDFontType0 gets the glyph its CID selects by the CFF's
  charset (the CID itself where the CFF is not CID-keyed) and then the character
  of the OpenType wrapper's cmap, else the glyph's name. `uses pasfontcff` gives
  `TCffFont` (`Valid`, `IsCID`, `NumGlyphs`, `GlyphName`, `GlyphOfCode`,
  `CidOfGlyph`, `GlyphOfCid`) and `TType1Font` (`HasEncoding`, `IsStandard`,
  `CodeName`); a damaged program gives nothing and is never a fault.
  A code the font's encoding does not define is read as pdftotext reads it (1.2.334,
  P517): a font with no Encoding and nothing else to say what its codes are (a
  TrueType subset with the symbolic flag, as Ghostscript writes them) is read as
  WinAnsi, so the codes 0x80 to 0x9F are the Windows characters and never the
  control characters of Latin-1; MacRomanEncoding has the fifteen signs of Mac OS
  Roman that the table of the specification lacks (the not-equal sign, infinity,
  the integral and others); the codes StandardEncoding leaves undefined give
  nothing; StandardEncoding named by a TrueType font is read as if it were not.
  The ligatures of the Alphabetic Presentation Forms (U+FB00 to U+FB06) and the
  private-use fi and fl (U+F001, U+F002) are written as their letters. A Type0
  font with no map gives U+FFFD for each code, and `WarningAt` says which font.
- **Text.** `PageText` puts a space between two strings of a line when the gap is
  wider than 0.15 of the font's size, and inside a TJ array where an adjustment
  is 180 thousandths or more; a line is the strings whose baselines are within
  0.4 of the smaller size; where every string of a line is one glyph (letter-spaced
  text, which Chromium writes a Tj to a glyph) or every piece of a TJ array is, the
  least gap of the line is the spacing of the letters and a space is a gap more than
  1.3 times it, at least 0.15 of the size and at most 0.4 of it, as pdftotext reads it
  (1.2.336, P518); no space is put after a space. Text drawn invisible (mode 3, the layer an OCR program
  adds to a scan) is text. A string shown a second time in its place, which is how
  a face with no bold is faked and a title is given a shadow (1.2.333, P514), is read
  once: the same font, size (to an eighth of a point) and bytes, starting within a
  tenth of the size along the line and a fifth across it of one already read on the
  page, the numbers pdftotext leaves it by; a string moved further, or in another
  font or size, or with other bytes, is read, and so is vertical writing. A marked-content sequence tagged
  Span with an ActualText entry (1.2.335, P516), which is how a producer says what a
  ligature, a hyphen or a glyph its font has no Unicode for stands for, is read as
  that text, once, where the sequence begins, in place of its glyphs: the outermost
  of nested sequences counts, the entry may be in the Properties of the resources, a
  UTF-16BE or PDFDocEncoding string is decoded and the language escape sequences left
  out, and a form or a page keeps to itself the sequences it began. The text of the annotations
  of a page comes after its own (1.2.338, P521), where pdftotext reads it: the normal
  appearance of each one that is shown (not those flagged Hidden or NoView) is drawn
  into the box of its Rect as 12.5.5 asks, a form field's value, a stamp, a free text
  note; of a checkbox the state /AS names, else Off, else the first; a text or
  choice field that has no appearance gives its value (a list box its options, a
  password a star for each character), its entries inherited from its parents.
  Rotated text comes after the lines, in the order of the
  stream. A run of text ends where its last glyph does (1.2.339, P522): the number
  that closes a TJ array moves the pen and is not part of the run, so a layout
  program that sets each letter of a turned line by itself and takes the last glyph
  back as far as it advanced (QuarkXPress 8.5 does) keeps that letter in its line;
  a run with no length, a glyph with no width, goes the way its text is set. What
  is not read: images and scans (there is no recognition), and
  a font program that says nothing: a CID-keyed CFF with no cmap (a bare CIDFontType0C) has no names to give,
  a TrueType subset that kept no cmap and no names (the CID subsets of cairo) has none, and a symbolic
  font whose subset has nothing but the codes (LibreOffice's) is only its codes; they give U+FFFD, or the
  guess of the Windows characters for a simple font (P517).
- **Encryption (1.2.315, P494).** A file with the standard security handler is read
  when the empty password opens it, which is how the encrypted files that readers
  open without asking are protected (an owner password forbids copying or
  printing): RC4 with a key of 40 to 128 bits (R2, R3), AES-128 (R4, V4's crypt
  filters) and AES-256 (R5 and R6, V5), with the metadata clear or not, a Crypt
  filter that names Identity, and the objects held in object streams. `Encrypted`
  says the file was; the strings of its objects (`Info('Producer')`) and its streams
  are read as they are in a file that is not. A file that needs the user's password,
  a handler that is not the standard one and a V or R that is not listed are an
  EPdfError that says so; the owner password is not tried (it gives the same key).
  The key and the ciphers are `paspdfcrypt`: Algorithms 1 and 2 and the checks of U
  of ISO 32000-1 7.6, and for R5 and R6 the file key of Adobe's extension levels 3
  and 8 (SHA-256, or the hardened hash of Algorithm 2.B for R6), RC4 and AES-CBC with
  PKCS #5 padding. `testdata/pdfenc` reads 11 files that qpdf wrote from two of
  `testdata/pdfreal` (RC4 of 40 and 128 bits, AES-128, AES-256 of R5 and R6, metadata
  clear, object streams) and finds the original's text and information in each,
  refuses the two that need a password, then bends each file 12 times; every stream of
  all of them (and of the same encryptions of 963 pages of a manual) is what
  `qpdf --json` gives; the standard itself, which is R3 with RC4 of 128 bits, reads as
  its decrypted copy does. A form that is encrypted can be read, not edited
  (`paspdfform`: what it wrote would have to be encrypted).
- **Damage.** A file with no `startxref`, a table that points to the wrong places
  (junk in front, an edit that moved the objects), a trailer that lost its Root,
  false stream lengths, a missing `endstream` or `endobj`, a Flate stream cut short
  or with a bad checksum or with no zlib header, is read as far as it can be: the
  table is rebuilt by looking for `N G obj` in the file and the catalog by its
  type. Each repair is a warning.
- **Limits.** Objects nest 100 deep, pages 64, forms 12, the graphics state 256;
  a file has at most 4,000,000 objects; a decoded stream is at most `MaxStreamSize`
  (128 MiB) and the object streams together 512 MiB; a page gives at most
  3,000,000 strings; a page reads at most `PageWorkLimit` bytes of content stream (a
  form counted each time it is drawn: 100 MB) and a document `DocWorkLimit` (1 GB),
  and what is past them is left out with a warning (1.2.337, P520). Whatever the
  bytes, `TPdfDoc.Create` and the readings raise
  EPdfError or return; the reader writes nothing, runs nothing the file holds
  (JavaScript, actions) and reads nothing but the string it was given.
- **Routines.** A TPdfDoc caches its objects, fonts and decoded object streams
  without a lock: it belongs to the routine that uses it, and any number of
  routines may each have one.
- **Checked.** `testdata/pdftext` reads 64 files and gives their text: 58 made
  byte by byte by `scripts/gen_pdf_tests.py` (every filter, both kinds of table and
  object streams, a hybrid file, an update, the encodings, ToUnicode maps, Type0
  fonts with mixed code lengths, forms, an inline image that holds `EI`, the page
  tree with a loop, sixteen kinds of damage, an encrypted file, a file that is
  no PDF), and six that cairo, Skia (Edge), LibreOffice, Ghostscript, groff and
  librsvg wrote from invented text; `qpdf --check` accepts the valid ones and
  `pdftotext` gives the same words (`--verify`). Then every file is bent 12 times
  (cut, a piece taken out, bytes changed, a piece copied over, bits flipped, junk
  in front) by a fixed generator and read again: 756 files, 595 read and 161
  refused, none anything else; 37,800 more of another seed, and 6,300 on the
  collector's stress (`PASLANG_GCSTRESS=3`, verify and poison), gave the same
  result. Against pdftotext's words on the first pages of six public manuals
  (about 230,000 words) 98.9 to 99.7 % agree.
  A whole manual of 963 pages (2.6 MB of text) takes 0.83 s, pdftotext -raw 2.2 s;
  the 5,364 pages of the Intel manual take 2.4 s against 5.6 s. Go has no PDF reader
  in its library, so there is no pair against Go yet (P496).

`uses paspdfform` fills the forms of PDF files and lays text over their pages
(1.2.314, P437). It is the other half of what the portal asked for: the
customer's form comes in, its fields are filled, a line of text goes where
the page has no field, and the file goes out, as the original with the changes
added at its end (an incremental update, ISO 32000-1 7.5.6), so that every byte
of the original is where it was and a signature that covers it stays valid.

```pascal
e := TPdfEditor.Create(Data);                  { EPdfError: not a PDF, encrypted }
f := e.FindField('person.first');              { the fully qualified name; nil when there is none }
e.SetText(f, 'Ana García');                    { a text field or a combo box, UTF-8 }
e.SetChecked(e.FindField('agree'), True);      { a check box }
e.SetState(e.FindField('plan'), 'plus');       { a radio button field: a state, or an Opt value }
e.SetChoice(e.FindField('city'), 'Valencia');  { a choice field: an item, its label or its export value }
e.DrawText(0, 72, 760, 'Ref 2026-0042', 'Helvetica', 11, 0, 0, 0, taLeft);   { page 1, 72 from the left, 760 up }
Out := e.Save;                                 { EPdfFormError: refused, with the reason }
```
- **Fields.** `FieldCount`, `Field(i)` and `FindField` give the fields of the AcroForm
  with their kind (`ftText`, `ftCheck`, `ftRadio`, `ftPush`, `ftCombo`, `ftList`,
  `ftSignature`), flags and widgets; `FieldValue` reads a value (a button's state
  name, `Off` when it is off), `IsChecked`, `OptionCount`, `OptionExport`,
  `OptionLabel`, `StateCount` and `StateName` read what a button or a choice has.
  A text is written as the file wants it (PDFDocEncoding when it fits, UTF-16BE
  when it does not), a rich text value is removed, a password field is refused,
  a value that is not an item of a list (or of a combo box that cannot be
  edited) is refused, a radio button's state that no widget has is refused.
- **Appearances.** Each widget of a field gets its appearance made again, as
  12.7.3.3 says: the font, its size and the colour from the default appearance
  DA (the field's, an ancestor's or the AcroForm's), a size of 0 fitted to the
  widget (the height, the width, at most 12 points, at least 4), the alignment
  Q, a Multiline field wrapped to the width (line breaks kept), a Comb field
  divided into MaxLen cells, the text cut to MaxLen, the background and border
  of MK and BS drawn if the widget had no appearance and kept if it had one (only the
  part between `/Tx BMC` and `EMC` is replaced). A list box shows its items
  with the selected one marked, a check box or a radio button that has no
  appearance is given ZapfDingbats' check mark or circle. The widths are those of
  the Widths array of the font, or, for the 14 standard fonts, Adobe's
  (`paspdfafm`, written by `scripts/gen_pdfafm.py` from the AFM files and
  compared with Ghostscript's fonts: 6,856 widths, no difference). What a
  font does not have is left out. A widget whose appearance cannot be made
  (a font that is not simple, one that cannot be measured, a rotated widget, no
  default appearance) keeps its value and the AcroForm gets `NeedAppearances`,
  which asks a viewer to make it; `NeedAppearances := True` asks it for all.
- **Text over a page.** `DrawText(Page, X, Y, Text, Font, Size, R, G, B, Align)` puts
  a line in Helvetica, Times, Courier (with Bold and Oblique or Italic) or their
  names Arial, Times New Roman and Courier New, in WinAnsiEncoding, with the
  colour and `taLeft`, `taCenter` or `taRight` of the point; `TextWidth` measures it.
  The page's content is wrapped in `q` and `Q` once, so that a graphics state
  it leaves (a scale, a colour) does not move the new text, the new content is
  the last of its `Contents`, and the font is added to the resources the page
  has (or inherits, which are written into the page).
- **The file.** `Save` appends the changed objects (the field and widget
  dictionaries, the AcroForm or the catalog when it holds the AcroForm itself,
  the pages that were written on) and the new ones (appearances, fonts, the
  content), then a cross-reference section of the file's own kind (a table, or a
  stream when the file's is one) with `Prev` to the one before. A file that
  was linearized, that has object streams or a hybrid table, that ends with
  other bytes or no end of line, is updated the same way. A file whose table
  had to be rebuilt is refused (an update would point back to a table that is
  not there), and an encrypted one is read but not edited (what it wrote would
  have to be encrypted). `DropXfa := True` takes the
  XFA entry out of the AcroForm, which a viewer needs to show the fields of a form
  that has both. JavaScript (formatting, calculation) is neither run nor
  removed: the value is written as it is given.
- **Checked.** `testdata/pdfform` fills 26 forms (23 built by
  `scripts/gen_pdf_forms.py`: text, multiline, comb, right-aligned and
  auto-sized fields, a hierarchy, two widgets of one field on two pages, check
  boxes and radio buttons with and without appearances and with Opt, combo and list
  boxes, a default font with a Differences array over StandardEncoding, inherited DA and Q, an
  AcroForm inside the catalog, resources inherited, contents in an array,
  XFA, passwords, the refusals; and three that qpdf wrote from the first:
  linearized, object streams, QDF), reads each result back (the original's bytes
  first, the values, the text laid over the page found by paspdf) and bends each
  form 8 times: 208 files, none raising anything but EPdfError and EPdfFormError.
  `scripts/gen_pdf_forms.py --verify` has qpdf --check, qpdf's JSON (every value
  and state), Ghostscript's rendering and pdftotext check the files the test writes
  (`testdata/pdfform out DIR`); 3,000 fields are filled in 0.6 s.

### HTTP clients

`uses httpclient` is an HTTP/1.1 client, and `pasconn`, `pastextproto`, `pashttp`
and `pasurl` are what it is made of (1.1.266, P432): `pasconn` is the connection as an object
(`TNetStream`: `ReadSome` and `WriteAll` with a deadline, TCP or a Unix socket,
`DialTcp`, `DialUnix`, `ReadLineFrom`), `pasurl` reads and writes URLs as Go's `net/url`
does, `pastextproto` reads header blocks as `net/textproto` does (`TMimeFields`,
`MimeReadHeader`; mail uses it too), `pashttp` reads HTTP/1.1 messages as `net/http` and `net/textproto` do,
and `httpclient` sends a request and reads the answer a piece at a time. They
are written for a service that calls other services (the portal calls a JSON
API over HTTPS and fetches files); the connection is TCP, or a Unix socket,
and `uses pastls` gives `https` (`TlsDialer` of `pasconn`, and `TlsUpgrader` for STARTTLS, which the IMAP and
SMTP clients use too; a program that links no TLS unit has an `https` address refused
with a clear error). Each is checked against Go:
`testdata/url` runs 1,232 strings (RFC 3986's examples, Go's own cases, and
the same with a character put in, changed or taken out) through `Parse`,
`ParseRequestURI`, three `ResolveReference`s and `ParseQuery`, with Go's
answer and its error texts; `testdata/httpmsg` reads 2,492 requests and
responses (every framing, each cut short and with a byte changed) whole and
in pieces of 1, 2, 3 and 7 bytes, and gets what `ReadRequest`, `ReadResponse`
and the body read to its end get; `testdata/httpcli` runs the client against
the project's own server and a scripted one, and
`scripts/http_client_go.sh` runs the same checks against Go's `net/http` and
diffs what is printed.

```pascal
c := THttpClient.Create;
c.TimeoutMs := 30000;                         { the whole exchange; also ConnectTimeoutMs, ReadTimeoutMs, HeaderTimeoutMs }
f := THttpFields.Create;
f.Add('Authorization', 'Bearer ' + Key);  f.Add('Content-Type', 'application/json');
r := c.Perform('POST', 'http://127.0.0.1:8080/v1/chat', f, Body);
if r.Status = 200 then j := JsonParse(r.ReadAll(1 shl 20));   { EHttpClientError past the limit }
while r.ReadChunk(piece) do ...               { or the body as it arrives: an event stream }
r.Dispose;                                    { not needed after the body was read to its end }
u: TUrl;  UrlParse('http://u:p@h:81/a%20b?q=1#f', u, err);  UrlString(u);  UrlResolve(base, ref);
```
- **The client.** `Get`, `Head`, `Post(url, type, body)` and `Perform(method,
  url, fields, body)` give a `THttpClientResponse` once the head is read:
  `Status`, `StatusLine`, `Proto`, `Fields`, `Url` (after redirects),
  `Redirects`, `ContentLength` (-1 when unknown or decoded), `Uncompressed`,
  and the body by `ReadChunk` (a piece when there is one, False at the end)
  or `ReadAll(max)`; `Trailers` once the body is read. The request is
  written as Go's `Request.Write` writes it: the request line, `Host`,
  `User-Agent`, `Content-Length` (also 0 for POST, PUT and PATCH), the other
  fields in name order, then `Accept-Encoding: gzip` (a gzip body is decoded
  while it is read, as the transport does, and `Content-Encoding` and
  `Content-Length` go; `DisableCompression` leaves it) and `Connection:
  close` when `DisableKeepAlives`. Connections are kept (`MaxIdle` 4,
  `IdleTimeoutMs` 90 s) and used again; a request that finds the kept
  connection closed by the server and got no byte back is made again on a
  new one when it is safe (GET, HEAD, OPTIONS, TRACE, or no body and not
  POST or PATCH). 1xx answers but 101 are passed over. Redirects (301, 302
  and 303 become GET without the body, 307 and 308 keep both; `Location`
  resolved against the URL; at most `MaxRedirects`, 10) are followed unless
  `FollowRedirects` is off; `Authorization`, `Www-Authenticate`, `Cookie` and
  `Cookie2` are dropped when the host is not the old one or a subdomain of
  it; `Referer` is set unless it goes from https to http. `UnixPath` sends
  every request to a Unix socket.
- **Limits and deadlines.** Every wait has a deadline and every size a limit:
  `TimeoutMs` (the whole exchange, body included), `ConnectTimeoutMs`
  (30 s; the name's resolution inside it), `HeaderTimeoutMs`, `ReadTimeoutMs`
  (each wait for bytes), `MaxHeaderBytes` (10 MiB, as Go's transport),
  `MaxBodyBytes`. A routine that waits parks. `EHttpClientError` has `Kind`
  (`ceUrl`, `ceDial`, `ceTimeout`, `ceProtocol`, `ceClosed`, `ceTooLarge`,
  `ceRedirects`, `ceTls`) and `Timeout`.
- **Messages.** `THttpMessageReader.Create(IsRequest, ReqMethod)` is fed with
  `Feed` and says `State` (`msHead`, `msBody`, `msDone`), `Head` (a
  `THttpHead`: method, target, `Url`, `Host`, proto and version, `Status`,
  `StatusLine`, `Fields`, `ConnClose`, `Chunked`, `ContentLength`,
  `BodyKind`), the decoded body by `TakeBody`, `Trailers`, `Unused` and
  `AtEof`. It does no I/O, so a server can use it as the client does. The
  rules are `net/http`'s: the header lines of `textproto.ReadMIMEHeader`
  (continuation lines, the colon, the bytes a name and a value may hold, the
  key made canonical), `Transfer-Encoding` chunked on HTTP/1.1 only, one
  `Content-Length` (several that agree are one), no body for HEAD, 1xx, 204
  and 304, until the connection closes for a response with neither, chunk
  extensions and a trailer, the HTTP/2 preface read as `net/http` reads it;
  the error texts are Go's, and `MaxHeaderBytes` and `MaxHeaders` make an
  `EHttpMsgError` with `TooLarge`. `THttpFields` keeps the lines in their
  order (`Add`, `Put`, `Get`, `ValuesOf`, `Has`, `HasToken`, `Remove`).
  `HttpChunk`, `HttpLastChunk`, `HttpRequestLine` and `HttpStatusLine` write.
- **URLs.** `UrlParse` and `UrlParseRequestURI` give a `TUrl` (scheme, opaque,
  user and password, host with its port, path decoded with `RawPath` when its
  spelling is not the canonical one, query, fragment), `UrlString`,
  `UrlRequestURI`, `UrlEscapedPath`, `UrlHostname`, `UrlPort`,
  `UrlResolve(base, ref)` and `UrlParseRef(base, text)`; the errors are
  Go's (`parse "x": reason`), the IPv6 literal checked as `netip.ParseAddr`
  checks it. `UrlEscape(s, mode)` and `UrlUnescape(s, mode, r, err)` with the
  seven modes of Go's `shouldEscape`; `TUrlValues` and `UrlParseQuery` are
  `url.Values` and `ParseQuery` (`Encode` sorts the keys). `pascodec` has
  `UrlQueryEscape` and `UrlPathEscape` for whole strings.
- **Cookies (1.2.375, P564).** `c.Jar := TCookieJar.Create` gives the client a
  jar: the `Set-Cookie` fields of every response (the redirects' too) are
  kept and the `Cookie` header of every request is written, unless the
  caller gave one. The jar is RFC 6265 section 5 as Go's
  `net/http/cookiejar` keeps it without a public suffix list: a cookie
  with no `Domain` is the host's alone, one with a `Domain` the host ends
  in goes to that domain and its subdomains (a leading dot ignored, a
  domain of one label, an address other than the host's, a trailing dot
  or a domain the host is not in refused); `Path` is the attribute's or
  the request path's default (5.1.4); `Max-Age` wins over `Expires`, zero
  or below deletes, a date is read as 5.1.1 reads every form servers send
  and an unreadable one is ignored; `Secure` cookies go over https only,
  or to `localhost` and the loopback addresses as Go sends them; a new
  cookie of the same name, domain and path takes the old one's creation
  time; at most 50 for a domain and 3000 in all, the least recently used
  going first (6.1). The header lists the longest paths first, then the
  oldest, as `name=value; name2=value2`, a value with a space or a comma
  or one that came in quotes written in quotes. `SetCookie(url, header)`,
  `SetCookies(url, fields)`, `CookieHeader(url)`, `CookiesFor(url)`,
  `Count`, `Reset`, `All` and `Clock` (Unix seconds, 0 for the real one)
  work the jar by hand; `CookieParse(header, out c)` reads a `Set-Cookie`
  as Go's `http.ParseSetCookie` (a token name, value bytes 0x20 to 0x7E
  but quote, semicolon and backslash, a pair of quotes stripped and
  remembered), `CookieParseDate` the dates, `CookieDefaultPath` the
  default path. `testdata/cookiejar` runs the script
  `testdata/cookiejar.txt` (Go's jar tests adapted: hosts, paths,
  domains, addresses, secure, expiry, every form of header, the order)
  and `scripts/cookie_oracle.go` runs it through Go's jar: the same
  headers; `testdata/cookiehttp` logs into a server on the loopback and
  follows the redirect with the cookies.
- **Left out.** Proxies, authentication beyond `HttpBasicAuth`, HTTP/2,
  `Expect: 100-continue`, a request body that is not a string and a public
  suffix list for the jar. `httpserver` still reads requests
  with its own code (P450 moves it onto `pashttp`).
- **Routines.** A client may be used by any number of routines (its pool is
  guarded); a response, a reader and a `TUrlValues` belong to the routine
  that uses them.

### Reading HTML

`uses pashtml` reads HTML as the HTML Standard of the WHATWG tokenizes it
(1.2.373, P565), for the mail that comes as HTML and the pages a program
scrapes: no tree is built, a program reads the tokens itself.
- **The tokenizer.** `t := THtmlTokenizer.Create(text)` then `while t.Next do`:
  `Kind` is `hkText`, `hkStartTag`, `hkEndTag`, `hkComment` or `hkDoctype`;
  `Name` the tag's name in lower case (or the doctype's); `Data` the text with
  its character references decoded, the comment's data or what follows the
  doctype's name; `Attrs[i].Name` and `.Value` (names in lower case, values
  decoded as in an attribute, a repeated name keeping its first value;
  `Attr(name)`, `HasAttr(name)`, `AttrCount`); `SelfClosing` for `<br/>`;
  `Start` and `Stop` the token's bytes in `Source`, the text with its line
  ends normalized (CR LF and CR become LF, as the standard's input stream).
  The states of 13.2.5 are followed: `<3` and `< a` are text, `</>` is
  nothing, `</3>` and `<!ELEMENT ...>` and `<?xml ...?>` and `<![CDATA[`
  are bogus comments to the first `>`, a comment ends at `-->` or `--!>`
  (`<!-->` and `<!--->` are empty), a doctype at the first `>`, a tag the
  text ends inside is dropped; the contents of `script`, `style`, `xmp`,
  `iframe`, `noembed` and `noframes` are raw text and those of `title` and
  `textarea` escapable raw text, both ending at their own end tag only
  (`</script foo>`, `</SCRIPT >` end it; `</scri` does not), `plaintext`
  runs to the end; a U+0000 is dropped in text and U+FFFD elsewhere.
- **References.** `HtmlUnescape(s)` decodes as in text: the 2231 names of
  the standard with their semicolon (`&nLt;` and `&fjlig;` give two code
  points), the 106 legacy names without it by the longest match (`&notit;`
  is `¬it;`, `&copy2` is `©2`, `&ampx;` is `&x;`), decimal and hex numbers
  with or without the semicolon (`&#65`, `&#x41g` is `Ag`; 0, surrogates
  and what is past U+10FFFF become U+FFFD; `&#x80;` to `&#x9F;` the
  characters Windows-1252 has there; other control characters and
  noncharacters stay, where Python drops them); `&#`, `&#x` with no digit
  and an ampersand that starts no reference stay. `HtmlUnescapeAttr(s)`
  decodes as inside an attribute value: a legacy name without its semicolon
  stays when `=`, a letter or a digit follows it (`&copy=x`, `&notit;`),
  and there is no prefix match. `HtmlEscape(s)` writes `& < > " '` as
  `&amp; &lt; &gt; &#34; &#39;`, Go's `html.EscapeString`. The table is
  written by `scripts/gen_htmlent.py` from the list Python ships
  (`html.entities.html5`, the standard's), which make check compares it
  with; Go's table lacks `&nLt;` and `&nGt;`, which its in-place decoder
  cannot hold.
- **The text.** `HtmlToText(s)` is what a reader shows: references decoded;
  `br` and the block elements (`div`, `tr`, `li`, `dd`, `dt`, `section`,
  `article`, `header`, `footer`, `nav`, `aside`, `main`, `form`, `fieldset`,
  `address`, `figure`, `details`, `center`, `tbody`, `thead`, `tfoot`,
  `caption`, `option`, `dl` and the like) as line breaks, a blank line
  around `p`, the headings, `table`, `ul`, `ol`, `blockquote`, `pre` and
  `hr`, never two; a tab between the cells of a row; the contents of
  `script`, `style`, `head` and `template` dropped; white space runs made
  one space and lines trimmed outside `pre`, a no-break space a space; the
  line feed after `<pre>` or `<textarea>` dropped; no line break at either
  end. `testdata/htmltok` runs the 222 cases of `testdata/htmltok.txt`
  (the standard's own examples, Go's vectors, every state, Outlook's
  conditional comments) and `scripts/html_oracle.py` works them out again
  with Python's `html.parser` and `html.unescape` where the two agree by
  design (193 of them; the other 16 are the standard's alone: a reference to
  a control character, a tag the text ends inside, `plaintext`, a U+0000 in
  a tag).
- **Routines.** A tokenizer belongs to the routine that reads it; the
  functions keep no state.

### Mail

`uses pasmime`, `uses passmtp` and `uses pasimap` are mail (1.1.267, P433): `pasmime`
reads and writes Internet messages as Go's `mime`, `mime/multipart`, `mime/quotedprintable`
and `net/mail` do (quoted-printable, encoded words, media types with RFC 2231 parameters,
multipart, addresses, dates) and adds what a mail program needs on top, a message read into a tree of
parts and a composer; `passmtp` is `net/smtp` (the same commands, the same replies read the same way, the
same dot writer) with AUTH LOGIN and XOAUTH2 added; `pasimap` is an IMAP4rev1 client. They sit on
`pasconn` (P432), so a connection is TCP and TLS comes from `pastls` (P431) through
`TlsDialer` (SMTPS on 465, IMAPS on 993, `SmtpImplicit`, `ImapImplicit`) and `TlsUpgrader` (STARTTLS on 587 and
143), set when the program uses it; without it a TLS connection is refused with a message and a plain one works (and PLAIN and LOGIN are refused
on a connection that is neither TLS nor to localhost, as Go's PlainAuth refuses). Checked: `testdata/mime`
has 2,213 cases (quoted-printable both ways, encoded words, media types, multipart, 653 addresses and lists, 302 dates,
89 messages) with what Go's `mime`, `net/mail` and `mime/multipart` answer, error text included; `testdata/mailtree`
has 153 messages that Python's `email` package reads and the same tree is read here; `testdata/mailbuild` builds 93
messages that `scripts/mail_build_verify.py` reads back with `email` (seven bits, CRLF, line lengths, fields,
bodies, files, structure); `testdata/mailscale` reads a text of 1 MB, a header of 20,000 words, a Content-Type of 20,000 parameters, 5,000 parts and the like in milliseconds; `testdata/mailtls` checks the TLS hooks with an upgrader of its own; `testdata/smtp` runs 57 scenarios of a scripted server and prints what the server received,
identical to what `scripts/smtp_client_go.go` prints for Go's `smtp.SendMail`; `testdata/imap` runs 47 scenarios
(the examples of RFC 3501 and what go-imap's server and Python's `imaplib` send and take) against a server of
its own, and `scripts/imap_python_check.py` reads a mailbox a go-imap server holds with `imaplib` after
this client wrote to it, and the other way.

```pascal
{ read }
if MailParseEntity(raw, e, err) then
begin
  WriteLn(e.HeaderText('Subject'));                         { encoded words decoded }
  t := MailFindText(e, False);                               { the plain text part, nil if none }
  if t <> nil then Body := t.Text(True);                     { in UTF-8, by the charset (True: also windows-1252, ISO-8859-15) }
  Body := MailTextOf(e, True);                               { the same, or the HTML part as text when there is no plain one }
  atts := MailAttachments(e);                                { FileName, MediaType, Body (decoded), ContentId }
end;
MailParseAddressList('"Garc' + ... + '" <g@x.y>, =?UTF-8?Q?Mar=C3=ADa?= <m@x.z>', True, list, err);
MailParseDate('Tue, 10 Jun 2003 04:00:00 +0200', unix, offset, err);

{ compose and send }
b := TMailBuilder.Create;
b.Sender.Name := 'Ana'; b.Sender.Address := 'ana@example.com';
b.AddTo('Bea', 'bea@example.org');  b.AddBcc('', 'audit@example.com');
b.Subject := 'Informe'; b.TextBody := Texto; b.HtmlBody := Pagina;       { alternative when both }
b.Attach('informe.xlsx', '', Datos);  b.AttachInline('logo.png', 'image/png', 'logo1', Png);
b.SetDate(NowUnix, 7200);                                       { NowUnix of pastime }
SmtpSend('smtp.example.com', 587, SmtpStartTls, 'ana', Clave, b, 30000);   { EMimeError for what is refused, ESmtpError }

{ read a mailbox }
c := ImapDial('imap.example.com', 143, ImapStartTls, 30000);
c.Login('ana', Clave);
sel := c.SelectMailbox('INBOX', False);                      { Exists, UidValidity, UidNext, Flags... }
uids := c.UidSearch('UNSEEN SINCE 1-Oct-2026');             { the UIDs, in the server's order }
msgs := c.UidFetch('1:*', '(UID FLAGS RFC822.SIZE ENVELOPE)');  { or '(BODY.PEEK[])' and MailParseEntity(m.Body, ...) }
c.UidStore('12', '+FLAGS', '(\Seen)');  c.UidMove('12', 'Archivo');  c.Logout;
```
- **Messages.** `MailParseEntity` gives a `TMailEntity`: `Header` (`TMimeFields`), `MediaType`, `Params`,
  `Disposition`, `Encoding`, `Body` (the transfer encoding undone: base64 and quoted-printable as mail readers take
  them, bytes that do not belong passed over and `BodyErr` set), `Kid(i)` for a multipart's parts and for the message
  inside a `message/rfc822`, `Text(Extra)`, `FileName` (the disposition's, else the type's `name`, an encoded word
  decoded), `ContentId`, `IsAttachment`, `HeaderText(key)`. `MailFindText(e, Html)` and `MailAttachments(e)` find
  the body and the files. `MailTextOf(e, Extra)` (1.2.374, P566) is the text a reader shows: the first
  text/plain body that is not an attachment as it is, else the first text/html one through `HtmlToText` of
  `pashtml` (blocks as lines, a tab between cells, scripts and styles gone), in UTF-8 by its charset; `''` when
  there is neither. `MailHtmlOf(e, Extra)` is the HTML body alone as text. `testdata/mailtext` shows a message of
  every shape the portal receives, Outlook's included. The reading is the lenient one a mail reader needs (a message that Go's `ReadMessage`
  refuses is refused here too, the parts of a broken multipart are kept, a part with no Content-Type is text/plain,
  the parts of `multipart/digest` are messages); at most 24 levels and 4,000 parts.
- **Addresses and dates.** `MailParseAddress` and `MailParseAddressList` are `net/mail`'s parser (groups, comments,
  quoted strings, domain literals, encoded words), the error texts Go's; `Extra` adds windows-1252 and ISO-8859-15
  to the three charsets of Go's default decoder, which Spanish mail needs. `MailAddressString` writes a name quoted or
  as encoded words. `MailParseDate` tries mail's 48 layouts as `time.Parse` does (a zone `GMT+3` keeps the
  clock reading as UTC, as Go does) except that the North American names EST to PDT have their offsets (Go knows them
  only when its local zone has them; elsewhere it takes them for UTC); `MailFormatDate` writes the RFC 5322 form.
- **Words and media types.** `MimeEncodeWord`, `MimeDecodeWord`, `MimeDecodeHeader`, `MimeParseMediaType` and
  `MimeParseMediaTypeEx` (Loose: also the RFC 2231 parameters in iso-8859-1, windows-1252 and iso-8859-15, which `MimeParseMediaType` drops as Go does) and `MimeFormatMediaType` (RFC 2231 continuations and encodings), `QpEncode`, `QpDecode` (Go's reader, strict) and
  `MailDecodeQp`, `MailDecodeBase64` (lenient), `MimeReadMultipart`, `MimeWriteMultipart`, `MimeNewBoundary`.
- **The composer.** `TMailBuilder.Build` gives the message with CRLF and seven bits: `text/plain` alone, or
  `multipart/alternative` with the page, `multipart/related` when the page has inline files, `multipart/mixed` with
  the attachments; text parts as 7bit when they are ASCII with lines of at most 998 bytes, else quoted-printable or
  base64, whichever is shorter; files in base64 of 76 columns; names and subject beyond ASCII as encoded words; every
  field folded to 78 where a space allows; a `Message-ID` from random bytes and the sender's domain, a boundary from
  random bytes (both can be set, and are in the tests); no `Date` unless `SetDate` (a submission server adds it);
  `Bcc` is never written, only returned by `Recipients`. A CR or LF in an address, a name, the subject or a
  header, an address with no `@`, a boundary that is not valid: `EMimeError`, nothing is written.
- **SMTP.** `SmtpSendMail(host, port, mode, user, pass, from, rcpts, msg, ms)` is `smtp.SendMail`: EHLO (HELO when it is
  refused), STARTTLS when offered and a TLS unit is linked (`SmtpStartTls` demands it), AUTH when `user` is not empty
  (PLAIN, else LOGIN, else CRAM-MD5), `MAIL FROM` with `BODY=8BITMIME` and `SMTPUTF8` when the server has them,
  `RCPT TO` for each, `DATA` with the text as the dot writer writes it, `QUIT`. `TSmtpClient` has the steps
  (`Hello`, `Extension`, `StartTls`, `AuthPlain`, `AuthLogin`, `AuthCramMd5`, `AuthXOAuth2`, `MailFrom`, `RcptTo`,
  `SendData`, `Verify`, `Reset`, `Noop`, `Quit`, `Disconnect`). An error is an `ESmtpError` with `Code` (the reply's, 0 when
  none) and `Timeout`; its text for a reply is Go's: `550 "no such user"`.
- **IMAP.** `ImapDial(host, port, mode, ms)` reads the greeting; `TImapClient` has `Login`, `AuthenticatePlain`,
  `AuthenticateXOAuth2`, `StartTls`, `ListMailboxes`, `SelectMailbox`, `MailboxStatus`, `UidSearch`, `UidFetch`,
  `FetchRaw`, `UidStore`, `Expunge`, `UidCopy`, `UidMove` (MOVE, else copy, mark and expunge), `AppendMessage` (the
  UID of UIDPLUS or 0), `CreateMailbox`, `DeleteMailbox`, `RenameMailbox`, `Subscribe`, `Unsubscribe`, `CloseMailbox`,
  `Idle(ms)` (True when the server told of a change), `Noop`, `Logout`. Mailbox names are UTF-8 and travel in the
  modified UTF-7 of RFC 3501 5.1.3 (`ImapEncodeMailbox`, `ImapDecodeMailbox`); a string with a CR, LF, NUL or a
  byte past 127 goes as a literal, after the server's `+` or at once with LITERAL+ (or LITERAL- when it is short). A
  response is read by the grammar of section 9: `TImapMessage.Attr('BODYSTRUCTURE')` gives any item as a
  `TImapNode` tree, `ImapParseEnvelope` the envelope (encoded words decoded, groups left out),
  `ImapParseInternalDate` the date; `Body`, `Header` and `BodyText` hold `BODY[]`, `BODY[HEADER]` and `BODY[TEXT]`.
  An error is an `EImapError`: `Kind` is `ImapNo`, `ImapBad` (the server said NO or BAD, `Code` is its response
  code, TRYCREATE and AUTHENTICATIONFAILED among them), `ImapBye`, `ImapIo` or `ImapProtocol` (the bytes were
  not IMAP). A literal is taken up to 1 GiB and a line up to 1 MiB. `Close`, `Select` and `Append` are words of
  the language, so the methods are `Disconnect`, `SelectMailbox` and `AppendMessage` (`CloseMailbox` is CLOSE).

### PostgreSQL with paspostgres

`uses paspostgres` supplies a native PostgreSQL protocol 3.0 client.
Use **one routine per connection**. Keep the entire transaction on
that connection and call `Disconnect` in a `finally` block.
This example takes a prepared password and a trusted CA bundle from
the caller. The two empty values in the first two columns are distinct.

```
var opt: TPgOptions; db: TPgConnection; rows: TPgResult; empty: TPgRow;
begin
  opt := Default(TPgOptions);
  opt.Host := 'db.example.org';
  opt.Port := 5432;
  opt.UserName := 'reader';
  opt.Database := 'catalog';
  opt.ApplicationName := 'catalog-reader';
  opt.UseTls := True;
  opt.RootsPem := caPem;
  db := TPgConnection.Create;
  try
    db.Connect(opt, password, 5000);
    rows := db.Query('BEGIN READ ONLY', empty, 2000);
    rows := db.Query('SELECT $1::text, $2::text, ($3::text[])[2]',
                     [PgNull, PgText(''), PgText('{a,b}')], 2000);
    if rows.RowCount = 1 then
      WriteLn(rows.Rows[0][0].IsNull, ' ', rows.Rows[0][2].Text);
    rows := db.Query('COMMIT', empty, 2000);
  finally
    db.Disconnect;
  end;
end;
```

Set `UnixPath` to the complete Unix socket path to use it in place of
TCP. TCP connections enable keepalive. `UseTls` requires SSLRequest
to succeed and verifies the certificate for `ServerName` or, by
default, `Host`. Specify the name explicitly for a Unix socket.
A failed TLS negotiation closes the connection. For plaintext transport
leave `UseTls` False only when the transport is trusted.

The client supports trust, MD5, SCRAM-SHA-256 and, only when
`AllowCleartext` is True, cleartext password authentication. Prefer
verified TLS and SCRAM. Supply prepared password bytes when Unicode
SASLprep changes them. SCRAM verifies the server signature, accepts
up to one million iterations and does not implement channel binding.
The client retains the password for redacting server diagnostics
until disconnection. See [PostgreSQL SASL authentication](https://www.postgresql.org/docs/18/sasl-authentication.html).

Each `Query` sends one SQL statement with positional text parameters
and unnamed statement and portal names. Parse, Bind, Describe, Execute
and Sync complete in one exchange, including under transaction pooling.
`PgNull` represents SQL NULL. `PgText('')` represents a present empty
string. Pass a PostgreSQL array literal as one parameter for a cast
such as `$3::text[]`. Text arguments must be free of NUL bytes.
`TPgResult.Columns` gives column names. `Rows` and its fields are
indexed from zero. Check `IsNull` before using `Text`. `RowCount`
counts returned rows. `CommandTag` contains the server's command
completion text. The client buffers results with a 16 MiB limit per
message payload and a 64 MiB row budget including field descriptors.
It does not stream COPY data or pipeline queries.

`EPgError` carries `SqlState`, `Message` and `Timeout`. Notices and
parameter status messages are consumed. `TransactionStatus` follows
ReadyForQuery and is I for idle, T in a transaction, E in a failed
transaction and #0 when disconnected. Roll back a failed transaction
before reusing the connection. `Connected` reports an open transport.
The next operation detects a peer that has gone away.

Pass a positive millisecond budget to `Connect` and each `Query`.
They use a single deadline per exchange. On a query timeout the client
attempts a separate CancelRequest when a backend key is available,
allowing up to 250 ms more for that exchange. It discards the original
connection even if cancellation fails. Reconnect explicitly after
transport failure or timeout. A timeout does not establish whether
a write committed. See [PostgreSQL message flow](https://www.postgresql.org/docs/18/protocol-flow.html)
and `testdata/pgclient.paslang`.

### SQLite

`uses sqlite` gives SQLite 3.54.1 in paslang: the library itself, written
from SQLite's own file format, documents and sources (P403 the file,
P404 the SQL, 1.1.253 P405 the rest). It is a library unit, as `pasnet`
and `sysutils` are (1.1.247, P418): installed with the compiler and
built for each processor level, its names are a program's when the
program names it and not otherwise, and a program that does not name it
carries nothing of it. A program that names it and reaches none of it
carries none of it either: each read-only item of a unit (a literal, a
class's tables, a call site's descriptor) is a section of its own that
the linker keeps only when kept code reaches it (1.1.246, P417), and so
is each of its variables and typed constants, with its entry in the
collector's roots (1.1.250, P420).

Its files are SQLite's to the byte: a database a paslang program
writes, in rollback-journal or WAL mode, is one the `sqlite3` program
reads, and the other way, at the same time, with SQLite's own POSIX
locks; a program killed in the middle of a commit leaves a file either
side brings back to the state before the transaction or after it. Its
SQL includes windows, JSON and date functions, application-defined
virtual tables, `ATTACH` and `VACUUM INTO`. The `testdata/sqlapi` tests
compare rows, types, result codes and messages with SQLite on UTF-8 and
UTF-16 databases. See the [SQLite guide](SQLITE_GUIDE.md) for examples
and the library's build options and extension coverage.

On GNU/Linux the SQLite VFS uses `fdatasync` for regular files, including a
growing WAL. It flushes the data and the metadata required to read it,
including the file length. Directory syncs and explicit VFS full-sync
requests use `fsync`. `PRAGMA synchronous` still selects when those
barriers are required. If the kernel returns `ENOSYS` for `fdatasync`,
the VFS uses `fsync`; other errors are returned to SQLite.

SQL's math functions are there as the `sqlite3` program and the
distributions build SQLite, with `SQLITE_ENABLE_MATH_FUNCTIONS` (1.1.255,
P411): `ceil`, `ceiling`, `floor`, `trunc`, `ln`, `log`, `log10`, `log2`,
`log(B, X)`, `exp`, `pow`, `power`, `mod`, `sqrt`, `pi`, `radians`,
`degrees`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`,
`cosh`, `tanh`, `asinh`, `acosh` and `atanh` (lang_mathfunc.html), and
`sqlite_compileoption_used('ENABLE_MATH_FUNCTIONS')` is 1. SQLite answers
them with the C library's libm; the unit carries a port of glibc 2.44's,
as its build for a processor with FMA computes them, so each answer is
the double SQLite on a current GNU/Linux system gives, to the bit, on both machines
and on any processor (`testdata/sqlmath` checks 20000 arguments of each
against SQLite's own). `exp`, `log`, `log2` and `pow` are Arm's
optimized-routines; `sin`, `cos`, `tan`, `asin`, `acos`, `atan` and
`atan2` IBM's Accurate Mathematical Library; the hyperbolic functions
CORE-MATH's, correctly rounded; their notices are in the unit.

`TSqlite` is a connection as a class. `TSqlite.Open(path)` opens or
makes a database file (`':memory:'` for one in memory), and
`TSqlite.Open(path, flags)` takes `sqlite3_open_v2`'s flags
(`SQLITE_OPEN_READONLY`, `SQLITE_OPEN_READWRITE`, `SQLITE_OPEN_CREATE`,
`SQLITE_OPEN_URI`, ...). `Exec(sql)` runs every statement of a text;
`Exec(sql, [args])` runs one with its parameters (`?`, `?NNN`, `:name`,
`@name`, `$name`) bound in order: an integer, a Boolean, a real, a
string (a text), `nil` (NULL), or `SqliteBlob(bytes)` for a blob; it
gives the rows changed. `Query(sql, [args])` gives the rows of a query,
a `TSqliteRows` walked with `Next`, each row's `Column(i)` a
`TSqliteValue` (its `Kind` `SQLITE_INTEGER`, `SQLITE_FLOAT`,
`SQLITE_TEXT`, `SQLITE_BLOB` or `SQLITE_NULL`, its value in `I`, `R` or
`S`) and `ColumnName(i)` its name, from the query's preparation on and
after its last row (1.3.19); `ColumnIndex(name)`, `Column(name)` and
`ColumnDeclType(i)`; a value's `AsText`, `AsInteger`, `AsReal` and
`IsNull` read it with SQLite's own conversions, as `sqlite3_column_text`,
`_int64` and `_double` do (P622); `QueryValue(sql, [args])` the first
column of the first row. `BeginTx`, `BeginImmediate` and `BeginExclusive`
give a transaction, a `TSqliteTx` with `Commit`, `Rollback`, `Done` for a
`finally` (it rolls back what was not ended and raises nothing) and
`Savepoint` (1.3.20, P623; the SQLite chapter, section 3). `LastInsertRowId` and `Changes` are
`sqlite3_last_insert_rowid` and `sqlite3_changes64`. An error raises
`ESqliteError` with SQLite's extended code (`ExtendedCode`), its primary
code (`Code`) and SQLite's words (`Message`). `Schema` gives
`sqlite_schema`'s rows, and `Rows(name)` and `RowsAt(rootpage)` the
records of a table's b-tree by rowid, or an index's keys in their order,
as the file holds them.

```
db := TSqlite.Open('shop.db');
db.Exec('CREATE TABLE IF NOT EXISTS item(id INTEGER PRIMARY KEY, name TEXT, price REAL)');
db.Exec('INSERT INTO item(name, price) VALUES(?, ?)', ['pen', 1.25]);
rows := db.Query('SELECT id, name, price FROM item WHERE price < ?', [10]);
while rows.Next do
  WriteLn(rows.Column(0).I, ' ', rows.Column(1).S, ' ', rows.Column(2).R);
db.Free;
```

Underneath is SQLite's C interface, under its own names and with its
constants (all of `sqlite3.h`'s): `sqlite3_open_v2`, `sqlite3_exec`,
`sqlite3_prepare_v2` and `_v3`, `sqlite3_step`, `sqlite3_reset`,
`sqlite3_finalize`, `sqlite3_bind_*`, `sqlite3_column_*`,
`sqlite3_value_*`, `sqlite3_result_*`, `sqlite3_create_function_v2`,
`sqlite3_create_window_function`, `sqlite3_create_collation_v2`,
`sqlite3_create_module_v2`, `sqlite3_backup_*`, `sqlite3_blob_*`,
`sqlite3_serialize`, `sqlite3_deserialize`, `sqlite3_wal_checkpoint_v2`,
the hooks, `sqlite3_trace_v2`, `sqlite3_db_config`, `sqlite3_db_status`
and the rest, on the classes `TSqlite3` (a connection, `sqlite3*`),
`TSqlite3Stmt`, `TSqlite3Context`, `TSqlite3Value`, `TSqlite3Backup`
and `TSqlite3Blob`; `TSqlite.Handle` is a `TSqlite` connection's. A
text is a string (UTF-8; the `16` routines take and give UTF-16 in the
machine's order), and where C tells a NULL text from an empty one an
overload says it in `IsNull`. A callback is a routine value and C's
`void*` an object: an application's function is a procedure of a
context and its arguments, `procedure(Ctx: TSqlite3Context; Argc:
Integer; const Argv: array of TSqlite3Value)`, and
`sqlite3_aggregate_context(Ctx, TMyState)` makes an aggregate's state an
object of a class. A virtual table is a `TSqlite3Module` of routine
values over classes derived from `TSqlite3Vtab` and
`TSqlite3VtabCursor`.

A connection can be shared by routines: as in SQLite's default build,
each call holds the connection's mutex, which the routine that holds it
may take again (a function of the application runs SQL on the
connection that calls it), and a routine that waits for it, or for a
file another connection holds (`sqlite3_busy_timeout`), parks while the
others run. A statement belongs to one routine at a time. The unit
keeps no count of its memory, which is the collector's
(`sqlite3_memory_used` is 0), and loads no extension library.

`SqliteParseTrace(sql)` gives the trees SQLite's debug build traces for
a statement (`.treetrace 0x10000`), then `ok`, or `error: ` and the
message (1.1.248, P404).

The [SQLite guide](SQLITE_GUIDE.md) covers values, transactions, database
files, memory, WAL, callbacks and concurrent access. Its seven example
programs run under `make check`.

## 17. The clock, chance and order

Four more units are installed beside the compiler. They are ordinary
paslang over `Syscall`, not part of the language: name them in `uses`.

`pastime` has two clocks, and they are not the same one. `NowUnix` and
`NowNanos` read the wall clock, which says what time it is and can jump
when somebody sets it. `Monotonic` and `Since` read the clock that only
goes forward, which is the one to measure with. `UnixToDate` takes a
moment apart into a `TDate` (year, month, day, hour, minute, second,
weekday, day of the year), `UnixToYMD(t, y, m, d)` gives the year, month
and day alone (Go's `Date`, in about two thirds of the time) and `DateToUnix(y, m, d, hh, mm, ss)` gives
the moment of a date; `DateStr`, `TimeStr` and `StampStr` write a
moment, and `DateOf`, `TimeOf` and `StampOf` a `TDate`, the way an ISO
date is written, `WeekdayName` and `MonthName` name its day and month,
and `Duration` says a length of time the way a person would.
Those dates are UTC. The local clock is Go's `time.Local` (P131): the
zone `TZ` names (a name under `/usr/share/zoneinfo`, `:Europe/Madrid`
too, or a TZif file's path), `/etc/localtime` when `TZ` is not set, UTC
when it is set and empty; read once, the first time a routine asks.
`LocalZoneAt(t, out abbrev, out offset, out isDST)` gives a moment's
zone (`CEST`, 7200 seconds east of UTC, daylight saving time),
`LocalOffset(t)` its offset alone and `LocalZoneName` the zone's name;
`UnixToLocalDate(t)` is the local date of a moment, and
`LocalDateToUnix(y, m, d, hh, mm, ss)` the moment the local clock shows
as that date, a time the clock skipped or showed twice taking one of
its two offsets as Go's `time.Date` does. Past the file's last
transition the POSIX rule at its end goes on, in 2080 as in 2026.
`LoadZone(name)` gives any other zone by name beside it (below).

`NowUnix` is seconds and `NowNanos` nanoseconds of the wall clock,
`Monotonic` nanoseconds of `CLOCK_MONOTONIC` and `Since(t0)` is
`Monotonic - t0`; `Millis`, `Micros` and `SecsOf` divide a count of
nanoseconds, and `NsPerMs`, `NsPerUs` and `NsPerSec` are the constants
to multiply by. `Duration(ns)` writes `ns` as `999ns` below a
microsecond, `12.3us`, `12.3ms` and `12.3s` with one decimal below a
millisecond, a second and a minute, and `2m05s` from a minute on, with
a `-` in front of a negative one.

`pasrand` draws numbers. `RandInit(R, Seed)` gives you a generator of
your own, and `RandNext`, `RandBelow`, `RandRange`, `RandReal` and
`RandBool` draw from it; the same seed gives the same sequence, which
is what a test needs. `RandSeed`, `Randomize`, `RandInt`, `RandN`,
`RandRangeN` and `RandFloat` use one global generator behind a mutex,
so two routines may call them at once. The stream is xoshiro256**,
seeded through splitmix64. It is not for secrets.

`RandNext(g)` is the whole word, sign included, so it prints negative
half the time. `RandBelow(g, n)` is from 0 to `n - 1`: the top of the
range that does not divide evenly by `n` is thrown away and drawn
again, so every value is as likely as every other, and an `n` of 1 or
less gives 0. `RandRange(g, lo, hi)` includes both ends and gives `lo`
when `hi` is below it. `RandReal(g)` is from 0 up to but not including
1, built from the top 53 bits, and `RandBool(g)` is the top bit.
`RandInit(g, seed)` makes the four words of state from the seed with
splitmix64, so nearby seeds give unrelated streams, and the one state
the generator cannot leave, all zero, is turned into another; a
`TRand` is a record of four `Int64` and assigning one copies the
stream, both copies then drawing the same numbers. The same seed draws
the same numbers on amd64 and on arm64. The global generator seeds
itself from the kernel (`getrandom`) the first time it is used, unless
`RandSeed` came first; `Randomize` seeds it from the kernel again.

`passort` puts things in order. `SortInts`, `SortReals` and
`SortStrings` sort a slice in place with quicksort (a `var` parameter
of `array of Int64`, `Real` or `string`: a static array goes as
`a[Low(a)..High(a)]`, which shares its elements), and
`SortIntsBy`, `SortRealsBy` and `SortStringsBy` take the order as a
routine value (`function(A, B: Int64): Boolean`), which is what Go's
`sort.Slice` takes. They use quicksort too, with the middle of three
for the pivot, so an array that is already sorted is not the slow
case; they have no insertion-sort cutoff, since each comparison is a
call of the routine value either way. `IntsSorted` and
its kin say whether an array is in order. `FindInt` and `FindStr` look
a value up in a sorted array and `PlaceInt` and `PlaceStr` say where
one would go.

`examples/sorting.paslang`:

```pascal
{ passort puts a slice in order, by < or by an order handed in as a
  routine value; a heap of T gives its least element first, so it is a
  priority queue, and a heap kept at k elements holds the k largest. }
program sorting;

uses
  passort;

var
  nums: array of Int64;
  names: array of string;
  queue: heap of string;
  top: heap of Int64;
  i: Integer;
  s: string;

function Descending(A, B: Int64): Boolean;
begin
  Result := A > B;
end;

procedure ShowInts;
begin
  for i := 0 to High(nums) do
    Write(nums[i], ' ');
  WriteLn;
end;

begin
  SetLength(nums, 8);
  nums[0] := 42; nums[1] := -7; nums[2] := 19; nums[3] := 0;
  nums[4] := 19; nums[5] := 100; nums[6] := -70; nums[7] := 3;
  SortInts(nums);
  ShowInts;                                   { -70 -7 0 3 19 19 42 100 }
  WriteLn(FindInt(nums, 19), ' ', FindInt(nums, 20), ' ', PlaceInt(nums, 20));   { 4 -1 6 }
  SortIntsBy(nums, @Descending);              { @ takes the routine as a value }
  ShowInts;                                   { 100 42 19 19 3 0 -7 -70 }
  SetLength(names, 5);
  names[0] := 'pear'; names[1] := 'Fig'; names[2] := 'apple'; names[3] := 'fig'; names[4] := 'kiwi';
  SortStrings(names);
  for i := 0 to High(names) do
    Write(names[i], ' ');
  WriteLn;                                    { Fig apple fig kiwi pear: by bytes, F before a }
  New(queue);                                 { the least string first: the priority, then the text }
  Push(queue, '2 write the report');
  Push(queue, '1 call back');
  Push(queue, '3 lunch');
  Push(queue, '1 answer the door');
  while Pop(queue, s) do
    WriteLn(s);
  New(top);                                   { the three largest of nums }
  for i := 0 to High(nums) do
  begin
    Push(top, nums[i]);
    if Length(top) > 3 then
      Pop(top);                               { the least of the four goes }
  end;
  WriteLn(Low(top), ' ', Pop(top), ' ', Pop(top), ' ', Pop(top));   { 19 19 42 100 }
end.
```

prints

```
-70 -7 0 3 19 19 42 100 
4 -1 6
100 42 19 19 3 0 -7 -70 
Fig apple fig kiwi pear 
1 answer the door
1 call back
2 write the report
3 lunch
19 19 42 100
```

`@Descending` is the routine as a value (§5); `SortIntsBy(a, nil)`
sorts nothing. The `By` forms partition down to two elements and never
switch to insertion sort, so their cost is the compares of quicksort
alone, one call of the routine each; the routine must answer the same
way about the same two values every time, and must not say both `A`
before `B` and `B` before `A`. `FindInt`, `FindStr`, `PlaceInt` and
`PlaceStr` are binary searches and ask for a sorted array: `PlaceInt`
is the first index whose value is not below the one sought, `Length`
when it goes at the end, and `FindInt` is that index when the value is
there, so of two equal values it names the first, and `-1` otherwise.
`SortStrings` orders bytes, `'Fig'` before `'apple'`; an order that
folds case, or sorts by length as `ByLength` might, is a `TStrLess`
handed to `SortStringsBy`. The heap of strings orders the same way,
which is why a priority written as a leading digit sorts the queue.

`pasx11` (`uses pasx11`) is raw X11 over the display's Unix socket, no
Xlib: a `TX11` object with `Connect`, `CreateWin`, `CreateGc`,
`MapWin`, `SetTitle`, `SetClass`, `SetProtocols` and `IsCloseEvent`
(the window manager's close), `FillRect`, `DrawLine`, `DrawText` (with
`LoadFont` and `TextWidth`), `SetFg`, `SetBg`, `SetClip`, `Sync`,
`NextEvent`, `Queued` and `CanRead` (what the server sent within 300
ms), `Atom`, `TakeProp`,
`AnswerSel` and `ClipRound` for the clipboard, `Keysym` and
`KeysymShift` for the keyboard, `SendClick` and `SendKey` to drive a
window from a test, and `PixelAt` to read one back. Its socket is
`pasnet`'s, not blocking and closed on exec, and the routine that draws
parks while it reads, writes or waits for an event, on amd64 and on
arm64 alike (1.1.129). `make check` opens its windows on an `Xvfb`
display when `Xvfb` is installed, and on the current display
otherwise, from both machines.

`examples/clock.paslang`:

```pascal
{ The clock, chance and order: three units of the installed library.
  pastime reads the two clocks and turns a moment into a date, pasrand
  draws numbers from a seed you choose, and passort puts them in order.
  Everything printed here is the same on every run: the date comes from
  a moment written down, the numbers from a seed written down, and the
  measured sleep is only asked whether it lasted. }
program clock;

uses
  paslib, pastime, pasrand, passort;

var
  start, took: Int64;
  d: TDate;
  g: TRand;
  a: array of Int64;
  i: Integer;
  line: string;

begin
  { The monotonic clock measures; it never goes back, whatever anybody
    does to the wall clock while we are counting. }
  start := Monotonic;
  Sleep(30);
  took := Since(start);
  WriteLn('slept at least 30ms: ', took >= 30 * NsPerMs);

  { The wall clock says what time it is. This one is written down so
    the example prints the same thing for everybody. }
  d := UnixToDate(1234567890);
  WriteLn(StampOf(d), ' ', WeekdayName(d.Wday));
  WriteLn(d.Year, ' ', MonthName(d.Month), ' ', d.Day, ' day ', d.Yday);
  WriteLn(DateToUnix(2009, 2, 13, 23, 31, 30) = 1234567890);

  { Ten numbers from a seed, and the same ten in order. }
  RandInit(g, 2026);
  SetLength(a, 10);
  line := '';
  for i := 0 to 9 do
  begin
    a[i] := RandBelow(g, 100);
    line := line + IntToStr(a[i]) + ' ';
  end;
  WriteLn(line);
  SortInts(a);
  line := '';
  for i := 0 to 9 do
    line := line + IntToStr(a[i]) + ' ';
  WriteLn(line, IntsSorted(a));
  WriteLn('50 would go at ', PlaceInt(a, 50));
end.
```

prints

```
slept at least 30ms: True
2009-02-13 23:31:30 Friday
2009 February 13 day 44
True
54 56 9 93 97 68 86 19 65 66 
9 19 54 56 65 66 68 86 93 97 True
50 would go at 2
```

## 18. SysUtils

### API design inventory

The reference catalogue is not a portability promise or an instruction to
copy obsolete APIs. This inventory covers its families: every compatibility
name retained below has a supported contract; replacements are intentional.
The declarations in `src/rtl/sysutils.paslang` are the precise public surface.

| Reference family | Decision and modern contract | Executable examples / regression gates |
|---|---|---|
| Exception hierarchy, Abort, exception-object/address inspection | Retain Pascal object exceptions; errors/exceptions belong to G. Contextual system failures also have explicit `TSysError` values. Never thread-local errno or a global last-error slot. | `errors`, `excobjects`, `cleanup`, `systemerrors`; `syserrors`, `syscalls` gate |
| Integer/Boolean conversion, Def/Try forms | Retain checked integer ranges; `Integer` is 64-bit. Boolean fallback tables are pure, custom tables/settings remain caller-owned process-wide compatibility state. | `convert`, `valuehelpers`; `sysutils1/2`, `syshelpers`, `valrange` |
| Real conversion, Format/FmtStr, format patterns | Retain useful formats/settings, replace historical approximation by exact once-rounded digits. Preserve Single/Integer/Quad values rather than forcing all through Double. Modern concurrent sites pass explicit settings. | `report`, `valuehelpers`; `fmtfloat1/2`, `format1`, `realtext`, `quadtext` |
| Currency | Retain the useful four-place decimal representation and familiar API names. Replace wrapping arithmetic, binary intermediates and implicit mixed arithmetic by checked exact kernels, once-rounded conversion and explicit binary/decimal boundaries. | `money`; `currency1`, `syscurrency`, unit interfaces, debug/reject gates and independent rational/IEEE oracle |
| Date/time, timestamp/file-date conversion, local-zone operations | Retain Pascal spellings, checked civil dates and explicit settings; current Go-shaped TZif/POSIX zone handling is initialized with `once`. Exact filesystem seconds/nanoseconds use `TFileTime`, not a lossy floating-point date. | `dates`, `filemetadata`; `dates1/2/3`, `zone1`, `sysmetadata` |
| String case/compare/search/replace/quote/trim/wrap/line-break words | Retain byte-string operations on shared CPU/base kernels. Case-insensitive byte APIs are ASCII-only, not locale-dependent Unicode collation. Do not duplicate language words inside the unit. | `convert`, `strings`, `valuehelpers`; `sysutils1/2`, `strwords`, `strkern`, `syshelpers` |
| PChar scan/copy/compare/search/case/format functions | Replace sentinel-only addresses by sized `TBytes`, explicit capacity and checked whole writes. `%s` accepts owned strings/Char. Omit silent-truncating `StrLCopy`/`StrLCat`/`StrLFmt` variants and raw `StrAlloc`/`StrNew`/`StrDispose`; caller-sized buffers and GC-owned snapshots replace them. | `textbuffers`; `syscstring`, `textcasts`, `textcastbad` |
| WideString/UnicodeString/ANSI code-page conversions | Replace duplicate historical string representations and mutable locale/code-page singletons by UTF-8 strings and immutable strict UTF-8/UTF-16LE/BE/ASCII `TEncoding`. ANSI means UTF-8. No silent replacement or implicit BOM handling; explicit error indexes. Obsolete arbitrary platform code pages are omitted, not guessed. | `textencoding`; `sysencoding`, independent strict-codecs oracle |
| TStringBuilder | Retain the use case, replace copyable mutable record tricks by an owned class, checked byte edits and independent snapshots. No implicit synchronization; `AddRune` rejects invalid scalars. Reserved method names have clear Pascal alternatives. | `textbuilding`; `sysbuilder`, `sysencoding` |
| Scalar/string/character helpers and memory overlays | Retain thin checked helpers of the same conversion/search kernels. Omit duplicate helper types for aliases and unsafe endian-dependent numeric overlays; the language's bit/memory words already provide explicit operations. A Char is a byte: classification says ASCII, not Unicode. Split takes a nonempty literal delimiter; quoting-aware parsing belongs in a real parser, not ambiguous Split overloads. | `valuehelpers`; `syshelpers`, existing `bits`, `views`, `strkern` |
| GUID creation/parsing/bytes/helpers | Retain Pascal fields and canonical text, make wire byte order explicit. Replace deterministic seed/callback/MAC-based generation by kernel-backed UUIDv4 and RFC UUIDv7. No inherited COM memory serialization, shared counter or mutable generator callback. | `identifiers`; `sysguid`, independent `uuid` oracle |
| Raw file handles, read/write/seek/flush/truncate | Retain useful handle operations with checked Linux descriptor widths and sized buffers. Explicit Try forms carry operation/path/error context. Pollable waits park G; necessarily blocking kernel calls release scheduler capacity centrally. Omit DOS sharing flags and unbounded untyped buffers. | `boundedfiles`, `blockedio`; `sysfiles`, `syspipes`, `syswidth`, syscall-progress gate |
| File metadata, attributes/times, whole contents | Replace layout-dependent stat/legacy attributes by uniform statx and exact times/valid-field flags. Whole reads require a budget; typed-array reads validate element widths. Omit Windows attribute mutation and ambiguous file-age fallback values; permissions and explicit metadata errors describe Linux. | `filemetadata`, `boundedfiles`; independent stat oracle, `sysmetadata`, `syscontents` |
| Directory cursors/search, mkdir/removal/cwd, paths/symlinks | Retain familiar lexical path/search names, provide owned cursors and explicit `*At` bases. Only `/` separates Linux components; actual component walking/resolution is not lexical cleaning. Cwd setters are process-wide, never G-local. Omit Windows drives/UNC/8.3 and inherited path/depth limits. | `directories`, `paths`; `sysdirectories`, `syscwd`, independent Pascal/Go path oracles |
| Environment, arguments, process execution and inherited handles | Replace mutable global environment hooks and shell-like command strings by immutable startup/explicit environment values, separate argv and owned process results. Preserve ignored signals, reset caught ones centrally after fork, close foreign descriptors, distinguish spawn failure from exit 127, reap on deadlines/failure. No global setters or implicit PATH search. | `environments`, `processes`; `sysenvironment`, `sysprocesses`, independent descriptor/signal probe |
| Temporary files/randomness | Replace name prediction and shared PRNG counters by kernel CSPRNG plus exclusive file/directory creation. GetTempFileName actually creates the file. Omit historical `/dev/urandom` fallback on the supported kernel floor. Owner closes/removes resources. | `temporaryresources`; `systemresources`, `sysprocessfds` |
| User/config/cache/data/state paths and application name | Use explicit immutable environments and XDG absolute-root/fallback rules. No invented HOME or mutable vendor callback. Application config names are validated single components. | `systempaths`; `systemresources` |
| OS version/architecture/platform | Retain useful read-only TOSVersion fields backed by uname and the compiled target. Omit Windows service-pack/release tables, distribution guesses and mutable platform hooks. | `systempaths`; independent uname oracle |
| Legacy internationalization/resource-string/locale hooks | Fixed deterministic English error messages and explicit format settings replace process-global mutable locale machinery. Full Unicode normalization/collation and message-catalogue translation are not claimed by ASCII byte APIs. | `systemerrors`, `report`; error-catalogue and independent-settings tests |

No family is considered complete solely because its names appear in the
interface. The full two-target gate also exercises G/M/P progress, per-G
errors/exceptions, GC, resource ownership and cleanup. Mutable objects and
buffers require an exclusive owner or caller-provided synchronization;
being callable from every pasroutine does not make a shared mutable object
race-free.

`uses sysutils` provides paslang's utility library. Familiar Pascal
names retain useful, documented semantics; Free Pascal is a compatibility
reference, not the design specification. Unsafe unbounded memory access,
implicit lossy conversions and obsolete platform assumptions are not
requirements. Deliberate differences have their contract and tests in §20;
real formatting follows current Go's correctly rounded conversion, rather
than reproducing historical FPC rounding defects. Existing string, number
and date routines have compatibility tests (`testdata/sysutils1`,
`fmtfloat1`, `format1`). It is a library unit like `pastime`, installed with the compiler and built for
each processor level (§22), so its string words run on the kernels of
the processor a program is compiled for.

```pascal
{ SysUtils: strings to numbers and back, a case-blind comparison, a
  replacement, and the exception a bad number raises. }
program convert;

uses sysutils;

var
  line: string;
  n: Integer;
  x: Double;
begin
  line := Trim('  42 ');
  n := StrToInt(line);
  if TryStrToFloat('2.5', x) then
    WriteLn(n * x:0:1);                               { 105.0 }
  WriteLn(UpperCase('abc'), ' ', CompareText('Abc', 'aBD'));  { ABC -1 }
  WriteLn(StringReplace('a-b-c', '-', '+', [rfReplaceAll]));  { a+b+c }
  try
    n := StrToInt('12x');
  except
    on e: EConvertError do
      WriteLn(e.Message);            { "12x" is an invalid integer }
  end;
end.
```

**Exceptions.** `Exception` holds a `Message` and a `HelpContext`
(`Create(msg)`, `CreateHelp(msg, ctx)`, and `CreateFmt(fmt, args)` and
`CreateFmtHelp`, the message made by `Format`), and its `ToString` is
`ClassName: Message`, what an exception nobody catches prints. Free Pascal's classes
are there with their parents: `EExternal`, `EIntError`, `EDivByZero`,
`ERangeError`, `EIntOverflow`, `EMathError`, `EInvalidOp`, `EZeroDivide`,
`EOverflow`, `EUnderflow`, `EInOutError` (with `ErrorCode`), `EHeapMemoryError`,
`EOutOfMemory`, `EInvalidPointer`, `EInvalidCast`, `EVariantError` (with
`CreateCode`), `EAccessViolation`, `EConvertError`, `EFormatError`,
`EAbort`, `EAbstractError`, `EAssertionFailed`, `EOSError` (with
`ErrorCode`), `EArgumentException` and its `EArgumentOutOfRangeException`
and `EArgumentNilException`, `ENotImplemented`, `ENotSupportedException`,
`EFileNotFoundException`, `EDirectoryNotFoundException`, `EListError`,
`EOperationCancelled` and the rest of `sysutilh.inc`. `ExceptObject` and
`ExceptAddr` are the object and the place of the raise an except part
handles, `nil` outside one; `Abort` raises `EAbort`, `OutOfMemoryError`
`EOutOfMemory`.

**System errors.** `TSysError` is an owned value containing a positive
Linux `Code` (zero means success), an `Operation` and a `Path`. Its
`Failed` tests the code, `Message` includes the supplied context, and
`RaiseError` raises `EOSError` with the same numeric `ErrorCode`, or
does nothing for zero. Prefer carrying this explicit value to relying
on a previous operation's implicit state. `SysErrorMessage(code)` gives
deterministic English descriptions of Linux errors, including newer
codes 133 and 134; an unassigned or unknown code includes its number.
The messages do not depend on process-global locale settings.

`GetLastOSError` and `SetLastOSError` are the Pascal compatibility API.
The slot belongs to the pasroutine (G), survives yielding, collection
and migration to another M, and starts at zero in every new or reused G,
including background routines. Changing this error code or `Carry` does
not change whether a routine or its descendants run in the background.
It accepts a nonnegative Int32 code; an invalid assignment raises
`EArgumentOutOfRangeException` and leaves the old value intact.
Raw `Syscall`/`Sys*` calls return negative errno directly and do not
set this compatibility slot. `RaiseLastOSError` raises `EOSError`
using the slot; its explicit-code overload does not change the slot.
Both overloads always raise, even for zero; to conditionally raise,
use `TSysError.RaiseError`.

[`examples/systemerrors.paslang`](../examples/systemerrors.paslang)
demonstrates contextual explicit errors and two independent pasroutine
error slots. `syserrors`, `syserrorstate`, `syserrcatalog` and the
syscall-migration tests check reuse, ownership, all Linux codes and GC
on both targets. `syserrorstate` also checks independence from `Carry`
and background inheritance.

**Files and owned handles.** `THandle` is a descriptor, `-1` on failed
open. `FileOpen(path, fmOpenRead/fmOpenWrite/fmOpenReadWrite)` and
`FileCreate(path[, rights])` open with atomic close-on-exec; rights are
Linux permission bits, subject to the process umask. `FileClose` closes
once, including after EINTR: retrying Linux close can close a descriptor
already reused by another G. No active operation may race closing its
handle. `TryOpenFileAt(base, path, flags, rights, out handle, out error)`
accepts `paslinux` flags and a base descriptor; `CurrentDirectoryHandle`
means the process cwd. An absolute path ignores the base. A base keeps
relative operations stable across chdir, but is not a confinement sandbox.
Paths containing NUL are rejected rather than silently truncated.
Handles must fit a nonnegative Linux signed 32-bit descriptor; only an
explicit directory base may also be `CurrentDirectoryHandle`. Wide
integers return EBADF instead of aliasing another file after truncation,
including for close and zero-byte IO. Open flags must fit a nonnegative
signed 32-bit value; seek origins are Linux 0..4. These validations do not
change the absolute-path rule: an absolute path ignores any base value.

`FileRead(handle, var bytes, count)` and `FileWrite(handle, bytes, count)`
return a transferred count or `-1`. Their `TryFileRead`/`TryFileWrite`
forms also take a buffer offset and return explicit count/error values.
The range is checked without addition overflow; an empty valid range
forms no pointer and does no IO. One call is one transfer: short reads,
short writes and read EOF (zero) are successful. EINTR retries; EAGAIN
parks G with the correct read/write interest. Failed poll registration
returns its error. Unavoidably blocking foreign descriptors, regular
disk IO and metadata use the same central M/P handoff as raw system
calls. There is no SysUtils-specific scheduler.

`TryFileReadAt`/`TryFileWriteAt` additionally take a nonnegative file
offset and do not change the shared position. Distinct positional writes
may share a handle; positional writes on append handles are rejected
because Linux otherwise ignores the supplied offset. Ordinary reads,
writes and `FileSeek(handle, offset, origin)` share the position:
coordinate them explicitly. `FileFlush` and `FileTruncate` operate on the
handle. `TryFileClose` reports close errors explicitly. The compatibility
forms set G-local last error, including zero on success; the `Try` forms
leave it unchanged.

**Aligned and positional IO.** Use `paslinux` for operations on a raw
pointer. `FileReadAt(fd, p, count, offset)` reads at a byte offset without
moving the cursor. It returns the number of bytes read, zero at EOF or
a negative Linux error number. It retries EINTR and reads at most 1 GiB
per call. Advance both pointer and offset by the actual count on a short
read. Negative lengths and offsets or a nil buffer with a nonzero count
give `-22`. Invalid descriptor numbers give `-9`. A zero count needs no
buffer and issues no system call. Keep the descriptor open and give the
reader exclusive use of at least `count` writable bytes. Separate reads
can share an open descriptor and use disjoint destinations. For a checked
slice use `TryFileReadAt` above.

`GetMemAligned(bytes, align[, scan])` allocates on the collected heap.
Both sizes must be positive and the alignment must be a power of two.
Invalid arguments and size overflow return nil. The aligned pointer keeps
the allocation alive. The default `scan = 0` is for data without managed
pointers. A nonzero value enables scanning as with `GetMem(bytes)`.
Use an unscanned buffer for direct IO. A read into storage that may hold
managed pointers can require an intermediate copy for the collector.

Pass `ORdonly or ODirect` to `TryOpenFileAt` or `OsOpen`. These interfaces
translate the flag for the target CPU. The file system determines the
alignment of the buffer, transfer size and offset. A misaligned request
can fail or fall back to buffered IO. Check the file system requirements
before using a value such as 4096. Finish direct IO to private memory
before a fork. `FileAdvise(fd, offset, bytes, advice)` gives Linux an access
hint. Zero bytes means through EOF. Choose `FAdvNormal`, `FAdvRandom`,
`FAdvSequential`, `FAdvWillNeed`, `FAdvDontNeed` or `FAdvNoReuse`.
It returns zero or a negative error number.

**Mapped buffers.** `MemMap(bytes[, huge])` returns a private, anonymous,
zero-filled writable mapping or nil. Use `TryMemMap(bytes, p[, huge])` for
a status code. The byte count must be positive. Passing `True` explicitly
requests `MAdvHugePage`. Linux can still choose ordinary pages. On failure
the library releases the mapping. If release itself fails, `TryMemMap`
returns that error and leaves the mapping in `p` for the caller to release.
The default leaves the kernel page policy alone.

`MemAdvise(p, bytes, advice)` takes a page-aligned address in a live
mapping and a positive length. Linux rounds the end up to a page. Stay
within the mapping and coordinate access to every affected page. Choices
include `MAdvNormal`, `MAdvRandom`, `MAdvSequential`, `MAdvWillNeed`,
`MAdvHugePage`, `MAdvNoHugePage` and `MAdvPopulateWrite`. `MAdvDontNeed`
discards data in a private anonymous range. Never apply these operations
to collected storage.

`MemPrefault(p, bytes)` asks Linux to populate the range for writing
with `MADV_POPULATE_WRITE`. It preserves existing data and makes no
huge-page request. Requests are at most 16 MiB each so that a large
population lets other threads map memory between calls. The first
error stops the sequence. Call directly for eager preparation or start a future
to overlap it with unrelated work. For a live mapping and a variable
`ready: future of Integer`, the owner can write

```pascal
ready := pas MemPrefault(p, bytes);
try
  PrepareIndex;
finally
  status := Await(ready);
end;
```

Zero means every page has been writable at least once. Pages remain
evictable. A negative result can leave some pages populated. Linux or
an emulator without the operation can return `-22` or `-38`. The library
returns the error without a fallback. The owner can still use the
mapping with ordinary demand paging. The same scheduler handoff as for
disk reads lets other routines run when population blocks.

Join every user, including background preparation, before releasing a
mapping with `MemUnmap(p, bytes)`. Supply the original address and exact
length once. The collector neither scans nor releases this memory. Drop
all aliases after release, since Linux can reuse the address. Use
`ShmClose` for a shared view. Mapping, advice and release status codes
are zero on success or a negative Linux error number.

**Whole contents with a budget.** `TryReadFileAt(base, path, maxBytes,
out bytes, out error)` owns/closes its opened handle.
`TryReadFileContents(handle, maxBytes, ...)` borrows the handle and
advances its position without closing it. Both read into the result
itself as Go's `os.ReadFile` does: room for the size the system gives
(less the handle's place) and one byte more, so a regular file is one
read and a second that finds the end; at least 512 bytes, doubling,
since a file of `/proc` says it is 0 bytes long and has data. The size
is only room: the read goes on to the end whatever it said. EOF at the
exact budget is accepted; the room is at most one byte past the budget,
and that byte detects excess and returns EFBIG with an empty result,
not silently truncated data. A negative budget is
invalid. `GetFileContents(path/handle, maxBytes)` and
`GetFileAsString(path, maxBytes)` raise contextual `EOSError` on failure;
the string form preserves the bytes and reads them into the string
where they stay. `TryWriteFileAt(base, path, bytes,
rights, out error)` writes all bytes and closes, also for an empty file.
It is not an atomic transaction: a write failure may leave a partial
file. Every mutable buffer has one owner during an operation.

**Metadata and exact timestamps.** `TryFileInfoAt(base, path, followLink,
out info, out error)` and `TryHandleInfo(handle, ...)` return `TFileInfo`.
`Has(fiType or fiSize ...)` checks `ValidFields`: do not invent missing
creation times. `IsDirectory`, `IsRegular` and `IsSymbolicLink` describe
the queried object, not an implicitly substituted target. Mode, owner,
group, links, size, inode, device and mount identity are retained.
`Accessed`, `Created`, `Changed` and `Modified` are `TFileTime` values:
signed Unix `Seconds` and `Nanoseconds` in 0..999999999. This preserves
filesystem precision without a floating-point date conversion. The
implementation follows the [Linux statx ABI](https://man7.org/linux/man-pages/man2/statx.2.html),
including the filesystem's returned availability mask.

`FileExists`, `DirectoryExists`, `FileGetAttr`, `FileAge` and
`FileGetDate` provide the familiar Pascal queries. Integer dates are
Unix seconds; `FileAge(..., out dateTime[, followLink])` and `FileAgeUTC`
convert to local/UTC `TDateTime`. `FileSetDate(path/handle, seconds)` and
the path's local `TDateTime`/`FileSetDateUTC` forms return zero or positive
errno. Their compatibility seconds discard subseconds deliberately.
`TrySetFileTimesAt` retains exact times and explicit link-following;
`TrySetFileModeAt` changes actual Linux permission bits, following links,
instead of pretending Windows/DOS attributes are portable permissions.

**Directory operations and searches.** `CreateDir`, `RemoveDir`,
`ForceDirectories`, `DeleteFile` and `RenameFile` have Pascal meanings.
Modern `TryCreateDirectoryAt`, `TryForceDirectoriesAt`,
`TryDeleteFileAt` and `TryRenameFileAt` use owned explicit bases/errors.
The rename takes old/new bases and `replaceExisting`; false uses atomic
no-replace, not a racy existence check. Directory creation walks real
components without lexical cleaning: symlink/`..` has filesystem
meaning. It verifies that an existing component really is a directory
and supports paths longer than one kernel pathname argument.

`RemoveAll(path)` and `TryRemoveAllAt(base, path, out error)` remove a
path and everything under it (1.3.21, P631), as Go's `os.RemoveAll` and
Rust's `remove_dir_all`: a file or a link is unlinked, a directory
emptied and removed, and a path that is not there is success. Trailing
slashes leave the final entry unchanged, so a path ending in a symbolic
link removes the link itself. The tree is walked by descriptors
(`openat` with `O_DIRECTORY` and `O_NOFOLLOW`,
`unlinkat`): a symbolic link is removed and never followed, and a
directory swapped for a link while the walk runs changes nothing outside
the tree: the walk acts through the descriptors of the directories it
came down through. When it releases a descriptor, the walk records
the ancestor's inode and device and checks both on reopening `..`.
A directory is listed once, with files unlinked by the kind its entry
gives, as Rust's walk does. The walk keeps its place in memory and holds
descriptors for up to 64 ancestor levels. If opening a directory reaches
the process descriptor limit, it releases an ancestor and retries, as
long as it has one to release. An entry that cannot be removed gives the first
error with its path, after the rest was tried; `.` is refused, as
`rmdir` refuses it. `testdata/rmall` removes trees with links out, a
read-only directory, a depth of 10,000 and 20,000 entries, races a link
swapped in, and runs eight removals at once.

`TryOpenDirectoryAt` creates an owned `TDirectoryReader`. `Next(out
name, out error)` returns false with code zero at EOF, or a nonzero error
on failure; names are copied out of a bounds-checked 8192-byte buffer.
It never yields `.` or `..`, and reports malformed records explicitly.
Different cursors are independent; calls on the same cursor require
exclusive ownership. EOF closes the descriptor. `CloseDirectory` is
idempotent; `Free` closes early-exit cursors as well. Keep it in `finally`.
`FindFirst(path, attr, out search)`, `FindNext(var search)` and
`FindClose(var search)` supply `TSearchRec` (`Name`, `Size`, `Time`,
`Mode`, `Attr`, `IsDirectory`, `IsCurrentOrParentDir`). Zero is a match;
2 is no match/end, other positive codes are errors. Always call
`FindClose` before reusing a live search; close is idempotent.
Readonly/archive are always allowed, other attributes are selected by
the mask; `faAnyFile` does not include `faSymLink`, which selects lstat.
`MatchesFileName` supports Pascal `*` and `?`; `?` consumes one UTF-8
character (an invalid byte consumes one), while brackets and backslash
are literal. Patterns match a complete basename, not a path.

**Paths and the process cwd.** Only `/` is a separator on Linux;
backslash, spaces and UTF-8 bytes are preserved. `ExtractFileName`,
`ExtractFilePath`, `ExtractFileDir`, `ExtractFileExt`, `ChangeFileExt`,
`ChangeFilePath` and the leading/trailing delimiter helpers are Pascal
spelling operations. A basename's initial dot alone is not an extension.
`ConcatPaths` retains Pascal joining, including its leading empty-base
behaviour. `JoinPaths` skips leading empties, joins once and applies
`CleanPath`, current Go's lexical clean. `CleanPath('')` is `'.'`, while
`JoinPaths([])` is `''`. `IsAbsolutePath` checks a leading slash;
`IsLocalPath` rejects empty, NUL, absolute and escaping cleaned paths.
These checks and cleaning do not resolve symlinks or establish security
boundaries. `IsPathDelimiter` uses the string's 1-based byte index.

`GetCurrentDir`/`TryGetCurrentDir` read the process cwd;
`SetCurrentDir` changes it for all Gs. Prefer explicit bases for parallel
work. `TryGetDirectoryPath(handle, out path, out error)` walks owned
descriptors without chdir, a global cache or a depth cap. It also supplies
the long-path fallback for getcwd, and returns an error for deleted or
unreachable directories. `ExpandFileName(path[, basePath])` performs
lexical absolute expansion. An absolute base avoids process cwd access;
a relative/empty base is resolved against the process cwd. NUL raises
`EArgumentException`. Expansion is not filesystem canonicalization.

`scripts/check_sysutils.py` checks both targets, inline 0/40, one/all
available CPUs and GC stress/off. File tests include 128 positional
writers, blocked/pollable pipes, write pressure, 64 competing no-replace
renames, 16 directory cursors and explicit bases under chdir. The path
tests include 2,017 independently modelled inputs, a 400-deep directory
longer than 4096 bytes, and host stat/lstat comparisons including sparse
files larger than 4 GiB, nanoseconds and links.

Executable examples: [`boundedfiles`](../examples/boundedfiles.paslang)
shows bounded and positional IO plus proc-file contents;
[`filemetadata`](../examples/filemetadata.paslang) distinguishes a
link from its target and checks timestamp availability;
[`directories`](../examples/directories.paslang) shows cursor/search
ownership and EOF; [`paths`](../examples/paths.paslang) compares lexical
cleaning, modern/Pascal joins, expansion and UTF-8 patterns. All have
checked output and run on both targets in `make check`.

**Immutable environments.** `GetEnvironmentVariable`,
`TryGetEnvironmentVariable` (distinguishes missing from an empty value),
`GetEnvironmentVariableCount` and 1-based `GetEnvironmentString` read
the initial Linux exec vector. It is read where Linux put it and shared
read-only by all libraries, and has no `/proc` dependency (1.1.276:
nothing is copied before a program asks, and the map of names is built at
the first lookup, under a `once` the pasroutines that look at the same
time wait on, as Go's `syscall.copyenv` does at the first `Getenv`; a
program that reads no variable does not pay for it when it starts). Lookup is
case-sensitive, rejects empty/`=`/NUL names and selects the first
duplicate. Raw enumeration retains malformed entries; invalid indexes
return `''`. Returned strings are owned COW values.

`TEnvironment.Current` provides a normalized immutable value, made at
its first use as well;
`TEnvironment.Create(entries)` validates `NAME=value` without NUL and
selects the last explicit duplicate value. Its `Count`, 1-based
`Entry`, `Lookup`, `ToArray`, `WithValue` and `WithoutValue` offer
read-only access, an independent array, and new updated values. Copies
can be shared by pasroutines; updates never change another copy or the
process environment. Malformed explicit entries raise
`EArgumentException`. Global environment setters are not offered.

**Processes.** `TryExecuteProcess(path, args, options, out outcome,
out error)` executes an exact path, without implicit shell parsing or
PATH search. Arguments exclude argv[0], which is the supplied path;
spaces, quotes and shell punctuation remain literal bytes. Start from
`TProcessOptions.Defaults`: inherited environment and standard handles,
an owned snapshot of cwd, no execution timeout. `DirectoryHandle` and
`Directory` choose an explicit base/path without changing parent cwd;
`InheritEnvironment=False` uses the immutable `Environment` (including
an explicitly empty one). `StandardHandles[0..2]` select borrowed
descriptors, `-2` inherits the corresponding standard descriptor (even
when closed), and `-1` closes it. Captured descriptors are duplicated
before spawn and stay owned until return. No other descriptor, even a
foreign one lacking CLOEXEC, is inherited across exec.

`TProcessResult` distinguishes `ProcessId`, `Exited`, `ExitCode`,
`Signal` and `TimedOut`; `Succeeded` means a normal zero exit. A
nonzero exit, including 127, or signal termination is a successfully
executed process, not a spawn error. The CLOEXEC status pipe reports
actual spawn errors separately. Waiting on its pidfd parks the G in
the shared poller. Positive `TimeoutMs` starts after successful exec;
zero is unlimited. Expiry returns errno 110, kills the direct child
and reaps it before return. The timeout does not include spawn setup
and is not a process-tree cancellation contract. Completion winning
the final status check succeeds; expiry winning it is a timeout.
Every failure also closes owned descriptors and reaps a created child.
No other code may wait for this call's PID, nor close its borrowed
handles concurrently. `ExecuteProcess(path, args)` uses defaults,
raises `EOSError` on system failure and returns an exit code or
`128 + Signal`. NUL in any path/argument is an explicit error. The
implementation follows the [Linux execve contract](https://man7.org/linux/man-pages/man2/execve.2.html)
and [pidfd lifetime/readiness](https://man7.org/linux/man-pages/man2/pidfd_open.2.html).
The shared runtime blocks signals on the original M before real fork,
restores that M's mask before the parent G can migrate, and keeps the
private child masked throughout raw setup. Immediately before exec it
resets caught handlers, preserves ignored ones and restores the original
mask. Failures in that exec prelude remain explicit spawn errors. This
also applies to low-level fork/exec callers in other units; a fork child
may execute only raw syscalls until exec or exit, never user Pascal,
allocation, stack growth or finalization. The
[Linux signal-mask contract](https://man7.org/linux/man-pages/man2/sigprocmask.2.html)
explains why masking only inside a library would be incorrect.
Executable examples [`environments`](../examples/environments.paslang)
and [`processes`](../examples/processes.paslang) show immutable updates,
owned array copies, explicit child settings and a real exit 127.

**Randomness and temporary resources.** `RandomBytes(count)` returns
owned bytes from Linux's kernel CSPRNG; `TryRandomBytes(buffer, offset,
count, out error)` fills a checked range, retrying short reads and EINTR.
Invalid ranges leave the buffer unchanged; an IO failure erases the
entire valid requested range, never exposing a partial random result.
This is not `pasrand`'s reproducible simulation generator. Waiting for
kernel entropy uses the same central syscall scheduler as every unit.

`TryCreateTempFileAt(base, directory, pattern, out name, out handle,
out error)` exclusively creates an owned read/write, CLOEXEC file with
mode 0600 before umask. `TryCreateTempDirectoryAt` creates a directory
with mode 0700 before umask and returns its owned pathname. The last
`*` in the pattern is replaced by 128 bits of kernel randomness in
32 hexadecimal digits; without `*`, the token is appended. Other `*`
bytes remain literal. Slash/NUL are rejected, and collisions are retried
up to 10,000 times. Creation uses an owned directory snapshot, never
predict-and-check. Empty directory selects `GetTempDir`: initial
`TMPDIR` or `/tmp`, with a trailing slash. On GNU/Linux the `Global`
argument selects the same temporary root. Returned relative paths remain relative to
the supplied base, which is not necessarily cwd. The caller closes
and removes resources; neither files nor directories auto-delete.
`GetTempFileName([directory, prefix])` also actually creates an empty
file, closes its handle and returns its name, not an unused-name guess.

**User/application directories.** The `TryGetUserDirectory`,
`TryGetUserConfigDirectory`, `TryGetUserCacheDirectory`,
`TryGetUserDataDirectory` and `TryGetUserStateDirectory` functions
accept an explicit immutable `TEnvironment` and return a cleaned,
absolute lexical path plus `TSysError`. They perform no filesystem IO
and create no directories. HOME must be absolute and nonempty; missing
HOME is errno 2, relative HOME errno 22. Absolute nonempty XDG roots
take priority; invalid relative roots are ignored, as the
[XDG Base Directory specification](https://specifications.freedesktop.org/basedir-spec/latest/)
requires. Fallbacks are HOME plus `.config`, `.cache`, `.local/share`
and `.local/state`. `GetUserDir` uses the initial environment and adds
a trailing slash, without silently substituting a temporary directory.
`GetApplicationConfigDirectory(environment, appName, Global=False)`
adds one validated application component and a trailing slash; global
configuration uses `/etc`. `ApplicationName` is the executable basename
without its extension. `GetAppConfigDir(Global)` uses that name;
`GetAppConfigFile(Global[, SubDir])` adds `ApplicationName + '.cfg'`.
No mutable vendor hooks, locale-dependent paths or implicit mkdir exist.

**Kernel identity.** Read-only `TOSVersion` class properties `Name`,
`Release`, `Version`, `Machine`, `Major`, `Minor`, `Build` and
`Architecture` are initialized once from bounded Linux `uname` data
before user code. Major/Minor/Build are the first three numeric kernel
release components, not Windows service packs or distribution names.
`Check(major[, minor[, patch]])` compares lexicographically;
`ToString` returns `machine-name release`. `GetCompiledArchitecture`
and `GetCompiledPlatform` describe this binary's target, not its host
under emulation. Immutable values are shared by all pasroutines.
Examples [`temporaryresources`](../examples/temporaryresources.paslang)
and [`systempaths`](../examples/systempaths.paslang) cover owned cleanup,
secure randomness, explicit XDG selection and read-only identity.

**Strings.** `UpperCase`, `LowerCase`, `AnsiUpperCase`, `AnsiLowerCase`;
`CompareStr` (the difference of the first bytes that differ, on the
`CompareByte` kernel), `CompareText` (the same with ASCII letters as
capitals, on its own kernel), `SameStr`, `SameText`, `AnsiCompareStr`,
`AnsiCompareText`, `AnsiSameStr`, `AnsiSameText`, `CompareMem`; `Trim`,
`TrimLeft`, `TrimRight`; `QuotedStr`, `AnsiQuotedStr`, `AnsiDequotedStr`;
`AnsiPos`, `LeftStr`, `RightStr`; `StringReplace` with `rfReplaceAll`
and `rfIgnoreCase`, and with the count of replacements as its last
parameter; `IsDelimiter`, `LastDelimiter`, `AdjustLineBreaks`, `WrapText`
(both forms), `IsValidIdent`, `CharInSet`, `AppendStr`, `BytesOf`,
`StringOf`, `TBytes`, `TSysCharSet`.

**Owned string builders.** `TStringBuilder` is an exclusively owned mutable
object, not a copyable record or an implicitly synchronized shared buffer.
Use `Create(capacity=64)` or `Create(text)`, `EnsureCapacity`, `AddText`,
`AddChar`, `AddRune`, `AddInteger`, `AddReal(value, settings)`, `AddBoolean`,
`AddLine`, and `AddFormat(template, args, settings)`. `InsertText` and
`Remove` use checked zero-based **byte** indexes/counts. `ByteLength` and
`Capacity` are byte counts; `Reset` keeps capacity, not a secure erasure
promise. `ToString` returns an independent snapshot, never a writable view
of the builder. Always `Free` the builder in `finally`; strings already
returned remain valid. A Unicode scalar in `AddRune` must be in 0..$10FFFF,
excluding surrogates; invalid values raise `EEncodingError` without changing
the builder. No implicit U+FFFD replacement. Executable example:
[`textbuilding`](../examples/textbuilding.paslang).

**Strict explicit encodings.** `TEncoding` is an immutable record, safe to
copy/share between pasroutines. Its zero value and `UTF8` represent UTF-8;
`ANSI` is an explicit alias for UTF-8, not the machine locale. `Unicode`
is UTF-16LE, `BigEndianUnicode` UTF-16BE, and `ASCII` US-ASCII.
`EncodingName` and `CodePage` identify them. `GetBytes(text)` and
`GetString(bytes)` validate strictly; the decoding overload accepts a
checked offset/count. `Convert(source, destination, bytes)` decodes then
encodes under those same contracts. `GetPreamble` returns an owned BOM
sequence; conversion never automatically adds or consumes it. A BOM in
input is ordinary U+FEFF text.

`TryGetBytes` and `TryGetString` return an empty output on failure and an
explicit `TEncodingError` (`Kind`, absolute zero-based input `ByteIndex`,
`Message`, `RaiseError`); success has `teNone` and index -1. Range errors
raise `EArgumentOutOfRangeException`; malformed UTF-8/UTF-16 or non-ASCII
values raise `EEncodingError`, whose `ByteIndex` identifies the input.
Invalid UTF-8, overlong sequences, surrogates and scalars above $10FFFF
are errors, not silently repaired text. Executable example:
[`textencoding`](../examples/textencoding.paslang).

**Bounded C-string buffers.** `CStringOf(text)` produces owned `TBytes`
with an additional NUL. `StrLen` and `StrPas` accept a whole byte slice or
an explicit offset/capacity; they require a NUL **within** that extent.
`StrPCopy`, `StrCopy`, `StrCat`, `StrMove`, `StrUpper` and `StrLower`
validate source/destination ranges and whole writes before mutation.
Capacity includes the NUL, except `StrMove`'s raw byte count and
`FormatBuf`'s raw formatted output. `StrCopy`, `StrMove` and `StrCat` work
with overlapping sources/destinations. `StrComp`/`StrIComp` use the byte
comparison kernels; the latter and the case conversions are ASCII-only.
`StrPos`, `StrScan`, `StrRScan` return zero-based positions, or -1; an
empty needle is at zero, and scanning for NUL returns the terminator.
`FormatBuf(buffer, offset, capacity, template, args, settings)` writes
complete bytes without adding NUL; `StrFmt` includes the terminator.
Insufficient space is an exception, never implicit truncation.
`PChar(text)` separately owns a writable NUL-terminated snapshot, including
literals/empty strings; it does not alias or extend the source string.
A raw pointer alone still proves no readable extent. Executable example:
[`textbuffers`](../examples/textbuffers.paslang).

**Checked helpers.** `TStringHelper` provides `IsEmpty`, `ByteLength`,
checked read-only zero-based `Chars`, `HasText`, `StartsWith`, `EndsWith`,
`IndexOf` (-1 absent; empty needle at the supplied start), `Substring`,
`InsertText`, `Remove`, `Replace`, `ToLower`, `ToUpper`, `Trim`, and numeric
conversions. `SplitText(separator, maxParts=-1)` retains empty fields,
requires a nonempty literal separator, and accepts zero (no fields), a
positive part limit or -1 (unlimited). `string.JoinText` is the checked
inverse. These are byte operations, not Unicode grapheme editing.
`TIntegerHelper`, `TDoubleHelper` and `TBooleanHelper` reuse `Parse`,
`TryParse` and the existing text conversions; double parsing/printing
requires explicit settings. Integers also offer `ToHexString`, `ToDouble`
and `ToBoolean`; doubles `IsNotANumber`, `IsInfinity`, `IsFinite`;
booleans `ToInteger`. `TCharHelper` classifies **bytes** with
`IsAsciiDigit`, `IsAsciiLetter`, `IsAsciiWhiteSpace`, and provides ASCII
`ToLower`/`ToUpper` and owned `ToString`. Language words (`Contains`,
`Split`, `Join`, `IsNan`, `Insert`, `Length`, `Clear`) are not redeclared
as library members. Executable example:
[`valuehelpers`](../examples/valuehelpers.paslang).

**GUID / UUID.** `TGUID` has Pascal's 16-byte `D1: UInt32`, `D2,D3: Word`
and `D4: array[0..7] of Byte`. `GuidToBytes`/`GuidFromBytes` and the helper's
`ToByteArray`/`Create(bytes)` use exactly sixteen bytes in **network order**,
not a native-memory dump. `StringToGUID`, `TryStringToGUID` and
`TGUID.Create(text)` accept canonical hex-and-dash text, optionally enclosed
in braces. They reject whitespace, truncated fields and alternate compact
forms; a failed Try clears the result. `GUIDToString` and `ToString`
write uppercase with braces; `ToString(True)` omits braces.
`IsEqualGUID`, `IsEmpty` and `Version` inspect values without global state.

`TryCreateGUID`, `CreateGUID` (zero success, positive errno), `NewGUID` and
`TGUID.NewGuid` generate UUIDv4 with kernel randomness. `NewTimeGUID` and
`TGUID.NewTimeGuid` generate RFC UUIDv7: a 48-bit Unix wall-clock millisecond
prefix and 74 fresh random bits. `UnixMilliseconds` requires an RFC UUIDv7.
UUIDv7 supports timestamp grouping but does **not** promise monotonic
order within a millisecond or across a backwards clock adjustment. There
is no shared counter, deterministic random seed or exposed MAC address.
Neither identifier is an authorization token. The bit layout and text
follow [RFC 9562](https://www.rfc-editor.org/rfc/rfc9562.html); executable
example: [`identifiers`](../examples/identifiers.paslang).

**Integers and Booleans.** `IntToStr`, `UIntToStr`, `IntToHex` (and its
one-argument form, sixteen digits); `StrToInt`, `StrToInt64`,
`StrToQWord`, `StrToUInt64`, `StrToDWord`, `StrToUInt`, each with its
`Def` and `Try` forms, reading what `Val` reads (decimal, `$`, `0x`, `%`,
`&`) into its type's range: a `DWord` past 2^32 - 1 is an error, where
its low 32 bits were kept (P149); `BoolToStr` (`-1` and `0`, or `TrueBoolStrs` and `FalseBoolStrs`,
or two strings given), `StrToBool`, `StrToBoolDef`, `TryStrToBool`.
Empty Boolean text tables use immutable `True`/`False` fallbacks; readers
never lazily populate global arrays. Custom compatibility tables must be
frozen before concurrent readers start or synchronized by their owner.

**Reals and the settings.** `StrToFloat`, `StrToFloatDef` and
`TryStrToFloat` (into a `Double` or a `Single`, rounded once), each with a
`TFormatSettings` too: no thousands separator, and the settings'
decimal separator. `DefaultFormatSettings` holds Free Pascal's values
(`.`, `,`, `$`, the month and day names), and `FormatSettings` is the same
record under the other name (`absolute`, §3), so a program that sets
`FormatSettings.DecimalSeparator := ','` changes what every routine
reads.

**Reals as text.** `FloatToStr` writes the fewest digits that read back
as the value, as Go's `strconv` does: `0.1 + 0.2` is `0.30000000000000004`,
`1/3` is `0.3333333333333333`, in the decimal form while the exponent is
above -6 and below 15 and as `1.5E20` beyond. `FloatToStrF(x, format,
precision, digits)` takes Free Pascal's five formats: `ffGeneral`
(`precision` significant digits, the decimal form while the exponent is
below it), `ffExponent` (`d.dddE+ddd`, the exponent with at least
`digits` digits and at most 4), `ffFixed` (`digits` places), `ffNumber`
(with the thousands separator) and `ffCurrency` (the settings'
`CurrencyString`, `CurrencyFormat`, `NegCurrFormat` and
`CurrencyDecimals`). `FormatFloat(pattern, x)` reads Free Pascal's
patterns: up to three sections, for a positive value, a negative one and
zero; `0` a digit always written, `#` one written when there is one, `.`
the point, `,` the thousands, `E+` and `E-` an exponent, text in quotes
as it is. `FloatToDecimal` gives the digits and the place of the point
in a `TFloatRec`, a compatibility record holding at most 18 significant
digits plus its NUL terminator; precision above 18 is capped for this
record only. String-returning formatters have no such cap. Each takes a
`Double`, a `Single`, an `Int64`, a `Currency` or a
`Quad` as its own value (a `Single`'s fewest digits are its own, `0.1`;
an `Int64`'s are exact; a `Quad`'s are worked out exactly, all 113 bits,
by `pasfmt`'s `PasQuadDigits`), and each has a form with a
`TFormatSettings` for the string-returning forms; `FloatToDecimal` returns
separator-independent digits. The digits are rounded once from the exact value, a
tie to even: `2.5` with no decimals is `2`, and `1.005` with two is
`1.00`, since the `Double` is 1.00499999999999989...

**Format.** `Format(fmt, [args])` reads Free Pascal's directives,
`%[index:][-][width][.precision]type`: `d`, `u` and `x` an integer (64
bits), `e`, `f`, `g`, `n` and `m` a real in the formats above (`%e` and
`%g` with no precision the fewest digits), `s` an owned string or a `Char`,
`p` a pointer, `b` a `Boolean`, `o` an object's `ToString` or a
class's name, `%%` a `%`, and `*` for a width or a precision taken from
the list. A missing argument, one of another kind or a letter that is no
directive raises `EConvertError` with Free Pascal's message (`Invalid
argument index in format "%d %d"`). `FmtStr(res, fmt, args)` is the
procedure form.
Raw `PChar` arguments to `%s` raise `EConvertError`, even with precision
zero: precision limits output, not the readable extent of an address.
Use a string, or `StrPas` on a bounded byte buffer, before formatting.

```pascal
{ SysUtils: a small report with Format, FormatFloat, FloatToStr and
  settings of another country. }
program report;

uses sysutils;

var
  names: array[0..2] of string = ('tea', 'lamp', 'sum');
  prices: array[0..2] of Double = (3.5, 1234.5, 1238);
  i: Integer;
  fs: TFormatSettings;
begin
  for i := 0 to 2 do
    WriteLn(Format('%-5s|%9.2f|%10s|', [names[i], prices[i], FormatFloat('#,##0.00', prices[i])]));
  WriteLn(FloatToStr(0.1 + 0.2), ' ', FloatToStr(1 / 3));     { the fewest digits that read back }
  WriteLn(FloatToStrF(2.5, ffFixed, 0, 0), ' ', Format('%.3e', [6.02214076e23]));
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := ',';
  fs.ThousandSeparator := '.';
  WriteLn(FormatFloat('#,##0.00', 1234567.891, fs), ' ', FloatToStrF(-42.5, ffCurrency, 0, 2));
end.
```

prints

```
tea  |     3.50|      3.50|
lamp |  1234.50|  1,234.50|
sum  |  1238.00|  1,238.00|
0.30000000000000004 0.3333333333333333
2 6.02E+023
1.234.567,89 -42.50$
```

### Exact decimal Currency

`Currency` is a distinct language type, not a `Double` alias: an eight-byte
signed count of ten-thousandths on both machines. Its range is
−922337203685477.5808..922337203685477.5807, including both endpoints.
`Default(Currency)` is zero; `Low` and `High` return those typed endpoints.
SysUtils also names them `MinCurrency` and `MaxCurrency`.
Untyped decimal literals are read directly from their digits, rounded once
to four places, nearest with ties to even. Typed constants and default
parameters retain that decimal value through separately compiled units.

`+`, `-`, `*`, `/`, unary minus, `Abs`, `Sqr`, comparisons, `Min`/`Max`,
`Inc`/`Dec` and compound assignment take Currency. Integer operands become
whole decimal values with range checking; an untyped decimal literal takes
the decimal type of its other operand. Every multiply/divide uses its exact
wide intermediate and rounds once. Overflow and division by zero raise the
core `ECurrencyError`, with `Kind` `cfOverflow`, `cfDivideByZero` or
`cfInvalidValue`. It is an `Exception` (1.3.7, P660), so `on E: Exception`
takes it with its `Message`. Constant failures are compile
errors. A failed arithmetic assignment leaves its destination unchanged.

`Currency(d)` converts the actual binary `Single`/`Double`/`Quad` value,
checked and once-rounded. `Double(c)`, `Single(c)` and `Quad(c)` are explicit
numeric conversions; a binary float and Currency never mix implicitly,
including `Min`/`Max`. `Trunc`, `Round`, `Floor` and `Ceil` return integers;
`Int` and `Frac` return Currency. It is not an ordinal, array index or
Boolean condition: there is no implicit scaled-integer cast. Raw storage
is explicit via `CurrencyToScaled`/`CurrencyFromScaled` or an unsafe byte
view, `c as Int64`. Ordinary binary-float expressions remain binary-float
expressions; introducing a Currency operand establishes decimal arithmetic.

| API | Contract |
|---|---|
| `StrToCurr`, `TryStrToCurr`, `StrToCurrDef` | Decimal input with optional exponent and surrounding blanks; explicit settings select the decimal separator. No thousands separators, NaN, infinity or embedded NUL. `Try` returns false and zero; raising forms use `EConvertError`. |
| `FloatToCurr`, `TryFloatToCurr` | Checked conversion of a Double's actual binary value. `Try` returns false and zero for nonfinite/out-of-range values; the raising form uses `EConvertError`. |
| `CurrToStr` | Minimal fixed decimal text, preserving the complete value and both endpoints; no intermediate Double and no unwanted exponent. |
| `CurrToStrF(c, format, digits)` | The same exact format engine and explicit settings as `FloatToStrF`; `digits` selects fractional places or exponent width, depending on the format. |
| `FloatToStr`, `FloatToStrF`, `FloatToDecimal`, `FormatFloat`, `FormatCurr` | Type-preserving Currency overloads; pattern and significant/fractional formatting round the exact decimal value once. |
| `Write`, `WriteLn`, `Str`, `Val`, `Format`/`FmtStr`, bounded formatting and builders | Currency is supported throughout; `array of const` uses `vtCurrency` and an inline `VCurrency` field. |
| `Currency.Parse`, `TryParse`, `FromScaled`; `c.ToString`, `ToScaled`, `ScaledValue` | Checked helper forms, including explicit format settings and an unambiguous scaled-integer interchange. |

The routines work from every pasroutine. Numeric scratch data, exceptions
and explicit settings are independent; mutable process-wide default settings
still require the caller's synchronization, as for all other formatters.
Calling destinations and mutable indexes are bound before a compound RHS:
`prices[Next] += ComputePrice` evaluates `Next` once and retains that same
destination if `ComputePrice` changes the index, grows a map or triggers GC.

The built-in debugger prints exact decimal values, including both endpoints.
DWARF describes an eight-byte signed fixed-point integer, decimal scale −4,
19 digits. External debugger display precision is that debugger's choice;
GDB's default decimal display shortens very large values, while the stored
scaled integer and DWARF scale remain exact.

[`money`](../examples/money.paslang) demonstrates invoices, nearest-even
rounding, scaled interchange, concurrent quotes and checked overflow.
`make check` compares both the kernels and the public language/SysUtils
paths with 11,005 independent rational/decimal/IEEE cases, with base and
selected CPU builds on amd64 and arm64. Interfaces, defaults, helpers,
negative compilation, debug values, side effects and concurrent GC stress
have separate regression gates.

### Dates and times

A `TDateTime` is a `Double`, the days since
1899-12-30 and the time the fraction of a day (`TDate` and `TTime` are
the same type), as in Free Pascal: `EncodeDate`, `EncodeTime` and their
`Try` forms, `DecodeDate`, `DecodeDateFully`, `DecodeTime`,
`ComposeDateTime`, `DayOfWeek` (1 for Sunday), `IsLeapYear`,
`IncMonth` and `IncAMonth` (the last day of a shorter month), `ReplaceDate`
and `ReplaceTime`, `TTimeStamp` with `DateTimeToTimeStamp`,
`TimeStampToDateTime`, `MSecsToTimeStamp` and `TimeStampToMSecs`,
`TSystemTime` with `DateTimeToSystemTime` and `SystemTimeToDateTime`,
`FloatToDateTime`, and `HoursPerDay`, `MSecsPerDay`, `DateDelta`,
`UnixDateDelta`, `MonthDays`, `MinDateTime` and `MaxDateTime`.
`Now`, `Date`, `Time`, `NowUTC`, `GetLocalTime`, `GetUniversalTime` and
`CurrentYear` read the wall clock in the local zone `pastime` gives (Go's
`time.Local`: `TZ`, `/etc/localtime`, the TZif files), and so do
`GetLocalTimeOffset` (the minutes to add to the local time to have UTC,
now or at a date given as UTC or as local time), `UniversalTimeToLocal`,
`LocalTimeToUniversal`, `DateTimeToFileDate`, `UniversalToFileDate`,
`FileDateToDateTime` and `FileDateToUniversal` (a file's date is its
Unix second). `FormatDateTime` and `DateTimeToString` write Free
Pascal's patterns: `d` to `dddddd`, `m` to `mmmm` (minutes after an
hour), `yy` and `yyyy`, `h`, `n`, `s`, `z` and `zzz`, `t` and `tt`, `c`
and `f`, `am/pm`, `a/p` and `ampm` for a 12-hour clock, `/` and `:` the
settings' separators, text in quotes, and with `[fdoInterval]` the hours,
minutes or seconds of a whole interval in brackets, `[h]:nn`.
`DateToStr`, `TimeToStr` and `DateTimeToStr` write the settings' short
date and long time. `StrToDate` reads a day, a month and a year in the
order of the short date format (or one given, with its separator), a
year of two digits placed by `TwoDigitYearCenturyWindow`, a day and a
month alone of this year; `StrToTime` an hour and optional minutes,
seconds and milliseconds with an AM or a PM; `StrToDateTime` both; each
with its `Try` and `Def` forms and a `TFormatSettings`, and a bad one
raises `EConvertError` with Free Pascal's message. Each setting is also
a variable of its own name, `ShortDateFormat`, `DateSeparator`,
`DecimalSeparator` and the rest, another name for the field of
`DefaultFormatSettings` (`absolute`, P162), as in Free Pascal.

`examples/dates.paslang`:

```pascal
{ SysUtils: a date and a time as a TDateTime, written and read back,
  a month later, taken apart, and the hours of an interval. }
program dates;

uses sysutils;

var
  start, due, back: TDateTime;
  y, m, d: Word;
begin
  start := EncodeDate(2026, 1, 31) + EncodeTime(9, 30, 0, 0);
  WriteLn(FormatDateTime('dddd d mmmm yyyy, hh:nn', start));    { Saturday 31 January 2026, 09:30 }
  due := IncMonth(start, 1);                        { February has no 31st: its last day }
  DecodeDate(due, y, m, d);
  WriteLn(y, '-', m, '-', d, ' ', FormatSettings.ShortDayNames[DayOfWeek(due)]);   { 2026-2-28 Sat }
  back := StrToDateTime('28-2-2026 17:45');         { d/m/y, the default settings }
  WriteLn(FormatDateTime('[h]:nn', back - start, [fdoInterval]));  { 680:15 }
  WriteLn(DateToStr(back), ' ', TimeToStr(back));   { 28-2-26 17:45:00 }
  try
    back := EncodeDate(2026, 2, 29);
  except
    on e: EConvertError do
      WriteLn(e.Message);            { 2026-2-29 is not a valid date specification }
  end;
end.
```

What differs from Free Pascal's, as paslang differs (§20): `Integer` is
64 bits, so `StrToInt` takes what `StrToInt64` takes; the `Ansi` words
change the ASCII letters of UTF-8 text and leave the other bytes;
`GetBaseException` is the object it is called on, since paslang keeps no
list of the exceptions being handled; `StringReplace` with a count,
`EInOutArgumentException`, `GetBaseException` and Format's `%b` and `%o`
come from Free Pascal's sources after 3.2.2; an exception nobody catches
prints `paslang: uncaught raise in the main routine: EConvertError: ...`,
then where it was raised (§9), and the program stops with status 1. A real is written with its own
digits rounded once, every digit asked for, a precision of 1 as one
digit, NaN as `NaN`; FormatFloat's empty section and a value that rounds
to 0, and Format's letters it does not know, as §20 says. The local
clock is Go's, a date's own offset and daylight saving time at any date,
and a year Free Pascal takes as a `Word` is an `Integer`, as §20 says of
the dates too.

## 19. The runtime model

The `RegExpr` unit (§14) uses the Free Pascal unit name. Its compiled
object has no mutable last-match state. This lets several pasroutines
share one expression without locking. Captures belong to the caller
and the ordered automaton bounds work on untrusted input.

When standard error matches the journal socket in `JOURNAL_STREAM`,
fatal runtime diagnostics start with `<2>`. Uncaught exceptions and
the default HTTP handler error log use `<3>`. The runtime checks the
live descriptor so stderr redirected to a pipe, file or terminal
keeps ordinary diagnostic text (§16).

A running program is a set of routines, Gs, on OS threads, Ms. A P is
the right to execute Pascal code, its run queue and allocation cache.
At startup, a positive decimal `PASLANG_MAXPROCS` overrides the
number of Ps. It accepts the supported range from 1 to 10,000, the
capacity of the scheduler's M table. With the variable unset or
invalid, the runtime starts with the number of CPUs in the kernel's
affinity mask, capped by the CPU quota from the process's cgroup and its
visible ancestors. Fractional CPU quotas round up. A failed or empty
affinity query falls back to one P. A service allowed five logical CPUs
with systemd `CPUQuota=125%` starts with two Ps by default.
`PASLANG_MAXPROCS=4` in that service selects four Ps while Linux still
enforces the quota and affinity.

If the startup affinity mask allows one CPU, an idle thread makes one
pass over the queues while counted as searching. It then drops that
count and checks again before sleeping. It can take the next routine
from another queue without waiting for its owner to run in parallel.
An explicit limit of four still gives the program four Ps. When checking
other Ps for work, the scheduler reads the clock only if it finds timers
and reuses the timestamp for that pass.

Each P belongs to at most one M. Only the first M starts with the
program; others start as work requires them. The current
G is in a register (`r14` on amd64, `x28` on arm64) and every routine
has its own stack that grows on demand: each routine entry checks the
stack and calls the runtime when it needs more. A system monitor thread
sleeps while all workers are idle. When only one worker has started,
the monitor also sleeps while its sole routine is blocked in a
system call. A worker that resumes wakes the monitor. While there
is work, the monitor
marks a long-running routine every 10 ms, and the scheduler takes it
off its M at its next routine entry; one still marked 10 ms later, a
loop that calls nothing, gets the signal `SIGURG` on its thread, which
stops it at the instruction it is at, keeps every register, the flags
and the vector registers on its stack, and parks it (1.1.147, as Go's
asynchronous preemption does), and a cycle of the collector stops its
routines the same way. The signal stops nothing inside the runtime, where
a loop of short runtime calls, such as concatenations or channel
operations that do not wait, spends most of its time. So while another
routine waits for that P, the first signal comes after 50 µs and the
monitor repeats it every 50 µs, up to 64 times each 10 ms (P924). Loops in
routines eligible for signal preemption
need no scheduler check on each iteration. A routine can be interrupted
this way only in code paslangc compiled with no `asm` in
it, outside the runtime's own units (`pasheap`, `pasroutines`,
`pasdebug`), past the test of the stack at a routine's entry, while it
runs and holds no runtime lock (`PASLANG_ASYNCPREEMPTOFF=1`, below,
turns it off): a program that
installs its own `SIGURG` handler takes this away, and on arm64 `x18`
is the runtime's as the routine comes back, so inline assembly must not
keep a value there. An
`asm` block is never stopped and runs to its end, so every word of the core
units gives its kernel at most 64 KiB a call, and a routine working on
a large value is taken off between two: the scans of JSON and UTF-8
(`PasJsonIndex`, `PasUtf8Valid`, `PasUtf8Feed`; 1.1.119, P269), the
searches, comparisons and case maps of strings, the hashes and CRCs,
JSON's escape finder and the rotation of a whole value (1.1.120, P270).
The runtime's own long work goes 256 KiB a piece too: copies (`Move`, `MoveNT`,
the growth of a string or an array, `Copy`, concatenation), clears
(`FillChar`, a zero value or a frame of more than 256 KiB, a large block
whose pages held something before), the comparisons of strings (`=`,
`<` and the others) and the hashes `XxHash3`, `XxHash64` and `XxHash32`.
Between two pieces the routine stops when it has been asked to, keeping
every register on its stack as Go's asynchronous preemption does; a
large block is invisible to the collector until it is clear (1.1.121,
P271).

Every compiled call has a stack-map descriptor for its return address:
the pointer words, pushed values and temporary storage the collector must
read or adjust if the stack moves. A cooperative loop check whose slow
path is placed outside the loop keeps its complete descriptor with that
code, including inside an inlined island or a nested promoted region.
The linked map table is in code-address order; the runtime retains its
defensive startup sorting for compatible objects that need it.

The main routine starts with a 64 KiB moving stack on both targets.
Other routines start in the same allocation as their routine record.
Once a stack reaches 32 KiB and through 4 MiB, growth quadruples its
capacity to avoid an intermediate copy and frame walk. Smaller stacks
grow to at least 8 KiB and otherwise double. Stacks over 4 MiB double
up to the 1 GiB limit. A forced move for collector verification keeps
the current capacity subject to the 8 KiB minimum.

Each grown stack keeps its own guard page. The runtime can split a
fresh 2 MiB mapping among several stacks. It touches a usable word
before installing guards so that Linux can supply a transparent huge
page when available. The program also works with ordinary pages.

The heap starts with base pages. The allocator normally asks Linux to
use transparent huge pages once it has assigned a whole chunk to spans.
For chunks up to 2 MiB, the allocator can align a fresh span that
occupies a whole number of chunks. For spans of at least 8 MiB it also
aligns a request with a partial last chunk if this lets one more full
chunk fit. The unused prefix stays on base pages and is available to
smaller requests. If alignment would exceed the mapping limit, the
allocator retries without it.

If Linux already enables transparent huge pages by default, a new
mapping with at least 8 MiB of fully assigned chunks can keep that
policy. This avoids requesting synchronous compaction on systems
configured to compact only on explicit advice. The unused tail
retains base pages.

For dense string copies it can ask earlier. When packed spans from one
processor's cache cover at least half the preceding chunk, the allocator
makes the next chunk eligible as soon as a packed span enters it, before
the first write. A switch between caches resets the count. The kernel
can still use base pages. If the copies stop early, at most one partially
assigned chunk can have extra resident pages.

When the collector returns a free run to Linux, it requests base pages
for the affected chunks. A later sparse allocation can reuse the hole
without bringing the entire chunk back into memory. Release statistics
count the free bytes successfully discarded, excluding unused space
past the allocation cursor.

At process entry, the runtime asks Linux to use base pages for its
sparse collector and scheduler tables. A small program can touch a few
words in several tables without allocating a huge page for each one.
Ordinary program globals retain the system's page policy.

A routine that waits, on a channel, a mutex, a condition, `Sleep`, a
socket or standard input, parks: its registers and stack pointer are
saved in the G and the thread picks the next runnable routine. A
routine that another one readies goes first in line on the thread that
readied it, so a send and the receive it wakes cost no thread switch.
When nothing is runnable, a thread looks for work briefly and then sleeps
on a futex. The first timer or wait for descriptor readiness creates the
two epoll sets and their wake eventfd. Concurrent first waits share one
initialization. From then on one idle thread can wait in `epoll_wait` for
events and timers while the others sleep on their futexes. The background
collector opens its own eventfd when it needs a worker.

When a look at the poller readies a routine, the runtime also wakes
another thread, which can poll or run something else meanwhile. A short
routine ends before that thread is of any use. So a thread whose queue is
empty keeps the routine of a lone event without waking anyone once the
last eight of them ended within 20 µs each and came at most 100 µs apart
(P917). A longer one or a pause brings the wakes back. While threads
work like this the monitor looks at least every 0.64 ms, and it wakes a
thread to poll if none has done so for 100 µs. If one of these routines
turns out to be long, the other events and the timers can wait a
millisecond or two for that.

The poller adds a new descriptor on its first wait and rearms
a known entry for another wait. The timers are heaps of routines by
wake time, one in each P under that P's own lock. These heaps use base
pages so a single timer uses one page of the reserved space.
`Sleep` and a wait with a deadline (`WaitMs`, `TcpReadDeadline`,
`UdpRecvFromMs`) go into the heap of the P they run on and out of it in
O(log n) and cost no system call, whichever of the descriptor and the
deadline comes first; ten thousand routines asleep at once are ten
thousand entries and nothing else (1.1.1). A thread runs its own P's due
timers whenever it looks for work and another P's before it takes work
from it, and the thread in `epoll_wait` sleeps to the earliest timer of
all, woken only by a new one earlier than that (1.1.197). The last thread to go to sleep checks whether anything can still
happen. A timer, a descriptor wait, a pending poller wake, a thread
in a system call or a thread looking for work can still make progress.
When none remains and a routine is alive, the runtime stops with
`paslang: all routines are asleep: deadlock` (§10, P687).

When every P has a CPU in the affinity mask and no worker is idle, the
monitor also compares the CPU time of the process with the time that
passed. If at least half a CPU is missing, it reads the processor of
each running worker from `/proc`. When two of them share one, it moves
one to a free CPU of that thread's own mask and gives the mask back.
Linux can otherwise leave both there for a whole run if the mask takes
a few CPUs of each cache, as a container's can. A look that changes
nothing doubles the wait for the next, up to 0.64 s (P910).

A stop of the collector moves threads in the same way when the one it
needs is waiting for a CPU, and gives the mask back (P893,
[GC.md](GC.md#pause-accounting-and-bounded-work-at-a-stop)). The change
lasts some microseconds. The program's own `sched_setaffinity` and
`sched_getaffinity` wait for it. A thread made at that moment takes the
mask of its maker again before it runs a routine. Another process that
sets the mask at that moment, as `taskset -p` does, can see it put back
and has to set it again. With more than one CPU the runtime keeps one
POSIX timer, which wakes the monitor in a stop that nobody else watches
(P918). With `PASLANG_ASYNCPREEMPTOFF=1` it makes none, and the monitor
looks at its own pace.

This model applies to every unit, including user-written units. A
pollable wait parks its G. An unavoidable blocking system call keeps
its P on the short-call path; sysmon retakes that P if the call is still
blocked and hands it to another M. After startup or a handoff the monitor
requests a 20 µs sleep before its first probe. It allows up to 49 more
such sleeps or 980 µs on the monotonic clock after that probe, whichever
comes first. Linux can resume the monitor later than requested. With
one P and one live foreground routine, the monitor can request the
remaining intervals in a single sleep. A competitor can appear during
that sleep. The monitor then doubles the interval up to 10 ms.
An earlier preemption deadline shortens any sleep,
and the standby network poll keeps its 10 ms cadence. The sleeps are of
0.64 ms at most while threads keep the routines of lone events to
themselves (above) and for some 10 ms after that, and of 50 µs at most
while a marked routine has not stopped and another waits for its P. When
all workers are
idle, the monitor sleeps until the scheduler wakes it. A returned G
whose P was retaken rejoins the
same scheduler and may resume on a different M. Its stack,
GC roots, exception and per-G state move with it. Returned no-P Ms are
reused, so the thread count follows simultaneous blocking demand, not
the number of completed calls. The runtime limits allocated Ms to
10,000 and stops with `paslang: thread limit exceeded (10000 Ms)` if
that limit is reached; it does not create them in advance. The P budget
does not increase when more Ms are needed. These transitions work with
the collector disabled too. A mutable object still needs its documented
ownership or synchronization; scheduling compatibility is not permission
for concurrent unsynchronized writes.

[`examples/blockedio.paslang`](../examples/blockedio.paslang) uses
deliberately blocking pipe reads. Even with one-CPU affinity (one P),
main must run to release four readers; the output is `completed 4`.
Higher-level units use the same runtime, not a private pool.

The runtime and Pascal units can make system calls directly, including
in a program linked to libc. `Syscall(nr, a, b, ...)` takes 1 to 7
arguments and gives the kernel's answer, a negative error number when
the call failed: `n := Syscall(...)`. As a statement it makes the call
and drops the answer (1.0.136; the statement put the number in the
wrong register and ran whatever call that register held).
The constant `Amd64` is 1 on an amd64 compile and 0 on arm64, the way to
pick a system call number. The child of a fork may run only raw system
calls until it calls `execve`; `paslib`'s `Run` shows the pattern.

`Remove` in `examples/kvstore.paslang` (§11) is the pattern at its
smallest: the path gets a `#0` on the end and goes as `Integer(@z[1])`,
the number is picked by `Amd64` since arm64 has no `unlink` (87 on
amd64) but only `unlinkat` (35, with `-100` for `AT_FDCWD` in front of
the path), and the call is a statement because nobody reads the
answer. A kernel error comes back as a negative number and does not
stop the program: a `Syscall` that must succeed is assigned and tested.

Memory is collected. A cycle of the collector stops the routines at
their next safe point, marks every block the globals, the routines'
records and their stacks reach, and frees the rest; pages that stay
free go back to the kernel. Compiled code carries a map of its frame at
every call, so a stack is read by the types of what it holds. The
automatic collection goal is the live bytes from the last cycle plus
the configured percentage of those bytes, with a default minimum
of 4 MiB. The allocator can start a cycle early to make room for
allocations during marking. With the default adaptive policy, at least
eight Ps and under 2 MiB live, it starts halfway to the minimum goal
or at 2.5 MiB when starting with no retained objects.
Calling `GcConfigure` or setting a positive young budget disables this
halfway trigger. `PASLANG_GC=100` is the default. A larger
percentage trades memory for fewer cycles. `PASLANG_GC=off` disables
automatic collection outside the runtime stress mode.
`GcCollect` runs a cycle at once and answers 1 (0 when it cannot, under
a runtime lock); a register the call may overwrite is dead there, as in
Go, and keeps nothing alive (1.1.254, P423). `HeapStat(k)` reads the heap's figures: 0 cycles, 1
bytes alive after the last one, 2 the next goal, 3 bytes mapped, 4 given
back to the kernel, 5 in use, 6 free, 7 handed out, 8 and 9 the total
and the last pause in nanoseconds, 14 the workers that marked the last
cycle, 15 how many may mark one, and 16, 17 and 18 the last cycle's
stop, mark and sweep in nanoseconds. `HeapStat(19)` gives the longest
cycle pause since startup. Figures 75, 76 and 77 give the p50, p95 and
p99 over the last 256 completed cycles or all cycles so far if fewer.
Each is zero before the first cycle. Scheduler observations 20, 21 and
22 report allocated M slots (including initial not-yet-started slots),
syscall Ms whose P was retaken, and Ps. Figure 23 counts the stops
routines have served at their own stack checks since the program
started, when the scheduler or the collector asked them to leave their
thread (1.3.249). Figure 78 is the number of bytes a small heap hands
out before an early cycle (1.3.255). Figures 79 and 80 count the workers
a stop waited for and the collectors that were taken off a CPU busy
with something else (1.3.257). They work with GC off and are
live observations, not one atomic snapshot. The marking is shared: the threads
the cycle stopped and the idle ones take the roots in turn and give
each other what they still have to scan. A cycle wakes one of them for
every 32 KB the cycle before scanned, a thread that has more than it
can scan soon asks for another, and one with nothing sleeps until there
is some. By default at most 16 workers mark. `PASLANG_GCWORKERS=n`
sets another limit, never
above the number of Ps, 0 one for each P, 1 the cycle's thread alone.
From 1.3.107 the heap has two generations (`docs/GC.md`, part 3). A
young collection reads the stacks, the globals and the old objects
the program wrote in since the last one, and sweeps what is young. With multiple Ps,
both generations mark beside the program from the first collection.
The collector stops the program to capture roots and finish the mark.
Idle threads help and leave when a routine needs them.
`HeapStat(14)` then gives the most workers that marked at
once. A program linked with a unit that does not report its pointer
stores collects the whole heap with the world stopped. Diagnostic modes
use the same generations and concurrent marking as an ordinary build.
Verification and poisoning finish while the world is stopped.
`FreeMem` does nothing: a block goes
when nothing points to it any more. An `Integer` holding an address
does not keep a block alive, as in Go; keep the pointer too.

With `uses pasheap`, programs can set the growth percentage, minimum
heap goal and young allocation budget, and read collection statistics.

```pascal
if not GcConfigure(50, 64 * 1024 * 1024) then Halt(1);
if not GcSetYoungTrigger(8 * 1024 * 1024) then Halt(1);
GcReadStats(Stats);  { Stats: TGcStats }
WriteLn(Stats.Cycles, ' cycles, longest pause ', Stats.PauseMaxNs, ' ns');
```

`GcConfigure(Percent, MinHeapBytes)` updates the goal immediately from
the last cycle's live bytes. A percentage of `-1` disables automatic
collection and `GcCollect` still works. The function returns `False`
for a percentage below `-1` or a negative minimum. A collection
already requested can complete after a policy change. With zero growth and a
zero floor, each cycle allows fresh allocation before the next automatic cycle.

`GcSetYoungTrigger(Bytes)` sets the number of newly allocated bytes
between young collections. The allocator checks it when refilling a
cache or requesting a large object. `GcYoungTrigger` reads the setting.
Zero is the default and restores pacing by the ordinary heap goal.
Any positive `Integer` is accepted. A negative value returns `False`
and preserves the setting. Both calls are safe during startup and from
concurrent routines. A due full collection can still run at the ordinary
goal. Executables linked for full-only collection use their ordinary
goal throughout. `GcConfigure(-1, ...)` disables automatic collections
at either threshold.

The default policy also accounts for the cost of scanning stacks.
After short stream reads, a small heap can reuse read buffers early.
For example, with 4 to 8 MiB live and several processors, the extra
allowance for a short trace is 6 KiB per routine record up to 1 MiB.
A program that holds less than 1 MiB can collect before it reaches the
4 MiB minimum, so that it reuses its memory in place of taking fresh
pages (1.3.255). It does so while the cycles cost little beside the
program's own work. Setting a policy with `GcConfigure` or `PASLANG_GC`
turns this off.
Larger services can start a young collection closer to the goal and
trace retained objects sooner. These decisions affect when the
collector runs. The reported goal and ownership of read results
stay the same. See [Collector pacing](GC.md) for the conditions.

`GcReadStats` fills a `TGcStats` without allocating. `Percent`,
`MinHeapBytes` and `GoalBytes` describe the current policy and goal.
`AllocatedBytes` includes the last cycle's live bytes plus slots
handed out to allocation caches since then. `Cycles` and `LiveBytes`
report the completed cycle count and surviving bytes. `OldSpanBytes` and
`YoungSpanBytes` count the capacity of spans in use by each generation,
including vacant slots. A partially reused old span counts toward old
capacity even while it contains new young objects. Both counters come
from the same observation. Their sum
is the capacity reported by `HeapStat(5)`. Read either generation on its
own with `HeapStat(72)` (old) or `HeapStat(73)` (young). `PauseTotalNs`,
`PauseLastNs`, `PauseMaxNs`, `MarkLastNs` and `MarkMaxNs` report
nanoseconds. Both maxima cover all completed cycles since startup.
A cycle pause adds the time of all its global stops, including the
wait for threads to stop. Marking can continue while the program runs,
so `MarkLastNs` can exceed `PauseLastNs`. For a window of N pauses in
ascending order, percentile P uses the zero-based index
`N * P div 100`. Each `HeapStat` call observes the heap separately.

A young collection distributes remembered old pages among its mark
workers. `GcProbeCardWork(Workers, Busiest)` reads two integers from
the last young collection. The first counts workers that scanned at
least one dirty page. The second gives the most pages scanned by one
worker. Both are zero until a young collection has scanned pages.
`HeapStat(15)` gives the worker limit. The actual reader count can be
lower if the first workers finish the queue before the others run.

An integer store through a pointer, `p^ := n` or `StoreLE64(p, n)`, is
one machine store, as Go and Rust compile theirs. The collector follows
a pointer that is stored as a pointer: a field, an element or a variable
of a pointer, class, string, slice, interface or routine type, a record
or an array that holds one, `Move`, `FillChar`. An `Integer` holding an
address keeps nothing alive, and a pointer written into a pointer's
place as a number is followed only where the compiler sees it: the
place of a pointer under an integer type, `PInt(@node^.Next)^ := n`, or
a pointer made a number in the value, `PInt(a)^ := Integer(p)`. Code
that carries a pointer through an `Integer` variable or an untyped
`Pointer` and then stores it through an integer type hides it from the
collector, as `*(*uintptr)(unsafe.Pointer(&x))` does in Go; it stores
the pointer through a pointer type instead (`PPointer(a)^ := p`).
A typed reference saved in a global record keeps the identity of the
local aggregate it names. For example, after `saved.Group := @items`,
`saved.Group = @items` stays true while the declaring routine runs,
including across stack growth and collection. A pointer to a field or
element of that aggregate keeps its offset within the same object.

A number does not follow a stack either. A routine's stack moves when
it grows: the pointers that its frames hold into it are adjusted, and
an `Integer` that held the address of a local still names the stack
the routine has left, which another routine may have taken. The
address of a local stays a pointer up to the call that takes it,
`Syscall(nr, fd, @buf, 512)`, as Go asks that the conversion of a
pointer to `uintptr` stand in the system call's own argument list
(`unsafe.Pointer`, rule 4). The runtime's read of the collector's
eventfd kept its buffer as a number across a loop until 1.3.118: after
a move there the kernel wrote the count into the old stack, over the
length of a slice that another routine kept in it.
`PASLANG_GCAUDIT=1` finds such code: it checks every minor collection
against a full trace and stops the program at the first young object
that a store did not report, with the slot that names it. It also
checks every full collection that marks beside the program: what the
globals reached when the collection began must be marked when it ends,
or a store erased a pointer without handing it to the collector.

Three switches test the runtime itself. `PASLANG_GCSTRESS=n` runs a
cycle every n-th time an allocation takes a new run of slots;
`PASLANG_GCPOISON=1` fills every freed block with $de, so a pointer the
collector did not see reads nonsense at once; `PASLANG_GCVERIFY=1`
reads every stack a second time word by word after the maps and fills
with $de, without freeing it, whatever only that reading keeps, so a
pointer a map left out shows the same way; it also moves every stack
after each cycle and fills the old one with $de. `HeapStat(11)` counts
those blocks, `HeapStat(12)` the frames whose map did not fit and
`HeapStat(13)` the stacks moved, grown or asked to.
`PASLANG_ASYNCPREEMPTOFF=1` stops no routine by a signal, as Go's
`GODEBUG=asyncpreemptoff=1`: a loop that calls nothing then holds its
thread until it ends, and a cycle of the collector and the routines
waiting for that thread wait for it, for ever when the loop waits for
another routine to write (testdata/asyncgc's Walker does); a debugger
that relays every signal, as gdb does through QEMU's stub, has no
`SIGURG` to relay.

Some words look at the program from inside, for tests and debuggers,
and DWARF line numbers are always emitted:

| Word | What it does |
|---|---|
| `DumpLocals` | a statement: prints the integer locals of the current routine, `name=value` a line, on both machines |
| `SrcLine` | the line of the source where it is written, an `Integer` |
| `Breakpoint` | parks the current routine and records it and the address its call returns to; one routine is recorded, the last |
| `BreakCount`, `BreakPC` | how many `Breakpoint`s have run, and that address of the last one |
| `ContinueBreak` | from another routine: readies the routine the last `Breakpoint` parked; nothing when none has |
| `HeapCheck` | waits for the current collection, pauses other routines and checks spans, pages, blocks, caches and collector lists. Returns the number of inconsistencies. Zero means the heap is sound |
| `HeapMaskOf(p)` | the pointer bits the heap keeps for the block that holds `p`, bit i for word i of its first 64: what the collector scans; -1 when `p` is in no heap block |

```
pas Worker;                    { Worker calls Breakpoint }
while BreakCount = 0 do
  Yield;
WriteLn(BreakPC <> 0);         { 1 }
ContinueBreak;                 { Worker goes on }
```

A fatal runtime error prints one line on standard error and exits 1,
the way `paslang: nil map` does. The line names the statement in the
program file when the fault is in it:

```
paslang: nil pointer dereference at line 16
paslang: integer divide by zero at line 11
paslang: index 10 out of range [0..4] at line 12
paslang: stack overflow at line 12
paslang: out of memory: 4 MiB mapped
paslang: send on closed channel at line 11
paslang: real out of integer range at line 11
paslang: sqrt domain at line 4
paslang: pointer outside its object at line 35
paslang: all routines are asleep: deadlock
```

The last one names no line: every routine is asleep and none is at
fault (§10).

**A failure the program takes (1.2.378, P567).** With `uses sysutils`
anywhere in the program the checked failures are exceptions where a
handler may take them, of the classes Free Pascal gives them (§18), whose
SysUtils is what turns run-time errors into exceptions there too:

| The failure | Its class |
|---|---|
| an index, a set's element or a bit out of range; logic or a funnel on two lengths | `ERangeError` |
| an integer division or remainder by zero, the 128-bit one too | `EDivByZero` |
| a 128-bit quotient past 64 bits | `EIntOverflow` |
| a real out of `Integer`'s range; `sqrt`, `ln` and the other domains | `EInvalidOp` |
| `as` of an object that is not of the class | `EInvalidCast` |
| a nil pointer; an address that is not the program's (1.2.384) | `EAccessViolation` |
| a write to a nil map, tree, heap or store (1.2.387) | `EAccessViolation` |
| a waitgroup counted below zero; a string view's length, the key or the index asked of a tree, the least of an empty heap, an index outside a Merkle tree's leaves (1.2.387) | `ERangeError` |
| a string view of nil with a length (1.2.387) | `EArgumentNilException` |
| a string view over bytes not marked shared; a size SHA-3 has not (1.2.387) | `EArgumentException` |
| a send on a closed channel, plain or in a `select`, found closed or closed while it waited; a second close (1.2.389); the close of a nil channel (1.3.12) | `EInvalidOpException` |
| a channel's capacity out of range (1.2.389) | `ERangeError` |
| memory whose file has ended, a bus error (1.2.384) | `EBusError` |

`E.Message` is the runtime's line without `paslang: `
(`index 10 out of range [0..4] at line 12`, and `at line 12 of unit U`
for a failure inside a unit, P572) and `ExceptAddr` the code that
failed. Initialization and finalization blocks of ordinary units follow
this rule too (P576): each block with no `asm` can take its own checked
or memory failure, run its `finally` cleanup and continue. Eligibility
is decided for each block separately; `asm` in initialization does not
exclude an ordinary finalization, nor the reverse. The runtime units
pasheap, pasroutines and pasdebug stay excluded (P588). The rule is the
running routine's: inside a `try` of its own or
of a routine that called it (a `finally` and a `lock` block count) the
failure is raised and unwinds as any `raise` does (§9), the `finally`
parts and the locks on the way included, and the handler that takes it
reads its variables as they were at the failure. One that no handler
takes still ends the program with its line and status 1, and from any
routine, where an object the program raised and nobody took ends its own
routine alone with its line: a failure is never lost. With no `try` on the routine's
way nothing is raised and the program stops at once, as it always did.
Outside a `try` the checked path is what it was. Inside one a variable
takes its new value only when the whole value is worked out, so a failure
half way through `b := (b - x) + a[i]` leaves `b` as it was.

```
try
  for i := 0 to n do
    total := total + a[i];
except
  on E: ERangeError do
    WriteLn('stopped at ', i, ': ', E.Message);   { stopped at 5: index 5 out of range [0..4] at line 3 }
end;
```

**A nil pointer (1.2.384, P568).** The faults of memory the processor
reports are exceptions by the same rule: a nil pointer read or written,
a field or a method of a nil object, a procedure, function or method
variable that is nil, called, an address where nothing is, a page of a
mapped file that was cut short. No check is written for them; the
signal's handler makes the routine that faulted call SysUtils from the
instruction it was at, as Go's turns a fault into a panic of the
goroutine, and SysUtils raises `EAccessViolation`, or `EBusError`, its
child, with the runtime's line as its Message (`nil pointer dereference
at line 12`, `invalid memory address 0x1cbe991a14 at line 14`, `bus
error at line 9`). A call of nothing has the line of the call. On amd64
an address that is not in canonical form (bits 63 to 47 not all the
same: text where a pointer was) is refused by the processor with no
address told, and the Message is `invalid memory address at line 14`;
arm64 tells the address of every one. The handler reads its variables
as they were at the fault, the ones a loop kept in registers too: such
a region has a pad that stores them before the raise. So a request
whose handler follows a nil pointer answers 500 and the server goes on
(§16).

```
try
  total := 0;
  while n <> nil do
  begin
    total := total + n^.V;
    n := n^.Next;        { the last one points nowhere }
  end;
except
  on E: EAccessViolation do
    WriteLn(total, ': ', E.Message);   { 150: invalid memory address 0x1cbe991a14 at line 5 }
end;
```

**The library's own failures (1.2.387, P569).** The units of the
library report some failures themselves, where the runtime's checks and
the processor report the others: a write to a nil map, a waitgroup
counted below zero, a string view that cannot be, the first key of an
empty tree. Where Go panics on the same, these are exceptions by the
same rule, of the classes above, and where Go's runtime throws they end
the program whatever stands around: two routines that write one map or
one tree at once, a json value used by two, a mutex unlocked when
nobody holds it. The failure is not the library's but the code's that
called it, so the place in the line, raised or fatal, is that call's:
`nil map at line 12`, where the line said `paslang: nil map` and no
place before 1.2.387. `testdata/libfault` takes every one.

**The failures of a channel (1.2.389, P583).** A send on a closed
channel, a second close, a capacity out of range and the close of a nil
channel (1.3.12, P586: a send, a receive or an arm of a `select` on one
is never ready, as in Go) are the routine's that made them, and raised there by the same rule, with
the line of the statement, a `select`'s own line for one of its arms.
The channel is as it was: its lock given back, what its buffer held
still to be read, and the value that could not be sent sent nowhere.
A routine that closes a channel on which senders wait goes on, and
each of them takes its own exception, as in Go; `testdata/chanfault`
takes every one, and `testdata/chanshut` closes three thousand
channels under their senders and counts what arrived.

What stays fatal everywhere: a stack overflow, memory that runs out,
the races and the misuse of a mutex just named and the
deadlock; a fault of the processor's
arithmetic (SIGFPE: a division is checked before its instruction, so
one would not be the program's); a signal that someone sent, which is no
fault of the code it lands on, and whose line says so since 1.2.385
(`paslang: SIGSEGV sent by process 4242 at line 31`, the process when
kill, sigqueue or tgkill sent it); a failure inside the runtime's own units
(pasheap, pasroutines and pasdebug), whose code signals never stop
and whose loops keep cooperative stack-guard checks (P588); or in a routine with `asm` (`testdata/fatal/faultasm`, `nilasm`,
`nilcall`, `nilasmtop`, `niljump`); one
that comes while the routine holds a `SpinLock` (*Runtime words*), which
an exception would leave held, as Go throws on a panic holding locks
(`testdata/fatal/faultspin`, `nilspin`); and every failure in a program
without SysUtils, where a `try` does not take it
(`testdata/fatal/faultbare`, `nilbare`).
`testdata/faults` takes every checked kind and `testdata/nilfault` every
fault of memory (`testdata/nilnative` the two that only a run on the
processor itself shows), and
`testdata/httpfault` shows a server whose handlers fail (§16).

Every index is checked, on every read and write, as in Go: a static
array's against its bounds, a slice's against `0..Length - 1`, a
string's against `1..Length`, a `View`'s against its `n`; a pointer's
(`PChar`, `p[i]` of a `^T`) is not, unless the unit is built with
`-checkptr`, which holds `p[i]` to `p`'s own object (§6). There is no
switch to turn it off, and a constant index of a
static array is checked when the program is compiled, so it costs
nothing when it is in range. For an index such as `a[i]`, `a[i + 1]`
or `a[i - 1]`, the compiler can check both ends of a range of counter
values before entering a group of iterations. This works for static
arrays and for slices whose length stays fixed. If both ends are in
range, the loop omits the individual checks. Otherwise it checks each
access in order, so the program still stops at the first index out of
range, at its line. A `for` from a constant
of at least 1 to `Length(s)` of a string variable whose body only
stores `s[i]` from values that call nothing checks `s` once before the
loop, making its characters its own, and its stores check nothing: the
loop can neither change the length nor share the string (1.1.1).
An index of a static array whose every value lies in its bounds is not
checked (1.1.143), as Go's compiler proves it: `x and K` with `K` not
negative lies in `0..K`, `x mod K` in `0..K - 1` when `x` cannot be
negative (and in `-(K - 1)..K - 1` otherwise), `x shr K` of an
`Integer` in `0..2^(64 - K) - 1`, a `Byte`, `Word`, `Char` or other
narrow value in its type's range, a sum or difference of those in the
sum of their ranges, and the counter of a `for` from a constant to a
constant in those two, when only the loop can write it (a local of the
routine whose address nothing takes, not given to a `var` parameter,
not assigned in the body, in a routine with no nested routine). So
`fns[i and 63]` of an `array[0..63]` and `h[(i and 15) + 1]` of an
`array[1..16]` cost no check, while `a[i and 127]` of the first, or
`a[(i and 63) + 1]`, still stops the program at its line.

The domain errors of the calculation set (`ln`, `log`, `power`,
`arcsin`, `arccos`, `arcsec`, `arccsc`, `arccosh`, `arctanh`, `lnxp1`)
read like `sqrt domain`. The others include `invalid memory address
0x...`, `bus error`, `integer overflow`, `close of closed channel`,
`close of nil channel`, `channel capacity N out of
range`, `concurrent map writes` (and `concurrent map read and map
write`, `concurrent map iteration and map write`), `bit N out of
range`, `128-bit division overflow`, `out of stack memory`,
`allocation too large` and `mmap failed`. A failure inside a unit names
its line and the unit (1.2.381, P572): `paslang: index 9 out of range
[0..2] at line 29 of unit PlaceV`, where the program's own code says `at
line 12` and no more; the unit is named as its source declares it. A
fault inside the runtime's own code, which has no lines, names the
address instead, as Go's signal report does: `paslang: nil pointer
dereference at pc 0x4086e7`. There is no core dump to read first
and no signal to catch: the program has said what happened.

The place comes from tables every object file carries, for its
routines, a program's main block and a unit's initialization and
finalization: a record of sixteen bytes a routine, which the linker
lays in the order of the code and drops with a routine the program
does not reach, and the routine's lines as steps of address and of
line, a little over two bytes a line. They are read only when a
failure is reported, by halving the records and reading one routine's
lines, and cost a program some 8 to 10 % beside its code
(`scripts/check_paslines.py --sizes`, which also compares every line
with the table the assembler wrote for the debugger; `testdata/units/placeuse`
and the four programs beside it that end on a failure of a unit).

### Runtime words

`pasroutines` is Pascal over a few words of the scheduler, which any
program may use to build a waiting structure of its own. A queue here
is one word (the first routine) or two (the first and the last), and
the routines in it are linked through a word of each routine's record,
so a routine is in one queue at a time. `@q` and `@w` are the addresses
of those words; a routine is an `Integer`, 0 for none.

| Word | What it does |
|---|---|
| `AtomicAdd(@v, d)` | adds `d` to the `Integer` `v` at once for every routine (`lock xadd`; `ldaxr`/`stlxr`) and gives the new value |
| `AtomicCas(@v, old, new)` | puts `new` in `v` when it holds `old`, at once for every routine, and says whether it did: a `Boolean`. `v` is an `Integer` or an integer of 4 bytes |
| `Pause` | the spin hint, `pause` (`yield` on arm64) |
| `SpinLock(@w)`, `SpinUnlock(@w)` | the runtime's lock on the word `w` (0 free, 1 held, 2 held with sleepers), Go's: a waiter spins a little, yields the thread, then sleeps on a futex. A routine that holds one is not preempted |
| `QWait(@q)` | puts the current routine in the one-word queue `q`, first; it does not park |
| `ParkUnlock(@w)` | marks the current routine waiting, releases the lock `w` and parks until something readies it; a wake that comes before the park is kept |
| `QWake1(@q)` | takes the first routine off the one-word queue `q` (the one queued last), or 0 |
| `ReadyG(g)` | makes `g` runnable: it runs next on this thread, when the current routine parks or yields |
| `QWaitBack(@q)`, `QWaitFront(@q)` | put the current routine at the end, or at the front, of the two-word queue `q` |
| `QWakeFirst(@q)` | takes the first routine off the two-word queue `q`, or 0 |
| `QSplice(@dst, @src)` | moves all of the two-word queue `src` to the end of `dst` |
| `WaitPush(@st, old, new, @stack)` | puts `new` in the word `st` when it holds `old`, and then pushes the current routine, marked about to park, on the one-word `stack`: `True`; `False`, and nothing done, when `st` had changed |
| `WaitFront(@st, old, new, @q)` | the same, with the current routine put first in the two-word queue `q` |
| `WaitTake(@stack, @q)` | the first routine of `q`; when `q` is empty it first moves the whole `stack` into it, in the order the routines came; 0 when both are empty |
| `ParkMarked` | parks a routine that `WaitPush` or `WaitFront` marked; returns at once when it was readied meanwhile. Before it the routine may compute, call, make system calls and give its turn away, and the mark stays. It must wait for nothing else there (a lock, a channel, `Sleep`, a descriptor), since that wait would use up the mark |
| `Goyield` | puts the current routine at the end of its thread's own queue and runs the next one |
| `CanSpin` | whether a lock's waiter should spin rather than park: other threads are running and this one has nothing else queued (Go's `canSpin`) |
| `Nanotime` | the monotonic clock in nanoseconds, an `Integer`. A routine that reads it gives its turn to another when the monitor has marked it, or when a timer of its P is due and no idle thread waits for it. So a loop that waits for a time does not hold up the routines that sleep. A routine that holds a `SpinLock` keeps its turn |

A gate that routines wait at until another opens it; `cond` is built
this way, and `mutex` on `WaitPush`, `WaitTake`, `WaitFront` and
`ParkMarked`:

```
type
  TGate = record
    Spin: Integer;            { the lock word }
    Head: Integer;            { the routines waiting: a one-word queue }
    Open: Integer;
  end;

procedure Pass(var G: TGate);
begin
  SpinLock(@G.Spin);
  while G.Open = 0 do
  begin
    QWait(@G.Head);           { queue this routine, }
    ParkUnlock(@G.Spin);      { release the lock and park }
    SpinLock(@G.Spin);
  end;
  SpinUnlock(@G.Spin);
end;

procedure OpenGate(var G: TGate);
var
  w: Integer;
begin
  SpinLock(@G.Spin);
  G.Open := 1;
  w := QWake1(@G.Head);
  while w <> 0 do
  begin
    ReadyG(w);
    w := QWake1(@G.Head);
  end;
  SpinUnlock(@G.Spin);
end;
```

### The debugger inside the executable

`paslangc -debug` builds a program that carries its own debugger. The
compiler adds `uses pasdebug` as if the program had written it, calls
the debugger at the start of every statement with the line, the routine
and the frame, and writes tables of the routines, their variables (name,
place, type) and the lines into the executable; a routine is never put
in place and no variable is kept in a register under the flag, so every
line is where it was written and every variable is in its slot. The
program runs normally until a debugging option or the environment
variable `PASLANG_DEBUG` names a listener.

**Restrict access before starting.** The protocol has no login or
encryption. A client with access can inspect source and variables,
control execution and restart the program. Prefer a pathname socket
in a new directory owned by you with mode 0700. Use a fresh name
because `UnixListen` removes an existing entry at that path before
binding. Keep other processes running as your user trusted too.

From a directory you control, try this with the hello program in §1.
At the prompt type `where` and then `continue`. Wait for the process
to finish before removing the socket and its directory.

```sh
paslangc -debug -o prog examples/hello.paslang
d=$(mktemp -d ./pasdbg.XXXXXXXX) || exit 1
./prog --debug-listen "$d/control" &
pid=$!
./prog --debug-attach "$d/control"
wait "$pid"
rm -f "$d/control"
rmdir "$d"
```

`--debug-listen` waits at the first statement. To start running
immediately while listening, set `PASLANG_DEBUG` to the socket path
instead. Use `pasdbg "$d/control"` in place of the attach command
for a separate console. Linux directory permissions do not apply to
an abstract socket (`@name`). Even `./prog --debug-mode`, with its
console on the same terminal, uses an abstract socket internally.
Use these modes only in a trusted, isolated environment.

The listener and the local console run as background routines.
The listener accepts one client at a time and answers a text
protocol: one request a line, a reply of lines that ends in `ok` or
`error: ...`. An editor, a script or another paslang program can use
the same protocol. Without `-debug` a program carries none of it.
When debugging is compiled in but inactive, the hooks cost a call each
and nothing listens.

`pasdbg` is installed with the compiler. Run `pasdbg --help` (`-h`)
for usage and the bug report address or `pasdbg --version` (`-v`)
for the release and license. These options print to standard output
and exit successfully without opening a socket. They ignore later words.

Use `pasdbg [--] SOCKET [COMMAND [ARG ...]]` to connect. A socket is a
path or an abstract name beginning with `@`, up to 107 bytes including
the `@`. Put `--` before a name starting with a dash. With just the socket,
`pasdbg` opens the interactive console. With a command, it joins the
remaining words with spaces, sends one line and prints the greeting and
reply. All words after the socket belong to the request, even `--help`.

```sh
pasdbg "$d/control" routines
pasdbg -- -private.sock vars g1 0
pasdbg "$d/control" run one two three --help
```

A missing or invalid socket name, an unknown option, an empty command
or a line break in a request gives a diagnostic on standard error and
exit status 2. A failed connection or incomplete single request gives
status 1. A complete reply, including a debugger `error:` line, is
protocol output on standard output. Check the last line for `ok`.

| Request | Reply |
|---|---|
| `routines` | every live routine: `g<n> <state>`, the state `running`, `ready`, `waiting` or `parked`, followed by `at <routine> <file>:<line>` for one the debugger has seen a statement of, or `stopped at <routine> <file>:<line>` for one it stopped |
| `stopped` | the routines stopped by the debugger and where each is |
| `wait [ms]` | waits until a routine stops (5000 ms by default) and says which and where; `error: nothing stopped in <ms> ms` otherwise; a stop already seen through `stopped` and let go on is not reported |
| `where g<n>` | the frames of a stopped routine, its own first: `<depth> <routine> <file>:<line>`, up the frame pointers while the return address is in a routine the tables know |
| `vars g<n> [frame]` | the variables of a frame (0, its own, by default): `name = value`, an integer as a number, a string quoted the Pascal way (`'it''s'#10`), a real with six decimals, a Boolean, a Char, a pointer as `nil` or `$hex`, anything else as `<n bytes>`; a variable a closure holds is read through its box |
| `globals` | the program's global variables the same way |
| `functions` | every routine with its source and first line, and `main` |
| `list <file>:<line> [n]` | n lines (10 by default) of a source of the program from that line, each `<line><tab><text>`; the file by its name in the tables or its base name, read where the program runs |
| `break <line>`, `break <file>:<line>`, `break <routine>` | a break at a line of the program (or of that file) or at every entry of a routine; the reply numbers it |
| `breaks` | the breaks set |
| `delete <n>` | removes one |
| `step g<n>` | lets a stopped routine run to its next statement, in any routine |
| `next g<n>` | to its next statement in the same frame or an outer one (a call runs through) |
| `continue g<n>` | lets it run |
| `stop [g<n>]` | stops one routine, or every routine, at its next statement |
| `run [args...]` | starts the program again from the beginning with those words as its command line, the environment (and the socket) the same, and closes the session |
| `help` | the commands |
| `quit` | ends the session; its breaks go and every stopped routine runs on |

A routine that stops parks on a channel of its own and the others run
on; the socket is served by a routine of the program, so the program
must be scheduling for the debugger to answer: a program spinning in a
loop that calls nothing is reached at its next routine entry or loop
head, as the monitor reaches it (§19). A stopped routine holds whatever
locks it holds. The serving routine is not one the program waits for
when its main routine ends.

Frame inspection and `next` remain valid when a pasroutine's stack grows
or moves under GC verification. Saved frames are stack-relative, and the
server waits for the routine to park before reading its variables. The
same debugger guard excludes resume while inspecting caller frames.

`testdata/debug1.paslang` debugs itself under `make check`, on both
machines: its main routine connects to its own socket and drives the
session. Its heart:

```pascal
function Twice(V: Integer): Integer;
begin
  Result := V * 2;
end;

procedure Work(Fin: chan of Integer);
var
  i, x, y: Integer;
  name: string;
  half: Real;
  flag: Boolean;
begin
  name := 'worker';
  flag := False;
  for i := 1 to 3 do
  begin
    x := Twice(i * 5);
    y := x + 1;
    half := x / 4;
    flag := y > 20;
    total := total + y;
  end;
  Send(Fin, 1);
end;

{ The session: its state is local here, so the globals the debugger
  lists are total and greeting alone, the same on every machine. }
procedure Session;
var
  c, v: Integer;
  buf, line: string;
  fin: chan of Integer;

  procedure Ask(const Cmd: string);
  var
    l: string;
  begin
    WriteLn('> ', Cmd);
    TcpWrite(c, Cmd + #10);
    while TcpReadLine(c, buf, l) do
    begin
      WriteLn(l);
      if (l = 'ok') or (Copy(l, 1, 7) = 'error: ') then
        Break;
    end;
  end;

begin
  fin := MakeChan(1);
  c := UnixConnect(ParamStr(1));
  if c < 0 then
  begin
    WriteLn('debug1: no debugger at ', ParamStr(1));
    Halt(1);
  end;
  buf := '';
  TcpReadLine(c, buf, line);
  WriteLn(line);
  Ask('functions');
  Ask('break 29');
  Ask('breaks');
  pas Work(fin);
  Ask('wait');
  Ask('vars g3');
  Ask('where g3');
  Ask('step g3');
  Ask('wait');
  Ask('vars g3');
  Ask('next g3');
  Ask('wait');
  Ask('vars g3');
  Ask('delete 1');
  Ask('break Twice');
  Ask('continue g3');
  Ask('wait');
  Ask('where g3');
  Ask('vars g3 1');
  Ask('delete 2');
  Ask('continue g3');
  v := Recv(fin);
  Ask('globals');
  Ask('quit');
  TcpClose(c);
end;
```

prints

```
paslang debugger: help for the commands
> functions
Twice debug1.paslang:17
Work debug1.paslang:27
Session debug1.paslang:63
Ask debug1.paslang:52
main debug1.paslang:101
ok
> break 29
break 1 at 29
ok
> breaks
break 1 at 29
ok
> wait
stopped g3 at Work debug1.paslang:29
ok
> vars g3
Fin = <8 bytes>
i = 0
x = 0
y = 0
name = 'worker'
half = 0.000000
flag = False
ok
> where g3
0 Work debug1.paslang:29
ok
> step g3
ok
> wait
stopped g3 at Work debug1.paslang:31
ok
> vars g3
Fin = <8 bytes>
i = 1
x = 0
y = 0
name = 'worker'
half = 0.000000
flag = False
ok
> next g3
ok
> wait
stopped g3 at Work debug1.paslang:32
ok
> vars g3
Fin = <8 bytes>
i = 1
x = 10
y = 0
name = 'worker'
half = 0.000000
flag = False
ok
> delete 1
ok
> break Twice
break 2 at Twice
ok
> continue g3
ok
> wait
stopped g3 at Twice debug1.paslang:17
ok
> where g3
0 Twice debug1.paslang:17
1 Work debug1.paslang:31
ok
> vars g3 1
Fin = <8 bytes>
i = 2
x = 10
y = 11
name = 'worker'
half = 2.500000
flag = False
ok
> delete 2
ok
> continue g3
ok
> globals
total = 63
greeting = 'hello'
ok
> quit
ok
total 63
```

### The console

A program compiled with `-debug` takes one of three words as its first
argument, and the words leave its command line before it starts:
`ParamCount` and `ParamStr` see the rest, and the environment is as it
was.

| Word | What the program does |
|---|---|
| `--debug-mode args...` | runs with a console on its terminal, stopped before its first statement |
| `--debug-listen <socket> args...` | serves the socket and waits there, stopped before its first statement, for a console or any client |
| `--debug-attach <socket>` | does not run: it is a console for the program that listens at the socket (waiting up to five seconds for it) |

`pasdbg <socket>` is the same console, for a program started with
`PASLANG_DEBUG` (which runs at once) or `--debug-listen`. The console
speaks the protocol above; the routine that stopped last is the one its
commands act on, so `step` needs no `g<n>`:

```
$ paslangc -debug -o debug2 testdata/debug2.paslang
$ ./debug2 --debug-mode one two
paslang debugger: help for the commands
g1 stopped at main debug2.paslang:26
=>   26    name := 'debug2';
(pasdbg) b Square
break 1 at Square
(pasdbg) c
args 2 one two
env 
g1 stopped at Square debug2.paslang:19
=>   19    r := X * X;
(pasdbg) bt
#0 Square debug2.paslang:19
#1 main debug2.paslang:31
(pasdbg) p X
X = 1
(pasdbg) n
g1 stopped at Square debug2.paslang:20
=>   20    Result := r;
(pasdbg) d 1
break 1 deleted
(pasdbg) c
total 14 of debug2
the program ended
```

| Command | Short | What it does |
|---|---|---|
| `break [line \| file:line \| routine]` | `b` | a break; alone, at the line the routine stopped at |
| `breaks`, `info b` | | the breaks |
| `delete n` | `d` | removes one |
| `continue` | `c` | lets the current routine run until a routine stops or the program ends |
| `step` | `s` | to its next statement, in any routine |
| `next` | `n` | to its next statement in this frame or an outer one |
| `stop` | | every routine at its next statement (waits a second for one) |
| `wait` | | waits for a routine to stop |
| `where` | `bt` | the frames, `#0` its own |
| `frame n` | `f` | the frame `vars` and `print` read |
| `vars`, `locals` | | the frame's variables |
| `globals` | | the program's global variables |
| `print name` | `p` | one variable, of the frame or global |
| `list [line \| file:line \| routine]` | `l` | ten lines around the stop, or around there; again, the next ten |
| `routines` | | every routine and where it is |
| `routine n` | `g` | makes a stopped routine the current one |
| `functions` | | the routines of the program |
| `run [args]` | `r` | starts the program again with those arguments, the breaks kept |
| `quit` | `q` | leaves: under `--debug-mode` the program ends; otherwise it runs on without its breaks |
| `help` | `h` | the commands |

After `continue`, `step` or `next`, an attached console prints
`the program ended` once if the program exits. The program can finish
before the debugger sends `ok`. Once the console has sent the whole
command, it treats an end of stream before any reply as completion.
A rejected command leaves the console at the prompt. A new stop shows
the source line, and `run` reconnects to the restarted program.

An empty line repeats `continue`, `step`, `next` or `list`. Any other
line, or `raw` and a request, goes to the program's debugger as it is.
While the program runs, Ctrl-C stops every routine at its next
statement; a second Ctrl-C gives the prompt back and the program runs
on, since a routine waiting for input or a lock reaches no statement.
The end of the input (Ctrl-D) is `quit`. Under `--debug-mode` the
program and the console share the terminal, and the console reads it
only while something is stopped: a program that reads its standard
input is debugged with `--debug-listen` in one terminal and
`--debug-attach` (or `pasdbg`) in another. `run` starts the program
again in the same process with the same words, the breaks passed in
`PASLANG_DEBUG_BREAKS`; the console of `--debug-attach` connects again
to the new one. `testdata/debug2.paslang` runs under `make check` with
the commands on standard input, under `--debug-mode` and under
`--debug-listen` with `--debug-attach`, on both machines.

## 20. Limits and differences from other Pascals

- `Byte`, `Word`, `Int32` and the rest keep their width in their values
  and in memory, and a record's fields lie at their natural alignment:
  a binary layout is declared as a record (a field that holds a pointer
  still starts on a word).
- `/` is never integer division.
- A comparison binds before `and`, `or` and `xor`, as in C and Go:
  `(j > 3) and (s <> '')` needs no parentheses, and `x and 4 = 4`, which
  would mix a Boolean with an integer, is a compile error (§3).
- `{$if}` reads numbers, `defined(NAME)` and the numeric names
  (`PASLANG_FULLVERSION` and its parts); a name that is not a number is
  an error, where Free Pascal reads an expression it cannot take as
  numbers as strings and goes on. `PASLANG_FULLVERSION` gives the
  release and the patch three digits each (1.1.108 is 1001108), where
  `FPC_FULLVERSION` gives them two: paslang's patch is past 100 (§2).
- A routine's `var`, `const` and `type` sections and its nested routines
  come in any order, as in FPC; a nested routine sees what is declared
  before it. So do the sections and the routines of a unit's
  implementation: a `const` after a routine is seen by the routines
  below it.
- No `Text`, no `file`, no `file of`. For C libraries see §3.
- JSON (§12) is a word of the language, not a library of objects to
  build and free (Free Pascal's fcl-json, `TJSONData`): a `json` is one
  word of a document that never changes, and the parse is strict I-JSON
  (RFC 7493) as Go's `encoding/json/v2`, where fcl-json takes comments,
  a comma before a closing bracket and a name twice. paslang refuses a
  noncharacter (U+FDD0 to U+FDEF and the last two of every plane), in
  the text or escaped (`\uFFFE`), which Go takes: RFC 7493 2.1 says an
  I-JSON message must not hold one. `AsInteger` takes an integer literal
  that fits and nothing else (`1.0` is no integer); `AsFloat` refuses
  a number past the largest `Double` instead of giving an infinity.
  `JsonDecode` (1.1.133) changes its variable only when the whole text
  reads, where Go's `v2` leaves what it wrote before the error; without
  `Merge` it replaces the variable, a member that is not there zero,
  where Go's `v2` always merges into what is there. An empty array or
  `""` for bytes reads as `nil`, since an empty dynamic array is `nil`
  in paslang, so `omitzero` then leaves it out where Go keeps a slice
  that is not `nil`; an integer key of a map is read only from the
  digits JsonEncode writes for it (no `-0`, which Go takes as 0).
  A stream's reader (1.1.237) reads NDJSON a line at a time and an RFC
  7464 sequence a record at a time, an error costing that line or
  record, where Go's `Decoder` reads values only and keeps its first
  error, as paslang's does in a plain stream; a writer can hold its
  values for `Flush` (`Buffered`) where Go writes each at once. A json
  constant (1.1.238) is parsed when compiling, which neither Go nor
  Free Pascal does: a constant text that is no JSON is no program.
- SysUtils file buffers are typed, bounded `TBytes`, not untyped memory
  whose extent cannot be checked. Whole-file reads require a byte budget;
  excess is an explicit error, never silent truncation. DOS file-sharing
  flags and Windows attribute mutation are omitted; use owned handles,
  explicit synchronization and Linux permissions. Positional writes on
  append handles are rejected to avoid Linux's ignored offset.
- Linux paths have only `/` as separator, unlike FPC's Unix backslash
  convention. `followLink=False` queries the link itself: a dangling
  symlink is not a directory, unlike FPC's fallback. Search cursors omit
  dot/parent entries; explicit directory-path walking has no inherited
  depth/string limit. Lexical expansion/cleaning is not symlink resolution.
- SysUtils system errors are explicit values; compatibility last-error
  storage belongs to a G, not Linux thread-local errno. Descriptions are
  deterministic English, not a global C locale. Raw system calls return
  negative errno without changing that slot. `RaiseLastOSError(0)` still
  raises, with the explicit `success` description; conditional raising
  uses `TSysError.RaiseError`, whose zero code does nothing.
- SysUtils process arguments are arrays, not an ambiguously parsed
  command-line string. Spawn errors are not confused with exit 127.
  No implicit PATH search, arbitrary handle inheritance or mutable
  global environment callbacks/setters are offered; use explicit
  `TProcessOptions` and immutable `TEnvironment` values.
- Temporary names use exclusive kernel-backed creation, not historical
  predictable name counters. There is no obsolete `/dev/urandom`
  fallback on the supported Linux kernels. User paths use XDG's
  relative-root fallback (unlike Go's error for a relative XDG root),
  without FPC's silent temporary-HOME fallback or mutable vendor hooks.
  OS identity is the Linux kernel/compiled target, not obsolete Windows
  release/service-pack enumerations or a guessed distribution version.
- No `Random`.
- SysUtils never scans sentinel-only text pointers. Typed, bounded byte
  slices replace the historical PChar functions; implicit truncation,
  `StrAlloc`/`StrNew`/`StrDispose` and duplicate raw allocation APIs are
  omitted. `PChar(string)` owns its complete NUL-terminated snapshot;
  `%s` accepts strings/Char, not raw pointers. Encodings are immutable,
  strict and explicit, not mutable process-locale singleton objects.
  Boolean default text reads are pure; mutable compatibility tables and
  default settings are process-wide, not local to a pasroutine.
- A static array goes into a `const` or a value `array of T` parameter
  as Pascal's open array parameter takes it (1.3.16, P633; it was
  refused before): the routine is given its whole slice,
  `a[Low(a)..High(a)]`, which shares its elements, and sees them from 0
  to its length less one whatever the array's index type; an element it
  writes is the array's, as through the written slice, and a `SetLength`
  gives it a block of its own. A call that found an overload before
  finds the same one, since the slice is the dearest conversion. A
  `var a: array of T` passes a slice by reference, so a `SetLength`
  inside changes the caller's: a static array is refused there, and a
  slice variable goes.
- No default value on `var` or `out`, or in a record.
- Use `cdecl` for `external` declarations. The compiler skips
  `nostackframe`. The `inline` directive after a routine's
  head puts it in place wherever it is called, whatever its size (§5;
  under `-inline 0` it stays a call). A routine whose body
  is `assembler` or `asm ... end` has that body discarded; the statement
  `asm amd64 (...) ... end` beside `asm arm64 (...) ... end` is assembled
  (inline assembly, §3).
- `packed` is a reserved word that nothing takes: `packed record` is
  `unknown type packed`. A record lies at its fields' natural alignment;
  there is no packed layout.
- `private`, `strict private`, `protected` and `strict protected` are
  held to (1.0.137); `Free` calls `Destroy` when there is one (§7).
- An integer of any width goes into an `array of const` as a
  `vtInteger` of 64 bits (Free Pascal makes an `Int64` a `vtInt64` and a
  `QWord` a `vtQWord`), and a string or a real lies in the `TVarRec`
  itself.
- `TClass` is the compiler's own name for `class of TObject`, a word
  of the language as `TObject` is. A program's class destructors run
  after its last statement, where Free Pascal runs them after the
  output is closed.
- `Close`, like `Send`, is a keyword (a channel's), so no method or
  routine takes the name.
- `Str(x, s)` of a real without a width writes what `Write(x)` writes
  (`2.5`), where Free Pascal writes ` 2.500000000E+00`; `Integer` is 64
  bits, so `Val` into one reads 64 bits, where Free Pascal's `Integer`
  is 32. `Val` of a number past its variable's type is an error, as in
  Free Pascal 3.3.1, where 3.2.2 kept the low bits: a value lost without
  a word; a subrange is held to its own bounds, where Free Pascal holds
  it to the bytes it takes. `Insert` and `Delete` of a slice read it more than once: one
  a call reaches is put in a variable first.
- A one-character literal is a string where a helper's method is called
  on it (`'x'.Twice` is string's helper), where Free Pascal takes it for
  a `Char`.
- A record constructor called on a variable, or from another
  constructor, changes that same record and keeps the string fields
  it assigns. Free Pascal 3.2.2 loses those strings when the call
  returns, although its numeric fields survive. paslang does not
  reproduce that defect: `r.Create('name')` keeps `r`'s new name, and
  a constructor called from another receives the same `Self`.
  `testdata/recmeth.paslang` checks both forms and the type and record
  helper constructors too.
- Record class destructors run at normal program or unit teardown,
  in reverse declaration order, so a dependency initialized first
  remains available until its dependants have finished. Free Pascal
  3.2.2 runs these record destructors in declaration order instead.
  `recstatic` tests paslang's explicit reverse-order contract;
  `recsuse` also checks their position after unit finalization.
- `Write` prints no set, as Free Pascal; it prints a `Boolean` as
  `True` or `False` (1.3.11, P635: it printed 1 or 0), where Free Pascal
  writes TRUE and FALSE and Go true and false; `Str` writes the same.
- SysUtils writes a real with the digits of the value itself, rounded
  once, a tie to even, and with no precision asked the fewest that read
  back, as Go's `strconv` does (P129). Free Pascal rounds an
  approximation of 17 or 18 digits (Grisu) and then rounds that again,
  stops at 15, 17 or 18 digits and writes zeros after them:
  `FloatToStr(0.1 + 0.2)` is `0.3` there, `2.5` with no decimals `3`,
  `1.005` with two `1.01`, and `1e100` in full
  `99999999999999999996700...`. A `Single`, an `Int64` and a `Quad` are
  written as their own values (Free Pascal writes a `Single` through its
  `Extended`: `0.1000000015`). Every digit asked for is written (Free
  Pascal: 18 at most); a precision of 1 is one digit (Free Pascal writes
  two, whatever it is asked); NaN, +Inf and -Inf are spelled as paslang
  and Go spell them (Free Pascal: `Nan`, and its `FormatFloat` of a NaN
  stops with `EInvalidOp`). `FormatFloat` takes the first section for an
  empty one (Free Pascal writes the general form, as its test of an
  empty section is never true) and writes a value that rounds to 0 with
  no sign and no digit for `#`, as `FloatToDecimal` gives it the exponent
  0 (Free Pascal keeps the exponent and the sign from before rounding and
  writes `-0` and `.00`). `Format`'s integers are 64 bits (`%x` of -1 is
  `FFFFFFFFFFFFFFFF`, `%.20x` twenty digits), and a letter that is no
  directive is an `EConvertError`, where Free Pascal writes nothing for
  it, or the text of the directive before it again. A set's bit n is element
  n whatever its range, so `set of 60..140` takes 32 bytes; a list in
  brackets may mix a constant and an integer variable (`[60, n]`),
  which Free Pascal refuses as a type conflict.
- Currency preserves Pascal's useful signed ten-thousandths representation,
  not historical unchecked overflow or binary intermediates. Decimal input
  and wide multiplication/division round once, nearest with ties to even;
  overflow and division by zero raise typed per-G core faults. Typed binary
  floats require explicit conversion. `CurrToStr` preserves all four places
  where needed, including both signed endpoints. Independent rational/IEEE
  oracles specify these results, not FPC's floating-point approximation or
  overflow behavior. The bounded `TFloatRec` retains its explicit 18-digit
  compatibility capacity; exact Currency string formatters have no such cap.
- SysUtils' dates and times (P131) follow Free Pascal 3.3.1's sources
  where they differ from its 3.2.2: 23:59:60, a leap second, is a time
  (the next midnight); an interval before 0 is written with its sign,
  `[hh]` and `[nn]` with two digits; a `#0` separator is none (3.2.2
  ends the text there); a number too long for its field is a bad date
  format, as 3.3.1's `Val` says; `TSystemTime` has the Windows names
  (`wYear` ...); `UniversalToFileDate`, `FileDateToUniversal`,
  `UniversalTimeToLocal`, `LocalTimeToUniversal` and the forms of
  `GetLocalTimeOffset` with a date are 3.3.1's. A year, a month, an
  hour Free Pascal takes as a `Word` value is an `Integer`: a year of
  70000 is no date, where the `Word` made it 4464-1-1 without a word.
  The counts of an interval are 64 bits (3.2.2 wraps them at 2^31 into
  negative numbers); a text has no 255-character limit (3.2.2 cuts it
  there); a letter that is no directive is written as it is (3.2.2
  writes it in capitals, `x` as `X`). The local clock is Go's
  `time.Local`: `TZ` is read, and every date has its own offset and
  daylight saving time (3.2.2 reads `/etc/localtime` alone and applies
  the offset of the day the program started to every date, so a January
  file date in Madrid is an hour off in summer), a moment before 1970 is
  its own day and second (3.2.2 mirrors it about midnight, `-1` as
  1970-01-01 00:00:01), a moment past 2038 is itself (3.2.2 wraps it to
  1902), `UniversalTimeToLocal` and `LocalTimeToUniversal` of one
  argument add the zone's offset to the second (Kolkata's +5:21:10
  before 1942; Free Pascal counts whole minutes), `LocalTimeToUniversal`
  of a time the clock showed twice (the hour a change of summer time
  repeats) is the later moment and of a time it skipped the moment Go's
  `time.Date` gives, 02:30 of the night the clock goes from 02:00 to
  03:00 being the moment the clock then shows 03:30 (1.1.275; it was the
  moment 01:30 showed, an hour earlier), and `GetUniversalTime` fills the
  day of the week too, where 3.2.2 leaves it as it was.
- An exception object is not freed when its handler ends, as Free
  Pascal frees it: the collector takes it back when nothing points to
  it, so a handler may keep it or raise it again with `raise E`.
  `raise;` outside an `except` part raises no object, where Free
  Pascal refuses it (§9).
- A value parameter is the routine's own copy: a change the routine
  makes to the caller's variable some other way (a global passed in,
  through a pointer, through a call) never shows in it (1.0.136; a
  parameter the routine only read followed such a change).
- A real goes into an integer only through `Trunc` or `Round`, also as
  an index, a `for` limit, an `Inc` step of an integer, a `SetLength`
  length, a `case` selector or a condition (1.0.136; its bits were
  taken).
- A hexadecimal literal is the word's bit pattern, so `$8000000000000000`
  and above are negative; a decimal literal above 2^63 - 1 is a compile
  error, and `-9223372036854775808` is written as such.
- A name is declared once where it is, whatever its kinds (a variable
  and a routine, a type and a constant), and the message says where
  the second one is and what the first is: `duplicate identifier Half
  (a routine with the same parameters) at 8:10` (1.1.26, P151),
  `duplicate identifier Count (a variable of the name) at 7:3` (1.1.30,
  P158; a type, a variable and a routine of one name compiled in
  silence). A parameter or a local hides an enclosing routine by name
  (P691). Within that scope a call of the name requires a callable
  value. A function's own name also denotes its result in its body
  and is reserved there for that purpose.
- A name a program declares hides a used unit's of that name, whatever
  the kind of either, as in Free Pascal: a program with SysUtils in its
  `uses` may have a variable `Date`, a constant `EmptyStr`, a type
  `TBytes` or a routine `Trim` of its own, and a routine's variable or
  parameter hides a unit's routine, constant or type inside the routine
  (1.1.30, P158; they were duplicates of the unit's, which made every
  name of a unit a reserved word for its users, and from 1.0.136 a
  program's variable of a unit variable's name was refused). A
  program's routine hides the unit's routines of its name whatever
  their parameters unless it is declared `overload` (1.1.37, P160; one
  of other parameters was always an overload, so `Half(3)` called the
  unit's `Half(Integer)` beside the program's `Half(Double)`).
- When two units a program uses have a name in common, the later one in
  `uses` hides the earlier one's, as in Free Pascal, whatever the kind
  of either (a constant, a variable, a type; of another kind from 1.1.30,
  P158; a routine every routine of its name unless it is declared
  `overload`, from 1.1.37, P160, the same parameters before); a unit's names hide the ones
  of a unit its implementation uses. A unit's name reaches its own
  names, hidden or not: `ua.Twice`, `ua.Count`, `var b: ua.TBox`
  (1.1.13), `x is ua.TSquare`, `x as ua.TShape`, and a type wherever a
  type goes: `SizeOf(ua.TBox)`, `High(ua.TColor)`, `class(ua.TBase)`,
  `class of ua.TShape`, `^ua.TBox`, `on E: ua.EFail` (1.1.30, P158). Two units may each declare a class, an interface,
  a helper or a record of one name: each is the unit's own, in the
  object code too (its table is `vmt_ua_tshape`, its methods
  `p_ua_tshape_name`), and `ua.TShape` and `ub.TShape` are two classes
  (1.1.28, P154; the program did not link, and the two were taken for
  one when their sizes matched). A type is declared once where it is,
  whatever its kind, an alias `T = Integer` and a class reference too;
  a program's own type of a name a unit it uses declares hides the
  unit's, which stays `ua.TPoint` (1.1.29, P155; an alias took the name
  in silence, and a record of the unit's name was refused).
- A map key cannot be a record, a real, a slice, a map or a method value.
- A map is not safe for concurrent writers; the runtime stops the
  program when it catches that (`concurrent map writes`, `concurrent
  map read and map write`, `concurrent map iteration and map write`).
  Any number of routines may read, walk and test a map at once while
  none writes it, as in Go: a read changes nothing in the map (1.1.257).
- A bare `Syscall(...)` statement makes the call and drops its answer
  (1.0.136; it ran whatever call a register happened to hold).
- A routine takes at most 32 parameters. `pas` passes values, so it
  does not start a routine with a `var` parameter.
- `Move(a, b, n)` copies between the two variables named; write
  `Move(p^, q^, n)` to copy through pointers.
- `send` is a keyword, so a routine cannot be named `Send`; the builtin
  `Send(c, v)` is the channel send.
- When the main routine ends, the program waits for every routine it
  started but the background ones (`pas background`, 1.3.17); when all
  of them are asleep and nothing can wake one, it stops with
  `paslang: all routines are asleep: deadlock` (§10).
- The target is GNU/Linux only, kernel 6.13 or newer, amd64 and arm64.
  If `madvise(MADV_GUARD_INSTALL)` fails, the runtime reports the Linux
  error number and running kernel release on standard error and exits with
  status 2. The release is shown as `unknown` if `uname` fails.

## 21. Reserved words

The lexer reserves these words, in any case of letters; none can name
a variable, a type or a routine, and one where a name goes says so:
`sleep is a reserved word, not a name at 5:3`.

The Pascal set: `and array as asm assembler begin case class const
constructor destructor div do downto else end except exit false
finally for function generic halt if implementation in inherited
initialization finalization interface is mod nil not object of or out
procedure program property raise read record repeat set shl shr
specialize string then to true try type unit until uses var virtual
while with xor`, and `break continue`.

Names that other Pascals predeclare and paslang reserves: `integer
boolean new write writeln readln`.

The paslang additions: `pas chan makechan send recv close select map
lock once mutex rwmutex waitgroup cond sleep safe tree heap store json`,
and `package contains` (Delphi's, §2).

The parser also reserves the bit operators `nand nor xnor andnot sar rol ror`
and the declaration words `forward overload override abstract public
private published protected strict operator inline cdecl nostackframe`.
The word `packed` is reserved (§20).

Predefined names are reserved for the language's routines, types and
constants (P634). A declaration such as `var Low: Integer;` produces
`Low is a predefined name of the language`, with its location. Choose
a different identifier that describes what you are declaring, such as
`LowerBound` for `Low`, `ParsedValue` for `Val`, or
`Sample` for a parameter of type `Single`. Changing the case
of a name still gives the same identifier. Each name in a comma-separated
variable, class field or generic record field declaration must be a
valid identifier.

The predefined names include

- the slice words `Append` and `Cap`;
- the ordinal, string, slice, map and memory words `Ord Chr Succ Pred Low
  High Odd SizeOf Length Copy Delete Clear TryGet Default Assigned ExternalAvailable
  SetLength Inc Dec GetMem FreeMem Move FillChar CompareByte IndexByte
  View MemBase MemSize MemEnd`, and Pascal's string words `Pos Insert Concat UpCase LowerCase
  StringOfChar Str Val` (1.1.10), `JsonOf` (§12, 1.1.131),
  `JsonDecode` and `TryJsonDecode` (§12, 1.1.133), and `JsonObject` and
  `JsonArray` (§12, 1.1.235); the options
  of a `json` directive, `omitzero` … `rfc3339`, are words only after
  `json` and stay names;
- the tree, heap and store words (§11): `Rank KeyAt PopLow PopHigh Split
  Join Include Exclude Push Pop StoreOpen StorePut StoreGet StoreDelete
  StoreSync StoreClose StoreAbandon`, and the types `tree`, `heap` and
  `store` are keywords;
- the hash words (§14): `Hex Md5 Sha1 Sha224 Sha256 Sha384 Sha512
  Sha3_224 Sha3_256 Sha3_384 Sha3_512 HmacMd5 HmacSha1 HmacSha224
  HmacSha256 HmacSha384 HmacSha512 Pbkdf2HmacSha1 Pbkdf2HmacSha256
  Crc32 Crc32c Adler32 Fnv1a32 Fnv1a64
  Murmur3 SipHash MerkleRoot MerkleProof MerkleCheck` (the table in §14,
  The algorithms, says what each computes and what it is for), and the
  pieces of a digest (1.1.259): `Md5Begin Md5Update Md5Final` and the
  same for `Sha1 Sha224 Sha256 Sha384 Sha512`, with the type
  `THashState`, and in pieces too (1.2.302): `HmacMd5Begin HmacMd5Update
  HmacMd5Final` and the same for the other five HMACs, `Sha3_224Begin
  Sha3_224Update Sha3_224Final` and the same for the other three sizes,
  with the types `THmacState` and `TSha3State`;
- the calculation set (§15): `Abs Sqr Sqrt Trunc Round Int Frac Floor
  Ceil Min Max Pi Exp Ln LnXP1 Log10 Log2 LogN Power Hypot Fma Ldexp Poly
  Sin Cos Tan Cot Sec Csc ArcSin ArcCos ArcTan ArcTan2 ArcCot ArcSec
  ArcCsc Sinh Cosh Tanh ArcSinh ArcCosh ArcTanh IsNan IsInfinite`;
- the program's, the debugger's and the runtime's words `ParamStr
  ParamCount SrcLine ErrOutput Syscall Amd64 GcCollect HeapStat HeapCheck
  HeapMaskOf DumpLocals Breakpoint BreakCount BreakPC ContinueBreak
  XxHash32 XxHash64 XxHash3 Nanotime Pause GId GCount Gosched Goyield
  ReadyG CanSpin SpinLock SpinUnlock ParkMarked ParkUnlock QSplice QWait
  QWaitBack QWaitFront QWake1 QWakeFirst WaitFd WaitIo WaitMs WaitFront
  WaitPush WaitTake`;
- the network words `NetListen NetAccept NetConnect NetClose NetRead
  NetWrite NetPort` and the RTTI words `PropKind GetPropInt GetPropStr
  SetPropInt SetPropStr SetPropMeth CallProp`;
- Carry's: `Carry CarryOn CarryOff CarryFlip`;
- the rotations and shifts: `RotateLeft RotateRight RotateLeftToCarry
  RotateRightToCarry RotateLeftThroughCarry RotateRightThroughCarry
  ShiftLeft ShiftRight ShiftRightSigned ShiftLeftToCarry
  ShiftRightToCarry ShiftRightSignedToCarry FunnelLeft FunnelRight`;
- the bit words: `IsBitSet SetBit ToggleBit GetBits SetBits PopCount
  LeadingZeros TrailingZeros ReverseBits ByteSwap AtomicSetBit
  AtomicClearBit`;
- the wide arithmetic: `MulHi MulHiS Mul128 DivMod128 AddCarry SubBorrow
  AddOverflow SubOverflow MulOverflow AddSat SubSat`;
- the memory words: `LoadFence StoreFence FullFence Prefetch
  PrefetchWrite CacheLine StoreNT AtomicLoad AtomicStore AtomicExchange
  AtomicAnd AtomicOr AtomicXor AtomicAdd AtomicCas LoadBE16 LoadBE32
  LoadBE64 LoadLE16 LoadLE32 LoadLE64 StoreBE16 StoreBE32 StoreBE64
  StoreLE16 StoreLE32 StoreLE64`;
- the processor's: `CycleCount CycleFreq CpuHas CpuFeatures`;
- the vectors: `V128`, `V256` and every vector word of §3 (`VAdd8` to
  `VSum64`, `VShrS64` included);
- the predefined types and their pointers: `Byte UInt8 Int8 ShortInt
  Word UInt16 Int16 SmallInt UInt32 LongWord DWord Int32 Int64 LongInt
  SizeInt NativeInt PtrInt Cardinal QWord UInt64 Rune Char AnsiChar Real
  Double Extended Single Quad Currency Pointer PChar` and `PByte PUInt8 PInt8 PShortInt
  PWord PUInt16 PInt16 PSmallInt PDWord PLongWord PUInt32 PInt32
  PInteger PInt64 PSingle PDouble PQuad PBoolean PPointer`;
- what the core units export (§16), predefined in every program and
  unit: `Goid NumGoroutine Yield PasReadLn PasReadLnFed PasEof PasIoRetry PasIoDeadline
  PasIoRead PasIoWrite PasNetRead PasNetWrite`, the sync types `TPasMutex
  TPasRWMutex TPasWaitGroup TPasCond TPasOnce` with their `PasMutexLock`
  … `PasOnceDone` routines, pasfmt's `PasFmtReal` … `PasFmtQuad`,
  pashash's `PasHex PasMd5 PasSha1Cpu` … `PasMerkleCheckBase` and
  pastree's `PasTreeNew` … `PasStoreAbandon`, pasjson's JSON words
  (§12) `JsonParse TryJsonParse JsonEncode JsonIndex JsonDefaults
  JsonPretty JsonCanonical JsonClone JsonSet JsonRemove JsonPatch
  JsonMergePatch` (1.1.235) and `JsonReader JsonWriter JsonRead
  TryJsonRead JsonWrite` (1.1.237), its types `TJsonKind` (`jkNull` …
  `jkObject`), `TJsonErrorKind` (`jeSyntax` … `jeIO`), `TJsonOptions`,
  `EJsonError`, `TJsonIter`, `TJsonIndex`, `TJsonHelper`, `TJsonBuild`,
  `TJsonVarItem` and `TJsonBuilder` (1.1.235), `TJsonSource`, `TJsonSink`,
  `TJsonToken` (`jtkEnd` … `jtkEndArray`), `TJsonLevel`, `PJsonOut`,
  `TJsonPlaces`, `TJsonReader` and `TJsonWriter` (1.1.237), the
  writer's `TJsonOut`, `TJsonOutLevel`, `TJsonOutMark`, `TJsonOutPair` and
  `TJsonOutPairs` and the reader's `TJsonIn` and `TJsonKeep`, and its
  `PasJsonIndex` … `PasJsonImage`, `PasJsonOutInit` … `PasJsonOutIntName`
  and `PasJsonInText` … `PasJsonInNameBool` routines, `PasJsonOfConsts`
  (1.1.235) and `PasJsonReadBegin` … `PasJsonWriteUndo` (1.1.237), and pasobject's `TObject`
  with `PasClassName` … `PasUncaught`, and the compiler's `TClass`
  (`class of TObject`), `TVarRec` and its kinds `vtInteger` …
  `vtJson`. A core unit declares its
  own exports; nothing else may, and a unit's implementation types are
  its own (an importer cannot name them, and they are not reserved).

A variable, a constant, a type, a routine, a parameter, a field, a
method, a property or an enumeration member of one of these names is a
compile error that names it, at the name: `Length is a reserved word,
not a name at 5:3`. A unit's `.pi` is not checked for these names when
it loads. The compiler loads only a `.pi` of the format it writes,
`PASLANGI36`, and refuses an older one with the minimum compiler needed to
rebuild it. A type is once in a compilation and in the `.pi` it writes,
however many units' `.pi` bring it in: a type another unit made says that
unit and its number there (1.1.274; a unit's `.pi` held a copy of every
table its unit had read, the core's again in each, and was twice the size
of the one it used, 19 MB for the tenth of a chain of ten units). A routine whose result is a record, a static array or a set
of 32 bytes writes it where its caller says (1.1.213), and one of one to
three words gives it back in registers (1.1.217), which a unit compiled
before did not; the interface carries the operators it declares
(1.1.230), its records' conversions (1.1.233) and its operators of one
operand (1.1.234); the object file beside it keeps the stack maps of its
plain code in a section linked to that code, which the link lays in the
order of the code (1.1.244); a field or a property carries its `json`
directive (1.1.131); a type may be `json`, kind 26 (1.1.124); Currency adds builtin type id 17; scoped members, generic
origin/argument identity and every exported alias remain recorded. All
installed libraries must be rebuilt when this format changes.

`safe` before `program`, `unit`, `procedure`, `function`,
`constructor` or `destructor` (a method's declaration in its class
too) forbids raw pointer work in that code: pointer arithmetic, `Inc`
and `Dec` of a pointer, `p[i]`, views (`PT(q)` of another pointer
type, `^T(q)`, `T(q^)`, `TRec(q)`), `View(p, n)`, `Pointer(n)` and `p^`
of an untyped `Pointer`. It also refuses every form of `GetMem` and
`FreeMem`: raw allocation lets its caller choose a byte count and whether
the collector scans the block. `New` derives both from the pointed-to
type and stays available. `FreeMem` remains a no-op outside `safe` code;
the collector owns the memory. Typed `p^`, `@x`, `nil`, comparisons,
arrays, strings, classes and slices stay. A routine declared inside a
safe one is safe too; a safe unit's `.pi` says so. It costs nothing at
run time.

`WriteLn`, `Write`, `ReadLn`, `New`, `Sleep`, `MakeChan`, `Send`,
`Recv` and `Close` are keywords (above) and are never names.

## 22. Command reference

```
paslangc [options] file.paslang [options]
```

Each compilation takes exactly one `.paslang` source. Options can go
before or after it. An option that takes a value consumes the next
argument even if it starts with a dash. For example,
`paslangc ./-demo.paslang -checkptr -o app` compiles a source whose
name begins with a dash. Use the `./` prefix for such names.

An unknown option or a second source makes the compiler print the
offending option or both paths on standard error and exit with status 1.
It leaves existing outputs intact and creates no files.

| Option | Meaning |
|--------|---------|
| `-o <path>` | output file; a program defaults to `a.out`, a unit to `build/<name>` (`build/a64/<name>` with `-target arm64`) |
| `-c` | compile and assemble only, no link |
| `-trimpath <dir>` | record source names relative to this directory in debug information and runtime diagnostic tables |
| `-build-inputs` | print a SHA-256 checksum list for the build inputs on standard output after a successful build |
| `-warn-import-shadow` | warn when an unqualified routine call selects an indirect import over a name from a directly imported unit; names declaration ownership and qualification. Default and explicitly qualified compilation stay quiet; warnings go to standard error with successful exit status |
| `-warn-case-shadow` | report a local declaration whose spelling differs only in case from the name it hides in an enclosing scope |
| `-checkptr` | check every pointer step and access against its object while the program runs (§6) |
| `-inline <n>` | inline by measure (§5): a plain routine of the unit whose body counts `n` statements and expression nodes or fewer goes in place where it is called; a routine declared `inline` goes in whatever its size; `-inline 0` keeps one copy of every routine and every loop; 40 by default |
| `-inline-trace` | say on the error output why each routine of the unit stays a call |
| `-debug` | the debugger inside the executable (§19): `uses pasdebug`, a call of the debugger at every statement, the tables of the routines, variables and lines; `-inline 0` and no variable in a register; run with `PASLANG_DEBUG=<socket>` and speak to it with `pasdbg <socket>` |
| `-Fl <dir>` | add a search directory for shared libraries at link time, repeatable |
| `-Fu <dir>` | a directory of compiled units, repeatable; units are looked for in these, then in the installed library (`lib/paslang` beside `bin`, `$PASLANG_LIB` first), `build` (`build/a64` before it for arm64), the current directory and the source's; a core unit found in none stops the compile with its name and where it was looked for, and a place that cannot be looked at (`access` failing for another reason than absence) stops it too (1.1.132) |
| `-install <dir>` | compile a package and install its units there |
| `-target amd64`, `-target intel64`, `-target arm64` | the machine to emit for; on amd64 the arm64 output is cross-assembled with `aarch64-linux-gnu-as` and `-ld`, and an arm64 machine uses its own `as` and `ld` |
| `-cpu <set>` | the processor the code is compiled for: `base` (SSE2; `fp` and `asimd` on arm64, runs anywhere), `native` (what the machine compiling has; the default when the target is this machine; an error when it is not the target), `max` (every feature the target names), the x86-64 psABI levels `v2`, `v3`, `v4`, the arm64 steps `v8.1`, `v8.2`, `crypto`, a processor by name (1.1.114, P261) with the features its manufacturer's tables give it, `zen1` to `zen5`, `haswell`, `broadwell`, `skylake`, `skylake-avx512`, `cascadelake`, `cannonlake`, `icelake`, `tigerlake`, `sapphirerapids`, `alderlake`, `cortex-a72`, `cortex-a76`, `neoverse-n1`, `neoverse-v1`, `neoverse-n2`, `neoverse-v2`, `neoverse-n3`, `neoverse-v3` (on Arm's cores the Cryptographic Extension is the chip's choice: `crypto` after the name adds that core's, `-cpu neoverse-v2+crypto`), or names of `CpuHas` joined by `+` (`-cpu v3+sha+pclmul`); `base` is the default when compiling across. The compiler chooses the instructions and the bodies of the words by it and the program tests nothing at run time; on a processor without them it dies with an illegal instruction. On arm64 a program for one of Arm's cores named here zeroes memory by DC ZVA, whose block is the core's (64 bytes, DCZID_EL0), and reads DCZID_EL0 when it starts: on a processor with another block it stops with `paslang: compiled for neoverse-n1, whose DC ZVA zeroes 64 bytes; this processor reads DCZID_EL0 6` instead of clearing past what it was asked to (1.1.123, P273). Every installed unit is built for `base` and for a level (`v3+aes+pclmul` on amd64, x86-64-v3 with AES-NI and PCLMULQDQ since 1.1.291, in the directory `v3`; `v8.2+crypto` on arm64, in a directory of that name; each beside the base build): a program whose `-cpu` has every feature of the level links the level's objects, so the words a unit uses take the program's processor too (1.1.18, P143; a unit took the base kernels whatever the program's `-cpu`). The amd64 compiler prefers current objects in `v3+sha` for the hash and TLS units when the target also has SHA-NI. An optimized object must be at least as recent as its fallback |
| `-tune <name>` | the processor whose costs choose between forms that do the same (1.1.114, P261), read in its manufacturer's latency tables (`docs/ref/asm`): the highest bit set of a word is `63 - lzcnt` on Zen to Zen 3, where `bsr` is 6 operations of latency 4, and `bsr` where it costs no more; a product by a constant is shifts and adds where they cost less than the multiply (1.1.157, P295); a `lea` of a base, an index and a displacement is two `lea`s of two on Intel's Haswell to Cascade Lake, where it takes 3 cycles on one port, and stays whole on AMD's and on Ice Lake and later (1.1.160, P298); on arm64 the address of an element whose size is not a power of two is shifted adds where they cost less than a `madd` (1.1.161, P310); the instructions stay those `-cpu` allows. `-cpu <processor>` and `native` imply their own; `generic` is none; `{$TUNE}` in the code prevails (§2) |
| `--lex` | print the first 41 tokens of the source (number, kind, text, line:column) and stop |
| `-h` | compiler release, concise usage summary, build example, common options and help topics |
| `--help`, `--help <topic>` | complete built-in reference, or one focused section: `flags`, `types`, `lang`, `runtime`, `lib`, `limits`, `examples`; `all` is every section, `index` (or `short`) the summary. An unknown topic reports an error on standard error and exits 1 |
| `-v`, `--version` | version, default target, detected host processor, copyright and license; the first line is `paslangc x.y.z`, followed by `target:` and `processor:` metadata |

With no arguments the compiler prints the same concise summary as `-h`,
starting with `paslangc x.y.z - modern Pascal compiler`, and exits 0.
The release identifier comes from the same version as `-v`. Help and version output is plain text on standard output;
build options without a source file report an error and exit 1.
See the [help guide](HELP.md) for the output and topic contract.

The compiler appends each suffix to the **whole executable name**.
For example, `-o bin/app-1.2` writes `bin/app-1.2.s` (assembly),
`bin/app-1.2.o` (object), `bin/app-1.2.ld` (linker script) and
`bin/app-1.2.link` (linker arguments). A concurrent build of
`bin/app-1.3` has its own files. The compiler rejects executable names
ending in `.s`, `.o`, `.ld` or `.link` to protect those files.

For a bare name or a name prefixed with `./`, the executable stays in
the current directory and its four files go under `build/`. The default
`a.out` therefore has `build/a.out.s`, `build/a.out.o`, `build/a.out.ld`
and `build/a.out.link`. With any other directory the files are beside
the executable.

A unit or a program built with `-c` writes assembly and an object.
A unit also writes its interface. A final `.o`, `.s`, `.paslang` or,
for a unit, `.pi` in the output path is replaced with each of these
suffixes. Other dots stay in the name. For example, `-c -o obj/math.2.o`
on a unit produces `obj/math.2.s`, `obj/math.2.o` and `obj/math.2.pi`.

The program is linked statically, with only the routines it reaches:
every routine sits in a section of its own and the linker drops the
ones nothing names (1.1.1), and so does every global variable and typed
constant, with its entry in the collector's roots (1.1.250, P420), so a
program that uses no tree, hash or map carries none of their code or
data (`hello` is about 114 KB of code on
amd64 and 154 on arm64, where it was 374).

A missing file, a syntax error or a failed assemble or link prints a
message on standard error and exits with a non-zero status. A compile
error names its file and its line and column: `paslangc: two pointers do
not add at 7:13 in src/demo.paslang`; where a name or a token goes, what
it met as well (`tree is a reserved word, not a field's name at 5:5
[tree]`, `a parameter's name expected at 2:13 [1]`), and one the
code generator gives, the line it was compiling (`at line 7`, 1.1.283).

The whole source tree is checked with `make check`: the golden programs
in `testdata/`, the examples of this manual, the network tests, the
stage-2 rebuild of the compiler by itself, and the arm64 build under
qemu. The collector stress check gives each golden program a time
limit, with separate limits for slower cases. If a program times out,
the check logs its last standard output and the wait channel of each
visible Linux thread before stopping the program.

### Reproducible builds

Use `-trimpath <dir>` when compiling a program and each unit from source.
With identical inputs, the same relative source layout and the same
compiler, GNU assembler, linker, target and code-generation options, the
assembly, compiled interfaces, objects and executable are byte-identical
across build directories, times, user IDs and hosts of the same target
architecture. This includes builds with `-debug`. Use a fixed `-cpu`
such as `base` and a fixed tune. `-cpu native` and `-tune native` select
features or costs from the compiling host. Fix the compiled SDK and
other units, including CPU variants. A change in the selected interface
or object, or in a file read by inline assembly, changes the build inputs.

The compiler resolves symlinks before computing the source name and
requires each Pascal source it compiles to be inside the root. Runtime
diagnostics and debug information record the relative name. For
interactive debugging, start from the source root or configure the
debugger's source lookup there. Compile errors still report the input
path passed to the compiler. The generated `.link` recipe records the
actual linker arguments for a local rebuild, one per line. Keep the
object, script and linked units in place. From the original working
directory, use the target linker and preserve each argument as written.
The following Bash commands relink the amd64 example above.

```bash
mapfile -t args < bin/app-1.2.link
ld "${args[@]}"
```

For an arm64 cross-build on amd64 use `aarch64-linux-gnu-ld`.

```bash
paslangc -target amd64 -cpu base -tune generic -trimpath . -build-inputs -o app src/main.paslang > app.sha256
sha256sum --check --strict app.sha256
```

The checksum list names the compiler and tools used by the invocation,
the Pascal source, included text files and interfaces it read, the objects passed to the
linker and the assembler's tracked `.include` and `.incbin` files. For a
dynamic link it includes the startup object, scripts and libraries
reported by GNU ld. Keep
these files stable throughout the build. The list uses absolute paths
to let `sha256sum` find the same files from any directory. File names
that contain a newline in the assembler dependency rule cannot be
reported, because GNU as writes those names without escaping the
newline. The file names in a checksum list can differ across builds.

**Auditing a unit (1.2.376, P561).** Two scripts measure a unit from the
tree, never from memory. `python3 -I scripts/unit_audit.py --gaps` prints,
for every unit of `CORE_UNITS` and `LIB_UNITS`, its lines, the words of its
interface and how many the manual names (`--missing` lists the rest), the
golden programs that use it directly and through other units and on which
machines `make check` runs them, the recipe blocks that exercise it, the
oracle, corpus and model scripts written for it, its bench pairs against
Go, whether a golden program runs it from several routines, its fuzzers
and (with `--registry docs/seed_milestones.py`) its open milestones, then
the units worst first with what each lacks. `python3 -I scripts/mutunit.py
UNIT` is mutation testing of any unit: each mutant (a relation turned, an
operator swapped, a constant off by one, a condition negated, a statement
deleted, a loop bound shortened, a `not` dropped, a Boolean flipped) is
compiled as a unit of its own with the units that depend on it, the golden
programs that use the unit are compiled against them and run, and the
first whose output differs, or that does not compile or end in time,
catches the mutant; the survivors are written with their lines in
`build/mut/UNIT/survivors.txt`, each a hole in the tests or an equivalent
change, which `--live FILE` names with its reason. `--sample N --seed S`
takes that many mutants evenly over the operators, `--routine A,B` the
lines of those routines, `--tests a,b` the programs to run, `--arm64` each
mutant on arm64 too, `--jobs K` that many at once. Run them in the tree as
its owner; every compile runs capped at 4 GB and 120 s. The opening
stores of `Result` and of locals are not mutated (the language clears
them); those of `out` and `var` parameters are, since the caller sees them.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation; with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
