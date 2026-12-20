#!/bin/sh
# Development aid (needs clang): diverse double compiling (DDC) of every C stage.
#
# t_cc.c, cc0.c + cc0_<arch>.c, and cc1_*.c are all valid C11 (with stage1/fc.h,
# stage1/t.h, or stage1/host_libc.c), so clang can compile every stage directly.
# Verifies that clang-built t_cc, cc0, and clang-started cc1 fixed-point
# iteration (cc1_host -> cc1_ref1 -> cc1_ref2) all match the hex-bootstrapped
# outputs in OUTDIR bit for bit. Run bootstrap.sh first.
set -eu
B=$(cd "$(dirname "$0")/.." && pwd)
O=${1:-$B/out}
C=$O/clang
S=$B/stage1
CC=${CC:-clang}
mkdir -p "$C"

UNAME_S=$(uname -s)
UNAME_M=$(uname -m)
SEED="$O/seed0"
case "$UNAME_S:$UNAME_M" in
    Darwin:arm64)
        CC0_ARCH=cc0_arm64.c
        ;;
    Linux:x86_64)
        CC0_ARCH=cc0_x64.c
        ;;
    *)
        printf 'unsupported platform %s/%s\n' "$UNAME_S" "$UNAME_M" >&2
        exit 1
        ;;
esac

CFLAGS="-std=c11 -w -O1 -fwrapv"
"$CC" $CFLAGS -o "$C/t_cc" "$S/t_cc.c"
"$CC" $CFLAGS -I "$S" -o "$C/cc0" "$O/cc0_all.c"

"$C/t_cc" "$O/cc0_all.c" < "$O/cc0_self.c" | cmp - "$O/cc0"
echo "clang-built t_cc produces the same native cc0 as seed0 + t_cc.c: ok"
"$C/t_cc" "$O/cc0_all.c" < "$O/cc1_all.c" | cmp - "$O/cc1a"
echo "clang-built t_cc produces the same cc1a as seed0 + t_cc.c: ok"
"$C/cc0" < "$O/cc0_self.c" | cmp - "$O/cc0"
echo "clang-built cc0 ($CC0_ARCH) produces the same native cc0: ok"
"$C/cc0" < "$O/cc1_all.c" | cmp - "$O/cc1a"
echo "clang-built cc0 ($CC0_ARCH) produces the same cc1a: ok"

CC="$CC" "$B/dev/build_cc1_host.sh" "$C/cc1_host"
"$C/cc1_host" -o "$C/cc1_ref1" "$O/cc1_all.c"
"$SEED" "$C/cc1_ref1" -o "$C/cc1_ref2" "$O/cc1_all.c"
cmp "$C/cc1_ref1" "$C/cc1_ref2"
cmp "$C/cc1_ref2" "$O/cc1"
echo "clang-started cc1 fixed-point (cc1_ref1 == cc1_ref2) matches bootstrapped cc1 bit for bit: ok"
