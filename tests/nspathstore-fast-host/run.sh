#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSPathStore2 lazy _components and NSPathUtilities stack buffers.
# Usage: run.sh [scratch-dir]
# Env: CC (default clang), OBJC_RUNTIME (default gcc), OBJC_LIBS (default "-lobjc -lpthread"),
#      NSPATHSTORE_M, NSPATHUTILS_M (alternate paths, e.g. origin/master).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ps_src=${NSPATHSTORE_M:-$here/../../src/NSPathStore.m}
psh_src=${NSPATHSTORE_H:-$here/../../src/NSPathStore.h}
pu_src=${NSPATHUTILS_M:-$here/../../src/NSPathUtilities.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

: > "$out/shared-helpers.inc"
: > "$out/pathstore-helpers.inc"
: > "$out/pathstore-methods.inc"
: > "$out/pathutils-helpers.inc"
: > "$out/pathutils-methods.inc"

awk '
  /^static (inline unichar \*_acquireUnicharBuf|NSString \*_NSPathStoreFromIndex|NSString \*_NSAbbreviateWithTildeInPath|inline BOOL _isBarredInPathExtension|inline NSRange _pathExtensionRange)\(/ { fn=1 }
  fn { print; if (/^}$/) fn=0 }
' "$psh_src" > "$out/shared-helpers.inc"

awk '
  /^static const NSUInteger kPathStack/ { print; next }
  /^static (NSUInteger _normalizePathChars|id \*_growPathComponentBuf)\(/ { fn=1 }
  fn { print; if (/^}$/) fn=0; next }
  /^@implementation NSPathStore2$/ { in_ps=1; next }
  /^@end$/ { in_ps=0; m=0; next }
  in_ps && /^[+-] \(/ {
    m=1
    if ($0 ~ /_allocPathStoreWithCharacters:|pathWithComponents:|pathStoreWithCharacters:|stringByAppendingPathExtension:|stringByAppendingPathComponent:|stringByDeletingLastPathComponent|lastPathComponent|pathComponents|isEqualToString:|dealloc|length|characterAtIndex:|getCharacters:/) count++
    else m=0
  }
  in_ps && m { print > meth_out }
  m && /^}$/ { m=0 }
  END { if (count != 13) exit 1 }
' meth_out="$out/pathstore-methods.inc" "$ps_src" > "$out/pathstore-helpers.inc"

awk '
  /^static const NSUInteger kPathUtilStackChars/ { print; next }
  /^@implementation NSString \(NSStringPathExtensions\)/ { in_pu=1; next }
  /^@end$/ { in_pu=0; m=0; next }
  in_pu && /^- \(/ {
    m=1
    if ($0 ~ /pathComponents|stringByDeletingLastPathComponent|stringByAppendingPathComponent:|pathExtension|stringByDeletingPathExtension|stringByAppendingPathExtension:|stringByAbbreviatingWithTildeInPath/) count++
    else m=0
  }
  in_pu && m { print > meth_out }
  m && /^}$/ { m=0 }
  END { if (count != 7) exit 1 }
' meth_out="$out/pathutils-methods.inc" "$pu_src" > "$out/pathutils-helpers.inc"

# shellcheck disable=SC2086
${CC:-clang} -O2 -Wall -Wno-unused-function -Wno-objc-root-class \
  -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions \
  -fconstant-string-class=MockConstString \
  -I"$out" -o "$out/nspathstore-fast-host" "$here/harness.m" ${OBJC_LIBS:--lobjc -lpthread}
"$out/nspathstore-fast-host"
