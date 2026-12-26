/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// How function expressions are written in a predicate's format, as on macOS 26.7.3 (the test passes there too).
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(NSString *name, NSString *expected, id (^make)(void)) {
    NSString *format = nil;
    @try {
        format = [make() description];
    } @catch (NSException *exception) {
        format = [@"raised " stringByAppendingString:[exception reason] ?: @""];
    }
    if (![format isEqualToString:expected]) {
        printf("FAIL %s: %s, not %s\n", [name UTF8String], [format UTF8String], [expected UTF8String]);
        failures++;
    }
}

static NSExpression *function(NSString *name, NSArray *arguments) {
    return [NSExpression expressionForFunction:name arguments:arguments];
}

int main(void) {
    @autoreleasepool {
        NSExpression *a = [NSExpression expressionForKeyPath:@"a"], *b = [NSExpression expressionForKeyPath:@"b"];
        NSExpression *two = [NSExpression expressionForConstantValue:@2], *text = [NSExpression expressionForConstantValue:@"s"];
        NSExpression *variable = [NSExpression expressionForVariable:@"v"];

        NSDictionary *operators = @{@"add:to:": @"+", @"from:subtract:": @"-", @"multiply:by:": @"*", @"divide:by:": @"/",
                                    @"raise:toPower:": @"**", @"bitwiseAnd:with:": @"&", @"bitwiseOr:with:": @"|",
                                    @"bitwiseXor:with:": @"^", @"leftshift:by:": @"<<", @"rightshift:by:": @">>"};
        for (NSString *name in operators) {
            NSString *op = operators[name], *plain = [NSString stringWithFormat:@"a %@ b", op];
            NSExpression *inner = function(name, @[a, b]);
            expect(name, plain, ^id { return inner; });
            expect(name, [NSString stringWithFormat:@"(%@) %@ 2", plain, op], ^id { return function(name, @[inner, two]); });
            expect(name, [NSString stringWithFormat:@"2 %@ (%@)", op, plain], ^id { return function(name, @[two, inner]); });
        }

        NSExpression *sum = function(@"add:to:", @[a, two]);
        expect(@"not", @"~a", ^id { return function(@"onesComplement:", @[a]); });
        expect(@"not", @"~~a", ^id { return function(@"onesComplement:", @[function(@"onesComplement:", @[a])]); });
        expect(@"not", @"(~a + 2)", ^id { return function(@"onesComplement:", @[sum]); });
        expect(@"abs", @"abs:(a)", ^id { return function(@"abs:", @[a]); });
        expect(@"abs", @"abs:(a + 2)", ^id { return function(@"abs:", @[sum]); });
        expect(@"sqrt", @"sqrt:(a)", ^id { return function(@"sqrt:", @[a]); });
        expect(@"modulus", @"modulus:by:(a, b)", ^id { return function(@"modulus:by:", @[a, b]); });

        // A function of an object.
        NSDictionary *calls = @{@"FUNCTION(a, \"f:\")": @[], @"FUNCTION(a, \"f:\" , $v)": @[variable], @"FUNCTION(a, \"f:\" , \"s\")": @[text],
                                @"FUNCTION(a, \"f:\" , $v, 2)": @[variable, two], @"FUNCTION(a, \"f:\" , a + 2)": @[sum]};
        for (NSString *format in calls)
            expect(@"call", format, ^id { return [NSExpression expressionForFunction:a selectorName:@"f:" arguments:calls[format]]; });
        expect(@"call", @"FUNCTION(FUNCTION(a, \"f\"), \"g:\" , 2)", ^id {
            return [NSExpression expressionForFunction:[NSExpression expressionForFunction:a selectorName:@"f" arguments:@[]] selectorName:@"g:" arguments:@[two]];
        });

        NSDictionary *parsed = @{@"(a + b) * c == 1": @"(a + b) * c == 1", @"a + b * c == 1": @"a + (b * c) == 1", @"a - (b - c) == 1": @"a - (b - c) == 1",
                                 @"a[0] == 1": @"a[0] == 1", @"a[FIRST] == 1": @"a[FIRST] == 1", @"(a + b)[1] == 1": @"(a + b)[1] == 1",
                                 @"abs(a) == 1": @"abs:(a) == 1", @"now() == 1": @"now() == 1", @"a.b.c + 1 == 1": @"a.b.c + 1 == 1"};
        for (NSString *format in parsed)
            expect(format, parsed[format], ^id { return [NSPredicate predicateWithFormat:format]; });
    }
    printf(failures ? "FAIL (%d)\n" : "PASS\n", failures);
    return failures != 0;
}
