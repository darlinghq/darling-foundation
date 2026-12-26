/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// The values of expressions in a format, as measured on macOS 26.7.3. The test also passes on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

@interface Thing : NSObject
@end

@implementation Thing
- (id)object { return @"object"; }
- (id)add:(id)a to:(id)b { return [NSString stringWithFormat:@"%@+%@", a, b]; }
- (id)valueForUndefinedKey:(NSString *)key { return nil; }
@end

// The expected value is NULL for nil and "raises" for an exception.
static const struct { const char *text, *value; } values[] = {
    {"FUNCTION(t, 'object')", "object"},
    {"FUNCTION(t, 'add:to:', 1, 'x')", "1+x"},
    {"FUNCTION(t, 'noSuch')", "raises"},
    {"FUNCTION(nil, 'object')", NULL},
    {"FUNCTION(missing, 'object')", NULL},
    {"FUNCTION('abc', 'uppercaseString')", "ABC"},
    {"FUNCTION('abc', 'stringByAppendingString:', 'd')", "abcd"},
    {"FUNCTION(5, 'description')", "5"},
    {"TERNARY(1 == 1, 'y', 'n')", "y"},
    {"TERNARY(1 == 2, 'y', 'n')", "n"},
    {"TERNARY(n == 5, a, n)", "alpha"},
    {"TERNARY(FALSEPREDICATE, 'y', 'n')", "n"},
    {"CAST(0, 'NSDate')", "2001-01-01 00:00:00 +0000"},
    {"CAST('5', 'NSNumber')", "5"},
    {"CAST(5, 'NSString')", "5"},
    {"list[FIRST]", "1"},
    {"list[last]", "3"},
    {"list[SIZE]", "3"},
    {"{1, 2, 3}[FIRST]", "1"},
    {"~0", "-1"},
    {"~TRUE", "-2"},
    {"~'x'", "raises"},
    {"~nil", "raises"},
    {"'x' << 1", "raises"},
    {"3 >> 0.9", "3"},
    {"-1 >> 70", "-1"},
    {"1e3 << 1", "2000"},
#ifdef __LP64__
    {"1 << 63", "-9223372036854775808"},
    {"1 << 65", "2"},
    {"~18446744073709551615", "0"},
    {"18446744073709551615 >> 1", "-1"},
#endif
};

static const struct { const char *text; BOOL matches; } matches[] = {
    {"FUNCTION(name, 'uppercaseString') == 'ABC'", YES},
    {"TERNARY(n == 5, 1, 2) == 1", YES},
    {"1 IN {FIRST, 1}", YES},
    {"'FIRST' IN {FIRST}", NO},
    {"FIRST == 'FIRST'", NO},
};

int main(void) {
    int failures = 0;

    @autoreleasepool {
        NSDictionary *object = @{ @"t" : [[Thing new] autorelease], @"n" : @5, @"a" : @"alpha", @"list" : @[ @1, @2, @3 ], @"name" : @"abc" };
        for (size_t i = 0; i < sizeof(values) / sizeof(values[0]); i++) {
            const char *found;
            @try {
                NSString *format = [NSString stringWithFormat:@"%s == 1", values[i].text];
                NSExpression *left = [(NSComparisonPredicate *)[NSPredicate predicateWithFormat:format argumentArray:nil] leftExpression];
                found = [[[left expressionValueWithObject:object context:nil] description] UTF8String];
            } @catch (NSException *exception) {
                found = [[exception name] isEqual:NSInvalidArgumentException] ? "raises" : "another exception";
            }
            if ((found == NULL) != (values[i].value == NULL) || (found != NULL && strcmp(found, values[i].value) != 0)) {
                printf("FAIL %s is %s\n", values[i].text, found ?: "nil");
                failures++;
            }
        }
        for (size_t i = 0; i < sizeof(matches) / sizeof(matches[0]); i++) {
            BOOL found = [[NSPredicate predicateWithFormat:[NSString stringWithUTF8String:matches[i].text] argumentArray:nil] evaluateWithObject:object];
            if (found != matches[i].matches) {
                printf("FAIL %s is %s\n", matches[i].text, found ? "true" : "false");
                failures++;
            }
        }
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
