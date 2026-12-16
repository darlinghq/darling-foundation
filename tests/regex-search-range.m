// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: NSRegularExpression search ranges (regionLimit = location + length),
// NSMatchingAnchored, NSMatchingWithoutAnchoringBounds, bounds validation,
// exception cleanup, and empty-string/subrange handling.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static BOOL raisesException(NSString *expectedName, void (^work)(void))
{
    @try
    {
        work();
    }
    @catch (NSException *ex)
    {
        return [[ex name] isEqualToString:expectedName];
    }
    return NO;
}

int main(void)
{
    @autoreleasepool
    {
        NSRegularExpression *digits = [NSRegularExpression regularExpressionWithPattern:@"[0-9]+" options:0 error:NULL];
        // Indices: 0..4="aa11 ", 5..14="bb22 cc33 ", 15..24="dd44 ee55 "
        NSString *s = @"aa11 bb22 cc33 dd44 ee55 ";

        // (a) range.location > range.length (previously failed with U_ILLEGAL_ARGUMENT_ERROR)
        NSRange tailRange = NSMakeRange(15, 10);
        NSArray *tailMatches = [digits matchesInString:s options:0 range:tailRange];
        report("location > length finds both matches in subrange",
               [tailMatches count] == 2 &&
               NSEqualRanges([[tailMatches objectAtIndex:0] range], NSMakeRange(17, 2)) &&
               NSEqualRanges([[tailMatches objectAtIndex:1] range], NSMakeRange(22, 2)));

        NSTextCheckingResult *firstTail = [digits firstMatchInString:s options:0 range:tailRange];
        report("firstMatchInString with location > length",
               firstTail != nil && NSEqualRanges([firstTail range], NSMakeRange(17, 2)));

        NSString *replaced = [digits stringByReplacingMatchesInString:s options:0 range:tailRange withTemplate:@"X"];
        report("stringByReplacingMatchesInString with location > length",
               [replaced isEqualToString:@"aa11 bb22 cc33 ddX eeX "]);

        // (b) 0 < range.location < range.length (previously truncated at index == range.length)
        NSRange midRange = NSMakeRange(5, 12); // covers indices 5..16 ("bb22 cc33 dd")
        NSArray *midMatches = [digits matchesInString:s options:0 range:midRange];
        report("0 < location < length finds matches beyond index == length",
               [midMatches count] == 2 &&
               NSEqualRanges([[midMatches objectAtIndex:0] range], NSMakeRange(7, 2)) &&
               NSEqualRanges([[midMatches objectAtIndex:1] range], NSMakeRange(12, 2)));

        // (c) matches outside the search range are excluded
        NSRange narrow = NSMakeRange(5, 4); // "bb22"
        NSArray *narrowMatches = [digits matchesInString:s options:0 range:narrow];
        report("narrow subrange excludes matches before and after",
               [narrowMatches count] == 1 &&
               NSEqualRanges([[narrowMatches objectAtIndex:0] range], NSMakeRange(7, 2)));

        // (d) NSMatchingAnchored matches only at range.location and respects region upper bound
        NSRange anchoredHit = [digits rangeOfFirstMatchInString:s options:NSMatchingAnchored range:NSMakeRange(7, 10)];
        report("NSMatchingAnchored hits at range.location",
               NSEqualRanges(anchoredHit, NSMakeRange(7, 2)));

        NSRange anchoredTruncated = [digits rangeOfFirstMatchInString:s options:NSMatchingAnchored range:NSMakeRange(7, 1)];
        report("NSMatchingAnchored respects range upper bound",
               NSEqualRanges(anchoredTruncated, NSMakeRange(7, 1)));

        NSRange anchoredMiss = [digits rangeOfFirstMatchInString:s options:NSMatchingAnchored range:NSMakeRange(5, 10)];
        report("NSMatchingAnchored misses when match starts after range.location",
               anchoredMiss.location == NSNotFound && anchoredMiss.length == 0);

        NSArray *anchoredCount = [digits matchesInString:@"1122 33" options:NSMatchingAnchored range:NSMakeRange(0, 7)];
        report("NSMatchingAnchored yields at most one match",
               [anchoredCount count] == 1 &&
               NSEqualRanges([[anchoredCount objectAtIndex:0] range], NSMakeRange(0, 4)));

        // (d2) NSMatchingAnchored | NSMatchingReportCompletion (hit and miss)
        __block NSUInteger hitResults = 0, hitCompleted = 0;
        [digits enumerateMatchesInString:s options:(NSMatchingAnchored | NSMatchingReportCompletion) range:NSMakeRange(7, 10)
                              usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m != nil) hitResults++;
            else if ((flags & NSMatchingCompleted) != 0) hitCompleted++;
        }];
        report("NSMatchingAnchored + ReportCompletion on hit", hitResults == 1 && hitCompleted == 1);

        __block NSUInteger missResults = 0, missCompleted = 0;
        [digits enumerateMatchesInString:s options:(NSMatchingAnchored | NSMatchingReportCompletion) range:NSMakeRange(5, 10)
                              usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m != nil) missResults++;
            else if ((flags & NSMatchingCompleted) != 0) missCompleted++;
        }];
        report("NSMatchingAnchored + ReportCompletion on miss", missResults == 0 && missCompleted == 1);

        // (e) NSMatchingWithoutAnchoringBounds vs default anchoring bounds on subrange
        NSRegularExpression *caret22 = [NSRegularExpression regularExpressionWithPattern:@"^22" options:0 error:NULL];
        report("default anchoring bounds lets ^ match at range.location",
               NSEqualRanges([caret22 rangeOfFirstMatchInString:s options:0 range:NSMakeRange(7, 2)], NSMakeRange(7, 2)));
        report("NSMatchingWithoutAnchoringBounds prevents ^ matching at non-zero range.location",
               [caret22 rangeOfFirstMatchInString:s options:NSMatchingWithoutAnchoringBounds range:NSMakeRange(7, 2)].location == NSNotFound);
        report("NSMatchingAnchored + NSMatchingWithoutAnchoringBounds still matches literal at range.location",
               NSEqualRanges([digits rangeOfFirstMatchInString:s options:(NSMatchingAnchored | NSMatchingWithoutAnchoringBounds) range:NSMakeRange(7, 2)], NSMakeRange(7, 2)));

        // (f) optional uncaptured group reports {NSNotFound, 0}
        NSRegularExpression *opt = [NSRegularExpression regularExpressionWithPattern:@"(foo)(bar)?" options:0 error:NULL];
        NSTextCheckingResult *optMatch = [opt firstMatchInString:@"xx foo yy" options:0 range:NSMakeRange(3, 4)];
        report("optional uncaptured group has NSNotFound location and 0 length",
               optMatch != nil &&
               NSEqualRanges([optMatch rangeAtIndex:1], NSMakeRange(3, 3)) &&
               [optMatch rangeAtIndex:2].location == NSNotFound &&
               [optMatch rangeAtIndex:2].length == 0);

        // (g) empty string and zero-length subrange
        NSRegularExpression *emptyPat = [NSRegularExpression regularExpressionWithPattern:@"^$" options:0 error:NULL];
        NSString *emptyStr = [NSMutableString string];
        report("empty mutable string matches ^$",
               [emptyPat numberOfMatchesInString:emptyStr options:0 range:NSMakeRange(0, 0)] == 1);
        report("zero-length subrange at end of non-empty string",
               [emptyPat numberOfMatchesInString:s options:0 range:NSMakeRange([s length], 0)] == 1);

        // (h) out-of-bounds ranges raise NSRangeException; nil block raises NSInvalidArgumentException
        report("location > length raises NSRangeException", raisesException(NSRangeException, ^{
            [digits matchesInString:s options:0 range:NSMakeRange([s length] + 1, 0)];
        }));
        report("location + length > string length raises NSRangeException", raisesException(NSRangeException, ^{
            [digits matchesInString:s options:0 range:NSMakeRange([s length] - 1, 2)];
        }));
        report("overflowing range raises NSRangeException", raisesException(NSRangeException, ^{
            [digits matchesInString:s options:0 range:NSMakeRange(1, NSUIntegerMax)];
        }));
        report("nil block raises NSInvalidArgumentException", raisesException(NSInvalidArgumentException, ^{
            [digits enumerateMatchesInString:s options:0 range:NSMakeRange(0, [s length]) usingBlock:nil];
        }));

        // (i) exception thrown in block propagates cleanly and leaves regex usable
        report("exception in block propagates cleanly", raisesException(@"RegexTestThrow", ^{
            [digits enumerateMatchesInString:s options:0 range:tailRange
                                  usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
                [NSException raise:@"RegexTestThrow" format:@"stop"];
            }];
        }));
        report("regex remains usable after exception in block",
               [digits numberOfMatchesInString:s options:0 range:tailRange] == 2);
    }
    printf("%d failures\n", failures);
    return failures != 0;
}
