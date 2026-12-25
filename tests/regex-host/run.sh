#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSRegularExpression.m compiled against real system ICU.
# Usage: run.sh [scratch-dir]
# Env: NSREGEX_M (alternate NSRegularExpression.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSREGEX_M:-$here/../../src/NSRegularExpression.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$src" > "$out/nsregex_body.inc"

echo "=== standard (-O2 -Wall -Wextra) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fblocks \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -o "$out/regex-host" "$here/harness.m" \
  ${OBJC_LIBS:--lobjc -licui18n -licuuc -lm -lpthread}
"$out/regex-host"

echo "=== ubsan (-O1 -g -fsanitize=undefined -fno-sanitize-recover=all) ==="
# shellcheck disable=SC2086
${CC:-clang} -O1 -g -fsanitize=undefined -fno-sanitize-recover=all \
  -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fblocks \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -o "$out/regex-host-ubsan" "$here/harness.m" \
  ${OBJC_LIBS:--lobjc -licui18n -licuuc -lm -lpthread}
"$out/regex-host-ubsan"
