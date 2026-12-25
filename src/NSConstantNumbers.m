//
//  NSConstantNumbers.m
//  Foundation
//
//  Classes for number literals (`@42`, `@2.5f`, `@2.5`) that newer clang emits as constant
//  objects directly into binaries. The object layouts must match clang's exactly (see
//  NSConstantIntegerNumber/NSConstantFloatNumber/NSConstantDoubleNumber in
//  clang/lib/CodeGen/CGObjCMac.cpp), so the classes read the structs directly instead of
//  declaring ivars. Comparison, hashing and descriptions go through an equivalent regular
//  NSNumber so they behave like every other number.
//

#import <Foundation/NSValue.h>
#import <Foundation/NSString.h>
#import <CoreFoundation/CFNumber.h>
#import <objc/runtime.h>
#import "NSObjectInternal.h"
#import "NSNumberCompareInternal.h"

struct __NSConstantIntegerNumberLayout {
    Class isa;
    const char *encoding;
    long long value;
};

struct __NSConstantFloatNumberLayout {
    Class isa;
    float value;
};

struct __NSConstantDoubleNumberLayout {
    Class isa;
    double value;
};

#define INTEGER_LAYOUT(obj) ((struct __NSConstantIntegerNumberLayout *)(obj))
#define FLOAT_LAYOUT(obj) ((struct __NSConstantFloatNumberLayout *)(obj))
#define DOUBLE_LAYOUT(obj) ((struct __NSConstantDoubleNumberLayout *)(obj))

static BOOL integerEncodingIsUnsigned(const char *encoding);

__attribute__((visibility("default")))
@interface NSConstantIntegerNumber : NSNumber
@end
__attribute__((visibility("default")))
@interface NSConstantFloatNumber : NSNumber
@end
__attribute__((visibility("default")))
@interface NSConstantDoubleNumber : NSNumber
@end

static inline NSNumValue nsconstIntegerValue(id obj)
{
    NSNumValue v;
    const char *enc = INTEGER_LAYOUT(obj)->encoding;
    long long raw = INTEGER_LAYOUT(obj)->value;
    if (enc[0] == 'B')
    {
        v.kind = NSNumKindSigned;
        v.val.s = raw != 0 ? 1 : 0;
    }
    else if (integerEncodingIsUnsigned(enc))
    {
        v.kind = NSNumKindUnsigned;
        v.val.u = (unsigned long long)raw;
    }
    else
    {
        v.kind = NSNumKindSigned;
        v.val.s = raw;
    }
    return v;
}

static inline NSNumValue nsconstFloatValue(id obj)
{
    NSNumValue v;
    v.kind = NSNumKindDouble;
    v.val.d = (double)FLOAT_LAYOUT(obj)->value;
    return v;
}

static inline NSNumValue nsconstDoubleValue(id obj)
{
    NSNumValue v;
    v.kind = NSNumKindDouble;
    v.val.d = DOUBLE_LAYOUT(obj)->value;
    return v;
}

static NSComparisonResult nsconstantCompare(NSNumber *selfObj, NSNumValue selfVal, NSNumber *other)
{
    if (other == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot compare to nil"];
    }
    if (selfObj == other)
    {
        return NSOrderedSame;
    }
    if (other == (id)kCFBooleanTrue || other == (id)kCFBooleanFalse)
    {
        NSNumValue bv = { NSNumKindSigned, { .s = (other == (id)kCFBooleanTrue) ? 1 : 0 } };
        return nsnumberCompareValues(selfVal, bv);
    }

    static Class sConstIntCls, sConstFltCls, sConstDblCls, sCFNumCls;
    static __CFOnceToken sClsOnce;
    CF_ONCE_BEGIN(sClsOnce)
        sConstIntCls = [NSConstantIntegerNumber class];
        sConstFltCls = [NSConstantFloatNumber class];
        sConstDblCls = [NSConstantDoubleNumber class];
        sCFNumCls = objc_getClass("__NSCFNumber");
    CF_ONCE_END(sClsOnce);

    Class otherCls = object_getClass(other);
    if (otherCls == sConstIntCls)
        return nsnumberCompareValues(selfVal, nsconstIntegerValue(other));
    if (otherCls == sConstFltCls)
        return nsnumberCompareValues(selfVal, nsconstFloatValue(other));
    if (otherCls == sConstDblCls)
        return nsnumberCompareValues(selfVal, nsconstDoubleValue(other));

    if (otherCls == sCFNumCls)
    {
        CFNumberRef cfOther = (CFNumberRef)other;
        if (_CFNumberGetType2(cfOther) == _kCFNumberSInt128Type)
        {
            _CFSInt128Struct v128 = {0, 0};
            CFNumberGetValue(cfOther, (CFNumberType)_kCFNumberSInt128Type, &v128);
            return nsnumberCompareWithSInt128(selfVal, v128);
        }
        if (CFNumberIsFloatType(cfOther))
        {
            double d = 0.0;
            CFNumberGetValue(cfOther, kCFNumberDoubleType, &d);
            NSNumValue ov = { NSNumKindDouble, { .d = d } };
            return nsnumberCompareValues(selfVal, ov);
        }
        int64_t s = 0;
        CFNumberGetValue(cfOther, kCFNumberSInt64Type, &s);
        NSNumValue ov = { NSNumKindSigned, { .s = s } };
        return nsnumberCompareValues(selfVal, ov);
    }

    if (CFGetTypeID((CFTypeRef)other) == CFBooleanGetTypeID())
    {
        NSNumValue bv = { NSNumKindSigned, { .s = CFBooleanGetValue((CFBooleanRef)other) ? 1 : 0 } };
        return nsnumberCompareValues(selfVal, bv);
    }

    return [other _reverseCompare:selfObj];
}

// Accessors shared by all constant number classes; `VALUE` is the stored value.
#define CONSTANT_NUMBER_ACCESSORS(VALUE) \
CONSTANT_NUMBER_COMMON_ACCESSORS(VALUE) \
- (float)floatValue { return (float)(VALUE); } \
- (double)doubleValue { return (double)(VALUE); }

#define CONSTANT_NUMBER_COMMON_ACCESSORS(VALUE) \
- (char)charValue { return (char)(VALUE); } \
- (unsigned char)unsignedCharValue { return (unsigned char)(VALUE); } \
- (short)shortValue { return (short)(VALUE); } \
- (unsigned short)unsignedShortValue { return (unsigned short)(VALUE); } \
- (int)intValue { return (int)(VALUE); } \
- (unsigned int)unsignedIntValue { return (unsigned int)(VALUE); } \
- (long)longValue { return (long)(VALUE); } \
- (unsigned long)unsignedLongValue { return (unsigned long)(VALUE); } \
- (long long)longLongValue { return (long long)(VALUE); } \
- (unsigned long long)unsignedLongLongValue { return (unsigned long long)(VALUE); } \
- (NSInteger)integerValue { return (NSInteger)(VALUE); } \
- (NSUInteger)unsignedIntegerValue { return (NSUInteger)(VALUE); } \
- (BOOL)boolValue { return (VALUE) != 0; } \
- (id)copyWithZone:(NSZone *)zone { return self; } \
- (CFTypeID)_cfTypeID { return CFNumberGetTypeID(); } \
- (BOOL)isEqual:(id)other { return self == other || (other != nil && [other isNSNumber__] && [self compare:other] == NSOrderedSame); } \
- (BOOL)isEqualToNumber:(NSNumber *)other { return self == other || (other != nil && [self compare:other] == NSOrderedSame); } \
- (NSComparisonResult)_reverseCompare:(NSNumber *)other \
{ \
    return nsnumberInvertComparison([self compare:other]); \
} \
- (NSString *)stringValue { return [[self _equivalentNumber] stringValue]; } \
- (NSString *)description { return [[self _equivalentNumber] description]; } \
- (NSString *)descriptionWithLocale:(id)locale { return [[self _equivalentNumber] descriptionWithLocale:locale]; }

@implementation NSConstantIntegerNumber

SINGLETON_RR()

CONSTANT_NUMBER_COMMON_ACCESSORS(INTEGER_LAYOUT(self)->value)

// clang stores unsigned literals (encodings C, S, I, L, Q) as their 64-bit pattern, so values
// from 2^63 up read back negative as long long; convert them as unsigned.
static BOOL integerEncodingIsUnsigned(const char *encoding)
{
    switch (encoding[0])
    {
        case 'C':
        case 'S':
        case 'I':
        case 'L':
        case 'Q':
            return YES;
        default:
            return NO;
    }
}

- (float)floatValue
{
    long long value = INTEGER_LAYOUT(self)->value;
    return integerEncodingIsUnsigned(INTEGER_LAYOUT(self)->encoding) ? (float)(unsigned long long)value : (float)value;
}

- (double)doubleValue
{
    long long value = INTEGER_LAYOUT(self)->value;
    return integerEncodingIsUnsigned(INTEGER_LAYOUT(self)->encoding) ? (double)(unsigned long long)value : (double)value;
}

- (CFNumberType)_cfNumberType
{
    return INTEGER_LAYOUT(self)->encoding[0] == 'B' ? kCFNumberCharType : kCFNumberSInt64Type;
}

- (Boolean)_getValue:(void *)value forType:(CFNumberType)type
{
    return nsnumberWriteValueForType(nsconstIntegerValue(self), type, value);
}

- (NSUInteger)hash
{
    NSNumValue v = nsconstIntegerValue(self);
    if (v.kind == NSNumKindUnsigned)
        return nsnumberHashUnsigned(v.val.u);
    return nsnumberHashSigned(v.val.s);
}

- (NSComparisonResult)compare:(NSNumber *)other
{
    return nsconstantCompare(self, nsconstIntegerValue(self), other);
}

- (const char *)objCType
{
    return INTEGER_LAYOUT(self)->encoding;
}

- (NSNumber *)_equivalentNumber
{
    long long value = INTEGER_LAYOUT(self)->value;
    switch (INTEGER_LAYOUT(self)->encoding[0])
    {
        case 'B':
            return [NSNumber numberWithBool:value != 0];
        case 'C':
        case 'S':
        case 'I':
        case 'L':
        case 'Q':
            return [NSNumber numberWithUnsignedLongLong:(unsigned long long)value];
        default:
            return [NSNumber numberWithLongLong:value];
    }
}

- (void)getValue:(void *)buffer
{
    long long value = INTEGER_LAYOUT(self)->value;
    switch (INTEGER_LAYOUT(self)->encoding[0])
    {
        case 'c': *(char *)buffer = (char)value; break;
        case 'C': *(unsigned char *)buffer = (unsigned char)value; break;
        case 'B': *(bool *)buffer = value != 0; break;
        case 's': *(short *)buffer = (short)value; break;
        case 'S': *(unsigned short *)buffer = (unsigned short)value; break;
        case 'i': *(int *)buffer = (int)value; break;
        case 'I': *(unsigned int *)buffer = (unsigned int)value; break;
        case 'l': *(long *)buffer = (long)value; break;
        case 'L': *(unsigned long *)buffer = (unsigned long)value; break;
        case 'Q': *(unsigned long long *)buffer = (unsigned long long)value; break;
        default: *(long long *)buffer = value; break;
    }
}

@end

@implementation NSConstantFloatNumber

SINGLETON_RR()

CONSTANT_NUMBER_ACCESSORS(FLOAT_LAYOUT(self)->value)

- (CFNumberType)_cfNumberType
{
    return kCFNumberFloat32Type;
}

- (Boolean)_getValue:(void *)value forType:(CFNumberType)type
{
    return nsnumberWriteValueForType(nsconstFloatValue(self), type, value);
}

- (NSUInteger)hash
{
    return (NSUInteger)_CFHashDouble((double)FLOAT_LAYOUT(self)->value);
}

- (NSComparisonResult)compare:(NSNumber *)other
{
    return nsconstantCompare(self, nsconstFloatValue(self), other);
}

- (const char *)objCType
{
    return @encode(float);
}

- (NSNumber *)_equivalentNumber
{
    return [NSNumber numberWithFloat:FLOAT_LAYOUT(self)->value];
}

- (void)getValue:(void *)buffer
{
    *(float *)buffer = FLOAT_LAYOUT(self)->value;
}

@end

@implementation NSConstantDoubleNumber

SINGLETON_RR()

CONSTANT_NUMBER_ACCESSORS(DOUBLE_LAYOUT(self)->value)

- (CFNumberType)_cfNumberType
{
    return kCFNumberFloat64Type;
}

- (Boolean)_getValue:(void *)value forType:(CFNumberType)type
{
    return nsnumberWriteValueForType(nsconstDoubleValue(self), type, value);
}

- (NSUInteger)hash
{
    return (NSUInteger)_CFHashDouble(DOUBLE_LAYOUT(self)->value);
}

- (NSComparisonResult)compare:(NSNumber *)other
{
    return nsconstantCompare(self, nsconstDoubleValue(self), other);
}

- (const char *)objCType
{
    return @encode(double);
}

- (NSNumber *)_equivalentNumber
{
    return [NSNumber numberWithDouble:DOUBLE_LAYOUT(self)->value];
}

- (void)getValue:(void *)buffer
{
    *(double *)buffer = DOUBLE_LAYOUT(self)->value;
}

@end
