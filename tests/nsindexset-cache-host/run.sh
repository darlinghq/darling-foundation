#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSIndexSet cache, binary search, zero-alloc reverse enum, and mutators.
# Usage: run.sh [scratch-dir]
# Env: NSINDEXSET_M (alternate src/NSIndexSet.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSINDEXSET_M:-$here/../../src/NSIndexSet.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

# Strip #import/#include lines and #warning lines; compile the real implementation against mock.h.
awk '
  /^[[:space:]]*#(import|include|warning) / { next }
  { print }
' "$src" > "$out/indexset_body.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter -Wno-unused-label -Wno-sign-compare \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fblocks \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here/../../src" -o "$out/nsindexset-cache-host" "$here/harness.m" ${OBJC_LIBS:--lobjc -lpthread}
"$out/nsindexset-cache-host"
