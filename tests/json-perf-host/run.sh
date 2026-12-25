#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSJSONSerialization buffered writer and reader leak/bug fixes.
# Usage: run.sh [scratch-dir]
# Env: NSJSON_M (alternate src/NSJSONSerialization.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSJSON_M:-$here/../../src/NSJSONSerialization.m}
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
' "$src" > "$out/nsjson_body.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter -Wno-implicit-fallthrough \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -o "$out/json-perf-host" "$here/harness.m" ${OBJC_LIBS:--lobjc -lm}
"$out/json-perf-host"
