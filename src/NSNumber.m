//
//  NSNumber.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSDecimalNumber.h>

#import "NSValueInternal.h"
#import "NSCoderInternal.h"
#import "ForFoundationOnly.h"
#import "NSNumberCompareInternal.h"

static NSNumValue nsnumberExtractObjCValue(NSNumber *num)
{
    NSNumValue v;
    if (num == (id)kCFBooleanTrue || num == (id)kCFBooleanFalse ||
        CFGetTypeID((CFTypeRef)num) == CFBooleanGetTypeID())
    {
        v.kind = NSNumKindSigned;
        v.val.s = CFBooleanGetValue((CFBooleanRef)num) ? 1 : 0;
        return v;
    }
    const char *t = [num objCType];
    if (!t)
    {
        v.kind = NSNumKindSigned;
        v.val.s = 0;
        return v;
    }
    switch (t[0])
    {
        case _C_FLT:
        case _C_DBL:
            v.kind = NSNumKindDouble;
            v.val.d = [num doubleValue];
            break;
        case _C_UCHR:
        case _C_USHT:
        case _C_UINT:
        case _C_ULNG:
        case _C_ULNG_LNG:
            v.kind = NSNumKindUnsigned;
            v.val.u = [num unsignedLongLongValue];
            break;
        case _C_BOOL:
            v.kind = NSNumKindSigned;
            v.val.s = [num boolValue] ? 1 : 0;
            break;
        default:
            v.kind = NSNumKindSigned;
            v.val.s = [num longLongValue];
            break;
    }
    return v;
}

static NSString *NS_number = @"NS.number";
static NSString *NS_boolval = @"NS.boolval";
static NSString *NS_intval = @"NS.intval";
static NSString *NS_dblval = @"NS.dblval";

static inline id newDecodedNumber(NSCoder *coder)
{
    if ([coder allowsKeyedCoding])
    {
        if ([coder class] == [NSKeyedUnarchiver class] || [coder containsValueForKey:NS_number])
        {
            return [[coder _decodePropertyListForKey:NS_number] retain];
        }
        else if ([coder containsValueForKey:NS_boolval])
        {
            if ([coder decodeBoolForKey:NS_boolval])
            {
                return [[NSNumber numberWithBool:YES] retain];
            }
            else
            {
                return [[NSNumber numberWithBool:NO] retain];
            }
        }
        else if ([coder containsValueForKey:NS_intval])
        {
            int64_t i = [coder decodeInt64ForKey:NS_intval];
            return [[NSNumber alloc] initWithLongLong:i];
        }
        else if ([coder containsValueForKey:NS_dblval])
        {
            double d = [coder decodeDoubleForKey:NS_dblval];
            return [[NSNumber alloc] initWithDouble:d];
        }
        else
        {
            // we already cleaned up self above here...
            [NSException raise:NSInternalInconsistencyException format:@"unknown number format from coder"];
            return nil;
        }
    }
    else
    {
        // Decode the number type
        char *encodeType = 0;

        [coder decodeValueOfObjCType:@encode(char *) at:&encodeType];

        // Decode the number value
        NSUInteger size = 0;
        NSGetSizeAndAlignment(encodeType, &size, NULL); 
        char buffer[size];

        [coder decodeValueOfObjCType:encodeType at:buffer];

        // Box 
        switch (*encodeType)
        {
            case _C_CHR:
            {
                char val = *(char*)buffer;
                return [[NSNumber alloc] initWithChar:val];
            }
            case _C_UCHR:
            {
                unsigned char val = *(unsigned char*)buffer;
                return [[NSNumber alloc] initWithUnsignedChar:val];
            }
            case _C_SHT:
            {
                short val = *(short*)buffer;
                return [[NSNumber alloc] initWithShort:val];
            }
            case _C_USHT:
            {
                unsigned short val = *(unsigned short*)buffer;
                return [[NSNumber alloc] initWithUnsignedShort:val];
            }
            case _C_INT:
            {
                int val = *(int*)buffer;
                return [[NSNumber alloc] initWithInt:val];
            }
            case _C_UINT:
            {
                unsigned int val = *(unsigned int*)buffer;
                return [[NSNumber alloc] initWithUnsignedInt:val];
            }
            case _C_LNG:
            {
                long val = *(long*)buffer;
                return [[NSNumber alloc] initWithLong:val];
            }
            case _C_ULNG:
            {
                unsigned long val = *(unsigned long*)buffer;
                return [[NSNumber alloc] initWithUnsignedLong:val];
            }
            case _C_LNG_LNG:
            {
                long long val = *(long long*)buffer;
                return [[NSNumber alloc] initWithLongLong:val];
            }
            case _C_ULNG_LNG:
            {
                unsigned long long val = *(unsigned long long*)buffer;
                return [[NSNumber alloc] initWithUnsignedLongLong:val];
            }
            case _C_FLT:
            {
                float val = *(float*)buffer;
                return [[NSNumber alloc] initWithFloat:val];
            }
            case _C_DBL:
            {
                double val = *(double*)buffer;
                return [[NSNumber alloc] initWithDouble:val];
            }
            case _C_BOOL:
            default:
                [NSException raise:NSInternalInconsistencyException format:@"Inconsistent objCType"];
                break;
        }

        return nil;
    }
}

@implementation NSNumber

// The concrete subclasses implement these; @dynamic stops Clang from synthesizing ivars for the
// header's properties, which would change the layout of the toll-free bridged class.
@dynamic charValue, unsignedCharValue, shortValue, unsignedShortValue, intValue, unsignedIntValue,
    longValue, unsignedLongValue, longLongValue, unsignedLongLongValue, floatValue, doubleValue, boolValue;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (Class)classForCoder
{
    return [NSNumber self];
}

- (NSInteger)integerValue
{
    return (NSInteger)[self longValue];
}

- (NSUInteger)unsignedIntegerValue
{
    return (NSUInteger)[self unsignedLongValue];
}

- (NSDecimal)decimalValue
{
    NSDecimal val;

    if (![[NSScanner scannerWithString:[self stringValue]] scanDecimal:&val])
    {
        return [[NSDecimalNumber notANumber] decimalValue];
    }
    else
    {
        return val;
    }
}

- (NSString *)stringValue
{
    return [self description];
}

- (id)initWithCoder:(NSCoder *)coder
{
    [self release];

    return newDecodedNumber(coder);
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if ([coder allowsKeyedCoding])
    {
        if ([coder class] == [NSKeyedArchiver class])
        {
            [coder _encodePropertyList:self forKey:NS_number];
        }
        else
        {
            CFTypeID type = CFGetTypeID((CFTypeRef)self);
            if (type == CFBooleanGetTypeID())
            {
                Boolean val = CFBooleanGetValue((CFBooleanRef)self);
                [coder encodeBool:val forKey:NS_boolval];
            }
            else
            {
                const char *objCType = [self objCType];
                switch (*objCType)
                {
                    case _C_CHR:
                    case _C_UCHR:
                    case _C_SHT:
                    case _C_USHT:
                    case _C_INT:
                    case _C_UINT:
                    case _C_LNG:
                    case _C_ULNG:
                    case _C_LNG_LNG:
                    case _C_ULNG_LNG:
                        [coder encodeInt64:[self longLongValue] forKey:NS_intval];
                        break;
                    case _C_FLT:
                    case _C_DBL:
                        [coder encodeDouble:[self doubleValue] forKey:NS_dblval];
                        break;
                    case _C_BOOL:
                        [coder encodeBool:[self boolValue] forKey:NS_boolval];
                        break;
                }
            }
        }
    }
    else
    {
        CFTypeID cfType = CFGetTypeID((CFTypeRef)self);
        if (cfType == CFBooleanGetTypeID())
        {
            Boolean val = CFBooleanGetValue((CFBooleanRef)self);

            // Encode the number type
            const char *encodeType = @encode(char);
            [coder encodeValueOfObjCType:@encode(char*) at:&encodeType];

            // Encode the number value
            [coder encodeValueOfObjCType:@encode(char) at:&val];
        }
        else
        {
            const char *encodeType = NULL;

            const char *objCType = [self objCType];
            switch (*objCType)
            {
                case _C_CHR:
                    encodeType = @encode(char);
                    break;
                case _C_UCHR:
                    encodeType = @encode(unsigned char);
                    break;
                case _C_SHT:
                    encodeType = @encode(short);
                    break;
                case _C_USHT:
                    encodeType = @encode(unsigned short);
                    break;
                case _C_INT:
                    encodeType = @encode(int);
                    break;
                case _C_UINT:
                    encodeType = @encode(unsigned int);
                    break;
                case _C_LNG:
                    encodeType = @encode(long);
                    break;
                case _C_ULNG:
                    encodeType = @encode(unsigned long);
                    break;
                case _C_LNG_LNG:
                    encodeType = @encode(long long);
                    break;
                case _C_ULNG_LNG:
                    encodeType = @encode(unsigned long long);
                    break;
                case _C_FLT:
                    encodeType = @encode(float);
                    break;
                case _C_DBL:
                    encodeType = @encode(double);
                    break;
                case _C_BOOL:
                default:
                    [NSException raise:NSInternalInconsistencyException format:@"Inconsistent objCType"];
                    break;
            }

            // Encode the number type
            [coder encodeValueOfObjCType:@encode(char*) at:&encodeType];

            // Encode the number value
            NSUInteger size = 0;
            NSGetSizeAndAlignment(encodeType, &size, NULL); 
            char buffer[size];
            CFNumberType cfNumberType = CFNumberGetType((CFNumberRef)self);

            CFNumberGetValue((CFNumberRef)self, cfNumberType, &buffer);

            [coder encodeValueOfObjCType:encodeType at:&buffer];
        }
    }
}

- (NSComparisonResult)compare:(NSNumber *)other
{
    if (other == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot compare to nil"];
    }
    if (self == other)
    {
        return NSOrderedSame;
    }
    static Class sCFNumCls;
    static __CFOnceToken sCFNumOnce;
    CF_ONCE_BEGIN(sCFNumOnce)
        sCFNumCls = objc_getClass("__NSCFNumber");
    CF_ONCE_END(sCFNumOnce);
    if (object_getClass(other) == sCFNumCls &&
        _CFNumberGetType2((CFNumberRef)other) == _kCFNumberSInt128Type)
    {
        _CFSInt128Struct v128 = {0, 0};
        CFNumberGetValue((CFNumberRef)other, (CFNumberType)_kCFNumberSInt128Type, &v128);
        return nsnumberCompareWithSInt128(nsnumberExtractObjCValue(self), v128);
    }
    return nsnumberCompareValues(nsnumberExtractObjCValue(self), nsnumberExtractObjCValue(other));
}

- (BOOL)isEqualToNumber:(NSNumber *)number
{
    if (self == number)
    {
        return YES;
    }
    if (number == nil)
    {
        return NO;
    }
    return [self compare:number] == NSOrderedSame;
}

@end


@implementation NSNumber (NSNumberCreation)

+ (NSNumber *)numberWithChar:(char)value
{
    return [[[self alloc] initWithChar:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedChar:(unsigned char)value
{
    return [[[self alloc] initWithUnsignedChar:value] autorelease];
}

+ (NSNumber *)numberWithShort:(short)value
{
    return [[[self alloc] initWithShort:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedShort:(unsigned short)value
{
    return [[[self alloc] initWithUnsignedShort:value] autorelease];
}

+ (NSNumber *)numberWithInt:(int)value
{
    return [[[self alloc] initWithInt:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedInt:(unsigned int)value
{
    return [[[self alloc] initWithUnsignedInt:value] autorelease];
}

+ (NSNumber *)numberWithLong:(long)value
{
    return [[[self alloc] initWithLong:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedLong:(unsigned long)value
{
    return [[[self alloc] initWithUnsignedLong:value] autorelease];
}

+ (NSNumber *)numberWithLongLong:(long long)value
{
    return [[[self alloc] initWithLongLong:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedLongLong:(unsigned long long)value
{
    return [[[self alloc] initWithUnsignedLongLong:value] autorelease];
}

+ (NSNumber *)numberWithFloat:(float)value
{
    return [[[self alloc] initWithFloat:value] autorelease];
}

+ (NSNumber *)numberWithDouble:(double)value
{
    return [[[self alloc] initWithDouble:value] autorelease];
}

+ (NSNumber *)numberWithBool:(BOOL)value
{
    return [[[self alloc] initWithBool:value] autorelease];
}

+ (NSNumber *)numberWithInteger:(NSInteger)value
{
    return [[[self alloc] initWithInteger:value] autorelease];
}

+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)value
{
    return [[[self alloc] initWithUnsignedInteger:value] autorelease];
}

- (id)initWithChar:(char)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedChar:(unsigned char)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithShort:(short)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedShort:(unsigned short)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithInt:(int)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedInt:(unsigned int)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithLong:(long)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedLong:(unsigned long)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithLongLong:(long long)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedLongLong:(unsigned long long)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithFloat:(float)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithDouble:(double)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithBool:(BOOL)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithInteger:(NSInteger)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithUnsignedInteger:(NSUInteger)value
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (NSUInteger)hash
{
    NSNumValue v = nsnumberExtractObjCValue(self);
    if (v.kind == NSNumKindDouble)
        return (NSUInteger)_CFHashDouble(v.val.d);
    if (v.kind == NSNumKindUnsigned)
        return nsnumberHashUnsigned(v.val.u);
    return nsnumberHashSigned(v.val.s);
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    
    if (![other isNSNumber__])
    {
        return NO;
    }
    
    return [self isEqualToNumber:other];
}

- (BOOL)isNSNumber__
{
    return YES;
}

- (NSComparisonResult)_reverseCompare:(id)other
{
    if (other == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot compare to nil"];
    }
    return nsnumberInvertComparison([self compare:other]);
}

- (Boolean)_getValue:(void *)value forType:(CFNumberType)type
{
    return nsnumberWriteValueForType(nsnumberExtractObjCValue(self), type, value);
}

- (CFNumberType)_cfNumberType
{
    // For NSNumber subclasses
    const char *type = [self objCType];
    if (!type) return 0;
    switch (type[0])
    {
        case _C_CHR      : return kCFNumberCharType;
        case _C_UCHR     : return kCFNumberCharType;
        case _C_SHT      : return kCFNumberShortType;
        case _C_USHT     : return kCFNumberShortType;
        case _C_INT      : return kCFNumberIntType;
        case _C_UINT     : return kCFNumberIntType;
        case _C_LNG      : return kCFNumberLongType;
        case _C_ULNG     : return kCFNumberLongType;
        case _C_LNG_LNG  : return kCFNumberLongLongType;
        case _C_ULNG_LNG : return kCFNumberLongLongType;
        case _C_FLT      : return kCFNumberFloatType;
        case _C_DBL      : return kCFNumberDoubleType;
        case _C_BOOL     : return kCFNumberCharType;
    }
    return 0;
}

- (CFTypeID)_cfTypeID
{
    return CFNumberGetTypeID();
}

@end


@implementation NSPlaceholderNumber

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithCoder:(NSCoder *)coder
{
    return newDecodedNumber(coder);
}

- (id)initWithBool:(BOOL)val
{
    return (id)(val ? kCFBooleanTrue : kCFBooleanFalse);
}

- (id)initWithDouble:(double)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &val);
}

- (id)initWithFloat:(float)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &val);
}

// Unsigned values above INT64_MAX use CoreFoundation's 128-bit number storage so they stay distinct
// from negative values (CFNumber compare, hash and plist encoding handle that type).
static CFNumberRef createUnsignedNumber(uint64_t val)
{
    if (val <= INT64_MAX)
    {
        SInt64 v = val;
        return CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &v);
    }
    _CFSInt128Struct v128;
    v128.high = 0;
    v128.low = val;
    return CFNumberCreate(kCFAllocatorDefault, (CFNumberType)_kCFNumberSInt128Type, &v128);
}

- (id)initWithUnsignedLongLong:(unsigned long long)val
{
    return (id)createUnsignedNumber(val);
}

- (id)initWithLongLong:(long long)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberLongLongType, &val);
}

- (id)initWithUnsignedLong:(unsigned long)val
{
    return (id)createUnsignedNumber(val);
}

- (id)initWithLong:(long)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberLongType, &val);
}

- (id)initWithUnsignedInteger:(NSUInteger)val
{
    return (id)createUnsignedNumber(val);
}

- (id)initWithInteger:(NSInteger)val
{
#if __LP64__
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &val);
#else
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &val);
#endif
}

- (id)initWithUnsignedInt:(unsigned int)val
{
    SInt64 v = val;
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt64Type, &v);
}

- (id)initWithInt:(int)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &val);
}

- (id)initWithUnsignedShort:(unsigned short)val
{
    SInt32 v = val;
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &v);
}

- (id)initWithShort:(short)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt16Type, &val);
}

- (id)initWithUnsignedChar:(unsigned char)val
{
    SInt16 v = val;
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt16Type, &v);
}

- (id)initWithChar:(char)val
{
    return (id)CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt8Type, &val);
}

- (id)init
{
    return nil;
}

@end
