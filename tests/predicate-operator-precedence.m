/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// How the operators of a predicate format are grouped. Nearly every line gives another result, or an
// exception, when its operators are grouped another way. The test also passes on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(NSString *format, BOOL expected, id object) {
    @try {
        if ([[NSPredicate predicateWithFormat:format argumentArray:nil] evaluateWithObject:object] != expected) {
            printf("FAIL %s is not %d\n", [format UTF8String], expected);
            failures++;
        }
    } @catch (NSException *exception) {
        printf("FAIL %s raised %s\n", [format UTF8String], [[exception reason] UTF8String]);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        id object = @{ @"zero": @0, @"one": @1, @"two": @2, @"three": @3,
                       @"box": @{ @"two": @2, @"deep": @{ @"three": @3 } },
                       @"list": @[ @5, @6, @7 ], @"rows": @[ @{ @"two": @2 }, @[ @8, @9 ] ] };

        // AND before OR, NOT before both.
        expect(@"one == 0 AND one == 1 OR one == 1", YES, object);
        expect(@"one == 1 OR one == 1 AND one == 0", YES, object);
        expect(@"one == 0 && one == 1 || one == 1", YES, object);
        expect(@"one == 1 OR one == 0 AND one == 0 OR one == 0", YES, object);
        expect(@"NOT one == 1 AND one == 0", NO, object);
        expect(@"NOT one == 0 OR one == 1", YES, object);
        expect(@"one == 0 AND NOT one == 0 OR one == 1", YES, object);

        // Key paths before arithmetic.
        expect(@"box.two + 1 == 3", YES, object);
        expect(@"1 + box.two == 3", YES, object);
        expect(@"box.two * box.deep.three + box.two == 8", YES, object);
        expect(@"box.deep.three - 1 == 2", YES, object);
        expect(@"box.two ** 3 == 8", YES, object);
        expect(@"box.two & 3 == 2", YES, object);
        expect(@"SELF.two + 1 == 3", YES, object);
        expect(@"list.@count + 1 == 4", YES, object);
        expect(@"box.two + 1 BETWEEN {3, 4}", YES, object);

        // An index as well.
        expect(@"1 + list[0] == 6", YES, object);
        expect(@"list[0] + 1 == 6", YES, object);
        expect(@"2 * list[one] == 12", YES, object);
        expect(@"list[zero + 1] == 6", YES, object);
        expect(@"rows[0].two + 1 == 3", YES, object);
        expect(@"rows[1][0] == 8", YES, object);

        // Arithmetic, from the left, with a sign first.
        expect(@"two + three * two ** three == 26", YES, object);
        expect(@"two ** three ** two == 64", YES, object);
        expect(@"three - two - one == 0", YES, object);
        expect(@"-two ** two == 4", YES, object);
        expect(@"-two + three == 1", YES, object);
        expect(@"two ** -one ** two == 0.25", YES, object);

        // The bitwise operators are equal to each other and come after arithmetic.
        expect(@"one | two & two == 2", YES, object);
        expect(@"three ^ one & one == 0", YES, object);
        expect(@"one | three ^ one == 2", YES, object);
        expect(@"one + one & two == 2", YES, object);
        expect(@"two & one + one == 2", YES, object);

        // An assignment takes the whole expression.
        NSComparisonPredicate *assignment = (id)[NSPredicate predicateWithFormat:@"$v := one + 2 == 3"];
        if ([[assignment leftExpression] expressionType] == NSFunctionExpressionType) {
            printf("FAIL the assignment is an operand\n");
            failures++;
        }
    }
    if (failures == 0) printf("PASS\n");
    return failures != 0;
}
