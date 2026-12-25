// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSNUMBERFORMATTER_HOST_MOCK_H
#define NSNUMBERFORMATTER_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdarg.h>
#include <math.h>

typedef signed char BOOL;
typedef unsigned short unichar;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
#define NSNotFound ((NSUInteger)-1)
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);

typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef long CFIndex;
typedef unsigned long CFOptionFlags;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFLocale *CFLocaleRef;
typedef const struct __CFNumber *CFNumberRef;
typedef struct __CFNumberFormatter *CFNumberFormatterRef;

typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) { NSRange r = { loc, len }; return r; }
typedef struct _CFRange { CFIndex location; CFIndex length; } CFRange;
static inline CFRange CFRangeMake(CFIndex loc, CFIndex len) { CFRange r = { loc, len }; return r; }
typedef struct { int _dummy; } NSDecimal;
typedef enum { NSOrderedAscending = -1, NSOrderedSame = 0, NSOrderedDescending = 1 } NSComparisonResult;

typedef CFIndex CFNumberFormatterStyle;
enum {
    kCFNumberFormatterNoStyle         = 0,
    kCFNumberFormatterDecimalStyle    = 1,
    kCFNumberFormatterCurrencyStyle   = 2,
    kCFNumberFormatterPercentStyle    = 3,
    kCFNumberFormatterScientificStyle = 4,
    kCFNumberFormatterSpellOutStyle   = 5,
    kCFNumberFormatterOrdinalStyle    = 6,
    kCFNumberFormatterDurationStyle   = 7
};
enum { kCFNumberFormatterParseIntegersOnly = 1 };

typedef enum : NSUInteger {
    NSNumberFormatterNoStyle         = kCFNumberFormatterNoStyle,
    NSNumberFormatterDecimalStyle    = kCFNumberFormatterDecimalStyle,
    NSNumberFormatterCurrencyStyle   = kCFNumberFormatterCurrencyStyle,
    NSNumberFormatterPercentStyle    = kCFNumberFormatterPercentStyle,
    NSNumberFormatterScientificStyle = kCFNumberFormatterScientificStyle,
    NSNumberFormatterSpellOutStyle   = kCFNumberFormatterSpellOutStyle,
    NSNumberFormatterOrdinalStyle    = kCFNumberFormatterOrdinalStyle,
    NSNumberFormatterDurationStyle   = kCFNumberFormatterDurationStyle
} NSNumberFormatterStyle;

typedef enum : NSUInteger {
    NSNumberFormatterBehaviorDefault = 0,
    NSNumberFormatterBehavior10_4    = 1040
} NSNumberFormatterBehavior;

typedef enum {
    NSNumberFormatterPadBeforePrefix = 0,
    NSNumberFormatterPadAfterPrefix  = 1,
    NSNumberFormatterPadBeforeSuffix = 2,
    NSNumberFormatterPadAfterSuffix  = 3
} NSNumberFormatterPadPosition;

typedef enum {
    NSNumberFormatterRoundCeiling  = 0,
    NSNumberFormatterRoundFloor    = 1,
    NSNumberFormatterRoundDown     = 2,
    NSNumberFormatterRoundUp       = 3,
    NSNumberFormatterRoundHalfEven = 4,
    NSNumberFormatterRoundHalfDown = 5,
    NSNumberFormatterRoundHalfUp   = 6
} NSNumberFormatterRoundingMode;

static const CFAllocatorRef kCFAllocatorDefault = NULL;
static const NSInteger NSFormattingError = 2048;
#define CFSTR(s) ((CFStringRef)@s)
#define DEBUG_LOG(...) do {} while (0)
#define out
#define inout

@interface NSObject {
    Class isa;
    int _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (id)new;
+ (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
- (id)copy;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopy;
- (id)mutableCopyWithZone:(NSZone *)zone;
@end

@interface NSString : NSObject {
@public
    char *_buf;
    NSUInteger _len;
}
+ (id)string;
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (id)initWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (const char *)UTF8String;
- (NSString *)substringFromIndex:(NSUInteger)from;
- (NSString *)substringWithRange:(NSRange)r;
- (NSString *)stringByAppendingString:(NSString *)s;
- (NSRange)rangeOfString:(NSString *)s;
- (BOOL)isEqualToString:(NSString *)other;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopyWithZone:(NSZone *)zone;
@end

@interface NSMutableString : NSString
- (void)setString:(NSString *)s;
- (void)appendString:(NSString *)s;
- (void)appendFormat:(NSString *)fmt, ...;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (id)copyWithZone:(NSZone *)zone;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (const char *)UTF8String;
- (NSString *)substringFromIndex:(NSUInteger)from;
- (NSString *)substringWithRange:(NSRange)r;
- (NSString *)stringByAppendingString:(NSString *)s;
- (NSRange)rangeOfString:(NSString *)s;
- (BOOL)isEqual:(id)other;
- (BOOL)isEqualToString:(NSString *)other;
- (NSUInteger)hash;
@end

@interface NSNumber : NSObject {
@public
    double _dval;
    NSUInteger _uval;
    int _isDouble;
    int _isBool;
}
+ (NSNumber *)numberWithBool:(BOOL)b;
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)v;
+ (NSNumber *)numberWithInteger:(NSInteger)v;
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v;
+ (NSNumber *)numberWithDouble:(double)v;
- (BOOL)boolValue;
- (int)intValue;
- (unsigned int)unsignedIntValue;
- (NSInteger)integerValue;
- (NSUInteger)unsignedIntegerValue;
- (double)doubleValue;
- (NSDecimal)decimalValue;
- (NSComparisonResult)compare:(NSNumber *)other;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface MockMutableNumber : NSNumber
- (void)setUnsignedIntegerValue:(NSUInteger)v;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSDecimalNumber : NSNumber
+ (id)decimalNumberWithDecimal:(NSDecimal)d;
@end

@interface NSArray : NSObject {
@public
    id *_items;
    NSUInteger _count;
}
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
@end

@interface NSMutableArray : NSArray {
@public
    NSUInteger _cap;
}
+ (id)array;
- (void)addObject:(id)obj;
@end

@interface NSDictionary : NSObject {
@public
    id *_keys;
    id *_vals;
    NSUInteger _count;
    NSUInteger _cap;
}
+ (id)dictionary;
+ (id)dictionaryWithObjects:(const id *)objs forKeys:(const id *)keys count:(NSUInteger)cnt;
- (id)objectForKey:(id)key;
- (id)objectForKeyedSubscript:(id)key;
- (NSUInteger)count;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopyWithZone:(NSZone *)zone;
@end

@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)obj forKey:(id)key;
- (void)setObject:(id)obj forKeyedSubscript:(id)key;
- (void)removeObjectForKey:(id)key;
- (void)removeObjectsForKeys:(NSArray *)keys;
@end

@interface NSLocale : NSObject {
@public
    NSString *_ident;
}
+ (id)currentLocale;
- (id)initWithLocaleIdentifier:(NSString *)ident;
- (NSString *)localeIdentifier;
@end

@interface NSError : NSObject {
@public
    NSString *_desc;
}
+ (id)errorWithDomain:(NSString *)domain code:(NSInteger)code userInfo:(NSDictionary *)info;
+ (id)errorWithDescription:(NSString *)desc;
- (NSString *)localizedDescription;
@end

@interface NSException : NSObject {
@public
    NSString *_name;
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end

@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding;
- (id)decodeObjectForKey:(NSString *)key;
- (BOOL)containsValueForKey:(NSString *)key;
- (BOOL)decodeBoolForKey:(NSString *)key;
- (void)encodeBool:(BOOL)value forKey:(NSString *)key;
- (void)decodeValuesOfObjCTypes:(const char *)types, ...;
- (void)encodeObject:(id)obj forKey:(NSString *)key;
@end

@interface NSAttributedString : NSObject
- (NSString *)string;
@end

@interface NSFormatter : NSObject
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSNumberFormatter : NSFormatter {
@public
    NSMutableDictionary *_attributes;
    CFNumberFormatterRef _formatter;
}
+ (NSString *)localizedStringFromNumber:(NSNumber *)num numberStyle:(NSNumberFormatterStyle)nstyle;
+ (NSNumberFormatterBehavior)defaultFormatterBehavior;
+ (void)setDefaultFormatterBehavior:(NSNumberFormatterBehavior)behavior;
- (id)init;
- (id)copyWithZone:(NSZone *)zone;
- (NSString *)stringForObjectValue:(id)obj;
- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string range:(NSRange *)rangep error:(NSError **)error;
- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string errorDescription:(NSString **)errorStr;
- (NSString *)stringFromNumber:(NSNumber *)number;
- (NSNumber *)numberFromString:(NSString *)string;
- (NSNumber *)minimum;
- (void)setMinimum:(NSNumber *)number;
- (NSNumber *)maximum;
- (void)setMaximum:(NSNumber *)number;
- (NSNumberFormatterStyle)numberStyle;
- (void)setNumberStyle:(NSNumberFormatterStyle)style;
- (NSLocale *)locale;
- (void)setLocale:(NSLocale *)locale;
- (NSNumberFormatterBehavior)formatterBehavior;
- (void)setFormatterBehavior:(NSNumberFormatterBehavior)behavior;
- (NSString *)format;
- (void)setFormat:(NSString *)format;
- (NSString *)positiveFormat;
- (void)setPositiveFormat:(NSString *)format;
- (NSString *)negativeFormat;
- (void)setNegativeFormat:(NSString *)format;
- (NSString *)zeroSymbol;
- (void)setZeroSymbol:(NSString *)string;
- (NSString *)nilSymbol;
- (void)setNilSymbol:(NSString *)string;
- (NSString *)notANumberSymbol;
- (void)setNotANumberSymbol:(NSString *)string;
- (NSString *)positiveInfinitySymbol;
- (void)setPositiveInfinitySymbol:(NSString *)string;
- (NSString *)negativeInfinitySymbol;
- (void)setNegativeInfinitySymbol:(NSString *)string;
- (NSDictionary *)textAttributesForNegativeValues;
- (void)setTextAttributesForNegativeValues:(NSDictionary *)a;
- (NSDictionary *)textAttributesForPositiveValues;
- (void)setTextAttributesForPositiveValues:(NSDictionary *)a;
- (NSDictionary *)textAttributesForZero;
- (void)setTextAttributesForZero:(NSDictionary *)a;
- (NSDictionary *)textAttributesForNil;
- (void)setTextAttributesForNil:(NSDictionary *)a;
- (NSDictionary *)textAttributesForNotANumber;
- (void)setTextAttributesForNotANumber:(NSDictionary *)a;
- (NSDictionary *)textAttributesForPositiveInfinity;
- (void)setTextAttributesForPositiveInfinity:(NSDictionary *)a;
- (NSDictionary *)textAttributesForNegativeInfinity;
- (void)setTextAttributesForNegativeInfinity:(NSDictionary *)a;
- (BOOL)allowsFloats;
- (void)setAllowsFloats:(BOOL)flag;
- (BOOL)generatesDecimalNumbers;
- (void)setGeneratesDecimalNumbers:(BOOL)b;
- (NSString *)decimalSeparator;
- (void)setDecimalSeparator:(NSString *)string;
- (BOOL)usesGroupingSeparator;
- (void)setUsesGroupingSeparator:(BOOL)b;
- (NSUInteger)minimumIntegerDigits;
- (void)setMinimumIntegerDigits:(NSUInteger)number;
- (NSUInteger)minimumFractionDigits;
- (void)setMinimumFractionDigits:(NSUInteger)number;
- (NSUInteger)maximumFractionDigits;
- (void)setMaximumFractionDigits:(NSUInteger)number;
- (NSUInteger)groupingSize;
- (void)setGroupingSize:(NSUInteger)number;
- (BOOL)isLenient;
- (void)setLenient:(BOOL)b;
- (void)setThousandSeparator:(NSString *)string;
- (void)setHasThousandSeparators:(BOOL)b;
- (void)setLocalizesFormat:(BOOL)flag;
- (void)_clearFormatter;
- (void)_regenerateFormatter;
- (void)_reset;
@property (getter=isPartialStringValidationEnabled) BOOL partialStringValidationEnabled;
@end

@interface NSNumberFormatter (MockAttributedZero)
- (void)setAttributedStringForZero:(NSAttributedString *)string;
@end

static inline NSString *NSStringFromRange(NSRange r) {
    (void)r;
    return @"{range}";
}
static inline NSError *_NSFormatterInvalidValueError(NSString *s) {
    return [NSError errorWithDescription:s ? s : @"<nil>"];
}

extern NSString * const NSCocoaErrorDomain;
extern NSString * const NSLocalizedDescriptionKey;
extern NSString * const NSRangeException;
extern NSString * const NSInvalidArgumentException;

#include "mock_cf.h"

#endif
