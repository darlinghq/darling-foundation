// CFLAGS: -framework Foundation
// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Lubos Dolezel
//
// Format strings can name a function by its full selector, also one with two arguments. A custom operator keeps working.
// Checked on macOS 26.7.3 (black-box). Prints PASS; the exit code is the number of failures.

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;

// function NULL: the format is refused; value nil: only the parsed expression is checked
static void check(const char *format, const char *function, NSUInteger count, id value) {
    NSString *text = [NSString stringWithUTF8String: format];
    BOOL right = NO;
    @try {
        NSExpression *expression = [NSExpression expressionWithFormat: @"%@", text] ? [NSExpression expressionWithFormat: text] : nil;
        right = function != NULL && [expression expressionType] == NSFunctionExpressionType
                && !strcmp([[expression function] UTF8String], function) && [[expression arguments] count] == count;
        if (right && value != nil) {
            NSDictionary *object = [NSDictionary dictionaryWithObject:
                    [NSArray arrayWithObjects: [NSNumber numberWithInt: 1], [NSNumber numberWithInt: 2], nil] forKey: @"a"];
            right = [[expression expressionValueWithObject: object context: nil] isEqual: value];
        }
    } @catch (NSException *exception) {
        right = function == NULL && [[exception name] isEqualToString: NSInvalidArgumentException];
    }
    if (!right) {
        printf("FAIL %s\n", format);
        failures++;
    }
}

@interface NSNumber (CustomOperator)
@end
@implementation NSNumber (CustomOperator)
- (BOOL) isBelow: (NSNumber *) other {
    return [self intValue] < [other intValue];
}
@end

static void holds(NSString *format) {
    NSDictionary *object = [NSDictionary dictionaryWithObjectsAndKeys: [NSArray arrayWithObjects:
            [NSNumber numberWithInt: 1], [NSNumber numberWithInt: 2], nil], @"a", [NSNumber numberWithInt: 3], @"b", nil];
    @try {
        if ([[NSPredicate predicateWithFormat: format] evaluateWithObject: object])
            return;
    } @catch (NSException *exception) {
    }
    printf("FAIL %s\n", [format UTF8String]);
    failures++;
}

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
#define INT(n) [NSNumber numberWithInt: n]
    check("count:(SELF)", "count:", 1, nil);
    check("count: (SELF)", "count:", 1, nil);
    check("count :(SELF)", "count:", 1, nil);
    check("count:()", "count:", 0, nil);
    check("count:({1,2})", "count:", 1, INT(2));
    check("sum:(a)", "sum:", 1, INT(3));
    check("max:({1,5,3})", "max:", 1, INT(5));
    check("uppercase:('ab')", "uppercase:", 1, @"AB");
    check("abs:(-3)", "abs:", 1, INT(3));
    check("add:to:(1,2)", "add:to:", 2, INT(3));
    check("add:to:( 1 , 2 )", "add:to:", 2, INT(3));
    check("from:subtract:(5,2)", "from:subtract:", 2, INT(3));
    check("multiply:by:(3,4)", "multiply:by:", 2, INT(12));
    check("divide:by:(8,4)", "divide:by:", 2, INT(2));
    check("modulus:by:(9,4)", "modulus:by:", 2, INT(1));
    check("raise:toPower:(2,3)", "raise:toPower:", 2, INT(8));
    check("bitwiseAnd:with:(6,3)", "bitwiseAnd:with:", 2, INT(2));
    check("castObject:toType:('3','NSNumber')", "castObject:toType:", 2, INT(3));
    check("objectFrom:withIndex:({4,5,6}, 1)", "objectFrom:withIndex:", 2, INT(5));
    check("2 * sum:(a)", "multiply:by:", 2, INT(6));
    check("count:(SELF) + 1", "add:to:", 2, nil);
    static const char *const refused[] = {"COUNT:(SELF)", "Count:(SELF)", "add(1,2)", "add:(1,2)", "now:()", "nosuch:(1)",
            "a:(1)", "count:SELF", "count::(SELF)"};
    for (unsigned i = 0; i < sizeof refused / sizeof *refused; i++)
        check(refused[i], NULL, 0, nil);
    holds(@"count:(a) == 2");
    holds(@"count:(a) == 2 AND min:(a) == 1");
    holds(@"max:(a) BETWEEN {1, 3}");
    holds(@"b == add:to:(1,2)");
    holds(@"b isBelow: 4");
    holds(@"b isBelow: add:to:(2,2)");
    if (!failures)
        printf("PASS\n");
    [pool drain];
    return failures;
}
