#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSRunLoop.m in standard, UBSan, and PowerPC (-fno-blocks) modes.
# Usage: run.sh [scratch-dir]
# Env: NSRUNLOOP_M (alternate NSRunLoop.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSRUNLOOP_M:-$here/../../src/NSRunLoop.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '/^[[:space:]]*#(import|include|warning) / { next } /^@interface _NSRunLoopInfo : NSObject$/ { print "@interface _NSRunLoopInfo : NSObject { NSPort *_port; NSRunLoopMode _mode; }"; next } { print } /^@implementation _NSRunLoopInfo$/ { print "@synthesize port = _port;\n@synthesize mode = _mode;" }' "$src" > "$out/nsrunloop_body.inc"

common_flags=(-Wall -Wextra -Werror -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fconstant-string-class=MockConstString -I"$out" -I"$here")
libs=${OBJC_LIBS:--lobjc -lm -lpthread}

echo "=== standard (-O2 -Wall -Wextra -Werror -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fblocks "${common_flags[@]}" -o "$out/runloop-host" "$here/harness.m" $libs
"$out/runloop-host"

echo "=== ubsan (-O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks "${common_flags[@]}" -o "$out/runloop-host-ubsan" "$here/harness.m" $libs
"$out/runloop-host-ubsan"

echo "=== ppc-style (-O2 -Wall -Wextra -Werror -fno-blocks -DDARLING_NO_LIBDISPATCH=1) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fno-blocks -DDARLING_NO_LIBDISPATCH=1 "${common_flags[@]}" -o "$out/runloop-host-ppc" "$here/harness.m" $libs
"$out/runloop-host-ppc"
