// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSDATEFORMATTER_HOST_MOCK_H
#define NSDATEFORMATTER_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);

typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef long CFIndex;
typedef unsigned long CFOptionFlags;
typedef double CFAbsoluteTime;
typedef double NSTimeInterval;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFLocale *CFLocaleRef;
typedef const struct __CFDate *CFDateRef;
typedef struct __CFDateFormatter *CFDateFormatterRef;

typedef struct _NSRange {
    NSUInteger location;
    NSUInteger length;
} NSRange;

static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) {
    NSRange r = { loc, len };
    return r;
}

typedef struct _CFRange {
    CFIndex location;
    CFIndex length;
} CFRange;

static inline CFRange CFRangeMake(CFIndex loc, CFIndex len) {
    CFRange r = { loc, len };
    return r;
}

typedef enum {
    kCFDateFormatterNoStyle     = 0,
    kCFDateFormatterShortStyle  = 1,
    kCFDateFormatterMediumStyle = 2,
    kCFDateFormatterLongStyle   = 3,
    kCFDateFormatterFullStyle   = 4
} CFDateFormatterStyle;

typedef enum {
    NSDateFormatterNoStyle     = kCFDateFormatterNoStyle,
    NSDateFormatterShortStyle  = kCFDateFormatterShortStyle,
    NSDateFormatterMediumStyle = kCFDateFormatterMediumStyle,
    NSDateFormatterLongStyle   = kCFDateFormatterLongStyle,
    NSDateFormatterFullStyle   = kCFDateFormatterFullStyle
} NSDateFormatterStyle;

typedef enum {
    NSDateFormatterBehaviorDefault = 0,
    NSDateFormatterBehavior10_0    = 1000,
    NSDateFormatterBehavior10_4    = 1040
} NSDateFormatterBehavior;

typedef enum {
    NSFormattingContextUnknown             = 0,
    NSFormattingContextDynamic             = 1,
    NSFormattingContextStandalone          = 2,
    NSFormattingContextListItem            = 3,
    NSFormattingContextBeginningOfSentence = 4,
    NSFormattingContextMiddleOfSentence    = 5
} NSFormattingContext;

typedef enum {
    UDISPCTX_TYPE_CAPITALIZATION = 1
} UDisplayContextType;

typedef enum {
    UDISPCTX_CAPITALIZATION_NONE                  = (UDISPCTX_TYPE_CAPITALIZATION << 8) + 0,
    UDISPCTX_CAPITALIZATION_FOR_MIDDLE_OF_SENTENCE = (UDISPCTX_TYPE_CAPITALIZATION << 8) + 1,
    UDISPCTX_CAPITALIZATION_FOR_BEGINNING_OF_SENTENCE = (UDISPCTX_TYPE_CAPITALIZATION << 8) + 2,
    UDISPCTX_CAPITALIZATION_FOR_UI_LIST_OR_MENU   = (UDISPCTX_TYPE_CAPITALIZATION << 8) + 3,
    UDISPCTX_CAPITALIZATION_FOR_STANDALONE        = (UDISPCTX_TYPE_CAPITALIZATION << 8) + 4
} UDisplayContext;

static const CFAllocatorRef kCFAllocatorDefault = NULL;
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
@end

@interface NSString : NSObject {
@public
    char *_buf;
    NSUInteger _len;
}
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithCString:(const char *)s;
- (id)initWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopyWithZone:(NSZone *)zone;
@end

@interface NSMutableString : NSString
- (void)setString:(NSString *)s;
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
- (const char *)UTF8String;
- (BOOL)isEqual:(id)other;
- (BOOL)isEqualToString:(NSString *)other;
- (NSUInteger)hash;
@end

@interface NSNumber : NSObject {
@public
    long _val;
    int _isBool;
}
+ (NSNumber *)numberWithBool:(BOOL)b;
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)v;
+ (NSNumber *)numberWithInteger:(NSInteger)v;
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v;
- (BOOL)boolValue;
- (int)intValue;
- (unsigned int)unsignedIntValue;
- (NSInteger)integerValue;
- (NSUInteger)unsignedIntegerValue;
@end

@interface NSArray : NSObject {
@public
    id *_items;
    NSUInteger _count;
}
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (id)copyWithZone:(NSZone *)zone;
- (id)mutableCopyWithZone:(NSZone *)zone;
@end

@interface NSMutableArray : NSArray {
@public
    NSUInteger _cap;
}
- (void)addObject:(id)obj;
- (void)replaceObjectAtIndex:(NSUInteger)idx withObject:(id)obj;
@end

@interface NSDictionary : NSObject {
@public
    id *_keys;
    id *_vals;
    NSUInteger _count;
    NSUInteger _cap;
}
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
@end

@interface NSDate : NSObject {
@public
    NSTimeInterval _t;
}
+ (id)dateWithTimeIntervalSinceReferenceDate:(NSTimeInterval)t;
- (NSTimeInterval)timeIntervalSinceReferenceDate;
- (id)dateWithCalendarFormat:(NSString *)fmt timeZone:(id)tz;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSCalendarDate : NSDate
+ (id)dateWithString:(NSString *)s calendarFormat:(NSString *)fmt locale:(id)loc;
+ (id)dateWithNaturalLanguageString:(NSString *)s locale:(id)loc;
- (NSString *)descriptionWithCalendarFormat:(NSString *)fmt locale:(id)loc;
@end

@interface NSLocale : NSObject {
@public
    NSString *_ident;
}
+ (id)currentLocale;
- (id)initWithLocaleIdentifier:(NSString *)ident;
- (NSString *)localeIdentifier;
@end

@interface NSTimeZone : NSObject {
@public
    NSString *_name;
}
+ (id)timeZoneWithName:(NSString *)name;
@end

@interface NSCalendar : NSObject {
@public
    int _tag;
}
@end

@interface NSError : NSObject {
@public
    NSString *_desc;
}
+ (id)errorWithDescription:(NSString *)desc;
- (NSString *)localizedDescription;
@end

@interface NSFormatter : NSObject
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSDateFormatter : NSFormatter {
    NSMutableDictionary *_attributes;
    struct __CFDateFormatter *_formatter;
}
+ (NSString *)localizedStringFromDate:(NSDate *)date dateStyle:(NSDateFormatterStyle)dstyle timeStyle:(NSDateFormatterStyle)tstyle;
#if !defined(__ppc__)
+ (NSString *)dateFormatFromTemplate:(NSString *)tmplate options:(NSUInteger)opts locale:(NSLocale *)locale;
#endif
+ (NSDateFormatterBehavior)defaultFormatterBehavior;
+ (void)setDefaultFormatterBehavior:(NSDateFormatterBehavior)behavior;
- (id)init;
- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string range:(NSRange *)rangep error:(NSError **)error;
- (BOOL)getObjectValue:(id *)obj forString:(NSString *)string errorDescription:(NSString **)error;
- (NSString *)stringFromDate:(NSDate *)date;
- (NSDate *)dateFromString:(NSString *)string;
- (NSDateFormatterStyle)dateStyle;
- (void)setDateStyle:(NSDateFormatterStyle)style;
- (NSDateFormatterStyle)timeStyle;
- (void)setTimeStyle:(NSDateFormatterStyle)style;
- (NSString *)dateFormat;
- (void)setDateFormat:(NSString *)string;
- (void)setLocalizedDateFormatFromTemplate:(NSString *)dateFormatTemplate;
- (NSLocale *)locale;
- (void)setLocale:(NSLocale *)locale;
- (NSFormattingContext)formattingContext;
- (void)setFormattingContext:(NSFormattingContext)context;
- (BOOL)generatesCalendarDates;
- (void)setGeneratesCalendarDates:(BOOL)generate;
- (NSDateFormatterBehavior)formatterBehavior;
- (void)setFormatterBehavior:(NSDateFormatterBehavior)behavior;
- (NSTimeZone *)timeZone;
- (void)setTimeZone:(NSTimeZone *)tz;
- (NSCalendar *)calendar;
- (void)setCalendar:(NSCalendar *)cal;
- (BOOL)isLenient;
- (void)setLenient:(BOOL)lenient;
- (NSDate *)twoDigitStartDate;
- (void)setTwoDigitStartDate:(NSDate *)date;
- (NSDate *)defaultDate;
- (void)setDefaultDate:(NSDate *)date;
- (NSArray *)eraSymbols;
- (void)setEraSymbols:(NSArray *)symbols;
- (NSArray *)monthSymbols;
- (void)setMonthSymbols:(NSArray *)symbols;
- (NSArray *)shortMonthSymbols;
- (void)setShortMonthSymbols:(NSArray *)symbols;
- (NSArray *)weekdaySymbols;
- (void)setWeekdaySymbols:(NSArray *)symbols;
- (NSArray *)shortWeekdaySymbols;
- (void)setShortWeekdaySymbols:(NSArray *)symbols;
- (NSString *)AMSymbol;
- (void)setAMSymbol:(NSString *)string;
- (NSString *)PMSymbol;
- (void)setPMSymbol:(NSString *)string;
- (NSArray *)longEraSymbols;
- (void)setLongEraSymbols:(NSArray *)array;
- (NSArray *)veryShortMonthSymbols;
- (void)setVeryShortMonthSymbols:(NSArray *)array;
- (NSArray *)standaloneMonthSymbols;
- (void)setStandaloneMonthSymbols:(NSArray *)array;
- (NSArray *)shortStandaloneMonthSymbols;
- (void)setShortStandaloneMonthSymbols:(NSArray *)array;
- (NSArray *)veryShortStandaloneMonthSymbols;
- (void)setVeryShortStandaloneMonthSymbols:(NSArray *)array;
- (NSArray *)veryShortWeekdaySymbols;
- (void)setVeryShortWeekdaySymbols:(NSArray *)array;
- (NSArray *)standaloneWeekdaySymbols;
- (void)setStandaloneWeekdaySymbols:(NSArray *)array;
- (NSArray *)shortStandaloneWeekdaySymbols;
- (void)setShortStandaloneWeekdaySymbols:(NSArray *)array;
- (NSArray *)veryShortStandaloneWeekdaySymbols;
- (void)setVeryShortStandaloneWeekdaySymbols:(NSArray *)array;
- (NSArray *)quarterSymbols;
- (void)setQuarterSymbols:(NSArray *)array;
- (NSArray *)shortQuarterSymbols;
- (void)setShortQuarterSymbols:(NSArray *)array;
- (NSArray *)standaloneQuarterSymbols;
- (void)setStandaloneQuarterSymbols:(NSArray *)array;
- (NSArray *)shortStandaloneQuarterSymbols;
- (void)setShortStandaloneQuarterSymbols:(NSArray *)array;
- (NSDate *)gregorianStartDate;
- (void)setGregorianStartDate:(NSDate *)date;
- (BOOL)doesRelativeDateFormatting;
- (void)setDoesRelativeDateFormatting:(BOOL)b;
- (void)_clearFormatter;
- (void)_regenerateFormatter;
- (void)_reset;
@end

@interface NSDateFormatter (DarlingPublicCompletions)
- (BOOL)allowsNaturalLanguage;
@end

static inline NSError *_NSFormatterInvalidValueError(NSString *s) {
    return [NSError errorWithDescription:s ? (NSString *)s : @"<nil>"];
}

#include "mock_cf.h"

#endif
