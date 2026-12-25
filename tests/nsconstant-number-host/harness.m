/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Host unit test harness for real NSConstantNumbers.m and NSNumber.m. */
#import "mock.h"

@implementation NSObject
+ (id)alloc { MockCFObj *o = (MockCFObj *)class_createInstance(self, 0); o->_rc = 1; return o; }
+ (Class)class { return self; }
+ (id)self { return self; }
- (Class)class { return object_getClass(self); }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc == 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { object_dispose(self); }
- (BOOL)isNSNumber__ { return NO; }
- (BOOL)respondsToSelector:(SEL)sel { (void)sel; return NO; }
- (void)doesNotRecognizeSelector:(SEL)cmd { (void)cmd; g_dead_msgs++; }
@end
@implementation NSString
- (const char *)UTF8String { return ""; }
- (BOOL)isEqualToString:(NSString *)o { return o && strcmp([self UTF8String], [o UTF8String]) == 0; }
@end
@implementation MockConstString
- (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; }
- (const char *)UTF8String { return c_string; }
- (BOOL)isEqual:(id)o { return o && strcmp(c_string, [(NSString *)o UTF8String]) == 0; }
- (BOOL)isEqualToString:(NSString *)o { return o && strcmp(c_string, [o UTF8String]) == 0; }
- (BOOL)isNSNumber__ { return NO; }
@end
@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt;
    NSException *e = [NSException alloc]; e->_name = name; @throw e;
}
- (NSString *)name { return _name; }
@end
@implementation NSCoder
- (BOOL)allowsKeyedCoding { return NO; } - (BOOL)containsValueForKey:(NSString *)k { (void)k; return NO; }
- (BOOL)decodeBoolForKey:(NSString *)k { (void)k; return NO; } - (int64_t)decodeInt64ForKey:(NSString *)k { (void)k; return 0; }
- (double)decodeDoubleForKey:(NSString *)k { (void)k; return 0.0; } - (id)_decodePropertyListForKey:(NSString *)k { (void)k; return nil; }
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p { (void)t; (void)p; }
- (void)encodeBool:(BOOL)b forKey:(NSString *)k { (void)b; (void)k; } - (void)encodeInt64:(int64_t)i forKey:(NSString *)k { (void)i; (void)k; }
- (void)encodeDouble:(double)d forKey:(NSString *)k { (void)d; (void)k; } - (void)_encodePropertyList:(id)o forKey:(NSString *)k { (void)o; (void)k; }
- (void)encodeValueOfObjCType:(const char *)t at:(const void *)p { (void)t; (void)p; }
@end
@implementation NSKeyedArchiver @end
@implementation NSKeyedUnarchiver @end
@implementation NSScanner
+ (id)scannerWithString:(NSString *)s { (void)s; return nil; }
- (BOOL)scanDecimal:(NSDecimal *)d { (void)d; return NO; }
@end
@implementation NSValue
- (const char *)objCType { return ""; }
- (void)getValue:(void *)buf { (void)buf; }
@end
@implementation NSDecimalNumber
+ (NSDecimalNumber *)notANumber { return nil; }
- (NSDecimal)decimalValue { NSDecimal d = {0}; return d; }
@end
@implementation NSPlaceholderValue @end

@implementation MockCFObj
- (BOOL)isNSNumber__ { return YES; }
- (NSUInteger)hash {
    if (_cfTypeID == kMockBooleanTypeID) return _CFHashInt(_boolVal ? 1 : 0);
    if (_isFloat) return _CFHashDouble(_dval);
    if (_numType == _kCFNumberSInt128Type) return _CFHashDouble(ref_i128_to_d(&_i128));
    if (_numType == kCFNumberSInt8Type || _numType == kCFNumberSInt16Type || _numType == kCFNumberSInt32Type ||
        _numType == kCFNumberCharType || _numType == kCFNumberShortType || _numType == kCFNumberIntType)
        return _CFHashInt((long)_ival);
    return _CFHashDouble((double)_ival);
}
- (NSComparisonResult)compare:(NSNumber *)other {
    if (!other) [NSException raise:NSInvalidArgumentException format:@"nil"];
    if (_cfTypeID == kMockBooleanTypeID) {
        MockCFObj *tmp = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt8Type, &(int8_t){_boolVal ? 1 : 0});
        NSComparisonResult r = (NSComparisonResult)CFNumberCompare(tmp, (CFNumberRef)other, NULL);
        CFRelease(tmp);
        return r;
    }
    return (NSComparisonResult)CFNumberCompare(self, (CFNumberRef)other, NULL);
}
- (NSComparisonResult)_reverseCompare:(id)other {
    if (!other) [NSException raise:NSInvalidArgumentException format:@"nil"];
    NSComparisonResult r = [self compare:other];
    return r == NSOrderedAscending ? NSOrderedDescending : (r == NSOrderedDescending ? NSOrderedAscending : NSOrderedSame);
}
@end
@implementation __NSCFNumber @end
@implementation __NSCFBoolean
SINGLETON_RR()
- (CFTypeID)_cfTypeID { return kMockBooleanTypeID; }
@end

#import "nsnumber_body.inc"
#import "nsconst_body.inc"

@interface CustomNum : NSNumber { @public const char *_type; union { int64_t s; uint64_t u; double d; } _v; }
+ (instancetype)signedVal:(int64_t)s type:(const char *)t;
+ (instancetype)unsignedVal:(uint64_t)u;
+ (instancetype)doubleVal:(double)d;
@end
@implementation CustomNum
+ (instancetype)signedVal:(int64_t)s type:(const char *)t { CustomNum *c = [CustomNum alloc]; c->_type = t; c->_v.s = s; return c; }
+ (instancetype)unsignedVal:(uint64_t)u { CustomNum *c = [CustomNum alloc]; c->_type = "Q"; c->_v.u = u; return c; }
+ (instancetype)doubleVal:(double)d { CustomNum *c = [CustomNum alloc]; c->_type = "d"; c->_v.d = d; return c; }
- (const char *)objCType { return _type; }
- (long long)longLongValue { return _type[0] == 'd' ? (long long)_v.d : _v.s; }
- (unsigned long long)unsignedLongLongValue { return _type[0] == 'd' ? (unsigned long long)_v.d : _v.u; }
- (double)doubleValue { return _type[0] == 'd' ? _v.d : (_type[0] == 'Q' ? (double)_v.u : (double)_v.s); }
- (BOOL)boolValue { return _v.u != 0; }
@end

@interface FakeDecimal : NSNumber { @public double _val; }
+ (instancetype)withDouble:(double)d;
@end
@implementation FakeDecimal
+ (instancetype)withDouble:(double)d { FakeDecimal *f = [FakeDecimal alloc]; f->_val = d; return f; }
- (const char *)objCType { return "d"; }
- (double)doubleValue { return _val; }
- (NSComparisonResult)compare:(NSNumber *)other {
    double o = [other doubleValue];
    return _val < o ? NSOrderedAscending : (_val > o ? NSOrderedDescending : NSOrderedSame);
}
@end

static int g_pass = 0, g_fail = 0;
#define CHECK(c) do { if (c) g_pass++; else { printf("FAIL line %d: %s\n", __LINE__, #c); g_fail++; } } while (0)

static NSConstantIntegerNumber *mk_ci(const char *enc, long long v) {
    struct __NSConstantIntegerNumberLayout *p = calloc(1, sizeof(*p));
    p->isa = objc_getClass("NSConstantIntegerNumber"); p->encoding = enc; p->value = v;
    return (NSConstantIntegerNumber *)(void *)p;
}
static NSConstantFloatNumber *mk_cf(float v) {
    struct __NSConstantFloatNumberLayout *p = calloc(1, sizeof(*p));
    p->isa = objc_getClass("NSConstantFloatNumber"); p->value = v;
    return (NSConstantFloatNumber *)(void *)p;
}
static NSConstantDoubleNumber *mk_cd(double v) {
    struct __NSConstantDoubleNumberLayout *p = calloc(1, sizeof(*p));
    p->isa = objc_getClass("NSConstantDoubleNumber"); p->value = v;
    return (NSConstantDoubleNumber *)(void *)p;
}

static BOOL throws_nil(NSNumber *target, int rev) {
    BOOL caught = NO;
    @try {
        if (rev) (void)[target _reverseCompare:nil];
        else (void)[target compare:nil];
    } @catch (NSException *e) {
        caught = [[e name] isEqualToString:NSInvalidArgumentException];
    }
    return caught;
}

int main(void) {
    Class bCls = objc_getClass("__NSCFBoolean");
    MockCFObj *bTrue = (MockCFObj *)class_createInstance(bCls, 0);
    bTrue->_cfTypeID = kMockBooleanTypeID; bTrue->_boolVal = 1; bTrue->_immortal = 1; bTrue->_rc = 1;
    MockCFObj *bFalse = (MockCFObj *)class_createInstance(bCls, 0);
    bFalse->_cfTypeID = kMockBooleanTypeID; bFalse->_boolVal = 0; bFalse->_immortal = 1; bFalse->_rc = 1;
    kCFBooleanTrue = bTrue; kCFBooleanFalse = bFalse;

    NSConstantIntegerNumber *cZero = mk_ci("i", 0);
    NSConstantIntegerNumber *cOne = mk_ci("i", 1);
    NSConstantIntegerNumber *cTwo = mk_ci("i", 2);
    NSConstantIntegerNumber *cNeg1 = mk_ci("i", -1);
    NSConstantIntegerNumber *cBoolTrue = mk_ci("B", 1);
    NSConstantIntegerNumber *cBoolFalse = mk_ci("B", 0);
    NSConstantIntegerNumber *cUMax = mk_ci("Q", (long long)UINT64_MAX);
    NSConstantIntegerNumber *cInt32Min = mk_ci("i", INT32_MIN);
    NSConstantIntegerNumber *cLongMin = mk_ci("q", INT64_MIN);
    NSConstantFloatNumber *cF15 = mk_cf(1.5f);
    NSConstantFloatNumber *cFNeg05 = mk_cf(-0.5f);
    NSConstantDoubleNumber *cD15 = mk_cd(1.5);
    NSConstantDoubleNumber *cDNeg01 = mk_cd(-0.1);
    NSConstantDoubleNumber *cDPosZero = mk_cd(0.0);
    NSConstantDoubleNumber *cDNegZero = mk_cd(-0.0);
    NSConstantDoubleNumber *cDNaN = mk_cd(NAN);

    MockCFObj *cfOne = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt64Type, &(int64_t){1});
    MockCFObj *cfNeg1 = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, kCFNumberSInt64Type, &(int64_t){-1});
    MockCFObj *cfU64Max = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, _kCFNumberSInt128Type, &(_CFSInt128Struct){0, UINT64_MAX});
    MockCFObj *cfHighOnly = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, _kCFNumberSInt128Type, &(_CFSInt128Struct){1, 0});
    MockCFObj *cfNegHighOnly = (MockCFObj *)CFNumberCreate(kCFAllocatorSystemDefault, _kCFNumberSInt128Type, &(_CFSInt128Struct){-1, 0});

    /* 1. Zero-alloc hot paths for NSConstant*Number */
    (void)[cOne compare:cfOne];
    g_cfnumber_creates = 0; g_bool_passed_to_cfnumber_compare = 0;
    for (int i = 0; i < 1000; i++) {
        CHECK([cTwo compare:(NSNumber *)kCFBooleanTrue] == NSOrderedDescending);
        CHECK([cOne compare:(NSNumber *)kCFBooleanTrue] == NSOrderedSame);
        CHECK([cZero compare:(NSNumber *)kCFBooleanFalse] == NSOrderedSame);
        CHECK([cBoolTrue compare:(NSNumber *)kCFBooleanTrue] == NSOrderedSame);
        CHECK([cBoolFalse compare:cZero] == NSOrderedSame);
        CHECK([cUMax compare:cNeg1] == NSOrderedDescending);
        CHECK([cUMax compare:cfU64Max] == NSOrderedSame);
        CHECK([cOne compare:cF15] == NSOrderedAscending);
        CHECK([cF15 compare:cD15] == NSOrderedSame);
        CHECK([cDNeg01 compare:cNeg1] == NSOrderedDescending);
        CHECK([cDNeg01 compare:cZero] == NSOrderedAscending);
        CHECK([cDNegZero compare:cDPosZero] == NSOrderedAscending);
        CHECK([cDNegZero compare:cZero] == NSOrderedAscending);
        CHECK([cDPosZero compare:cNeg1] == NSOrderedDescending);
        CHECK([cFNeg05 compare:cNeg1] == NSOrderedDescending);
        CHECK([cOne isEqual:cfOne]);
        CHECK([cOne isEqualToNumber:cBoolTrue]);
        CHECK([cOne _reverseCompare:cF15] == NSOrderedDescending);
        CHECK([cBoolTrue _cfNumberType] == kCFNumberCharType);
        CHECK([cOne _cfNumberType] == kCFNumberSInt64Type);
        CHECK([cF15 _cfNumberType] == kCFNumberFloat32Type);
        CHECK([cD15 _cfNumberType] == kCFNumberFloat64Type);
        int64_t s = 0; CHECK([cOne _getValue:&s forType:kCFNumberSInt64Type] && s == 1);
        float f = 0; CHECK([cF15 _getValue:&f forType:kCFNumberFloat32Type] && f == 1.5f);
        double d = 0; CHECK([cD15 _getValue:&d forType:kCFNumberFloat64Type] && d == 1.5);
        CHECK([cOne hash] == [cfOne hash]);
        CHECK([cNeg1 hash] == [cfNeg1 hash]);
        CHECK([cBoolTrue hash] == [(NSNumber *)kCFBooleanTrue hash]);
        CHECK([cUMax hash] == (NSUInteger)_CFHashDouble((double)UINT64_MAX));
    }
    CHECK(g_cfnumber_creates == 0);
    CHECK(g_bool_passed_to_cfnumber_compare == 0);

    /* 128-bit CFNumber comparisons are also zero-alloc! */
    CHECK([cUMax compare:cfHighOnly] == NSOrderedAscending);
    CHECK([cLongMin compare:cfNegHighOnly] == NSOrderedDescending);
    CHECK([cBoolTrue compare:cfHighOnly] == NSOrderedAscending);
    CHECK([cD15 compare:cfHighOnly] == NSOrderedAscending);
    CHECK([cD15 compare:cfNegHighOnly] == NSOrderedDescending);
    CHECK([cDNaN compare:cfHighOnly] == NSOrderedAscending);
    CHECK([cDNaN compare:cfNegHighOnly] == NSOrderedDescending);
    CHECK(g_cfnumber_creates == 0);

    #include "harness-extra.inc"

    /* 2. Custom NSDecimalNumber-like subclass preserves custom compare: */
    FakeDecimal *dec15 = [FakeDecimal withDouble:1.5];
    CHECK([cOne compare:dec15] == NSOrderedAscending);
    CHECK([cTwo compare:dec15] == NSOrderedDescending);
    CHECK([cDNaN compare:cNeg1] == NSOrderedDescending);
    CHECK([cDNaN compare:cZero] == NSOrderedAscending);
    CHECK([cDNaN compare:cDNaN] == NSOrderedSame);
    CHECK(throws_nil(cOne, 0));
    CHECK(throws_nil(cOne, 1));
    CHECK([cOne isEqualToNumber:nil] == NO);

    /* 3. NSNumber base class fixes */
    CustomNum *n1 = [CustomNum signedVal:1 type:"q"];
    CustomNum *nNeg1 = [CustomNum signedVal:-1 type:"q"];
    CustomNum *nInt32Min = [CustomNum signedVal:INT32_MIN type:"i"];
    CustomNum *nLongMin = [CustomNum signedVal:INT64_MIN type:"q"];
    CustomNum *nUMax = [CustomNum unsignedVal:UINT64_MAX];
    CustomNum *nF15 = [CustomNum doubleVal:1.5];
    CustomNum *nFNaN = [CustomNum doubleVal:NAN];
    CustomNum *nFNeg01 = [CustomNum doubleVal:-0.1];
    CustomNum *nFNeg05 = [CustomNum doubleVal:-0.5];
    CustomNum *nFNeg1 = [CustomNum doubleVal:-1.0];
    CustomNum *nFNeg15 = [CustomNum doubleVal:-1.5];
    CustomNum *nFPos0 = [CustomNum doubleVal:0.0];
    CustomNum *nFNeg0 = [CustomNum doubleVal:-0.0];
    CustomNum *nUnknown = [CustomNum signedVal:7 type:"?"];

    CHECK([n1 compare:nF15] == NSOrderedAscending);
    CHECK([nF15 compare:n1] == NSOrderedDescending);
    CHECK([nUMax compare:nNeg1] == NSOrderedDescending);
    CHECK([nNeg1 compare:nUMax] == NSOrderedAscending);
    CHECK([nFNaN compare:n1] == NSOrderedAscending);
    CHECK([nFNaN compare:nNeg1] == NSOrderedDescending);
    CHECK([nFNaN compare:nFNaN] == NSOrderedSame);
    CHECK([nFNeg01 compare:nNeg1] == NSOrderedDescending);
    CHECK([nFNeg05 compare:nNeg1] == NSOrderedDescending);
    CHECK([nFNeg1 compare:nNeg1] == NSOrderedSame);
    CHECK([nFNeg15 compare:nNeg1] == NSOrderedAscending);
    CHECK([nFNeg0 compare:nFPos0] == NSOrderedAscending);
    CHECK([nFNeg0 compare:cZero] == NSOrderedAscending);
    CHECK([n1 isEqualToNumber:nil] == NO);
    CHECK(throws_nil(n1, 0));
    CHECK(throws_nil(n1, 1));
    CHECK([nInt32Min hash] == [cInt32Min hash]);
    CHECK([nLongMin hash] == [cLongMin hash]);
    CHECK([nUMax hash] == [cUMax hash]);
    _CFSInt128Struct i128 = {0, 0};
    CHECK([nUMax _getValue:&i128 forType:_kCFNumberSInt128Type] && i128.high == 0 && i128.low == UINT64_MAX);
    CHECK([nFNeg01 _getValue:&i128 forType:_kCFNumberSInt128Type] == NO && i128.high == 0 && i128.low == 0);
    CHECK([n1 _getValue:&i128 forType:(CFNumberType)99] == NO);
    CHECK([nUnknown _cfNumberType] == 0);
    CHECK(g_debug_breaks == 0);
    CHECK(g_dead_msgs == 0);

    printf("PASS=%d FAIL=%d cfnumber_creates=%ld bool_cmp=%ld debug_breaks=%ld dead_msgs=%ld\n",
           g_pass, g_fail, g_cfnumber_creates, g_bool_passed_to_cfnumber_compare, g_debug_breaks, g_dead_msgs);
    return g_fail ? 1 : 0;
}
