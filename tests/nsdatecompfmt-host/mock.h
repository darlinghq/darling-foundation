// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSDATECOMPFMT_HOST_MOCK_H
#define NSDATECOMPFMT_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdarg.h>
#include <limits.h>
#include <math.h>

typedef signed char BOOL;
typedef unsigned short unichar;
typedef uint16_t UChar;
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef void *NSZone;
typedef long NSComparisonResult;
typedef NSUInteger NSCalendarUnit;
typedef NSInteger NSFormattingContext;
typedef NSInteger NSDateComponentsFormatterUnitsStyle;
typedef NSUInteger NSDateComponentsFormatterZeroFormattingBehavior;
typedef int UErrorCode;
typedef int UAMeasureUnit;
typedef int UAMeasureFormatWidth;
typedef int UListFormatterWidth;
typedef struct UAMeasureFormat UAMeasureFormat;
typedef struct UListFormatter UListFormatter;
typedef struct UResourceBundle UResourceBundle;
typedef struct UNumberFormat UNumberFormat;
typedef struct { double value; UAMeasureUnit unit; } UAMeasure;
typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger l, NSUInteger n) { NSRange r = { l, n }; return r; }

#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
#define NSOrderedAscending ((NSComparisonResult)-1)
#define NSUndefinedDateComponent ((NSInteger)0x7fffffffffffffffL)
#define NSFormattingContextUnknown 0
#define U_ZERO_ERROR 0
#define U_BUFFER_OVERFLOW_ERROR 15
#define U_MISSING_RESOURCE_ERROR 2
#define U_SUCCESS(x) ((x) <= 0)
#define U_FAILURE(x) ((x) > 0)
#define ULOC_FULLNAME_CAPACITY 157
#define U_ICUDATA_NAME "icudt"
#define U_TREE_SEPARATOR_STRING "-"
#define ULISTFMT_TYPE_UNITS 1
#define ULISTFMT_WIDTH_NARROW 2
#define ULISTFMT_WIDTH_WIDE 0
#define UAMEASFMT_WIDTH_NARROW 2
#define UAMEASFMT_WIDTH_SHORT 1
#define UAMEASFMT_WIDTH_SHORTER 3
#define UAMEASFMT_WIDTH_WIDE 0
#define UAMEASUNIT_DURATION_YEAR 1
#define UAMEASUNIT_DURATION_MONTH 2
#define UAMEASUNIT_DURATION_WEEK 3
#define UAMEASUNIT_DURATION_DAY 4
#define UAMEASUNIT_DURATION_HOUR 5
#define UAMEASUNIT_DURATION_MINUTE 6
#define UAMEASUNIT_DURATION_SECOND 7
#define UNUM_DECIMAL 1
#define UNUM_SPELLOUT 5
#define UNUM_GROUPING_USED 1
#define UNUM_MIN_INTEGER_DIGITS 16

enum {
    NSCalendarUnitYear = (1UL << 2),
    NSCalendarUnitMonth = (1UL << 3),
    NSCalendarUnitDay = (1UL << 4),
    NSCalendarUnitHour = (1UL << 5),
    NSCalendarUnitMinute = (1UL << 6),
    NSCalendarUnitSecond = (1UL << 7),
    NSCalendarUnitWeekOfMonth = (1UL << 12),
};

enum {
    NSDateComponentsFormatterUnitsStylePositional = 0,
    NSDateComponentsFormatterUnitsStyleAbbreviated = 1,
    NSDateComponentsFormatterUnitsStyleShort = 2,
    NSDateComponentsFormatterUnitsStyleFull = 3,
    NSDateComponentsFormatterUnitsStyleSpellOut = 4,
    NSDateComponentsFormatterUnitsStyleBrief = 5,
};

enum {
    NSDateComponentsFormatterZeroFormattingBehaviorNone = 0,
    NSDateComponentsFormatterZeroFormattingBehaviorDefault = (1UL << 0),
    NSDateComponentsFormatterZeroFormattingBehaviorDropLeading = (1UL << 1),
    NSDateComponentsFormatterZeroFormattingBehaviorDropMiddle = (1UL << 2),
    NSDateComponentsFormatterZeroFormattingBehaviorDropTrailing = (1UL << 3),
    NSDateComponentsFormatterZeroFormattingBehaviorDropAll = (1UL << 1) | (1UL << 2) | (1UL << 3),
    NSDateComponentsFormatterZeroFormattingBehaviorPad = (1UL << 16),
};

#if DARLING_NO_LIBDISPATCH
typedef volatile int32_t __CFOnceToken;
#define CF_ONCE_BEGIN(tok) if (__atomic_compare_exchange_n(&(tok), &(int32_t){0}, 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) {
#define CF_ONCE_END(tok) __atomic_store_n(&(tok), 2, __ATOMIC_RELEASE); } else { while (__atomic_load_n(&(tok), __ATOMIC_ACQUIRE) != 2) {} }
#else
typedef long __CFOnceToken;
static inline void mock_dispatch_once(long *tok, void (^blk)(void)) {
    if (!*tok) { *tok = 1; blk(); }
}
#define CF_ONCE_BEGIN(tok) mock_dispatch_once(&(tok), ^{
#define CF_ONCE_END(tok) })
#endif

extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);

@interface NSObject {
@public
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
- (id)copy;
@end

@interface NSString : NSObject {
@public
    UChar *_chars;
    NSUInteger _len;
    char *_utf8;
}
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len;
+ (id)stringWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
@end

@interface NSMutableString : NSString {
@public
    NSUInteger _cap;
}
+ (id)string;
- (void)appendString:(NSString *)s;
- (void)appendFormat:(NSString *)fmt, ...;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
@end

@interface NSArray : NSObject {
@public
    id _items[16];
    NSUInteger _count;
}
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (NSString *)componentsJoinedByString:(NSString *)sep;
@end

@interface NSMutableArray : NSArray
+ (id)array;
- (void)addObject:(id)obj;
@end

@interface NSDate : NSObject {
@public
    NSTimeInterval _at;
}
+ (id)date;
- (NSDate *)dateByAddingTimeInterval:(NSTimeInterval)ti;
- (NSTimeInterval)timeIntervalSinceDate:(NSDate *)other;
- (NSComparisonResult)compare:(NSDate *)other;
@end

@interface NSDateComponents : NSObject {
@public
    NSInteger year, month, weekOfMonth, day, hour, minute, second;
}
- (NSInteger)year; - (void)setYear:(NSInteger)v;
- (NSInteger)month; - (void)setMonth:(NSInteger)v;
- (NSInteger)weekOfMonth; - (void)setWeekOfMonth:(NSInteger)v;
- (NSInteger)day; - (void)setDay:(NSInteger)v;
- (NSInteger)hour; - (void)setHour:(NSInteger)v;
- (NSInteger)minute; - (void)setMinute:(NSInteger)v;
- (NSInteger)second; - (void)setSecond:(NSInteger)v;
- (id)calendar;
@end

@interface NSLocale : NSObject
+ (id)currentLocale;
+ (id)localeWithLocaleIdentifier:(NSString *)ident;
- (NSString *)localeIdentifier;
@end

@interface NSCalendar : NSObject
+ (id)autoupdatingCurrentCalendar;
- (id)initWithCalendarIdentifier:(NSString *)ident;
- (id)copy;
- (NSLocale *)locale;
- (void)setLocale:(NSLocale *)loc;
- (NSDate *)dateByAddingComponents:(NSDateComponents *)c toDate:(NSDate *)d options:(NSUInteger)opts;
- (NSDateComponents *)components:(NSCalendarUnit)units fromDate:(NSDate *)a toDate:(NSDate *)b options:(NSUInteger)opts;
@end

@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
@end

@interface NSDateComponentsFormatter : NSObject {
@public
    NSDateComponentsFormatterUnitsStyle _unitsStyle;
    NSCalendarUnit _allowedUnits;
    NSDateComponentsFormatterZeroFormattingBehavior _zeroFormattingBehavior;
    NSCalendar *_calendar;
    NSDate *_referenceDate;
    BOOL _allowsFractionalUnits;
    NSInteger _maximumUnitCount;
    BOOL _collapsesLargestUnit;
    BOOL _includesApproximationPhrase;
    BOOL _includesTimeRemainingPhrase;
    NSFormattingContext _formattingContext;
}
@end

@interface NSDateComponentsFormatter (HostSetters)
- (void)setUnitsStyle:(NSDateComponentsFormatterUnitsStyle)style;
@end

extern NSString * const NSInvalidArgumentException;
extern NSString * const kCFGregorianCalendar;
static inline void NSLog(NSString *fmt, ...) { (void)fmt; }
static size_t mock_strlcpy(char *dst, const char *src, size_t size);
#define strlcpy mock_strlcpy

static void *mock_malloc(size_t sz);
static void mock_free(void *p);

#endif
