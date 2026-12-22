#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/nsvalue-struct-getters-host.sh [OBJC_PREFIX]   (a GNUstep-ABI libobjc2 with include/ and lib/).
# Runs NSValue's typed getters, cut from NSValue.m, NSRange.m and NSDataCompletions.m, on the host under AddressSanitizer.
# Environment: CC (default clang), OBJC_RUNTIME (default gnustep-1.9), OBJC_LIBS (default "-lobjc -lpthread"), SRC_DIR
# (another copy of src/, to check the test fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${SRC_DIR:-$root/src}
prefix_flags=()
[ $# -ge 1 ] && prefix_flags=(-I"$1/include" -L"$1/lib")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

# the helper, where there is one, then the eleven getters
names='range|rect|size|point|CGPoint|CGRect|CGSize|CGAffineTransform|edgeInsets|pointer|nonretainedObject'
awk -v getter="^- [(][^)]*[)]($names)Value\$" '/^void _NSGetStructValue/ || $0 ~ getter {on = 1}
    on {print} on && /^}/ {on = 0}' "$src/NSValue.m" "$src/NSRange.m" "$src/NSDataCompletions.m" >"$temp/getters.m"
[ "$(grep -c '^- ' "$temp/getters.m")" = 11 ]
awk '/^void/ {helper = 1} helper {print} helper && /^}/ {exit}' "$temp/getters.m" >"$temp/helper.inc"
awk '/^- / {on = 1} on {print} on && /^}/ {on = 0}' "$temp/getters.m" >"$temp/getters.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -g -fsanitize=address -x objective-c -fobjc-runtime="${OBJC_RUNTIME:-gnustep-1.9}" -fno-objc-arc \
    -Wall -Wno-objc-root-class -DHELPER_INC="\"$temp/helper.inc\"" -DGETTERS_INC="\"$temp/getters.inc\"" \
    "${prefix_flags[@]}" "$root/tests/nsvalue-struct-getters-host.m" ${OBJC_LIBS:--lobjc -lpthread} -o "$temp/getters"
ASAN_OPTIONS=detect_leaks=0 "$temp/getters"
