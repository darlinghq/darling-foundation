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

// Expected values are what macOS 26.7.3 answers (black-box probe): the attributed strings are views of the nil, zero and
// not-a-number symbols and drive the formatted output; the grouping digits and the rounding behavior are stored only.
int main(void)
{
    @autoreleasepool {
        NSNumberFormatter *fresh = [[NSNumberFormatter alloc] init];
        report("a fresh formatter has an empty string for nil, NaN for not-a-number and none for zero",
               [[[fresh attributedStringForNil] string] length] == 0 && [[[fresh attributedStringForNotANumber] string] isEqualToString:@"NaN"] && [fresh attributedStringForZero] == nil);
        report("a fresh formatter has the defaults of macOS", [fresh minimumGroupingDigits] == 1 && [fresh formattingContext] == NSFormattingContextUnknown && ![fresh isPartialStringValidationEnabled] && [fresh roundingBehavior] != nil);
        NSNumberFormatter *nf = [[NSNumberFormatter alloc] init];
        [nf setNumberStyle:NSNumberFormatterDecimalStyle];
        [nf setLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]];
        NSMutableAttributedString *mutable = [[NSMutableAttributedString alloc] initWithString:@"none"];
        [nf setAttributedStringForNil:mutable];
        [mutable replaceCharactersInRange:NSMakeRange(0, 4) withString:@"changed"];
        report("a copy-declared value is copied when set", [[[nf attributedStringForNil] string] isEqualToString:@"none"]);
        report("the nil string is the nil symbol and is what formats a nil object", [[nf nilSymbol] isEqualToString:@"none"] && [[nf stringForObjectValue:nil] isEqualToString:@"none"]);
        NSAttributedString *zero = [[NSAttributedString alloc] initWithString:@"zero" attributes:@{@"X": @1}];
        [nf setAttributedStringForZero:zero];
        report("the zero string is the zero symbol, keeps its attributes and formats zero", [[nf zeroSymbol] isEqualToString:@"zero"] && [[nf textAttributesForZero] isEqual:@{@"X": @1}] && [[nf attributedStringForZero] isEqual:zero] && [[nf stringFromNumber:@0] isEqualToString:@"zero"]);
        [nf setAttributedStringForNotANumber:[[NSAttributedString alloc] initWithString:@"nan?"]];
        report("the not-a-number string is the not-a-number symbol", [[nf notANumberSymbol] isEqualToString:@"nan?"] && [[[nf attributedStringForNotANumber] string] isEqualToString:@"nan?"]);
        [nf setZeroSymbol:@"nil zero"];
        report("setting the symbol changes the attributed string", [[[nf attributedStringForZero] string] isEqualToString:@"nil zero"]);
        [nf setAttributedStringForZero:nil];
        report("nil clears the zero string", [nf attributedStringForZero] == nil && [nf zeroSymbol] == nil && [[nf stringFromNumber:@0] isEqualToString:@"0"]);
        [nf setFormattingContext:NSFormattingContextStandalone];
        [nf setMinimumGroupingDigits:2];
        [nf setPartialStringValidationEnabled:YES];
        id behavior = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundDown scale:0 raiseOnExactness:NO raiseOnOverflow:NO raiseOnUnderflow:NO raiseOnDivideByZero:NO];
        [nf setRoundingBehavior:behavior];
        report("formatting context", [nf formattingContext] == NSFormattingContextStandalone);
        report("minimum grouping digits", [nf minimumGroupingDigits] == 2);
        report("partial string validation flag", [nf isPartialStringValidationEnabled]);
        report("rounding behavior", [nf roundingBehavior] == behavior);
        [nf setRoundingBehavior:nil];
        report("a cleared rounding behavior is the default handler again", [nf roundingBehavior] != nil && [nf roundingBehavior] != behavior);
        [nf setRoundingBehavior:behavior];
        NSNumberFormatter *copy = [nf copy];
        report("settings survive -copy", [copy minimumGroupingDigits] == 2 && [copy formattingContext] == NSFormattingContextStandalone && [copy isPartialStringValidationEnabled] && [copy roundingBehavior] == behavior && [[[copy attributedStringForNil] string] isEqualToString:@"none"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
