#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for lazy NSFileAttributes extracted from src/NSFileAttributes.m.
# Usage: nsfileattributes-lazy-host.sh [scratch-dir]
# Env: CC (default clang), OBJC_RUNTIME (default gcc), OBJC_LIBS (default "-lobjc -lpthread"),
#      NSFILEATTRS_M (alternate src/NSFileAttributes.m path, e.g. origin/master).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSFILEATTRS_M:-$here/../src/NSFileAttributes.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '
  /^static NSString \*fileTypeForMode\(/ { on=1 }
  /^@implementation NSFileAttributes$/ { on=1; found=1 }
  on { print }
  END { exit !found }
' "$src" > "$out/fileattrs-cut.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wno-unused-function -Wno-objc-root-class \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions \
  -D__APPLE__ -I"$out" -o "$out/nsfileattributes-lazy-host" \
  "$here/nsfileattributes-lazy-host.m" ${OBJC_LIBS:--lobjc -lpthread}
"$out/nsfileattributes-lazy-host"
