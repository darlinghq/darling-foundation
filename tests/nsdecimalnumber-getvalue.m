#import <Foundation/Foundation.h>
#include <math.h>
#include <string.h>

// -[NSValue getValue:] copies the value of the type -objCType names, which is double for NSDecimalNumber.

static int failures = 0;

static void checkValue(NSDecimalNumber *number, BOOL sized)
{
    struct { double value; unsigned char guard[8]; } out;
    unsigned char untouched[sizeof(out.guard)];
    double expected = [number doubleValue];

    memset(&out, 0xaa, sizeof(out));
    memset(untouched, 0xaa, sizeof(untouched));
    if (sized)
    {
        [number getValue:&out.value size:sizeof(out.value)];
    }
    else
    {
        [number getValue:&out.value];
    }

    BOOL same = isnan(expected) ? isnan(out.value) : memcmp(&out.value, &expected, sizeof(expected)) == 0;
    if (!same || memcmp(out.guard, untouched, sizeof(untouched)) != 0)
    {
        NSLog(@"FAIL: %@ (sized %d): got %g, expected %g", number, sized, out.value, expected);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool
    {
        NSArray *numbers = @[
            [NSDecimalNumber decimalNumberWithString:@"0.5"],
            [NSDecimalNumber decimalNumberWithString:@"-0.5"],
            [NSDecimalNumber decimalNumberWithString:@"1.5"],
            [NSDecimalNumber zero],
            [NSDecimalNumber decimalNumberWithString:@"-3"],
            [NSDecimalNumber notANumber],
            [NSDecimalNumber maximumDecimalNumber],
            [NSDecimalNumber decimalNumberWithString:@"1e-20"],
        ];
        for (NSDecimalNumber *number in numbers)
        {
            checkValue(number, NO);
            checkValue(number, YES);
        }
        if ([numbers count] != 8 || [[numbers objectAtIndex:0] doubleValue] != 0.5)
        {
            NSLog(@"FAIL: test values are not what the test expects");
            failures++;
        }
    }
    NSLog(@"%d failures", failures);
    return failures != 0;
}
