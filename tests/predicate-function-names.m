/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// The bare function names accepted in a predicate format string include the documented
// string, bitwise, now and random functions, not only the aggregate and math ones.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

static BOOL parses(NSString *format) {
    @try {
        return [NSPredicate predicateWithFormat:format] != nil;
    } @catch (NSException *exception) {
        printf("  '%s' raised: %s\n", [format UTF8String], [[exception reason] UTF8String]);
        return NO;
    }
}

static BOOL holds(NSString *format, id object) {
    @try {
        return [[NSPredicate predicateWithFormat:format] evaluateWithObject:object];
    } @catch (NSException *exception) {
        printf("  '%s' raised: %s\n", [format UTF8String], [[exception reason] UTF8String]);
        return NO;
    }
}

int main(void) {
    @autoreleasepool {
        NSDictionary *object = @{@"title": @"MiXed", @"n": @5, @"nums": @[@1, @2, @3],
                                 @"when": [NSDate dateWithTimeIntervalSince1970:0]};

        CHECK(holds(@"lowercase(title) == 'mixed'", object));
        CHECK(holds(@"uppercase(title) == 'MIXED'", object));
        CHECK(!holds(@"lowercase(title) == 'MiXed'", object));
        CHECK(holds(@"noindex(title) == 'MiXed'", object));

        // A numeric function that was rejected before.
        CHECK(holds(@"onesComplement(n) == -6", object));

        // Zero-argument functions name a no-colon selector.
        CHECK(holds(@"now() > when", object));
        CHECK(parses(@"random() >= 0"));

        // The functions that were already accepted still parse and evaluate.
        CHECK(holds(@"abs(-3) == 3", object));
        CHECK(holds(@"sum(nums) == 6", object));

        // Names that are not functions, and the wrong argument count, are still refused.
        BOOL refused = NO;
        @try {
            [NSPredicate predicateWithFormat:@"nosuchfunction(title) == 'x'"];
        } @catch (NSException *exception) {
            refused = YES;
        }
        CHECK(refused);
        refused = NO;
        @try {
            [NSPredicate predicateWithFormat:@"now(1) > 0"];
        } @catch (NSException *exception) {
            refused = YES;
        }
        CHECK(refused);
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
