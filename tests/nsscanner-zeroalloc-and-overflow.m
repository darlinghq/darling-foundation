/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Guest test for NSScanner chunked zero-alloc numeric scans, overflow clamping,
// non-ASCII digit rejection, embedded NUL safety, and scanDecimal exponent handling.
#import <Foundation/Foundation.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>

static int failures;
static void expect(BOOL condition, const char *label)
{
    printf("%s %s\n", condition ? "PASS" : "FAIL", label);
    failures += !condition;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    unsigned u = 0;
    unsigned long long ull = 0;
    long long ll = 0;
    int iv = 0;
    NSScanner *s = [NSScanner scannerWithString:@"  0x1aF 0xffffffff 100000000"];
    expect([s scanHexInt:&u] && u == 0x1afu && [s scanLocation] == 7, "scanHexInt basic");
    expect([s scanHexInt:&u] && u == UINT_MAX && [s scanLocation] == 18, "scanHexInt UINT_MAX");
    expect([s scanHexInt:&u] && u == UINT_MAX && [s scanLocation] == 28, "scanHexInt overflow clamp");

    s = [NSScanner scannerWithString:@"0x"];
    u = 77u;
    expect(![s scanHexInt:&u] && u == 77u && [s scanLocation] == 0, "scanHexInt bare 0x leaves loc");

    s = [NSScanner scannerWithString:@"0xffffffffffffffff 10000000000000000"];
    expect([s scanHexLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 18, "scanHexLongLong max");
    expect([s scanHexLongLong:&ull] && ull == ULLONG_MAX && [s scanLocation] == 36, "scanHexLongLong overflow clamp");

    s = [NSScanner scannerWithString:@"+42 -9223372036854775808 -9223372036854775809 9223372036854775808"];
    expect([s scanLongLong:&ll] && ll == 42 && [s scanLocation] == 3, "scanLongLong leading +");
    expect([s scanLongLong:&ll] && ll == LLONG_MIN && [s scanLocation] == 24, "scanLongLong LLONG_MIN");
    expect([s scanLongLong:&ll] && ll == LLONG_MIN && [s scanLocation] == 45, "scanLongLong LLONG_MIN-1 clamp");
    expect([s scanLongLong:&ll] && ll == LLONG_MAX && [s scanLocation] == 65, "scanLongLong LLONG_MAX+1 clamp");

    s = [NSScanner scannerWithString:@"+7 -2147483648 -2147483649 2147483648"];
    expect([s scanInt:&iv] && iv == 7 && [s scanLocation] == 2, "scanInt leading +");
    expect([s scanInt:&iv] && iv == INT_MIN && [s scanLocation] == 14, "scanInt INT_MIN");
    expect([s scanInt:&iv] && iv == INT_MIN && [s scanLocation] == 26, "scanInt INT_MIN-1 clamp");
    expect([s scanInt:&iv] && iv == INT_MAX && [s scanLocation] == 37, "scanInt INT_MAX+1 clamp");

    unichar arabic[2] = { 0x0661, 0x0662 };
    NSString *arabicStr = [NSString stringWithCharacters:arabic length:2];
    s = [NSScanner scannerWithString:arabicStr];
    iv = 99;
    expect(![s scanInt:&iv] && iv == 99 && [s scanLocation] == 0, "scanInt rejects Arabic-Indic digits");

    unichar tokNul[6] = { '4', '2', '\0', '9', '9', ' ' };
    NSString *nulStr = [NSString stringWithCharacters:tokNul length:6];
    s = [NSScanner scannerWithString:nulStr];
    expect([s scanInt:&iv] && iv == 42 && [s scanLocation] == 2, "scanInt stops at embedded NUL");

    unichar skipNul[6] = { ' ', '\0', ' ', '7', '1', 'x' };
    NSString *skipNulStr = [NSString stringWithCharacters:skipNul length:6];
    unichar skipSetChars[2] = { ' ', '\0' };
    NSCharacterSet *skipSet = [NSCharacterSet characterSetWithCharactersInString:
        [NSString stringWithCharacters:skipSetChars length:2]];
    s = [NSScanner scannerWithString:skipNulStr];
    [s setCharactersToBeSkipped:skipSet];
    expect([s scanInt:&iv] && iv == 71 && [s scanLocation] == 5, "scanInt skips embedded NUL in skip set");

    NSDecimal d = { 0 };
    double dv = 0.0;
    s = [NSScanner scannerWithString:@"1.5end"];
    expect([s scanDouble:&dv] && fabs(dv - 1.5) < 1e-9 && [s scanLocation] == 3, "scanDouble stops before non-numeric e with value 1.5");
    expect([s scanString:@"end" intoString:NULL], "scanDouble leaves end intact");

    NSMutableString *oneDot128 = [NSMutableString stringWithString:@"1."];
    for (int i = 0; i < 128; i++)
        [oneDot128 appendString:@"0"];
    s = [NSScanner scannerWithString:oneDot128];
    expect([s scanDouble:&dv] && fabs(dv - 1.0) < 1e-9 && [s scanLocation] == 130, "scanDecimal 1. + 128 zeros equals 1.0");

    NSMutableString *one128 = [NSMutableString stringWithString:@"1"];
    for (int i = 0; i < 128; i++)
        [one128 appendString:@"0"];
    s = [NSScanner scannerWithString:one128];
    expect([s scanDecimal:&d] && d._exponent == 127 && [s scanLocation] == 129, "scanDecimal 1 + 128 zeros clamps exponent to 127");

    NSMutableString *spaces = [NSMutableString string];
    for (int i = 0; i < 130; i++)
        [spaces appendString:@" "];
    [spaces appendString:@"42z"];
    s = [NSScanner scannerWithString:spaces];
    expect([s scanInt:&iv] && iv == 42 && [s scanLocation] == 132, "scanInt skips >128 spaces across chunk boundary");

    s = [NSScanner scannerWithString:@"1e999999999999999999999999"];
    expect([s scanDecimal:&d] && d._exponent == 127 && [s scanLocation] == 26, "scanDecimal huge exponent clamps to 127");

    s = [NSScanner scannerWithString:@"1e-999999999999999999999999"];
    expect([s scanDecimal:&d] && d._exponent == -128 && [s scanLocation] == 27, "scanDecimal huge neg exponent clamps to -128");

    NSMutableString *many = [NSMutableString string];
    for (int i = 0; i < 512; i++)
        [many appendString:@"1234567 "];
    s = [NSScanner scannerWithString:many];
    int count = 0;
    while ([s scanInt:&iv] && iv == 1234567)
        count++;
    expect(count == 512 && [s isAtEnd], "512-token scanInt matches all values");

    [pool drain];
    return failures ? 1 : 0;
}
