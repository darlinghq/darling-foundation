// Copyright (C) 2026 Darling Team
//
// Guest test: NSScriptCoercionHandler without a registered coercer returns the value unchanged. QUIRK: observed on
// macOS 10.14.4 and 26.7.3, see NSScriptCoercionHandler.m.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void unchanged(const char *name, id value, Class cls)
{
    id result = [[NSScriptCoercionHandler sharedCoercionHandler] coerceValue:value toClass:cls];
    printf("%s: %s\n", result == value ? "PASS" : "FAIL", name);
    if (result != value)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        Class number = [NSNumber class], string = [NSString class];
        NSString *texts[] = { @"12", @"-3", @"1.5", @" 12 ", @"abc", @"5 apples", @"" };
        for (int i = 0; i < 7; i++)
            unchanged([texts[i] UTF8String], texts[i], number);
        unchanged("text to decimal number", @"12", [NSDecimalNumber class]);
        unchanged("text to data", @"abc", [NSData class]);
        unchanged("integer to text", [NSNumber numberWithInt:12], string);
        unchanged("double to text", [NSNumber numberWithDouble:1.5], string);
        unchanged("boolean to text", [NSNumber numberWithBool:YES], string);
        unchanged("URL to text", [NSURL URLWithString:@"http://a/b"], string);
        unchanged("list to number", [NSArray arrayWithObject:@"12"], number);
    }
    printf("%s failures=%d\n", failures ? "FAILED" : "PASSED", failures);
    return failures != 0;
}
