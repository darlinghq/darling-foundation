#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSUUID.m in standard, UBSan, and non-blocks modes.
# Usage: run.sh [scratch-dir]
# Env: NSUUID_M (alternate NSUUID.m path).
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSUUID_M:-$here/../../src/NSUUID.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$src" > "$out/nsuuid_body.inc"

common_flags=(-Wall -Wextra -Werror -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter -Wno-deprecated-objc-isa-usage -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fconstant-string-class=MockConstString -I"$out" -I"$here")
libs=${OBJC_LIBS:--lobjc -lm -lpthread}

echo "=== standard (-O2 -Wall -Wextra -Werror -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fblocks "${common_flags[@]}" -o "$out/nsuuid-host" "$here/harness.m" $libs
"$out/nsuuid-host"

echo "=== ubsan (-O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks "${common_flags[@]}" -o "$out/nsuuid-host-ubsan" "$here/harness.m" $libs
"$out/nsuuid-host-ubsan"

echo "=== no-blocks (-O2 -Wall -Wextra -Werror -fno-blocks -DDARLING_NO_LIBDISPATCH=1) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fno-blocks -DDARLING_NO_LIBDISPATCH=1 "${common_flags[@]}" -o "$out/nsuuid-host-noblocks" "$here/harness.m" $libs
"$out/nsuuid-host-noblocks"
