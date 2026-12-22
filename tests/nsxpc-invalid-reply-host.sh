#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/nsxpc-invalid-reply-host.sh [OBJC_PREFIX]   (a GNUstep-ABI libobjc2 with include/ and lib/).
# Runs -_decodeAndInvokeReplyBlockWithEvent:sequence:replyInfo: from src/NSXPCConnection.m on the host against mock
# classes; see nsxpc-invalid-reply-host.m. Environment: CC (default clang), OBJC_RUNTIME (default gnustep-1.9),
# OBJC_LIBS (default "-lobjc -lpthread"), CONNECTION_M (another copy of NSXPCConnection.m, to check the test fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${CONNECTION_M:-$root/src/NSXPCConnection.m}
prefix_flags=()
[ $# -ge 1 ] && prefix_flags=(-I"$1/include" -L"$1/lib")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

awk '/^static void __NSXPCCONNECTION_IS_CALLING_OUT_TO_(ERROR|REPLY)_BLOCK__\(/ {on=1; found++}
     /^- \(void\)_decodeAndInvokeReplyBlockWithEvent:/ {on=1; method=1; found++; print "@implementation NSXPCConnection (Reply)"}
     on {print} on && /^}/ {on=0; if (method) print "@end"; method=0} END {exit found != 3}' "$src" >"$temp/methods.inc" ||
    { echo "FAIL: reply code not found in $src; update $0" >&2; exit 1; }

# shellcheck disable=SC2086
${CC:-clang} -x objective-c -fobjc-runtime="${OBJC_RUNTIME:-gnustep-1.9}" -fno-objc-arc -fblocks -fexceptions \
    -fobjc-exceptions -Wall -Wno-objc-root-class -DMETHODS_INC="\"$temp/methods.inc\"" \
    "${prefix_flags[@]}" "$root/tests/nsxpc-invalid-reply-host.m" ${OBJC_LIBS:--lobjc -lpthread} -o "$temp/reply"
"$temp/reply"
