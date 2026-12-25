# NSDateComponentsFormatter fast path and bug fixes

Guest test: `tests/nsdatecompfmt-fast-and-bugs.m`
Host test: `tests/nsdatecompfmt-host/run.sh`

Covers:
- Replacing block-based `NSDCFStringFromICU` (and `NSDCFWriteMultiple` in `_unitsStringWithValues:`) with C function-pointer callbacks so `-fno-blocks` builds compile and run, plus negative-length, `<= 0` overflow, and `INT32_MAX` overflow guards (host, all 3 modes; capacity check is code-verified; `NSDCFWriteMultiple` and `spellOut` are not exercised by the host mock).
- Zero-alloc stack buffers in `NSDCFJoinUnits` (up to 8 parts / 256 UTF-16 code units, eliminating `componentsJoinedByString:` and heap metadata allocations), 32-bit `totalLen` overflow guard (code-verified), heap fallback for strings >256 UTF-16 code units, and OOM handling for both `NSDCFStringFromICU` and `NSDCFJoinUnits` (host asserts exact output, `malloc_calls`, and `malloc_live == 0`).
- Skipping `uameasfmt_open`/`uameasfmt_close` and `ulistfmt_openForType` on numeric-only positional clock formatting (`1:5:3` in host; guest verifies `0:05` and `1:05:03` output strings).
- Guarding `stringFromDateComponents:nil` -> `nil` (unprobed against Apple macOS Foundation runtime; changes baseline's accidental `"0:00"`, consistent with `NS_ASSUME_NONNULL_BEGIN`, `stringFromDate:toDate:`, and `stringForObjectValue:nil`), `smallest < 0` (`units:0`, preventing `shown[-1]` underflow), `nil` locale (`en_US_POSIX` fallback verified on `ures_open`/`unum_open`), `ures_open` failure, `uloc_getParent` self-loop and `U_STRING_NOT_TERMINATED_WARNING`, and `copyWithZone:` `nil` `init` (host; guest checks `stringFromDateComponents:nil` and `copy`).
- Skipping zero/unallowed fields when building `whole` for `allowsFractionalUnits` (code change in `src/NSDateComponentsFormatter.m`; not separately asserted by the host mock).

Validation status:
- Verified on host in standard (`-O2 -fblocks`), UBSan (`-O1 -g -fsanitize=undefined -fno-sanitize-recover=all -fblocks`), and `-fno-blocks` modes, plus baseline regression check against `a3a4c390f`.
- Guest test `tests/nsdatecompfmt-fast-and-bugs.m` has not yet been run inside a Darling guest.
