# nsconstant-and-nsnumber-bugs

Build `nsconstant-and-nsnumber-bugs.m` against Foundation and CoreFoundation and run it under Darling (or macOS) to verify:

- Zero-allocation `NSConstant*Number` comparisons against booleans, dynamic numbers, `NSDecimalNumber`, `nil`, and extreme integer/float values.
- Hash agreement between constant number literals and `[NSNumber numberWith*:]`.
- `NSNumber` base-class `compare:`, `isEqualToNumber:nil`, `_reverseCompare:nil`, `hash`, and `_getValue:forType:` (including `_kCFNumberSInt128Type` and unknown types without trapping).

For host-side verification without Darling, run `./tests/nsconstant-number-host/run.sh`.
