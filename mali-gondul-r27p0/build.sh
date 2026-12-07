#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Builds the Mali-G52 "gondul" kernel driver r27p0 (mali_gondul.ko) for the factory kernel 4.14.133 of the
# ROCO K706 / QF001 head unit (Unisoc UIS7862s / UMS512), as shipped in carOS as /vendor/mali_gondul_r27p0.ko.
#
#   KERNEL=/path/to/kernel CLANG=/path/to/clang-r353983c BINUTILS=/path/to/aarch64-linux/bin ./build.sh
#
# KERNEL    built kernel tree with Module.symvers (see README.md, "Building")
# CLANG     Android prebuilt clang r353983c; its bin/ holds clang-9
# BINUTILS  directory with aarch64-linux-ld, aarch64-linux-objcopy and the other binutils
# MALI      driver source, default: the mali/ directory next to this script
# OUT       stripped module, default: mali_gondul_r27p0.ko next to this script
#
# Use clang-9 from r353983c, not GCC: the symbol version checksums of the factory kernel only match with this
# compiler. A GCC 8.5 build matched 59 % of them and had a different module_layout.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
MALI=${MALI:-$HERE/mali}
OUT=${OUT:-$HERE/mali_gondul_r27p0.ko}
: "${KERNEL:?set KERNEL to the built kernel tree}"
: "${CLANG:?set CLANG to the clang-r353983c directory}"
: "${BINUTILS:?set BINUTILS to the directory with the aarch64-linux- binutils}"
[ -f "$KERNEL/Module.symvers" ] || { echo "missing: $KERNEL/Module.symvers (build the kernel first)"; exit 1; }
[ -x "$CLANG/bin/clang-9" ] || { echo "missing: $CLANG/bin/clang-9"; exit 1; }
[ -x "$BINUTILS/aarch64-linux-objcopy" ] || { echo "missing: $BINUTILS/aarch64-linux-objcopy"; exit 1; }

export PATH="$CLANG/bin:$BINUTILS:$PATH"

make -j"$(nproc)" -C "$KERNEL" M="$MALI" \
     ARCH=arm64 CC=clang-9 HOSTCC=gcc \
     CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux- \
     KBUILD_EXTRA_SYMBOLS="$KERNEL/Module.symvers" \
     CONFIG_MALI_MIDGARD=m CONFIG_MALI_PLATFORM_NAME=sharkl5Pro \
     KCFLAGS=-Wno-error modules

echo
echo "=== built ==="
ls -l "$MALI/mali_gondul.ko"
modinfo "$MALI/mali_gondul.ko" | grep -E '^(name|version|vermagic|srcversion):'

# --strip-debug shrinks the module from about 17.8 MB to 1.3 MB. The __versions table and the undefined
# symbols stay as they are.
aarch64-linux-objcopy --strip-debug "$MALI/mali_gondul.ko" "$OUT"
echo
echo "=== stripped (as shipped) ==="
ls -l "$OUT"
sha256sum "$OUT"
