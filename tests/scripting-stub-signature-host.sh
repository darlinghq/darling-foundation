#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/scripting-stub-signature-host.sh [OBJC_PREFIX]   (a GNUstep-ABI libobjc2 with include/ and lib/).
# Runs the methodSignatureForSelector: and forwardInvocation: stubs of the scripting classes on the host. A method a
# class or a subclass implements must keep its own signature; any other selector must be logged and get an object per
# colon and an object return. Environment: CC (default clang), OBJC_RUNTIME (default gnustep-1.9), OBJC_LIBS (default
# "-lobjc -lpthread"), SRC_DIR (another copy of src/, to check the test fails there).
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${SRC_DIR:-$root/src}
prefix_flags=()
[ $# -ge 1 ] && prefix_flags=(-I"$1/include" -L"$1/lib")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

# every class with a stub in these files; NSScriptClassDescription.m and NSScriptSuiteRegistry.m are not covered
: >"$temp/stubs.inc"
: >"$temp/names.inc"
for file in NSScriptObjectSpecifiers NSExtensionContext NSScriptCommand NSScriptCommandDescription \
    NSScriptExecutionContext NSScriptStandardSuiteCommands NSSocketPortNameServer; do
    awk -v names="$temp/names.inc" '
        /^@implementation / {class = $2; open = 0}
        /^- \(NSMethodSignature \*\)methodSignatureForSelector:|^- \(void\)forwardInvocation:/ {
            if (!open) {
                print "@interface " class " : NSObject\n@end\n@implementation " class
                print "SUBCLASSES(" class ")" >>names
                open = 1
            }
            on = 1
        }
        on {print} on && /^}/ {on = 0}
        /^@end/ && open {print; open = 0}' "$src/$file.m" >>"$temp/stubs.inc"
done

# shellcheck disable=SC2086
${CC:-clang} -x objective-c -fobjc-runtime="${OBJC_RUNTIME:-gnustep-1.9}" -fno-objc-arc -Wall -Wno-objc-root-class \
    -I"$src" -DSTUBS_INC="\"$temp/stubs.inc\"" -DNAMES_INC="\"$temp/names.inc\"" "${prefix_flags[@]}" \
    "$root/tests/scripting-stub-signature-host.m" ${OBJC_LIBS:--lobjc -lpthread} -o "$temp/stubs"
"$temp/stubs"
