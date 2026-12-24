// SPDX-License-Identifier: GPL-3.0-or-later
// Darling guest regression test for NSConstantNumbers and NSNumber fixes.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <limits.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

@interface NSNumber (PrivateTest)
- (NSComparisonResult)_reverseCompare:(id)other;
- (CFNumberType)_cfNumberType;
- (Boolean)_getValue:(void *)value forType:(CFNumberType)type;
@end

@interface TestBoxedNumber : NSNumber {
    const char *_type;
    union { int64_t s; uint64_t u; double d; } _v;
}
+ (instancetype)withSigned:(int64_t)s type:(const char *)t;
+ (instancetype)withUnsigned:(uint64_t)u type:(const char *)t;
+ (instancetype)withDouble:(double)d;
@end

@implementation TestBoxedNumber
+ (instancetype)withSigned:(int64_t)s type:(const char *)t {
    TestBoxedNumber *n = [[[self alloc] init] autorelease];
    n->_type = t; n->_v.s = s; return n;
}
+ (instancetype)withUnsigned:(uint64_t)u type:(const char *)t {
    TestBoxedNumber *n = [[[self alloc] init] autorelease];
    n->_type = t; n->_v.u = u; return n;
}
+ (instancetype)withDouble:(double)d {
    TestBoxedNumber *n = [[[self alloc] init] autorelease];
    n->_type = @encode(double); n->_v.d = d; return n;
}
- (const char *)objCType { return _type; }
- (void)getValue:(void *)buf { memcpy(buf, &_v, 8); }
- (long long)longLongValue {
    if (_type[0] == 'd') return (long long)_v.d;
    return (long long)_v.s;
}
- (unsigned long long)unsignedLongLongValue {
    if (_type[0] == 'd') return (unsigned long long)_v.d;
    return _v.u;
}
- (long)longValue { return (long)[self longLongValue]; }
- (unsigned long)unsignedLongValue { return (unsigned long)[self unsignedLongLongValue]; }
- (int)intValue { return (int)[self longLongValue]; }
- (unsigned int)unsignedIntValue { return (unsigned int)[self unsignedLongLongValue]; }
- (short)shortValue { return (short)[self longLongValue]; }
- (unsigned short)unsignedShortValue { return (unsigned short)[self unsignedLongLongValue]; }
- (char)charValue { return (char)[self longLongValue]; }
- (unsigned char)unsignedCharValue { return (unsigned char)[self unsignedLongLongValue]; }
- (double)doubleValue {
    if (_type[0] == 'd') return _v.d;
    if (_type[0] == 'Q') return (double)_v.u;
    return (double)_v.s;
}
- (float)floatValue { return (float)[self doubleValue]; }
- (BOOL)boolValue { return _type[0] == 'd' ? _v.d != 0.0 : _v.u != 0; }
@end

int main(void)
{
    @autoreleasepool
    {
        // Constant literals vs booleans, dynamic numbers, NSDecimalNumber, NaN, and extremes.
        CHECK([@0 compare:@NO] == NSOrderedSame);
        CHECK([@1 compare:@YES] == NSOrderedSame);
        CHECK([@2 compare:@YES] == NSOrderedDescending);
        CHECK([@(-1) compare:@NO] == NSOrderedAscending);
        CHECK([@(ULLONG_MAX) compare:@YES] == NSOrderedDescending);
        CHECK([@(ULLONG_MAX) compare:@(-1)] == NSOrderedDescending);
        CHECK([@1.5 compare:@1] == NSOrderedDescending);
        CHECK([@(-0.5) compare:@(-1)] == NSOrderedDescending);
        CHECK([@(-0.5) compare:@0] == NSOrderedAscending);
        CHECK([@1 isEqualToNumber:[NSNumber numberWithInt:1]]);
        CHECK([@42 hash] == [[NSNumber numberWithInt:42] hash]);
        CHECK([@(-1) hash] == [[NSNumber numberWithInt:-1] hash]);
        CHECK([@(INT32_MIN) hash] == [[NSNumber numberWithInt:INT32_MIN] hash]);
        CHECK([@(INT64_MAX) hash] == [[NSNumber numberWithLongLong:INT64_MAX] hash]);
        CHECK([@(INT64_MIN) hash] == [[NSNumber numberWithLongLong:INT64_MIN] hash]);
        CHECK([@(UINT32_MAX) hash] == [[NSNumber numberWithUnsignedInt:UINT32_MAX] hash]);
        CHECK([@(ULLONG_MAX) hash] == [[NSNumber numberWithUnsignedLongLong:ULLONG_MAX] hash]);
        CHECK([@1.5 hash] == [[NSNumber numberWithDouble:1.5] hash]);
        CHECK([@(-0.5) hash] == [[NSNumber numberWithDouble:-0.5] hash]);
        CHECK([@(-0.0) compare:@(0.0)] == NSOrderedAscending);
        CHECK([@(INFINITY) compare:@(ULLONG_MAX)] == NSOrderedDescending);
        CHECK([@(-INFINITY) compare:@(INT64_MIN)] == NSOrderedAscending);
        CHECK([@(NAN) compare:@(-0.0)] == NSOrderedDescending);
        CHECK([@(NAN) compare:@(0.0)] == NSOrderedAscending);
        CHECK([@(NAN) compare:@(INFINITY)] == NSOrderedAscending);
        CHECK([@(NAN) compare:@(-INFINITY)] == NSOrderedDescending);

        struct { int64_t high; uint64_t low; } h128 = {1, 0};
        CFNumberRef cfHigh = CFNumberCreate(kCFAllocatorDefault, (CFNumberType)17, &h128);
        h128.high = -1; h128.low = 0;
        CFNumberRef cfNegHigh = CFNumberCreate(kCFAllocatorDefault, (CFNumberType)17, &h128);
        CHECK(cfHigh != NULL && cfNegHigh != NULL);
        if (cfHigh && cfNegHigh) {
            CHECK([@(ULLONG_MAX) compare:(NSNumber *)cfHigh] == NSOrderedAscending);
            CHECK([@(INT64_MIN) compare:(NSNumber *)cfNegHigh] == NSOrderedDescending);
            CHECK([@1.5 compare:(NSNumber *)cfHigh] == NSOrderedAscending);
            CHECK([@1.5 compare:(NSNumber *)cfNegHigh] == NSOrderedDescending);
        }
        if (cfHigh) CFRelease(cfHigh);
        if (cfNegHigh) CFRelease(cfNegHigh);

        NSDecimalNumber *dec = [NSDecimalNumber decimalNumberWithString:@"1.5"];
        CHECK([@1 compare:dec] == NSOrderedAscending);
        CHECK([@2 compare:dec] == NSOrderedDescending);

        BOOL threw = NO;
        @try { (void)[@1 compare:nil]; } @catch (NSException *e) { threw = [e.name isEqualToString:NSInvalidArgumentException]; }
        CHECK(threw);
        CHECK([@1 isEqualToNumber:nil] == NO);

        // NSNumber base-class subclass tests.
        TestBoxedNumber *s1 = [TestBoxedNumber withSigned:1 type:@encode(long long)];
        TestBoxedNumber *sNeg1 = [TestBoxedNumber withSigned:-1 type:@encode(long long)];
        TestBoxedNumber *uMax = [TestBoxedNumber withUnsigned:ULLONG_MAX type:@encode(unsigned long long)];
        TestBoxedNumber *f15 = [TestBoxedNumber withDouble:1.5];
        TestBoxedNumber *fNaN = [TestBoxedNumber withDouble:NAN];
        CHECK([s1 compare:f15] == NSOrderedAscending);
        CHECK([uMax compare:sNeg1] == NSOrderedDescending);
        CHECK([sNeg1 compare:uMax] == NSOrderedAscending);
        CHECK([fNaN compare:s1] == NSOrderedAscending);
        CHECK([fNaN compare:sNeg1] == NSOrderedDescending);
        CHECK([fNaN compare:fNaN] == NSOrderedSame);
        CHECK([s1 isEqualToNumber:nil] == NO);
        threw = NO;
        @try { (void)[s1 _reverseCompare:nil]; } @catch (NSException *e) { threw = [e.name isEqualToString:NSInvalidArgumentException]; }
        CHECK(threw);

        struct { int64_t high; uint64_t low; } i128 = {0, 0};
        int32_t out32 = 0;
        CHECK([uMax _getValue:&i128 forType:(CFNumberType)17] && i128.high == 0 && i128.low == UINT64_MAX);
        CHECK([@1.5 _getValue:&out32 forType:kCFNumberIntType] == NO && out32 == 1);
        CHECK([@1 _getValue:NULL forType:kCFNumberIntType] == YES);
        CHECK([s1 _getValue:&i128 forType:(CFNumberType)99] == NO);
        CHECK([@1 _getValue:&i128 forType:(CFNumberType)99] == NO);
    }
    if (failures != 0) {
        printf("%d failures\n", failures);
        return 1;
    }
    printf("PASS: NSConstantNumbers and NSNumber regressions\n");
    return 0;
}
