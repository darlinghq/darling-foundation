#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/kvc-struct-value-size-host.sh [OBJC_PREFIX]   (a GNUstep-ABI libobjc2 with include/ and lib/).
# Runs the struct setters of NSKeyValueAccessor.m, cut from the source, on the host under AddressSanitizer.
# Environment: CC (default clang), OBJC_RUNTIME (default gnustep-1.9), OBJC_LIBS (default "-lobjc -lpthread"), SRC_DIR
# (another copy of src/, to check the test fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${SRC_DIR:-$root/src}
prefix_flags=()
[ $# -ge 1 ] && prefix_flags=(-I"$1/include" -L"$1/lib")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

awk '/^#define TYPE_TO_IMP/ || /^#pragma mark _NSSetXXXValueForKey(WithMethod|InIvar) static functions$/ {on = 1}
    /^@implementation NSKeyValueIvarSetter$/ || /^#undef DEFINE_SET_WITH_METHOD$/ {on = 0}
    on {print} /^ *\*\/$/ {on = 0}' "$src/NSKeyValueAccessor.m" >"$temp/setters.inc"
grep -q '^static void _NSSetStructValueForKeyInIvar' "$temp/setters.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -g -fsanitize=address -x objective-c -fobjc-runtime="${OBJC_RUNTIME:-gnustep-1.9}" -fno-objc-arc \
    -Wall -Wno-objc-root-class -Wno-unused-function -DSETTERS_INC="\"$temp/setters.inc\"" "${prefix_flags[@]}" \
    "$root/tests/kvc-struct-value-size-host.m" ${OBJC_LIBS:--lobjc -lpthread} -o "$temp/setters"
ASAN_OPTIONS=detect_leaks=0 "$temp/setters"
