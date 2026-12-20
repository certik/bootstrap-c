# bootstrap-c

A minimal, fast, cross-platform C11 compiler bootstrap chain from a
hand-checkable hexadecimal seed — **884 bytes** on Linux x86_64, **1,625
bytes** on macOS arm64 (+ 256-byte ad-hoc SHA-256 signature), and **2,026
bytes** on Windows x86_64 — to a self-hosting native C11 compiler (`cc1`).

In the spirit of [bootstrappable.org](https://bootstrappable.org) and
[bcompiler](https://github.com/certik/bcompiler).

## Quick start

No C compiler, no root, and no packages are required — only base system tools
(`sh`, `sed`, `xxd`, `dd`, `cat`, `cmp`, `chmod`, `mkdir`; Git Bash / MSYS2 on
Windows):

```sh
sh bootstrap.sh
```

This builds `out/seed0` (or `out/seed0.exe` on Windows) and `out/cc1` in
**~0.25 seconds** on Linux x86_64 (~1.8 s on Windows CI), verifying:
- `cc0 == cc0b` fixpoint + `tests/c0_features.c`
- `tests/cc1_basic.c` (133 tests)
- `cc1 == cc1b` fixpoint

To verify Diverse Double Compiling (DDC) with `clang` — confirming that
clang-built `t_cc`, `cc0`, and clang-started `cc1` fixed-point iteration all
match the hex-bootstrapped binaries bit for bit:

```sh
sh dev/check_with_clang.sh
```

### Using `bootstrap-c` in another project

Add `bootstrap-c` as a git submodule and invoke it with `BOOTSTRAP_FAST=1`
(which performs a single `cc1a -> cc1` recompilation and skips redundant
self-checks):

```sh
BOOTSTRAP_FAST=1 sh bootstrap-c/bootstrap.sh build/boot
build/boot/seed0 build/boot/cc1 -I include -o build/app.bin src/*.c
build/boot/seed0 build/app.bin args...
```

`cc1` emits flat, position-independent native machine-code images run by
`seed0`, which provides six OS-independent host functions (`host_exit`,
`host_read`, `host_write`, `host_open`, `host_close`, `host_alloc`). A larger
compiler (such as [tinyc](https://github.com/certik/mlir)) can be compiled by
`cc1` into a flat image and then emit standalone ELF / Mach-O / PE executables.

## The chain

After `seed0`, the bootstrap consists of **just three C compilers** (`t_cc`,
`cc0`, `cc1`):

```
seed0 (564 B) ─[FC]─> t_cc.c (311 L) ─[T]─> cc0.c + cc0_<arch>.c (1.4k L) ─[C0]─> cc1 (7.1k L) ─[C11]─> any C11 project
```

| Stage | Compiler | Written in | Compiles | Output | Check |
| --- | --- | --- | --- | --- | --- |
| 0 | `stage0/<os-cpu>/loader.hex` + `stage0/<cpu>/kernel.hex` | hand-checked hex | **FC** | `seed0` (runs native images or `t_cc.c`) | exit 111 check |
| 1a | `stage1/t_cc.c` (311 L) | **FC** (`stage1/FC.md`) | **T** | threaded code executed in memory by `seed0` | `clang` twin matches bit for bit |
| 1b | `stage1/cc0.c` (1,262 L) + `cc0_x64.c` (95 L) / `cc0_arm64.c` (113 L) | **T** (`stage1/T.md`) | **C0** | flat native `cc0`, then `cc1a` | `cc0 == cc0b`; `tests/c0_features.c`; `clang` twin matches |
| 2 | `stage2/cc1_*.c` (~6.5k L/arch, ~7.1k L total) | **C0** | **C11** | flat native `cc1` | `tests/cc1_basic.c`; `cc1 == cc1b`; `clang` fixpoint matches |

`seed0` is the only hand-written machine code in the entire chain. **Only the
`.hex` files in `stage0/` are platform-specific and must be audited for every
new platform** (`loader.hex` per OS+CPU, `kernel.hex` per CPU). **Every `.c`
file after `seed0` — including Stage 1 (`t_cc.c`, `cc0.c`) and Stage 2 (`cc1`)
— is OS-independent valid C11 source code** (zero `#ifdef`s in Stage 1,
compiling identically with `clang -fwrapv` and through the bootstrap chain) and
only has to be audited once (with tiny per-CPU emitter files `cc0_<arch>.c` and
`cc1_<arch>.c` shared across OSes on the same CPU, e.g. Linux and Windows
x86_64).

## The four C subsets

1. **FC** (`stage1/FC.md` + `stage1/fc.h`) — *what `t_cc.c` is written in*:
   postfix, explicit-stack C built on 20 single-letter primitives (`a`..`t`).
   Valid C11 via `fc.h`.
2. **T** (`stage1/T.md` + `stage1/t.h`) — *what `cc0.c` and `cc0_<arch>.c` are written in*:
   infix C functions with `long` values, globals, locals, `if`/`else`/`while`,
   `return`, 8 binary operators (`+ - * / & | < ==`), `ld`/`st`/`ldb`/`stb`,
   `S("...")`, and `sys`. Valid C11 via `t.h`.
3. **C0** — *what `cc1` is written in*:
   adds `char`, `int`, `struct`, pointers, 1D arrays, `enum`, `sizeof(type)`,
   casts, hex literals, string/char escapes, `break`/`continue`, postfix
   `++`/`--`, full C operator precedence, and block scoping.
4. **C11** — *what `cc1` compiles*:
   full C11 preprocessor (`#include`, `#if`, `#define`, variadic macros,
   `__VA_OPT__`, hide sets), `unsigned`/`short`/`float`/`double`/`_Bool`,
   `typedef`, `union`, `switch`/`case`, `for`/`do`, function pointers,
   variadic functions (`va_arg`/`va_copy`), struct value pass/return,
   designated & compound initializers, `_Generic`, weak/inline functions, and
   common GNU extensions.

## Layout

```
bootstrap.sh                         builds seed0 -> cc0 -> cc1 (verified)
stage0/
  README.md                          loader / kernel ABI and host-function table
  linux-x86_64/loader.{hex,s}        ELF64 header + loader (320 B)
  macos-arm64/loader.{hex,s}         Mach-O header + loader (1,052 B) + sig.hex (256 B)
  windows-x86_64/loader.{hex,s}      PE32+ header + KERNEL32 imports + loader (1,462 B)
  x86_64/kernel.{hex,s}              x86_64 stage0 kernel (564 B, shared by Linux & Windows)
  arm64/kernel.{hex,s}               aarch64 stage0 kernel (573 B)
stage1/
  t_cc.c, fc.h, FC.md                FC -> T compiler
  cc0.c, cc0_{x64,arm64}.c           T -> C0 native compiler
  t.h, T.md, t_c0.c, host_libc.c     C11 / C0 shims for T and host builds
stage2/
  cc1_*.c                            C0 -> C11 native compiler (x86_64 & arm64)
tests/
  c0_features.{c,expected}           C0 feature test
  cc1_basic.c, cc1_prelude.h         133-test C11 suite
dev/
  mkseed.py, asmlisting.py           regenerate stage0/*/*.hex from *.s
  mkproto.py                         regenerate stage2/cc1_proto.c
  build_cc1_host.sh                  build cc1 directly with clang
  check_with_clang.sh                full DDC verification against clang
```
