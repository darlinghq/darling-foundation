# nsdateformatter-lazy-and-bugs

Guest regression test for `NSDateFormatter`:

1. `-copy` returns a mutable, independent copy and preserves subclasses.
2. `veryShortWeekdaySymbols` survives formatter regeneration and does not overwrite `veryShortStandaloneMonthSymbols`.
3. `nil` arguments (`stringFromDate:`, `dateFromString:`, `localizedStringFromDate:`, `dateFormatFromTemplate:`, `getObjectValue:forString:range:error:`) and out-of-bounds `NSRange` return cleanly without crashing.
4. Resetting properties to `nil` after materialization (`timeZone`, `defaultDate`, `twoDigitStartDate`, `AMSymbol`, `monthSymbols`, `calendar`, `dateFormat`, `locale`) does not crash.
5. `init` respects `+defaultFormatterBehavior`, while `+localizedStringFromDate:dateStyle:timeStyle:` continues to use `NSDateFormatterBehavior10_4`.
6. Mutable inputs passed to `setDateFormat:`, `setAMSymbol:`, and `setMonthSymbols:` are copied so later caller mutations do not affect the formatter.
7. Setting `doesRelativeDateFormatting = YES` alongside an explicit `dateFormat` preserves the custom `dateFormat`.

Expected output: `PASS` and exit status `0`.
