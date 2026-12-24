/*
 Copyright (C) 2026 Lubos Dolezel

 Licensed under the MIT license, the same as the rest of this project.
*/
// Guest test for NSJSONSerialization buffered UTF-8 writer, reader leak fixes,
// exponents, UTF-8 BOM, surrogate pairs across chunk boundaries, depth limit, and streams.
#import <Foundation/Foundation.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

static int failures;
static void expect(BOOL cond, const char *label)
{
    printf("%s %s\n", cond ? "PASS" : "FAIL", label);
    failures += !cond;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSError *err = nil;

    NSNumber *n1 = [NSJSONSerialization JSONObjectWithData:[@"1e2" dataUsingEncoding:NSUTF8StringEncoding]
                                                 options:NSJSONReadingFragmentsAllowed error:&err];
    expect(n1 != nil && fabs([n1 doubleValue] - 100.0) < 1e-9, "single-digit exponent 1e2 == 100");

    NSNumber *n2 = [NSJSONSerialization JSONObjectWithData:[@"5e-3" dataUsingEncoding:NSUTF8StringEncoding]
                                                 options:NSJSONReadingFragmentsAllowed error:&err];
    expect(n2 != nil && fabs([n2 doubleValue] - 0.005) < 1e-9, "negative exponent 5e-3 == 0.005");

    NSNumber *nmin = [NSJSONSerialization JSONObjectWithData:[@"-9223372036854775808" dataUsingEncoding:NSUTF8StringEncoding]
                                                   options:NSJSONReadingFragmentsAllowed error:&err];
    expect(nmin != nil && [nmin longLongValue] == LLONG_MIN, "LLONG_MIN parses accurately");

    uint8_t bomJson[] = { 0xEF, 0xBB, 0xBF, '[', '1', ',', '2', ']' };
    NSArray *bomArr = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:bomJson length:sizeof(bomJson)]
                                                      options:0 error:&err];
    expect(bomArr != nil && [bomArr count] == 2, "UTF-8 BOM parses cleanly");

    uint8_t utf16le[] = { 0xFF, 0xFE, '[', 0, '1', 0, ',', 0, '2', 0, ']', 0 };
    NSArray *u16leArr = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:utf16le length:sizeof(utf16le)]
                                                        options:0 error:&err];
    expect(u16leArr != nil && [u16leArr count] == 2, "UTF-16LE BOM parses cleanly");

    uint8_t utf16be[] = { 0xFE, 0xFF, 0, '[', 0, '1', 0, ',', 0, '2', 0, ']' };
    NSArray *u16beArr = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:utf16be length:sizeof(utf16be)]
                                                        options:0 error:&err];
    expect(u16beArr != nil && [u16beArr count] == 2, "UTF-16BE BOM parses cleanly");

    unichar sp[260];
    for (int i = 0; i < 255; i++) sp[i] = 'x';
    sp[255] = 0xD83D; sp[256] = 0xDE00;
    sp[257] = 'y'; sp[258] = 'z'; sp[259] = '!';
    NSString *spStr = [NSString stringWithCharacters:sp length:260];
    NSData *spd = [NSJSONSerialization dataWithJSONObject:spStr options:NSJSONWritingFragmentsAllowed error:&err];
    NSString *spBack = [NSJSONSerialization JSONObjectWithData:spd options:NSJSONReadingFragmentsAllowed error:&err];
    expect([spBack isEqualToString:spStr], "surrogate pair split across 256-unichar chunk round-trips");

    err = nil;
    id badKey = [NSJSONSerialization JSONObjectWithData:[@"{1:2}" dataUsingEncoding:NSUTF8StringEncoding]
                                                options:0 error:&err];
    expect(badKey == nil && err != nil, "non-string dictionary key rejected");

    NSMutableString *deep = [NSMutableString string];
    for (int i = 0; i < 520; i++) [deep appendString:@"["];
    for (int i = 0; i < 520; i++) [deep appendString:@"]"];
    err = nil;
    id deepObj = [NSJSONSerialization JSONObjectWithData:[deep dataUsingEncoding:NSUTF8StringEncoding]
                                                 options:0 error:&err];
    expect(deepObj == nil && err != nil, "nesting depth > 512 rejected");

    NSOutputStream *os = [NSOutputStream outputStreamToMemory];
    [os open];
    NSDictionary *d = [NSDictionary dictionaryWithObject:[NSArray arrayWithObjects:@"a", @1, [NSNull null], nil]
                                                  forKey:@"k"];
    NSInteger nw = [NSJSONSerialization writeJSONObject:d toStream:os options:0 error:&err];
    NSData *out = [os propertyForKey:NSStreamDataWrittenToMemoryStreamKey];
    expect(nw > 0 && (NSUInteger)nw == [out length], "writeJSONObject:toStream: matches written bytes");

    NSInputStream *is = [NSInputStream inputStreamWithData:out];
    [is open];
    id sr = [NSJSONSerialization JSONObjectWithStream:is options:0 error:&err];
    expect([sr isEqual:d], "JSONObjectWithStream: round-trips");

    [pool drain];
    return failures ? 1 : 0;
}
