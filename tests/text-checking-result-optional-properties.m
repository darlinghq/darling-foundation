// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: every NSTextCheckingResult answers the properties of the other kinds of result. A regular expression
// match has no URL, date, time zone, duration, phone number, components or replacement string; a link result has no
// regular expression and one range, the one it covers. The properties of a result's own kind are unchanged.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static void expect(BOOL ok, const char *label)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:@"(a)(b)" options:0 error:NULL];
        NSTextCheckingResult *match = [expression firstMatchInString:@"xab" options:0 range:NSMakeRange(0, 3)];
        expect(match != nil && [match resultType] == NSTextCheckingTypeRegularExpression, "a regular expression match");
        expect([match URL] == nil && [match date] == nil && [match timeZone] == nil && [match duration] == 0, "no URL, date, time zone or duration");
        expect([match phoneNumber] == nil && [match components] == nil && [match addressComponents] == nil, "no phone number or components");
        expect([match replacementString] == nil && [match orthography] == nil && [match grammarDetails] == nil, "no replacement, orthography or grammar");
        expect([match numberOfRanges] == 3 && NSEqualRanges([match rangeAtIndex:2], NSMakeRange(2, 1)), "its own ranges are kept");
        expect([match regularExpression] == expression, "its own expression is kept");

        NSURL *url = [NSURL URLWithString:@"https://example.org/"];
        NSTextCheckingResult *link = [NSTextCheckingResult linkCheckingResultWithRange:NSMakeRange(4, 8) URL:url];
        expect([[link URL] isEqual:url], "a link keeps its URL");
        expect([link regularExpression] == nil && [link date] == nil && [link replacementString] == nil, "a link has no expression, date or replacement");
        expect([link numberOfRanges] == 1 && NSEqualRanges([link rangeAtIndex:0], NSMakeRange(4, 8)), "a link has its one range");
        NSString *raised = nil;
        @try { [link rangeAtIndex:1]; } @catch (NSException *e) { raised = [e name]; }
        expect([raised isEqualToString:NSRangeException], "a range past the only one raises NSRangeException");

        NSDate *now = [NSDate date];
        NSTextCheckingResult *date = [NSTextCheckingResult dateCheckingResultWithRange:NSMakeRange(0, 5) date:now];
        expect([[date date] isEqual:now] && [date URL] == nil && [date phoneNumber] == nil, "a date result has its date only");
    }
    return failures ? 1 : 0;
}
