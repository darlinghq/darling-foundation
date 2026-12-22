// NSByteCountFormatter with a measurement: the amount is formatted with the
// formatter's settings, and a unit that is not an information storage
// unit raises. Exits non-zero on failure.
#import <Foundation/Foundation.h>
#include <math.h>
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

// For behaviour that the documentation leaves open.
static void expectEnds(const char *what, NSString *got, NSString *prefix, NSString *suffix)
{
    if (![got hasPrefix:prefix] || ![got hasSuffix:suffix])
    {
        printf("FAIL %s: got \"%s\"\n", what, got ? [got UTF8String] : "(nil)");
        failures++;
    }
}

static NSMeasurement *measurement(double value, NSUnit *unit)
{
    return [[[NSMeasurement alloc] initWithDoubleValue:value unit:unit] autorelease];
}

static void expectRaise(const char *what, void (*call)(NSByteCountFormatter *, NSMeasurement *),
                        NSByteCountFormatter *f, NSMeasurement *m)
{
    @try
    {
        call(f, m);
        printf("FAIL %s: did not raise\n", what);
        failures++;
    }
    @catch (NSException *e)
    {
        if (![[e name] isEqualToString:NSInvalidArgumentException])
        {
            printf("FAIL %s: raised %s\n", what, [[e name] UTF8String]);
            failures++;
        }
    }
}

static void callInstance(NSByteCountFormatter *f, NSMeasurement *m)
{
    [f stringFromMeasurement:m];
}

static void callClass(NSByteCountFormatter *f, NSMeasurement *m)
{
    [NSByteCountFormatter stringFromMeasurement:m countStyle:NSByteCountFormatterCountStyleFile];
}

static void callObjectValue(NSByteCountFormatter *f, NSMeasurement *m)
{
    [f stringForObjectValue:m];
}

int main(void)
{
    @autoreleasepool {
        NSByteCountFormatter *f = [[[NSByteCountFormatter alloc] init] autorelease];

        NSMeasurement *kilobytes = measurement(1500, [NSUnitInformationStorage kilobytes]);
        expect("kilobytes", [f stringFromMeasurement:kilobytes], @"1.5 MB");
        expect("object value", [f stringForObjectValue:kilobytes], @"1.5 MB");
        expect("bits",
               [f stringFromMeasurement:measurement(8, [NSUnitInformationStorage gigabits])],
               @"1 GB");
        expect("beyond long long",
               [f stringFromMeasurement:measurement(1, [NSUnitInformationStorage yottabytes])],
               @"1 YB");
        expect("class method, file",
               [NSByteCountFormatter stringFromMeasurement:measurement(2, [NSUnitInformationStorage mebibytes])
                                                countStyle:NSByteCountFormatterCountStyleFile],
               @"2.1 MB");
        expect("class method, memory",
               [NSByteCountFormatter stringFromMeasurement:measurement(2, [NSUnitInformationStorage mebibytes])
                                                countStyle:NSByteCountFormatterCountStyleMemory],
               @"2 MB");

        [f setAllowedUnits:NSByteCountFormatterUseMB];
        expect("allowed units",
               [f stringFromMeasurement:measurement(3, [NSUnitInformationStorage gigabytes])],
               @"3,000 MB");

        [f setAllowedUnits:NSByteCountFormatterUseDefault];
        [f setIncludesActualByteCount:YES];
        // 12 bits are one byte and a half.
        expectEnds("fraction of a byte",
                   [f stringFromMeasurement:measurement(12, [NSUnitInformationStorage bits])],
                   @"2 ", @"bytes");

        NSMeasurement *meters = measurement(1, [NSUnitLength meters]);
        expectRaise("length, instance method", callInstance, f, meters);
        expectRaise("length, class method", callClass, f, meters);
        expectRaise("length, object value", callObjectValue, f, meters);
        expectRaise("not a number", callInstance, f, measurement(NAN, [NSUnitInformationStorage bytes]));
        expectRaise("infinity", callInstance, f, measurement(INFINITY, [NSUnitInformationStorage bytes]));
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
