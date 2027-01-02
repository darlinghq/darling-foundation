#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Usage: tests/filecoordinationd-rejected-xpc-log-host.sh
# Verifies that services/filecoordinationd/daemon.m formats rejected XPC messages
# with type and reason only (never dumping raw XPC payloads via xpc_nsdescription).
# Environment: CC (default cc), DAEMON_M (override daemon.m path for negative control).
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
src=${DAEMON_M:-$root/services/filecoordinationd/daemon.m}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT

# Check across multiline FCDLog(...) statements that none pass xpc_nsdescription,
# and verify all 3 rejected-message sites invoke fcdFormatRejectedXPCMessage.
awk '
	BEGIN { in_log = 0; bad = 0; fmt_calls = 0 }
	{
		line = $0
		sub(/\/\/.*/, "", line)
		if (in_log || index(line, "FCDLog(") > 0) {
			in_log = 1
			if (index(line, "xpc_nsdescription") > 0) {
				printf("FAIL: FCDLog dumps raw XPC object via xpc_nsdescription at %s:%d\n", FILENAME, FNR) > "/dev/stderr"
				bad = 1
			}
			if (index(line, ");") > 0) {
				in_log = 0
			}
		}
		if (line ~ /fcdFormatRejectedXPCMessage\(/ && line !~ /^[[:space:]]*static[[:space:]]/) {
			fmt_calls++
		}
	}
	END {
		if (bad) exit 1
		if (fmt_calls != 3) {
			printf("FAIL: expected 3 fcdFormatRejectedXPCMessage call sites in %s, found %d\n", FILENAME, fmt_calls) > "/dev/stderr"
			exit 1
		}
	}
' "$src"

awk '
	/^static const char\* fcdXPCTypeName\(/ { on=1; found_type=1 }
	/^static size_t fcdFormatRejectedXPCMessage\(/ { on=1; found_fmt=1 }
	on { print }
	on && /^}/ { on=0 }
	END { exit !(found_type && found_fmt) }
' "$src" >"$temp/helpers.inc" || {
	echo "FAIL: missing fcdXPCTypeName or fcdFormatRejectedXPCMessage in $src" >&2
	exit 1
}

"${CC:-cc}" -std=c11 -Wall -Wextra -Werror \
	-DHELPERS_INC="\"$temp/helpers.inc\"" \
	"$root/tests/filecoordinationd-rejected-xpc-log-host.c" \
	-o "$temp/filecoordinationd-rejected-xpc-log-host"
"$temp/filecoordinationd-rejected-xpc-log-host"
