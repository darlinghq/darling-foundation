// NSByteCountFormatter -stringFromByteCount:: units, fraction digits and the
// formatting properties. Exits non-zero on failure.
#import <Foundation/Foundation.h>
#include <limits.h>
#include <stdio.h>

static int failures = 0;

// want is written with "." and ",", which stand for the separators of the
// current locale.
static NSString *localized(NSString *want)
{
    NSLocale *locale = [NSLocale currentLocale];
    NSString *string = [want stringByReplacingOccurrencesOfString:@"." withString:@"\x01"];
    string = [string stringByReplacingOccurrencesOfString:@"," withString:[locale objectForKey:NSLocaleGroupingSeparator]];
    return [string stringByReplacingOccurrencesOfString:@"\x01" withString:[locale objectForKey:NSLocaleDecimalSeparator]];
}

static void expect(const char *what, NSString *got, NSString *want)
{
    if (![got isEqualToString:localized(want)])
    {
        printf("FAIL %s: got \"%s\", want \"%s\"\n", what, got ? [got UTF8String] : "(nil)", [want UTF8String]);
        failures++;
    }
}

// Two outputs, compared as they are so that the locale does not matter.
static void expectSame(const char *what, NSString *got, NSString *want)
{
    if (![got isEqualToString:want])
    {
        printf("FAIL %s: got \"%s\", want \"%s\"\n", what, got ? [got UTF8String] : "(nil)", [want UTF8String]);
        failures++;
    }
}

// For behaviour that the documentation leaves open.
static void expectEnds(const char *what, NSString *got, NSString *prefix, NSString *suffix)
{
    if (![got hasPrefix:prefix] || ![got hasSuffix:suffix])
    {
        printf("FAIL %s: got \"%s\"\n", what, got ? [got UTF8String] : "(nil)");
        failures++;
    }
}

static NSByteCountFormatter *formatter(void)
{
    return [[[NSByteCountFormatter alloc] init] autorelease];
}

int main(void)
{
    @autoreleasepool {
        NSByteCountFormatter *f = formatter();
        expect("1000 bytes", [f stringFromByteCount:1000], @"1 KB");
        expect("adaptive MB", [f stringFromByteCount:1400000], @"1.4 MB");
        expect("1 GB", [f stringFromByteCount:1000000000], @"1 GB");
        expect("1.5 GB", [f stringFromByteCount:1500000000], @"1.5 GB");
        expect("adaptive GB", [f stringFromByteCount:1190000000], @"1.19 GB");
        expect("no padding", [f stringFromByteCount:1200000000], @"1.2 GB");
        expect("largest count", [f stringFromByteCount:LLONG_MAX], @"9.22 EB");

        [f setZeroPadsFractionDigits:YES];
        expect("padding", [f stringFromByteCount:1200000000], @"1.20 GB");

        f = formatter();
        [f setCountStyle:NSByteCountFormatterCountStyleBinary];
        expect("1024 bytes", [f stringFromByteCount:1024], @"1 KB");
        [f setCountStyle:NSByteCountFormatterCountStyleMemory];
        expect("memory", [f stringFromByteCount:1536 * 1024], @"1.5 MB");

        f = formatter();
        [f setAdaptive:NO];
        expect("three digits, MB", [f stringFromByteCount:1234000], @"1.23 MB");
        expect("three digits, KB", [f stringFromByteCount:12340], @"12.3 KB");

        // Padded digits follow the number as shown, not the one before rounding.
        [f setZeroPadsFractionDigits:YES];
        expectSame("rounded to 1 MB", [f stringFromByteCount:999999], [f stringFromByteCount:1000000]);
        expectSame("rounded to 10 KB", [f stringFromByteCount:9999], [f stringFromByteCount:10000]);

        f = formatter();
        [f setAllowedUnits:NSByteCountFormatterUseMB];
        expect("MB only", [f stringFromByteCount:3000000], @"3 MB");
        expect("zero, MB only", [f stringFromByteCount:0], @"Zero KB");

        f = formatter();
        [f setIncludesCount:NO];
        expect("unit alone", [f stringFromByteCount:1000000000], @"GB");
        expect("zero ignores the flags", [f stringFromByteCount:0], @"Zero KB");

        f = formatter();
        [f setIncludesActualByteCount:YES];
        expect("actual byte count", [f stringFromByteCount:722842], @"723 KB (722,842 bytes)");
        expect("already exact", [f stringFromByteCount:500], @"500 bytes");

        f = formatter();
        expectEnds("negative", [f stringFromByteCount:-1500], @"-", @" KB");
        expectEnds("one byte", [f stringFromByteCount:1], @"1 ", @"byte");
        expectEnds("rounds up to a unit", [f stringFromByteCount:999999], @"1", @" MB");
        [f setAllowedUnits:NSByteCountFormatterUseGB];
        expectEnds("small value, large unit", [f stringFromByteCount:1000000], @"0", @"1 GB");
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
