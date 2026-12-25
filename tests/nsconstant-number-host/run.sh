#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSConstantNumbers.m and NSNumber.m zero-alloc & bug fixes.
# Usage: run.sh [scratch-dir]
# Env: NSCONST_M, NSNUM_M (alternate source paths).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src_dir="$here/../../src"
nsconst=${NSCONST_M:-$src_dir/NSConstantNumbers.m}
nsnum=${NSNUM_M:-$src_dir/NSNumber.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$nsconst" > "$out/nsconst_body.inc"
awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$nsnum" > "$out/nsnumber_body.inc"
awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$src_dir/NSNumberCompareInternal.h" > "$out/NSNumberCompareInternal.h"

echo "=== standard (-O2 -Wall -Wextra) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -I"$src_dir" -o "$out/nsconst-num-host" "$here/harness.m" \
  ${OBJC_LIBS:--lobjc -lm -lpthread}
"$out/nsconst-num-host"

echo "=== ubsan (-O1 -g -fsanitize=undefined -fno-sanitize-recover=all) ==="
# shellcheck disable=SC2086
${CC:-clang} -O1 -g -fsanitize=undefined -fno-sanitize-recover=all \
  -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -I"$src_dir" -o "$out/nsconst-num-host-ubsan" "$here/harness.m" \
  ${OBJC_LIBS:--lobjc -lm -lpthread}
"$out/nsconst-num-host-ubsan"
