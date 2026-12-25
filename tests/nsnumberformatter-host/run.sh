#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Host unit test for NSNumberFormatter.m in standard, UBSan, and non-blocks modes,
# plus baseline failure check against a3a4c390f.
# Usage: run.sh [scratch-dir]
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src=${NSNUMBERFORMATTER_M:-$here/../../src/NSNumberFormatter.m}
if [ $# -ge 1 ]; then
    out=$1
    mkdir -p "$out"
else
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
fi

awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$src" > "$out/nsnumberformatter_body.inc"

common_flags=(-Wall -Wextra -Werror -Wno-unused-function -Wno-objc-root-class -Wno-unused-parameter -Wno-deprecated-objc-isa-usage -fobjc-runtime="${OBJC_RUNTIME:-gcc}" -fno-objc-arc -fobjc-exceptions -fexceptions -fconstant-string-class=MockConstString -I"$out" -I"$here")
libs=${OBJC_LIBS:--lobjc -lm}

echo "=== standard (-O2 -Wall -Wextra -Werror -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fblocks "${common_flags[@]}" -o "$out/nsnumberformatter-host" "$here/harness.m" $libs
"$out/nsnumberformatter-host"

echo "=== ubsan (-O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks) ==="
# shellcheck disable=SC2086
${CC:-clang} -O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks "${common_flags[@]}" -o "$out/nsnumberformatter-host-ubsan" "$here/harness.m" $libs
"$out/nsnumberformatter-host-ubsan"

echo "=== no-blocks (-O2 -Wall -Wextra -Werror -fno-blocks -DDARLING_NO_LIBDISPATCH=1) ==="
# shellcheck disable=SC2086
${CC:-clang} -O2 -fno-blocks -DDARLING_NO_LIBDISPATCH=1 "${common_flags[@]}" -o "$out/nsnumberformatter-host-noblocks" "$here/harness.m" $libs
"$out/nsnumberformatter-host-noblocks"

if [ "${CHECK_BASELINE:-1}" = "1" ] && [ -z "${NSNUMBERFORMATTER_M:-}" ]; then
    echo "=== baseline check (a3a4c390f) ==="
    if git -C "$here/../.." show a3a4c390f:src/NSNumberFormatter.m > "$out/baseline.m" 2>/dev/null; then
        awk '/^[[:space:]]*#(import|include|warning) / { next } { print }' "$out/baseline.m" > "$out/nsnumberformatter_body.inc"
        if ${CC:-clang} -O2 -fblocks "${common_flags[@]}" -o "$out/nsnumberformatter-baseline" "$here/harness.m" $libs 2>/dev/null; then
            set +e
            "$out/nsnumberformatter-baseline"
            brc=$?
            set -e
            echo "baseline rc=$brc"
            if [ "$brc" -eq 0 ]; then
                echo "ERROR: baseline unexpectedly passed"
                exit 1
            fi
        else
            echo "baseline failed to compile (expected if missing guards)"
        fi
    else
        echo "ERROR: baseline git show unavailable (set CHECK_BASELINE=0 to skip)"
        exit 1
    fi
fi
