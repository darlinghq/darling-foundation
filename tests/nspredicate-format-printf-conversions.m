// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: +[NSPredicate predicateWithFormat:] takes the printf-style conversions besides %@ and %K, with their
// length modifiers, and reads each argument at its size, so that later arguments are not shifted. The expected
// formats are those macOS 26.7.3 (x86_64) gives for the same calls; a predicate made with an argument also matches
// an object with that value (checked by evaluation where only the description of a value would differ). No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failed;

static void expectFormat(NSPredicate *predicate, const char *name, const char *expected)
{
    const char *got = predicate ? [[predicate predicateFormat] UTF8String] : "(nil)";
    BOOL ok = strcmp(got, expected) == 0;
    printf("%s: %s -> %s\n", ok ? "PASS" : "FAIL", name, got);
    if (!ok) {
        printf("    expected %s\n", expected);
        failed = 1;
    }
}

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failed = 1;
}

#define FORMAT(fmt, expected, ...) expectFormat([NSPredicate predicateWithFormat:@fmt, __VA_ARGS__], fmt, expected)

int main(void)
{
    @autoreleasepool {
        FORMAT("x == %d", "x == -5", -5);
        FORMAT("x == %i", "x == -5", -5);
        FORMAT("x == %ld", "x == -5", -5L);
        FORMAT("x == %li", "x == -5", -5L);
        FORMAT("x == %lld", "x == -5", -5LL);
        FORMAT("x == %qd", "x == -5", -5LL);
        FORMAT("x == %hd", "x == -5", (short)-5);
        FORMAT("x == %hhd", "x == -5", (char)-5);
        FORMAT("x == %u", "x == 5", 5u);
        FORMAT("x == %lu", "x == 5", 5UL);
        FORMAT("x == %llu", "x == 5", 5ULL);
        FORMAT("x == %hu", "x == 5", (unsigned short)5);
        FORMAT("x == %x", "x == 255", 255u);
        FORMAT("x == %lx", "x == 255", 255UL);
        FORMAT("x == %X", "x == 255", 255u);
        FORMAT("x == %o", "x == 8", 8u);
        FORMAT("x == %f", "x == 1.5", 1.5);
        FORMAT("x == %lf", "x == 1.5", 1.5);
        FORMAT("x == %e", "x == 1.5", 1.5);
        FORMAT("x == %g", "x == 1.5", 1.5);
        expect("%lf reads a large double exactly",
               [[NSPredicate predicateWithFormat:@"SELF == %lf", 1e300] evaluateWithObject:@1e300]);
        FORMAT("x == %c", "x == 65", 'A');
        FORMAT("x == %C", "x == 65", (unichar)'A');
        FORMAT("x == %s", "x == \"abc\"", "abc");

        // arguments of different sizes one after another
        NSPredicate *mixed = [NSPredicate predicateWithFormat:@"a == %lf AND b == %d AND c == %lld AND d == %@ AND e == %hd",
                                                              2.25, 7, 1LL << 40, @"s", (short)3];
        NSDictionary *object = @{ @"a": @2.25, @"b": @7, @"c": @(1LL << 40), @"d": @"s", @"e": @3 };
        expect("the mixed predicate matches an object with those values", [mixed evaluateWithObject:object]);
        expect("and not one with another value",
               ![mixed evaluateWithObject:@{ @"a": @2.5, @"b": @7, @"c": @(1LL << 40), @"d": @"s", @"e": @3 }]);
        expect("%lf compares as a number",
               [[NSPredicate predicateWithFormat:@"SELF > %lf", 1.25] evaluateWithObject:@1.5]);
        expect("%K still takes a key path",
               [[NSPredicate predicateWithFormat:@"%K == %ld", @"n", 9L] evaluateWithObject:@{ @"n": @9 }]);
    }
    printf(failed ? "FAILED\n" : "ALL PASSED\n");
    return failed;
}
