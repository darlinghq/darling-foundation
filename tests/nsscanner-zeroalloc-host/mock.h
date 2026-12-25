/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Minimal ObjC runtime mock for host testing real src/NSScanner.m. */
#ifndef NSSCANNER_ZEROALLOC_HOST_MOCK_H
#define NSSCANNER_ZEROALLOC_HOST_MOCK_H

#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
#define nil ((void *)0)
#define Nil ((Class)0)

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
typedef uintptr_t NSUInteger;
typedef intptr_t NSInteger;
typedef uint16_t unichar;
typedef void NSZone;
typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) { NSRange r = { loc, len }; return r; }
#define NSIntegerMax INTPTR_MAX
#define NSNotFound ((NSUInteger)NSIntegerMax)
#define NSCaseInsensitiveSearch ((NSUInteger)1)
#define NSAnchoredSearch ((NSUInteger)8)
#define CF_PRIVATE
#define DEBUG_BREAK() abort()
#define NSRequestConcreteImplementation() abort()
#define RELEASE_LOG(...) do { } while (0)
#define NSLog(...) do { } while (0)

typedef struct {
    signed int _exponent:8;
    unsigned int _length:4;
    unsigned int _isNegative:1;
    unsigned int _isCompact:1;
    unsigned int _reserved:18;
    unsigned short _mantissa[8];
} NSDecimal;
typedef NSUInteger NSRoundingMode;
#define NSRoundPlain ((NSRoundingMode)0)

static long g_mallocs = 0;
static long g_frees = 0;
static long g_live_mallocs = 0;
static long g_get_chars_calls = 0;
static long long g_get_chars_total = 0;
static long g_dead_messages = 0;
static long g_inverted_set_calls = 0;
static long g_is_equal_calls = 0;
static long g_set_loc_calls = 0;
static long g_exception_raises = 0;

static void reset_counters(void)
{
    g_mallocs = 0;
    g_frees = 0;
    g_live_mallocs = 0;
    g_get_chars_calls = 0;
    g_get_chars_total = 0;
    g_dead_messages = 0;
    g_inverted_set_calls = 0;
    g_is_equal_calls = 0;
    g_set_loc_calls = 0;
    g_exception_raises = 0;
}

static void *track_malloc(size_t sz)
{
    g_mallocs++;
    g_live_mallocs++;
    return malloc(sz);
}

static void track_free(void *p)
{
    if (p)
    {
        g_frees++;
        g_live_mallocs--;
    }
    free(p);
}

@interface NSObject {
    Class isa;
    int _rc;
}
+ (id)alloc;
+ (id)allocWithZone:(NSZone *)zone;
+ (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (id)copy;
- (BOOL)isEqual:(id)other;
@end

@interface NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd;
@end

@interface NSException : NSObject
+ (void)raise:(id)name format:(id)fmt, ...;
@end
static id NSRangeException = nil;

@interface NSString : NSObject
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)index;
- (void)getCharacters:(unichar *)buf range:(NSRange)range;
- (NSString *)substringWithRange:(NSRange)range;
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opts range:(NSRange)range;
- (NSRange)rangeOfString:(NSString *)str options:(NSUInteger)opts range:(NSRange)range;
- (const char *)UTF8String;
@end

@interface MockConstString {
    Class isa;
    const char *c_string;
    unsigned int c_len;
}
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)index;
- (void)getCharacters:(unichar *)buf range:(NSRange)range;
- (NSString *)substringWithRange:(NSRange)range;
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opts range:(NSRange)range;
- (NSRange)rangeOfString:(NSString *)str options:(NSUInteger)opts range:(NSRange)range;
- (BOOL)isEqual:(id)other;
- (const char *)UTF8String;
@end

@interface MockHeapString : NSString {
    unichar *_u;
    NSUInteger _ulen;
}
+ (MockHeapString *)stringWithUnichars:(const unichar *)chars length:(NSUInteger)len;
@end

@interface NSCharacterSet : NSObject {
    BOOL _inverted;
    int _kind; /* 1=ws, 2=digit, 3=letter, 4=custom */
    unichar *_chars;
    NSUInteger _nchars;
}
+ (NSCharacterSet *)whitespaceAndNewlineCharacterSet;
+ (NSCharacterSet *)decimalDigitCharacterSet;
+ (NSCharacterSet *)letterCharacterSet;
+ (NSCharacterSet *)characterSetWithCharactersInString:(NSString *)s;
- (NSCharacterSet *)invertedSet;
- (BOOL)characterIsMember:(unichar)ch;
@end

@interface NSLocale : NSObject {
    id _sep;
}
+ (NSLocale *)currentLocale;
+ (NSLocale *)localeWithDecimalSeparator:(id)sep;
- (id)objectForKey:(id)key;
@end
static id NSLocaleDecimalSeparator = nil;

@interface NSDecimalNumber : NSObject {
    NSDecimal _dec;
}
- (id)initWithDecimal:(NSDecimal)dcm;
- (double)doubleValue;
@end

@interface NSScanner : NSObject
+ (id)scannerWithString:(NSString *)string;
+ (id)localizedScannerWithString:(NSString *)string;
- (id)initWithString:(NSString *)string;
- (NSString *)string;
- (NSUInteger)scanLocation;
- (void)setScanLocation:(NSUInteger)pos;
- (void)setCharactersToBeSkipped:(NSCharacterSet *)set;
- (NSCharacterSet *)charactersToBeSkipped;
- (void)setCaseSensitive:(BOOL)flag;
- (BOOL)caseSensitive;
- (void)setLocale:(id)locale;
- (id)locale;
- (BOOL)scanInteger:(NSInteger *)value;
- (BOOL)scanHexInt:(unsigned *)value;
- (BOOL)scanHexLongLong:(unsigned long long *)value;
- (BOOL)scanLongLong:(long long *)value;
- (BOOL)scanUnsignedLongLong:(unsigned long long *)value;
- (BOOL)scanInt:(int *)value;
- (BOOL)scanDouble:(double *)value;
- (BOOL)scanFloat:(float *)value;
- (BOOL)scanUpToCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)value;
- (BOOL)scanCharactersFromSet:(NSCharacterSet *)set intoString:(NSString **)value;
- (BOOL)scanUpToString:(NSString *)string intoString:(NSString **)value;
- (BOOL)scanString:(NSString *)string intoString:(NSString **)value;
- (BOOL)isAtEnd;
@end

@interface NSScanner (NSDecimalNumberScanning)
- (BOOL)scanDecimal:(NSDecimal *)dcm;
@end

CF_PRIVATE
@interface NSConcreteScanner : NSScanner {
    NSString *scanString;
    NSCharacterSet *skipSet;
    NSCharacterSet *invertedSkipSet;
    id locale;
    unsigned int scanLocation;
    struct {
        unsigned int caseSensitive:1;
        unsigned int :31;
    } flags;
}
- (void)dealloc;
- (id)locale;
- (void)setLocale:(id)locale;
- (BOOL)caseSensitive;
- (void)setCaseSensitive:(BOOL)caseSensitive;
- (id)charactersToBeSkipped;
- (void)setCharactersToBeSkipped:(NSCharacterSet *)charactersToBeSkipped;
- (NSUInteger)scanLocation;
- (void)setScanLocation:(NSUInteger)location;
- (NSCharacterSet *)_invertedSkipSet;
- (NSString *)string;
- (id)initWithString:(NSString *)string;
@end

#include "mock-impl.inc"

#define malloc track_malloc
#define free track_free

#endif
