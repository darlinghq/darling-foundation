// Copyright (C) 2026 Darling Team
//
// Guest test: the stored NSNumberFormatter settings (see the QUIRK note in src/NSNumberFormatterSettings.m).
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSNumberFormatter *nf = [[NSNumberFormatter alloc] init];
        NSMutableAttributedString *mutable = [[NSMutableAttributedString alloc] initWithString:@"none"];
        [nf setAttributedStringForNil:mutable];
        [mutable replaceCharactersInRange:NSMakeRange(0, 4) withString:@"changed"];
        report("a copy-declared value is copied when set", [[[nf attributedStringForNil] string] isEqualToString:@"none"]);
        NSAttributedString *zero = [[NSAttributedString alloc] initWithString:@"zero"];
        [nf setAttributedStringForZero:zero];
        [nf setAttributedStringForNotANumber:zero];
        report("zero and not-a-number strings", [[nf attributedStringForZero] isEqual:zero] && [[nf attributedStringForNotANumber] isEqual:zero]);
        [nf setAttributedStringForNil:nil];
        report("nil clears the value", [nf attributedStringForNil] == nil);
        [nf setFormattingContext:NSFormattingContextStandalone];
        [nf setMinimumGroupingDigits:2];
        [nf setPartialStringValidationEnabled:YES];
        id behavior = [NSDecimalNumberHandler defaultDecimalNumberHandler];
        [nf setRoundingBehavior:behavior];
        report("formatting context", [nf formattingContext] == NSFormattingContextStandalone);
        report("minimum grouping digits", [nf minimumGroupingDigits] == 2);
        report("partial string validation flag", [nf isPartialStringValidationEnabled]);
        report("rounding behavior", [nf roundingBehavior] == behavior);
        NSNumberFormatter *copy = [nf copy];
        report("settings survive -copy", [copy minimumGroupingDigits] == 2 && [copy formattingContext] == NSFormattingContextStandalone && [copy isPartialStringValidationEnabled] && [copy roundingBehavior] == behavior && [[copy attributedStringForZero] isEqual:zero]);
        report("a fresh formatter has defaults", [[[NSNumberFormatter alloc] init] minimumGroupingDigits] == 0 && [[[NSNumberFormatter alloc] init] formattingContext] == NSFormattingContextUnknown);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
