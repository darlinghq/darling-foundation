#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/foundation-sdk-import-host.sh SDK
# Compiles users of Foundation and CoreServices with the SDK alone, with no -I into the Darling tree, on the host
# (syntax only), for every architecture Darling builds. SDK is a MacOSX.sdk whose Foundation.framework holds the
# headers under test. CC defaults to clang.
set -uo pipefail
sdk=${1:?usage: $0 SDK}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
failures=0
cs='#import <CoreServices/CoreServices.h>'

# check NAME LANGUAGE FLAGS LINE...
check() {
    local name="$target $2 $1" lang=$2 flags=$3 use='AEDesc desc; return sizeof(desc) == 0;'
    shift 3
    case $lang in objective-c*) use='AEDesc desc; NSAppleEventDescriptor *d = nil; return sizeof(desc) && !d;' ;; esac
    printf '%s\n' "$@" "int main(void) { $use }" >"$temp/t"
    # shellcheck disable=SC2086
    if ${CC:-clang} -x "$lang" -target "$target" -isysroot "$sdk" -fsyntax-only -fmodules-cache-path="$temp/cache" \
        -Wno-nullability-completeness $flags "$temp/t" 2>"$temp/err"; then
        echo "PASS $name"
    else
        echo "FAIL $name"
        grep -m2 'error: ' "$temp/err"
        failures=$((failures + 1))
    fi
}

for target in i386-apple-darwin20 x86_64-apple-darwin20 aarch64-apple-darwin20; do
    for lang in objective-c objective-c++; do
        modules=-fmodules
        [ "$lang" = objective-c++ ] && modules="-fmodules -fcxx-modules"
        check "#import" $lang "" '#import <Foundation/Foundation.h>'
        check "#import then CoreServices" $lang "" '#import <Foundation/Foundation.h>' "$cs"
        check "CoreServices then #import" $lang "" "$cs" '#import <Foundation/Foundation.h>'
        check "@import" $lang "$modules" '@import Foundation;'
        check "@import then CoreServices" $lang "$modules" '@import Foundation;' "$cs"
        check "CoreServices then @import" $lang "$modules" "$cs" '@import Foundation;'
    done
    for lang in c c++; do
        check "CoreServices" $lang "" "$cs"
    done
done
echo "$failures failures"
[ "$failures" -eq 0 ]
