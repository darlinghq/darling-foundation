// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: NSRegularExpression's NSMatchingReportCompletion and NSMatchingReportProgress. The block gets the
// matches, then (completion) one call with no result and NSMatchingCompleted; progress calls have no result and
// NSMatchingProgress. -matchesInString:, -numberOfMatchesInString:, -firstMatchInString: and
// -rangeOfFirstMatchInString: skip the calls with no result whatever options they get. Code generators run under
// Darling (SwiftGen's string filters) pass these options.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool
    {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"[a-z]" options:0 error:NULL];
        NSString *s = @"Ab_cd";
        NSRange r = NSMakeRange(0, [s length]);

        __block NSUInteger results = 0, empty = 0;
        __block NSMatchingFlags last = 0;
        [re enumerateMatchesInString:s options:NSMatchingReportCompletion range:r usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m)
                results++;
            else
                empty++;
            last = flags;
        }];
        report("completion: every match, then one call with no result", results == 3 && empty == 1);
        report("completion: the last call says completed", (last & NSMatchingCompleted) != 0);

        results = 0;
        __block BOOL progressOnly = YES;
        [re enumerateMatchesInString:s options:NSMatchingReportProgress range:r usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m)
                results++;
            else if (flags != NSMatchingProgress)
                progressOnly = NO;
        }];
        report("progress: every match", results == 3);
        report("progress: calls with no result say progress", progressOnly);

        results = 0;
        [re enumerateMatchesInString:s options:0 range:r usingBlock:^(NSTextCheckingResult *m, NSMatchingFlags flags, BOOL *stop) {
            if (m)
                results++;
            else
                empty = 99;
        }];
        report("no options: matches only", results == 3 && empty != 99);

        NSMatchingOptions both = NSMatchingReportCompletion | NSMatchingReportProgress;
        report("matchesInString", [[re matchesInString:s options:both range:r] count] == 3);
        report("numberOfMatchesInString", [re numberOfMatchesInString:s options:both range:r] == 3);
        report("firstMatchInString", [[re firstMatchInString:s options:NSMatchingReportCompletion range:r] range].location == 1);
        report("rangeOfFirstMatchInString", [re rangeOfFirstMatchInString:s options:NSMatchingReportCompletion range:r].location == 1);
        report("stringByReplacingMatchesInString", [[re stringByReplacingMatchesInString:s options:NSMatchingReportCompletion range:r withTemplate:@"-"] isEqualToString:@"A-_--"]);
    }
    printf("%d failures\n", failures);
    return failures != 0;
}
