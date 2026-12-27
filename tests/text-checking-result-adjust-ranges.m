// Copyright (C) 2026 Darling contributors
//
// -resultByAdjustingRangesWithOffset: gives a new result of the same kind with the same properties, whose ranges are moved by
// the offset. Ranges that were not found stay so, and an offset that would move a range to before 0 raises
// NSInvalidArgumentException. Passes on macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *name, const char *what)
{
    if (!ok) {
        printf("FAIL: %s: %s\n", name, what);
        failures++;
    }
}

static BOOL same(id a, id b)
{
    return a == b || [a isEqual:b];
}

// The first range of the result starts at 5, and no other one starts before it.
static void adjust(const char *name, NSTextCheckingResult *result)
{
    static const NSInteger offsets[] = {10, 0, -3, -5};
    for (int i = 0; i < 4; i++) {
        NSTextCheckingResult *moved = nil;
        @try {
            moved = [result resultByAdjustingRangesWithOffset:offsets[i]];
        } @catch (NSException *exception) {
            printf("%s\n", [[exception reason] UTF8String]);
        }
        expect(moved != nil && moved != result, name, "a new result");
        if (moved == nil)
            continue;
        expect([moved resultType] == [result resultType], name, "the type");
        expect([moved numberOfRanges] == [result numberOfRanges], name, "the number of ranges");
        for (NSUInteger k = 0; k < [result numberOfRanges]; k++) {
            NSRange wanted = [result rangeAtIndex:k];
            if (wanted.location != NSNotFound)
                wanted.location += offsets[i];
            expect(NSEqualRanges([moved rangeAtIndex:k], wanted), name, "a moved range");
        }
        expect(NSEqualRanges([moved range], [moved rangeAtIndex:0]), name, "the whole range");
        expect(same([moved replacementString], [result replacementString]), name, "the replacement string");
        expect(same([moved URL], [result URL]), name, "the URL");
        expect(same([moved date], [result date]), name, "the date");
        expect(same([moved timeZone], [result timeZone]), name, "the time zone");
        expect([moved duration] == [result duration], name, "the duration");
        expect(same([moved components], [result components]), name, "the components");
        expect(same([moved phoneNumber], [result phoneNumber]), name, "the phone number");
        expect(same([moved grammarDetails], [result grammarDetails]), name, "the grammar details");
        expect(same([moved orthography], [result orthography]), name, "the orthography");
        expect(same([moved regularExpression], [result regularExpression]), name, "the regular expression");
    }

    NSString *raised = nil;
    @try {
        [result resultByAdjustingRangesWithOffset:-6];
    } @catch (NSException *exception) {
        raised = [exception name];
    }
    expect([raised isEqual:NSInvalidArgumentException], name, "an offset to before 0");
}

int main(void)
{
    @autoreleasepool {
        NSRange range = NSMakeRange(5, 4);
        NSDictionary *components = @{NSTextCheckingCityKey: @"Prague"};
        NSArray *details = @[@{@"NSGrammarRange": [NSValue valueWithRange:NSMakeRange(1, 2)]}];
        NSOrthography *orthography = [NSOrthography orthographyWithDominantScript:@"Latn" languageMap:@{@"Latn": @[@"en"]}];
        NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:0];

        adjust("spelling", [NSTextCheckingResult spellCheckingResultWithRange:range]);
        adjust("orthography", [NSTextCheckingResult orthographyCheckingResultWithRange:range orthography:orthography]);
        adjust("grammar", [NSTextCheckingResult grammarCheckingResultWithRange:range details:details]);
        adjust("date", [NSTextCheckingResult dateCheckingResultWithRange:range date:date timeZone:[NSTimeZone timeZoneForSecondsFromGMT:3600] duration:60]);
        adjust("address", [NSTextCheckingResult addressCheckingResultWithRange:range components:components]);
        adjust("link", [NSTextCheckingResult linkCheckingResultWithRange:range URL:[NSURL URLWithString:@"https://example.org/"]]);
        adjust("quote", [NSTextCheckingResult quoteCheckingResultWithRange:range replacementString:@"q"]);
        adjust("dash", [NSTextCheckingResult dashCheckingResultWithRange:range replacementString:@"d"]);
        adjust("replacement", [NSTextCheckingResult replacementCheckingResultWithRange:range replacementString:@"r"]);
        adjust("correction", [NSTextCheckingResult correctionCheckingResultWithRange:range replacementString:@"c"]);
        adjust("phone number", [NSTextCheckingResult phoneNumberCheckingResultWithRange:range phoneNumber:@"123"]);
        adjust("transit", [NSTextCheckingResult transitInformationCheckingResultWithRange:range components:components]);

        // Without a group, and with 2, 5 and 9 groups, of which the last one is not found.
        NSString *patterns[] = {@"bcde", @"(b)cde|(z)", @"(b)(c)(d)(e)|(z)", @"(b)(c)(d)(e)()()()()|(z)"};
        for (int i = 0; i < 4; i++) {
            NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:patterns[i] options:0 error:NULL];
            NSTextCheckingResult *match = [expression firstMatchInString:@"aaaaabcdeaaa" options:0 range:NSMakeRange(0, 12)];
            expect(i == 0 || [match rangeAtIndex:[match numberOfRanges] - 1].location == NSNotFound, [patterns[i] UTF8String], "a group that is not found");
            adjust([patterns[i] UTF8String], match);
        }

        NSTextCheckingResult *nowhere = [NSTextCheckingResult spellCheckingResultWithRange:NSMakeRange(NSNotFound, 0)];
        NSTextCheckingResult *moved = nil;
        if ([nowhere respondsToSelector:@selector(resultByAdjustingRangesWithOffset:)])
            moved = [nowhere resultByAdjustingRangesWithOffset:-6];
        expect(moved != nil && NSEqualRanges([moved range], NSMakeRange(NSNotFound, 0)), "nowhere", "a range that is not found");
    }
    printf(failures ? "FAILED: %d\n" : "PASSED\n", failures);
    return failures != 0;
}
