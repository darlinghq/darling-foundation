/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// A predicate format string may use the bitwise operators &, | and ^. They make the documented
// bitwiseAnd:with:, bitwiseOr:with: and bitwiseXor:with: function expressions, can be
// compared and be combined with arithmetic. && and || stay the logical operators.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

static NSPredicate *parse(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSPredicate *predicate = nil;
    @try {
        predicate = [NSPredicate predicateWithFormat:format arguments:args];
    } @catch (NSException *exception) {
        printf("  '%s' raised: %s\n", [format UTF8String], [[exception reason] UTF8String]);
    }
    va_end(args);
    return predicate;
}

int main(void) {
    @autoreleasepool {
        NSDictionary *object = @{@"flags": @6, @"kind": @1};

        NSPredicate *p = parse(@"(flags & %d) == 0", 1);
        CHECK(p != nil);
        CHECK([p evaluateWithObject:object]);
        NSExpression *lhs = [(NSComparisonPredicate *)p leftExpression];
        CHECK([lhs expressionType] == NSFunctionExpressionType);
        CHECK([[lhs function] isEqualToString:@"bitwiseAnd:with:"]);

        CHECK(![parse(@"(flags & 2) == 0") evaluateWithObject:object]);
        CHECK([parse(@"(flags | 1) == 7") evaluateWithObject:object]);
        CHECK([parse(@"(flags ^ 4) == 2") evaluateWithObject:object]);
        CHECK([[[(NSComparisonPredicate *)parse(@"(flags | 1) == 7") leftExpression] function] isEqualToString:@"bitwiseOr:with:"]);
        CHECK([[[(NSComparisonPredicate *)parse(@"(flags ^ 4) == 2") leftExpression] function] isEqualToString:@"bitwiseXor:with:"]);
        // Combined with arithmetic.
        CHECK([parse(@"(flags & 4) + kind == 5") evaluateWithObject:object]);
        // The logical operators are unchanged.
        CHECK([parse(@"kind == 1 && (flags & 2) != 0") evaluateWithObject:object]);
        CHECK([parse(@"kind == 2 || (flags & 1) == 0") evaluateWithObject:object]);
        NSPredicate *combined = parse(@"(removed == FALSE) AND (kind == %d OR kind == %d) AND ((flags & %d) == 0)", 1, 2, 8);
        NSDictionary *values = @{@"removed": @NO, @"kind": @1, @"flags": @6};
        CHECK([combined evaluateWithObject:values]);
    }
    printf("%s\n", failures ? "FAILED" : "PASSED");
    return failures ? 1 : 0;
}
