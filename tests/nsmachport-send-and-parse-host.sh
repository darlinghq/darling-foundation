#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "${script_dir}/.." && pwd)"
src_file="${repo_root}/src/NSPort.m"
test_c="${script_dir}/nsmachport-send-and-parse-host.c"

if [[ ! -f "${src_file}" ]]; then
    echo "missing source file: ${src_file}" >&2
    exit 1
fi

tmpdir="$(mktemp -d)"
cleanup() {
    rm -rf "${tmpdir}"
}
trap cleanup EXIT

extracted="${tmpdir}/nsmachport_helpers.h"
awk '
    /\/\* NSMACHPORT_HOST_TEST_BEGIN \*\// { capture = 1; next }
    /\/\* NSMACHPORT_HOST_TEST_END \*\//   { capture = 0; next }
    capture { print }
' "${src_file}" > "${extracted}"

if [[ ! -s "${extracted}" ]]; then
    echo "failed to extract NSMACHPORT_HOST_TEST block from ${src_file}" >&2
    exit 1
fi

cc="${CC:-cc}"
san_flags=()
if printf 'int main(void) { return 0; }\n' | "${cc}" -x c - -fsanitize=address,undefined -o "${tmpdir}/san_probe" >/dev/null 2>&1; then
    san_flags=(-fsanitize=address,undefined)
fi

for mode in 1 0; do
    label="64-bit"
    if [[ "${mode}" == "0" ]]; then
        label="32-bit"
    fi
    bin="${tmpdir}/nsmachport-test-${mode}"
    "${cc}" -std=c11 -Wall -Wextra -Werror -O1 ${san_flags[@]+"${san_flags[@]}"} \
        -DTEST_64BIT="${mode}" -I"${tmpdir}" \
        "${test_c}" -lm -o "${bin}"
    "${bin}"
    echo "PASS ${label}"
done
