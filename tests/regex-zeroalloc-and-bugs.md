# regex-zeroalloc-and-bugs

Build `regex-zeroalloc-and-bugs.m` against Foundation and run it under Darling (or macOS) to verify:

- `escapedPatternForString:` across all 15 metacharacters (including `?`), empty, no-meta, and `nil`, plus `NSRegularExpressionIgnoreMetacharacters` (including combined with `NSRegularExpressionAllowCommentsAndWhitespace`) and `copyWithZone:`.
- `replacementStringForResult:inString:offset:template:` for positive and negative `offset`, `$0x`, unmatched optional capture groups, matched empty capture `(a)()`, multi-digit `$10`/`$20`/`$00`/`$01`, and `\\`/`\$` escapes.
- More than 16 capture groups without stack VLA overflow.
- Zero-length match replacements (`^`, `$`, `(?=b)`), `nil` template raising `NSInvalidArgumentException`, and zero-match replacement leaving mutable strings unchanged.

For host-side verification against real system ICU, run `./tests/regex-host/run.sh`.
