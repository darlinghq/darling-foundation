#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for indexed NSNotificationCenter dispatch and removal.
# Usage: run.sh [scratch-dir]
# Env: CC (default clang), OBJC_RUNTIME (default gcc), OBJC_LIBS (default "-lobjc -lpthread"),
#      NSNOTIFICATIONCENTER_M (alternate src/NSNotificationCenter.m, e.g. origin/master).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSNOTIFICATIONCENTER_M:-$here/../../src/NSNotificationCenter.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

grep -v -E '^#(include|import)' "$src" > "$out/source.inc"
grep -q '^@implementation NSNotificationCenter$' "$out/source.inc" ||
    { echo "FAIL: no @implementation NSNotificationCenter in $src" >&2; exit 1; }

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wno-objc-root-class -Wno-unused-function -Wno-#warnings -Wno-incomplete-implementation \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fblocks \
  -fconstant-string-class=MockConstString -I"$out" \
  -o "$out/notification-center-index-host" "$here/harness.m" ${OBJC_LIBS:--lobjc -lpthread}
"$out/notification-center-index-host"
