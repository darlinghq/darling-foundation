/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Minimal host ObjC mock header for testing real NSConstantNumbers.m and NSNumber.m. */
#ifndef NSCONSTANT_NUMBER_HOST_MOCK_H
#define NSCONSTANT_NUMBER_HOST_MOCK_H

#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef unsigned char Boolean;
typedef uintptr_t NSUInteger;
typedef intptr_t NSInteger;
typedef NSUInteger CFHashCode;
typedef void NSZone;
typedef int8_t SInt8;
typedef int16_t SInt16;
typedef int32_t SInt32;
typedef int64_t SInt64;
typedef intptr_t CFIndex;
typedef unsigned long CFTypeID;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const void *CFDictionaryRef;
typedef const void *CFStringRef;
typedef long NSComparisonResult;
#define NSOrderedAscending ((NSComparisonResult)-1)
#define NSOrderedSame ((NSComparisonResult)0)
#define NSOrderedDescending ((NSComparisonResult)1)
typedef NSComparisonResult CFComparisonResult;
#define kCFCompareLessThan ((CFComparisonResult)-1)
#define kCFCompareEqualTo ((CFComparisonResult)0)
#define kCFCompareGreaterThan ((CFComparisonResult)1)

typedef CFIndex CFNumberType;
enum {
    kCFNumberSInt8Type = 1, kCFNumberSInt16Type = 2, kCFNumberSInt32Type = 3,
    kCFNumberSInt64Type = 4, kCFNumberFloat32Type = 5, kCFNumberFloat64Type = 6,
    kCFNumberCharType = 7, kCFNumberShortType = 8, kCFNumberIntType = 9,
    kCFNumberLongType = 10, kCFNumberLongLongType = 11, kCFNumberFloatType = 12,
    kCFNumberDoubleType = 13, kCFNumberCFIndexType = 14, kCFNumberNSIntegerType = 15,
    kCFNumberCGFloatType = 16, _kCFNumberSInt128Type = 17,
};
typedef struct { int64_t high; uint64_t low; } _CFSInt128Struct;
typedef struct { char _d; } NSDecimal;

#define _C_CHR 'c'
#define _C_UCHR 'C'
#define _C_SHT 's'
#define _C_USHT 'S'
#define _C_INT 'i'
#define _C_UINT 'I'
#define _C_LNG 'l'
#define _C_ULNG 'L'
#define _C_LNG_LNG 'q'
#define _C_ULNG_LNG 'Q'
#define _C_FLT 'f'
#define _C_DBL 'd'
#define _C_BOOL 'B'

#define kCFAllocatorDefault NULL
#define kCFAllocatorSystemDefault ((CFAllocatorRef)(uintptr_t)1)
#define CF_EXPORT
#define CF_PRIVATE
#define CF_INLINE static inline
#define HASHFACTOR 2654435761U
static inline CFHashCode _CFHashInt(long i) {
    return ((i > 0) ? (CFHashCode)(i) : (CFHashCode)(-i)) * HASHFACTOR;
}
static inline CFHashCode _CFHashDouble(double d) {
    if (d < 0) d = -d;
    double dInt = floor(d + 0.5);
    const double ulMax = (double)ULONG_MAX;
    CFHashCode ih = HASHFACTOR * (CFHashCode)fmod(dInt, ulMax);
    return (CFHashCode)(ih + (CFHashCode)((d - dInt) * ulMax));
}

typedef int __CFOnceToken;
static pthread_mutex_t g_once_lock = PTHREAD_MUTEX_INITIALIZER;
#define CF_ONCE_BEGIN(t) do { pthread_mutex_lock(&g_once_lock); if (!(t)) { (t) = 1;
#define CF_ONCE_END(t) } pthread_mutex_unlock(&g_once_lock); } while (0)
#define SINGLETON_RR() - (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; }

static long g_cfnumber_creates = 0;
static long g_bool_passed_to_cfnumber_compare = 0;
static long g_debug_breaks = 0;
static long g_dead_msgs = 0;
#define DEBUG_BREAK() do { g_debug_breaks++; } while (0)
#define NSRequestConcreteImplementation() ((void)0)

extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
extern Class objc_getClass(const char *name);
static inline Class object_getClass(id obj) { return obj ? *(Class *)(void *)obj : Nil; }

@interface NSObject {
@public
    Class isa;
    int _rc;
}
+ (id)alloc; + (Class)class; + (id)self;
- (Class)class;
- (id)init; - (id)retain; - (oneway void)release; - (id)autorelease; - (void)dealloc;
- (BOOL)isNSNumber__;
- (BOOL)respondsToSelector:(SEL)sel;
- (void)doesNotRecognizeSelector:(SEL)cmd;
@end

@interface NSString : NSObject
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
@end

@interface MockConstString { Class isa; const char *c_string; unsigned int c_len; }
- (id)retain; - (oneway void)release; - (id)autorelease;
- (const char *)UTF8String;
- (BOOL)isEqual:(id)other;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isNSNumber__;
@end

@interface NSException : NSObject {
@public
    NSString *_name;
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end
static NSString *const NSInvalidArgumentException = (NSString *)@"NSInvalidArgumentException";
static NSString *const NSInternalInconsistencyException = (NSString *)@"NSInternalInconsistencyException";

@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding;
- (BOOL)containsValueForKey:(NSString *)k;
- (BOOL)decodeBoolForKey:(NSString *)k;
- (int64_t)decodeInt64ForKey:(NSString *)k;
- (double)decodeDoubleForKey:(NSString *)k;
- (id)_decodePropertyListForKey:(NSString *)k;
- (void)decodeValueOfObjCType:(const char *)t at:(void *)p;
- (void)encodeBool:(BOOL)b forKey:(NSString *)k;
- (void)encodeInt64:(int64_t)i forKey:(NSString *)k;
- (void)encodeDouble:(double)d forKey:(NSString *)k;
- (void)_encodePropertyList:(id)o forKey:(NSString *)k;
- (void)encodeValueOfObjCType:(const char *)t at:(const void *)p;
@end
@interface NSKeyedArchiver : NSCoder @end
@interface NSKeyedUnarchiver : NSCoder @end
@interface NSScanner : NSObject
+ (id)scannerWithString:(NSString *)s;
- (BOOL)scanDecimal:(NSDecimal *)d;
@end

@interface NSValue : NSObject
- (const char *)objCType;
- (void)getValue:(void *)buf;
@end

@interface NSNumber : NSValue
@property (readonly) char charValue;
@property (readonly) unsigned char unsignedCharValue;
@property (readonly) short shortValue;
@property (readonly) unsigned short unsignedShortValue;
@property (readonly) int intValue;
@property (readonly) unsigned int unsignedIntValue;
@property (readonly) long longValue;
@property (readonly) unsigned long unsignedLongValue;
@property (readonly) long long longLongValue;
@property (readonly) unsigned long long unsignedLongLongValue;
@property (readonly) float floatValue;
@property (readonly) double doubleValue;
@property (readonly) BOOL boolValue;
- (NSInteger)integerValue;
- (NSUInteger)unsignedIntegerValue;
- (NSComparisonResult)compare:(NSNumber *)other;
- (BOOL)isEqualToNumber:(NSNumber *)other;
- (NSString *)stringValue;
@end

@interface NSNumber (MockPrivate)
- (NSComparisonResult)_reverseCompare:(id)other;
- (NSNumber *)_equivalentNumber;
- (CFNumberType)_cfNumberType;
- (CFTypeID)_cfTypeID;
- (Boolean)_getValue:(void *)value forType:(CFNumberType)type;
- (NSString *)description;
- (NSString *)descriptionWithLocale:(id)locale;
@end

@interface NSNumber (NSNumberCreation)
- (id)initWithChar:(char)v; - (id)initWithUnsignedChar:(unsigned char)v;
- (id)initWithShort:(short)v; - (id)initWithUnsignedShort:(unsigned short)v;
- (id)initWithInt:(int)v; - (id)initWithUnsignedInt:(unsigned int)v;
- (id)initWithLong:(long)v; - (id)initWithUnsignedLong:(unsigned long)v;
- (id)initWithLongLong:(long long)v; - (id)initWithUnsignedLongLong:(unsigned long long)v;
- (id)initWithFloat:(float)v; - (id)initWithDouble:(double)v; - (id)initWithBool:(BOOL)v;
- (id)initWithInteger:(NSInteger)v; - (id)initWithUnsignedInteger:(NSUInteger)v;
+ (NSNumber *)numberWithChar:(char)v; + (NSNumber *)numberWithUnsignedChar:(unsigned char)v;
+ (NSNumber *)numberWithShort:(short)v; + (NSNumber *)numberWithUnsignedShort:(unsigned short)v;
+ (NSNumber *)numberWithInt:(int)v; + (NSNumber *)numberWithUnsignedInt:(unsigned int)v;
+ (NSNumber *)numberWithLong:(long)v; + (NSNumber *)numberWithUnsignedLong:(unsigned long)v;
+ (NSNumber *)numberWithLongLong:(long long)v; + (NSNumber *)numberWithUnsignedLongLong:(unsigned long long)v;
+ (NSNumber *)numberWithFloat:(float)v; + (NSNumber *)numberWithDouble:(double)v; + (NSNumber *)numberWithBool:(BOOL)v;
+ (NSNumber *)numberWithInteger:(NSInteger)v; + (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v;
@end

@interface NSDecimalNumber : NSNumber
+ (NSDecimalNumber *)notANumber;
- (NSDecimal)decimalValue;
@end
@interface NSPlaceholderValue : NSNumber @end
@interface NSPlaceholderNumber : NSPlaceholderValue @end

@interface MockCFObj : NSNumber {
@public
    CFTypeID _cfTypeID;
    CFNumberType _numType;
    int _isFloat;
    int _boolVal;
    int _immortal;
    double _dval;
    int64_t _ival;
    _CFSInt128Struct _i128;
}
@end
@interface __NSCFNumber : MockCFObj @end
@interface __NSCFBoolean : MockCFObj @end

typedef MockCFObj *CFNumberRef;
typedef MockCFObj *CFBooleanRef;
static const CFTypeID kMockNumberTypeID = 20;
static const CFTypeID kMockBooleanTypeID = 21;
static CFBooleanRef kCFBooleanTrue = NULL;
static CFBooleanRef kCFBooleanFalse = NULL;

static inline CFTypeID CFNumberGetTypeID(void) { return kMockNumberTypeID; }
static inline CFTypeID CFBooleanGetTypeID(void) { return kMockBooleanTypeID; }
static inline CFTypeID CFGetTypeID(CFTypeRef cf) {
    if (!cf) return 0;
    Class c = object_getClass((id)cf);
    if (c == objc_getClass("__NSCFNumber")) return kMockNumberTypeID;
    if (c == objc_getClass("__NSCFBoolean")) return kMockBooleanTypeID;
    return [(NSNumber *)cf _cfTypeID];
}
static inline Boolean CFBooleanGetValue(CFBooleanRef b) { return b && b->_boolVal ? 1 : 0; }
static inline Boolean CFNumberIsFloatType(CFNumberRef n) { return n && n->_isFloat ? 1 : 0; }
static inline CFNumberType _CFNumberGetType2(CFNumberRef n) { return n ? n->_numType : 0; }
static inline CFNumberType CFNumberGetType(CFNumberRef n) {
    return (n && n->_numType == _kCFNumberSInt128Type) ? kCFNumberSInt64Type : (n ? n->_numType : 0);
}
static inline void CFRelease(CFTypeRef cf) {
    if (!cf) return;
    MockCFObj *o = (MockCFObj *)cf;
    if (!o->_immortal && --o->_rc == 0) object_dispose(o);
}
static inline void NSGetSizeAndAlignment(const char *t, NSUInteger *sz, NSUInteger *al) {
    (void)al;
    if (!sz) return;
    *sz = (t && (t[0] == 'd' || t[0] == 'q' || t[0] == 'Q' || t[0] == 'l' || t[0] == 'L')) ? 8 : 4;
}

#include "mock_cfnumber.h"
#include "NSNumberCompareInternal.h"

#endif
