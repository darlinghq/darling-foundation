#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSScanner zero-alloc chunked cursor and overflow fixes.
# Usage: run.sh [scratch-dir]
# Env: NSSCANNER_M (alternate src/NSScanner.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSSCANNER_M:-$here/../../src/NSScanner.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '
  /^[[:space:]]*#(import|include|warning) / { next }
  { print }
' "$src" > "$out/scanner_body.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -o "$out/nsscanner-zeroalloc-host" "$here/harness.m" ${OBJC_LIBS:--lobjc -lpthread -lm}
"$out/nsscanner-zeroalloc-host"
