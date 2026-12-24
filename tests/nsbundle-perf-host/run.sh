#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSBundle cache, ownership, NULL guards, and principalClass fixes.
# Usage: run.sh [scratch-dir]
# Env: NSBUNDLE_M (alternate src/NSBundle.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSBUNDLE_M:-$here/../../src/NSBundle.m}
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
' "$src" > "$out/nsbundle_body.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wextra -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -I"$here" -o "$out/nsbundle-perf-host" "$here/harness.m" ${OBJC_LIBS:--lobjc}
"$out/nsbundle-perf-host"
