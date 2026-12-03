// Copyright (C) 2026 Darling Team
//
// Guest test: the validated-format NSString initialisers and -variantFittingPresentationWidth:.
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
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSError *err = nil;
        NSString *ok = [NSString stringWithValidatedFormat:@"%d items of %@" validFormatSpecifiers:@"%d %@" error:&err, 3, @"x"];
        report("valid format is formatted", [ok isEqualToString:@"3 items of x"] && err == nil);
        NSString *bad = [NSString stringWithValidatedFormat:@"%s" validFormatSpecifiers:@"%d" error:&err, "x"];
        report("a specifier outside the list is rejected", bad == nil && [err code] == NSFormattingError && [[err domain] isEqualToString:NSCocoaErrorDomain]);
        NSString *pct = [NSString stringWithValidatedFormat:@"100%% of %ld" validFormatSpecifiers:@"%ld" error:&err, 5L];
        report("%% needs no entry and length modifiers are part of the token", [pct isEqualToString:@"100% of 5"]);
        NSString *wrongLength = [NSString stringWithValidatedFormat:@"%lld" validFormatSpecifiers:@"%d" error:&err, 5LL];
        report("a different length modifier is a different specifier", wrongLength == nil);
        NSString *flags = [NSString stringWithValidatedFormat:@"%05.1f" validFormatSpecifiers:@"%f" error:&err, 2.5];
        report("flags, width and precision are ignored in the comparison", [flags isEqualToString:@"002.5"]);
        NSString *danglingFormat = @"50%";
        NSString *incomplete = [NSString stringWithValidatedFormat:danglingFormat validFormatSpecifiers:@"%d" error:&err];
        report("a dangling % is rejected", incomplete == nil);
        NSString *located = [[NSString alloc] initWithValidatedFormat:@"%@" validFormatSpecifiers:@"%@" locale:nil error:&err, @"loc"];
        report("locale variant", [located isEqualToString:@"loc"]);
        // Formatting a number with a locale goes through ICU number formatting, which some guests do not have.
        CFNumberFormatterRef probe = CFNumberFormatterCreate(NULL, (CFLocaleRef)[NSLocale currentLocale], kCFNumberFormatterDecimalStyle);
        if (probe) {
            CFRelease(probe);
            NSString *loc = [NSString localizedStringWithValidatedFormat:@"%d" validFormatSpecifiers:@"%d" error:&err, 7];
            report("localized variant", [loc isEqualToString:@"7"]);
            NSString *bad2 = [NSString localizedStringWithValidatedFormat:@"%s" validFormatSpecifiers:@"%d" error:&err, "x"];
            report("localized variant rejects", bad2 == nil);
        } else {
            printf("SKIP: localized variant (no ICU number formatter)\n");
        }
        report("variantFittingPresentationWidth returns the string", [[@"abc" variantFittingPresentationWidth:10] isEqualToString:@"abc"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
