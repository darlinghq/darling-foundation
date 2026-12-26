// NSJSONSerialization writes a floating-point number with the 17 digits it takes to read the same number again, as
// measured on macOS 26.7.3, and refuses NaN and infinity. The test also passes on macOS.
// Build: clang json-number-digits.m -framework Foundation
#import <Foundation/Foundation.h>
#include <float.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    int failures = 0;
    @autoreleasepool {
        NSDictionary *expected = @{
            @"0.10000000000000001" : [NSNumber numberWithDouble:0.1],
            @"0.33333333333333331" : [NSNumber numberWithDouble:1.0 / 3],
            @"0.10000000149011612" : [NSNumber numberWithFloat:0.1f],
            @"0" : [NSNumber numberWithDouble:0],
            @"-0" : [NSNumber numberWithDouble:-0.0],
            @"100" : [NSNumber numberWithDouble:100],
            @"1.5" : [NSNumber numberWithDouble:1.5],
            @"1e+20" : [NSNumber numberWithDouble:1e20],
            @"1.7976931348623157e+308" : [NSNumber numberWithDouble:DBL_MAX],
            @"18446744073709551615" : [NSNumber numberWithUnsignedLongLong:ULLONG_MAX],
            @"-5" : [NSNumber numberWithInt:-5],
            @"0.1" : [NSDecimalNumber decimalNumberWithString:@"0.1"],
            @"1.23456789012345678901234567" : [NSDecimalNumber decimalNumberWithString:@"1.23456789012345678901234567"],
        };
        for (NSString *text in expected) {
            NSData *data = [NSJSONSerialization dataWithJSONObject:@[ expected[text] ] options:0 error:NULL];
            NSString *found = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
            if (![found isEqual:[NSString stringWithFormat:@"[%@]", text]]) {
                printf("FAIL %s is %s\n", [text UTF8String], [found UTF8String]);
                failures++;
            }
        }
        // JSON has no text for these
        for (NSNumber *number in @[ @(NAN), @(-INFINITY), [NSNumber numberWithFloat:INFINITY], [NSDecimalNumber notANumber] ]) {
            NSString *raised = nil;
            @try {
                [NSJSONSerialization dataWithJSONObject:@{@"a" : @[ number ]} options:0 error:NULL];
            } @catch (NSException *exception) {
                raised = [exception name];
            }
            if ([NSJSONSerialization isValidJSONObject:@[ number ]] || ![raised isEqual:NSInvalidArgumentException]) {
                printf("FAIL %s is written, exception %s\n", [[number description] UTF8String], [raised UTF8String]);
                failures++;
            }
        }
    }
    if (failures == 0)
        printf("PASS\n");
    return failures != 0;
}
