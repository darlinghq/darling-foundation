/* Copyright (C) 2026 Lubos Dolezel */
// -rangeOfString: compares canonically equivalent sequences (NSLiteralSearch turns that off). The cases where both
// strings are ASCII and the cases where only one is must answer as before.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(const char *what, NSString *string, NSString *target, NSStringCompareOptions options,
                   NSUInteger location, NSUInteger length)
{
    NSRange found = [string rangeOfString:target options:options];
    if (found.location != location || found.length != length)
    {
        printf("FAIL %s: {%lu, %lu}\n", what, (unsigned long)found.location, (unsigned long)found.length);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool
    {
        NSString *ascii = [NSString stringWithUTF8String:"one/two/Three\r\nfour"];
        NSString *marked = [NSString stringWithUTF8String:"cafe\xcc\x81 /\xcc\x81 end"];

        expect("ascii", ascii, @"two", 0, 4, 3);
        expect("ascii miss", ascii, @"five", 0, NSNotFound, 0);
        expect("ascii case", ascii, @"three", NSCaseInsensitiveSearch, 8, 5);
        expect("ascii backwards", ascii, @"/", NSBackwardsSearch, 7, 1);
        expect("ascii anchored", ascii, @"two", NSAnchoredSearch, NSNotFound, 0);
        expect("ascii line end", ascii, @"\n", 0, 14, 1);
        // A combining mark after the match makes it part of another character.
        expect("mark after match", marked, @"cafe", 0, NSNotFound, 0);
        expect("mark after separator", marked, @"/", 0, NSNotFound, 0);
        expect("literal", marked, @"cafe", NSLiteralSearch, 0, 4);
        expect("composed target", marked, [NSString stringWithUTF8String:"caf\xc3\xa9"], 0, 0, 5);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
