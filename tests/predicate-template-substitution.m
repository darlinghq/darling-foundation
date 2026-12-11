/*
 * Copyright (C) 2026 Lubos Dolezel
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>
#include <stdio.h>

#define CHECK(condition) do { \
    if (!(condition)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); return 1; } \
} while (0)

int main(void)
{
    @autoreleasepool {
        NSPredicate *predicate = [NSPredicate predicateWithFormat:@"name == $NAME AND count == $COUNT"];
        NSDictionary *record = @{@"name": @"Ada", @"count": @3};
        NSPredicate *matching = [predicate predicateWithSubstitutionVariables:@{@"NAME": @"Ada", @"COUNT": @3}];
        NSPredicate *other = [predicate predicateWithSubstitutionVariables:@{@"NAME": @"Ada", @"COUNT": @4}];
        CHECK([matching evaluateWithObject:record]);
        CHECK(![other evaluateWithObject:record]);
        CHECK([matching evaluateWithObject:record]);

        NSPredicate *nullable = [NSPredicate predicateWithFormat:@"name == $NAME"];
        NSPredicate *nullBinding = [nullable predicateWithSubstitutionVariables:@{@"NAME": [NSNull null]}];
        CHECK([nullBinding evaluateWithObject:@{}]);
        CHECK(![nullBinding evaluateWithObject:record]);
    }
    puts("PASS: predicate template value substitution");
    return 0;
}
