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
        // Observed on macOS 26.7.3: integer conversions are interchangeable whatever their length, floating point ones are a class of their own.
        NSString *wrongLength = [NSString stringWithValidatedFormat:@"%lld" validFormatSpecifiers:@"%d" error:&err, 5LL];
        report("integer conversions of another length are covered", [wrongLength isEqualToString:@"5"]);
        NSString *wrongClass = [NSString stringWithValidatedFormat:@"%f" validFormatSpecifiers:@"%d" error:&err, 1.0];
        report("a floating point conversion is not covered by an integer one", wrongClass == nil && [err code] == NSFormattingError);
        NSString *swapped = [NSString stringWithValidatedFormat:@"%d %@" validFormatSpecifiers:@"%@ %d" error:&err, 1, @"a"];
        report("the order of the arguments matters", swapped == nil);
        NSString *twice = [NSString stringWithValidatedFormat:@"%@ and %@" validFormatSpecifiers:@"%@" error:&err, @"a", @"b"];
        report("a format may not use more arguments than the list names", twice == nil);
        NSString *fewer = [NSString stringWithValidatedFormat:@"%@" validFormatSpecifiers:@"%@ %@" error:&err, @"a"];
        report("a format may use fewer", [fewer isEqualToString:@"a"]);
        NSString *positional = [NSString stringWithValidatedFormat:@"%2$d %1$@" validFormatSpecifiers:@"%@ %d" error:&err, @"a", 1];
        report("positional arguments are matched by position", [positional isEqualToString:@"1 a"]);
        NSString *reused = [NSString stringWithValidatedFormat:@"%1$d %1$d" validFormatSpecifiers:@"%d" error:&err, 4];
        report("a position may be used twice", [reused isEqualToString:@"4 4"]);
        NSString *star = [NSString stringWithValidatedFormat:@"%*d" validFormatSpecifiers:@"%d" error:&err, 3, 1];
        report("a star width is refused", star == nil);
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
