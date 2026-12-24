# NSNumberFormatter lazy regeneration and bug fixes

Guest test: `tests/nsnumberformatter-lazy-and-bugs.m`
Host test: `tests/nsnumberformatter-host/run.sh`

Covers:
- `+localizedStringFromNumber:nil` returning `nil` without allocating a formatter.
- `-init` respecting `+defaultFormatterBehavior` and handling `_attributes` allocation failure.
- `-copyWithZone:` preserving subclasses, clearing stale `_formatter` created by subclass `-init`, and handling allocation failures.
- Lazy `-_reset`, no-op fast paths on `setNumberStyle:`, `setLocale:`, `setFormatterBehavior:`, `setZeroSymbol:`, and CF-backed property setters.
- `setNumberStyle:` clearing custom format keys even when the style matches, without allocating a temporary `NSArray`, and storing full-width `NSUInteger` values.
- `setLocale:nil` removing the stored locale so future reads track `[NSLocale currentLocale]`.
- `_formatter == NULL` guards across `stringFromNumber:`, `numberFromString:`, `numberStyle`, `locale`, `positiveFormat`, and CF-backed getters, plus `zeroFormatter == NULL` guard.
- Rule-based styles (`SpellOutStyle` / `OrdinalStyle` / `DurationStyle`) where `CFNumberFormatterGetFormat` returns `NULL` and non-lenient properties are ignored by CoreFoundation.
- Table-driven replay of all 38 `CFNumberFormatter` property keys in their original order with one lookup per key.
- Zero-autorelease `CFRelease` in `_boolProperty:` and `_unsignedIntegerProperty:`, copying mutable inputs on `@property (copy)` setters, and clearing the key/`_formatter` on `SET_ID(..., nil)` instead of passing `NULL` to CoreFoundation.
