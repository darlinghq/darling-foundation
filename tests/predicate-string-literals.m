/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Text in quotes in a predicate format, with letters outside ASCII. The test also passes on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(NSString *literal, NSString *expected) {
    @try {
        NSPredicate *predicate = [NSPredicate predicateWithFormat:[@"SELF == " stringByAppendingString:literal] argumentArray:nil];
        id value = [[(NSComparisonPredicate *)predicate rightExpression] constantValue];
        if (![value isEqual:expected] || ![predicate evaluateWithObject:expected]) {
            printf("FAIL %s gives %s\n", [literal UTF8String], [[value description] UTF8String]);
            failures++;
        }
    } @catch (NSException *exception) {
        printf("FAIL %s raised %s\n", [literal UTF8String], [[exception reason] UTF8String]);
        failures++;
    }
}

int main(void) {
    @autoreleasepool {
        // ASCII only: these also passed when the text was read in the system encoding.
        expect(@"'plain'", @"plain");
        expect(@"''", @"");
        expect(@"'100 %'", @"100 %");

        expect(@"'é'", @"é");
        expect(@"\"é\"", @"é");
        expect(@"'Zoë und Jürgen'", @"Zoë und Jürgen");
        expect(@"\"日本\"", @"日本");
        expect(@"'\U0001F600'", @"\U0001F600");
        expect(@"'a\"é'", @"a\"é");
        expect(@"\"é'日\"", @"é'日");
        expect(@"'é\\n日'", @"é\n日");
        expect(@"'\\é'", @"é");
        expect(@"'\\日本'", @"日本");
        expect(@"'%é'", @"%é");
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
