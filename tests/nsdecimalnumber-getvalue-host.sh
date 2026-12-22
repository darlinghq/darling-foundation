#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/nsdecimalnumber-getvalue-host.sh [OBJC_PREFIX]   (a GNUstep-ABI libobjc2 with include/ and lib/).
# Runs -[NSDecimalNumber getValue:], cut from the source, on the host against a mock -doubleValue. Environment: CC
# (default clang), OBJC_RUNTIME (default gnustep-1.9), OBJC_LIBS (default "-lobjc -lpthread"), SRC_DIR (another copy of
# src/, to check the test fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${SRC_DIR:-$root/src}
prefix_flags=()
[ $# -ge 1 ] && prefix_flags=(-I"$1/include" -L"$1/lib")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

awk '/^@implementation NSDecimalNumber$/ {inside = 1}
    inside && /^- \(void\)getValue:/ {on = 1}
    on {print} on && /^}/ {exit}' "$src/NSDecimalNumber.m" >"$temp/getvalue.inc"
grep -q '^- (void)getValue:' "$temp/getvalue.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -x objective-c -fobjc-runtime="${OBJC_RUNTIME:-gnustep-1.9}" -fno-objc-arc -Wall -Wno-objc-root-class \
    -DGETVALUE_INC="\"$temp/getvalue.inc\"" "${prefix_flags[@]}" \
    "$root/tests/nsdecimalnumber-getvalue-host.m" ${OBJC_LIBS:--lobjc -lpthread} -o "$temp/getvalue"
"$temp/getvalue"
