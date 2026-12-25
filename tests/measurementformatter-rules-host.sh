#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/measurementformatter-rules-host.sh [ICU_SOURCES]   (darling-icu's icuSources directory, for
# unicode/uameasureformat.h; by default that of the sibling submodule).
# Checks src/NSMeasurementFormatterRules.h on the host, and that each unit it lists is a class property of
# include/Foundation/NSUnit.h and has the ICU unit that src/NSUnitDimensions.m archives it with. Environment: CC (default cc), SRC_DIR (another copy of src, to check the test
# fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
icu=${1:-$root/../icu/icuSources}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

${CC:-cc} -std=gnu99 -Wall -Werror -I"${SRC_DIR:-$root/src}" -I"$icu/common" -I"$icu/i18n" \
    "$root/tests/measurementformatter-rules-host.c" -lm -o "$temp/rules"
"$temp/rules" >"$temp/out" || { grep FAIL "$temp/out" >&2; exit 1; }

awk '/^@interface/ {class=$2} /^@property \(class/ {name=$NF; gsub(/[*;]/, "", name); print "unit", class, name}' \
    "$root/include/Foundation/NSUnit.h" | sort >"$temp/declared"
undeclared=$(awk '$1 == "id" {print "unit", $2, $3}' "$temp/out" | sort -u | comm -23 - "$temp/declared")
[ -z "$undeclared" ] || { printf 'FAIL: not declared in NSUnit.h:\n%s\n' "$undeclared" >&2; exit 1; }

# The archive ids are ICU's unit numbers.
grep -o '{ "NSUnit[A-Za-z]*", "[A-Za-z0-9]*", [0-9]* }' "$root/src/NSUnitDimensions.m" |
    tr -d '{}",' | awk '{print "id", $1, $2, $3}' | sort >"$temp/ids"
[ -s "$temp/ids" ] || { echo "FAIL: no archive ids in NSUnitDimensions.m" >&2; exit 1; }
# every archived unit is listed, with that number; a second kilocalories row is food calories
missing=$(comm -13 <(grep '^id ' "$temp/out" | sort) "$temp/ids")
[ -z "$missing" ] || { printf 'FAIL: differs from the archive ids:\n%s\n' "$missing" >&2; exit 1; }
