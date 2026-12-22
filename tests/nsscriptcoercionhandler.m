// Copyright (C) 2026 Darling Team
//
// Guest test: the string to number conversion of NSScriptCoercionHandler. What counts as a number is not in the
// public documentation; the cases expect the implementation's own conservative choice.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;

static id number(NSString *text)
{
    return [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:text toClass:[NSNumber class]];
}

static void expect(NSString *text, BOOL ok)
{
    printf("%s: \"%s\"\n", ok ? "PASS" : "FAIL", [text UTF8String]);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSString *texts[] = { @"5", @" 5 ", @"-2.5", @"+3", @".5", @"1e3", @"0" };
        double values[] = { 5, 5, -2.5, 3, 0.5, 1000, 0 };
        for (int i = 0; i < 7; i++) {
            id result = number(texts[i]);
            expect(texts[i], result != nil && [result doubleValue] == values[i]);
        }
        // Integers that a double cannot hold.
        NSString *large = @"9007199254740993", *negative = @"-9007199254740993", *huge = @"18446744073709551615";
        expect(large, [number(large) longLongValue] == 9007199254740993LL);
        expect(negative, [number(negative) longLongValue] == -9007199254740993LL);
        expect(huge, [number(huge) unsignedLongLongValue] == 18446744073709551615ULL);
        NSString *beyond = @"18446744073709551616";
        id rounded = number(beyond);
        expect(beyond, rounded != nil && strcmp([rounded objCType], @encode(double)) == 0
            && [rounded doubleValue] == 18446744073709551616.0);
        NSString *refused[] = { @"", @" ", @"abc", @"5 apples", @"1,5", @"1.2.3", @"1e", @"--1", @"0x10", @"nan",
            @"inf", @"1e999" };
        for (int i = 0; i < 12; i++)
            expect(refused[i], number(refused[i]) == nil);
    }
    printf("%s failures=%d\n", failures ? "FAILED" : "PASSED", failures);
    return failures != 0;
}
