#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSUserDefaults objectForKey: leak fix, dispatch_sync removal,
# stringArrayForKey: stack buffers, dictionaryRepresentation nil safety,
# setVolatileDomain:, and atomic-list setPersistentDomain:.
# Usage: run.sh [scratch-dir]
# Env: NSUSERDEFAULTS_M (alternate source path, e.g. /tmp/claude/NSUserDefaults.orig.m).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSUSERDEFAULTS_M:-$here/../../src/NSUserDefaults.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

extract() {
    local noblocks=$1 dest=$2
    awk -v nb="$noblocks" '
      /^#define STACK_BUFFER_SIZE/ { print; next }
      /^static (void|BOOL) _applyPersistentDomain\(/ { h=1 }
      h { print; if (/^}$/) h=0; next }
      /^#if __BLOCKS__/ { inblk=1; next }
      /^#else$/ { if (inblk) inblk=2; next }
      /^#endif/ { inblk=0; next }
      inblk == 1 && nb == 1 { next }
      inblk == 2 && nb == 0 { next }
      /^- \(id\) _volatileObjectForKey:/ { m=1 }
      /^- \(id\)objectForKey:\(NSString \*\)key$/ { m=1 }
      /^- \(NSArray \*\)stringArrayForKey:/ { m=1 }
      /^- \(NSDictionary \*\)dictionaryRepresentation/ { m=1 }
      /^- \(void\) _addValues:/ { m=1 }
      /^- \(void\) setVolatileDomain:/ { m=1 }
      /^- \(void\) setPersistentDomain:/ { m=1 }
      m { print; if (/^}$/) m=0 }
    ' "$src" > "$dest"
}

run_mode() {
    local label=$1 nb=$2
    extract "$nb" "$out/ud-methods.inc"
    # shellcheck disable=SC2086
    ${CC:-clang} -O2 -Wall -Wno-unused-function -Wno-objc-root-class \
      -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fblocks \
      -fconstant-string-class=MockConstString \
      -I"$out" -o "$out/nsuserdefaults-fast-host-$label" "$here/harness.m" ${OBJC_LIBS:--lobjc}
    echo "=== mode: $label ==="
    "$out/nsuserdefaults-fast-host-$label"
}

run_mode blocks 0
run_mode noblocks 1
