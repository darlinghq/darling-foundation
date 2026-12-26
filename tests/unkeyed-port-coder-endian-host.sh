#!/usr/bin/env bash
# Extracts encodeInteger/decodeInteger (and encodeShort/decodeShort when present)
# from src/NSUnkeyedPortCoder.m and compiles them in plain C against both
# little-endian and simulated big-endian scalar layouts.
# Usage: tests/unkeyed-port-coder-endian-host.sh
# Env: CC (default cc), NSUNKEYEDPORTCODER_M (alternate source file for pre-fix checks).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${NSUNKEYEDPORTCODER_M:-$root/src/NSUnkeyedPortCoder.m}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

extract_fn() {
    local name=$1
    awk -v head="static void ${name}(" '
        index($0, head) == 1 { on = 1; found = 1 }
        on {
            if ($0 ~ /\[NSException raise:/) {
                print "        TEST_RAISE_INVALID_ARG();"
            } else {
                print
            }
        }
        on && /^}/ { on = 0 }
        END { exit !(found && !on) }
    ' "$src"
}

{
    extract_fn encodeInteger
    extract_fn decodeInteger
} >"$temp/codec.inc"

short_flags=()
if grep -q '^static void encodeShort(' "$src"; then
    {
        extract_fn encodeShort
        extract_fn decodeShort
    } >>"$temp/codec.inc"
    short_flags=(-DHAS_SHORT_CODEC=1)
fi

if grep -q '^#ifndef NSUNKEYED_PORT_CODER_BIG_ENDIAN' "$src"; then
    awk '/^#ifndef NSUNKEYED_PORT_CODER_BIG_ENDIAN/ { on = 1; d = 0 }
         on { print; if ($0 ~ /^#if/) d++; else if ($0 ~ /^#endif/) { d--; if (d == 0) on = 0 } }' "$src" >"$temp/endian.inc"
    printf '#include "%s/endian.inc"\n_Static_assert(NSUNKEYED_PORT_CODER_BIG_ENDIAN == WANT_BE, "endian macro");\n' "$temp" >"$temp/endian-check.c"
    ${CC:-cc} -std=gnu11 -fsyntax-only -U__BIG_ENDIAN__ -U__BYTE_ORDER__ -D__BYTE_ORDER__=1234 -D__ORDER_BIG_ENDIAN__=4321 -DWANT_BE=0 "$temp/endian-check.c"
    ${CC:-cc} -std=gnu11 -fsyntax-only -D__BIG_ENDIAN__=1 -DWANT_BE=1 "$temp/endian-check.c"
    ${CC:-cc} -std=gnu11 -fsyntax-only -U__BIG_ENDIAN__ -U__BYTE_ORDER__ -D__BYTE_ORDER__=4321 -D__ORDER_BIG_ENDIAN__=4321 -DWANT_BE=1 "$temp/endian-check.c"
fi

common=(-std=gnu11 -O2 -g -Wall -Wextra -Werror -DCODEC_INC="\"$temp/codec.inc\"" "${short_flags[@]+"${short_flags[@]}"}")

echo "=== little-endian ==="
${CC:-cc} "${common[@]}" -DTEST_BIG_ENDIAN=0 -DNSUNKEYED_PORT_CODER_BIG_ENDIAN=0 \
    "$root/tests/unkeyed-port-coder-endian-host.c" -o "$temp/test-le"
"$temp/test-le"

echo "=== simulated big-endian ==="
${CC:-cc} "${common[@]}" -DTEST_BIG_ENDIAN=1 -DNSUNKEYED_PORT_CODER_BIG_ENDIAN=1 \
    "$root/tests/unkeyed-port-coder-endian-host.c" -o "$temp/test-be"
"$temp/test-be"
