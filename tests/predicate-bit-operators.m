/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// The operators ~, << and >> of a predicate format: how they are grouped and what they give, as measured on
// macOS 26.7.3. The test also passes on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void format(NSString *text, NSString *expected) {
    NSString *found = nil;
    @try {
        found = [[NSPredicate predicateWithFormat:text argumentArray:nil] predicateFormat];
    } @catch (NSException *exception) {
        found = [exception reason];
    }
    if (![found isEqual:expected]) {
        printf("FAIL %s is %s\n", [text UTF8String], [found UTF8String]);
        failures++;
    }
}

static void value(NSString *text, NSInteger expected) {
    id found = nil;
    @try {
        found = [[NSExpression expressionWithFormat:text argumentArray:nil] expressionValueWithObject:nil context:nil];
    } @catch (NSException *exception) {
        found = [exception reason];
    }
    if (![found isEqual:[NSNumber numberWithInteger:expected]]) {
        printf("FAIL %s is %s\n", [text UTF8String], [[found description] UTF8String]);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        format(@"a << 1 == 1", @"a << 1 == 1");
        format(@"a >> 1 == 1", @"a >> 1 == 1");
        format(@"a << b + 1 == 1", @"a << (b + 1) == 1");
        format(@"a + b << 1 == 1", @"(a + b) << 1 == 1");
        format(@"a << b & c == 1", @"(a << b) & c == 1");
        format(@"a & b << c == 1", @"(a & b) << c == 1");
        format(@"a | b >> c == 1", @"(a | b) >> c == 1");
        format(@"a << b << c == 1", @"(a << b) << c == 1");
        format(@"a << b >> c == 1", @"(a << b) >> c == 1");
        format(@"a * b << c == 1", @"(a * b) << c == 1");
        format(@"~a == 1", @"~a == 1");
        format(@"~ a == 1", @"~a == 1");
        format(@"~~a == 1", @"~~a == 1");
        format(@"-~a == 1", @"0 - ~a == 1");
        format(@"~-a == 1", @"(~0 - a) == 1");
        format(@"~a ** 2 == 1", @"~a ** 2 == 1");
        format(@"~a << 1 == 1", @"~a << 1 == 1");
        format(@"~a & b == 1", @"~a & b == 1");
        format(@"a & ~b == 1", @"a & ~b == 1");
        format(@"a + ~b == 1", @"a + ~b == 1");
        format(@"~(a + b) == 1", @"(~a + b) == 1");
        format(@"~5 == 1", @"~5 == 1");
        format(@"a<<1 == 1", @"a << 1 == 1");
        format(@"onesComplement(a) == 1", @"~a == 1");

        value(@"~5", -6);
        value(@"5 << 2", 20);
        value(@"-20 >> 1", -10);
        value(@"~5 & 7", 2);
        value(@"1.7 << 1", 2);
        value(@"~1.7", -2);
#if __LP64__
        value(@"1 << 40", 1099511627776LL);
        value(@"1 << 64", 1);
        value(@"1 << -1", NSIntegerMin);
#endif
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
