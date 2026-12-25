/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Minimal host ObjC mock header for testing real NSRegularExpression.m against real ICU. */
#ifndef REGEX_HOST_MOCK_H
#define REGEX_HOST_MOCK_H

#include <limits.h>
#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unicode/uregex.h>
#include <unicode/ustring.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef uintptr_t NSUInteger;
typedef intptr_t NSInteger;
typedef uint16_t unichar;
typedef void NSZone;
typedef const void *CFTypeRef;
typedef const void *CFStringRef;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger l, NSUInteger n) { NSRange r = {l, n}; return r; }
static inline NSUInteger NSMaxRange(NSRange r) { return r.location + r.length; }
#define NSIntegerMax INTPTR_MAX
#define NSNotFound ((NSUInteger)NSIntegerMax)

typedef NSUInteger NSRegularExpressionOptions;
enum {
    NSRegularExpressionCaseInsensitive = 1 << 0,
    NSRegularExpressionAllowCommentsAndWhitespace = 1 << 1,
    NSRegularExpressionIgnoreMetacharacters = 1 << 2,
    NSRegularExpressionDotMatchesLineSeparators = 1 << 3,
    NSRegularExpressionAnchorsMatchLines = 1 << 4,
    NSRegularExpressionUseUnixLineSeparators = 1 << 5,
    NSRegularExpressionUseUnicodeWordBoundaries = 1 << 6,
};
typedef NSUInteger NSMatchingOptions;
enum {
    NSMatchingReportProgress = 1 << 0,
    NSMatchingReportCompletion = 1 << 1,
    NSMatchingAnchored = 1 << 2,
    NSMatchingWithTransparentBounds = 1 << 3,
    NSMatchingWithoutAnchoringBounds = 1 << 4,
};
typedef NSUInteger NSMatchingFlags;
enum {
    NSMatchingProgress = 1 << 0,
    NSMatchingCompleted = 1 << 1,
    NSMatchingHitEnd = 1 << 2,
    NSMatchingRequiredEnd = 1 << 3,
    NSMatchingInternalError = 1 << 4,
};
enum { NSUTF8StringEncoding = 4 };
typedef int __CFOnceToken;
static pthread_mutex_t g_once_lock = PTHREAD_MUTEX_INITIALIZER;
#define CF_ONCE_BEGIN(t) do { pthread_mutex_lock(&g_once_lock); if (!(t)) { (t) = 1;
#define CF_ONCE_END(t) } pthread_mutex_unlock(&g_once_lock); } while (0)
#define DEBUG_LOG(...) ((void)0)

extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
extern void *_NSConcreteStackBlock[32];

static long g_mallocs = 0, g_live_mallocs = 0;
static long g_uregex_live = 0, g_uregex_clones = 0;
static long g_pattern_live = 0, g_dead_msgs = 0;
static int g_fail_group_count = 0;
static int g_hide_fast_chars = 0;

static inline void *test_malloc(size_t n) {
    g_mallocs++; g_live_mallocs++;
    return malloc(n);
}
static inline void test_free(void *p) {
    if (p) { g_live_mallocs--; free(p); }
}
static inline URegularExpression *test_uregex_open(const UChar *p, int32_t len, uint32_t fl, UParseError *pe, UErrorCode *st) {
    URegularExpression *r = uregex_open(p, len, fl, pe, st);
    if (r) g_uregex_live++;
    return r;
}
static inline URegularExpression *test_uregex_clone(const URegularExpression *re, UErrorCode *st) {
    URegularExpression *r = uregex_clone(re, st);
    if (r) { g_uregex_live++; g_uregex_clones++; }
    return r;
}
static inline void test_uregex_close(URegularExpression *re) {
    if (re) { g_uregex_live--; uregex_close(re); }
}
static inline int32_t test_uregex_groupCount(URegularExpression *re, UErrorCode *st) {
    if (g_fail_group_count) { *st = U_INTERNAL_PROGRAM_ERROR; return -1; }
    return uregex_groupCount(re, st);
}

@class NSString;
@interface NSObject { @public Class isa; int _rc; }
+ (id)alloc; + (Class)class;
- (id)init; - (id)retain; - (oneway void)release; - (id)autorelease; - (void)dealloc;
- (id)copy; - (id)mutableCopy;
- (void)doesNotRecognizeSelector:(SEL)cmd;
- (NSString *)description;
@end

@interface NSString : NSObject {
@public
    unichar *_chars;
    NSUInteger _len;
    NSUInteger _cap;
    int _isPat;
    int _isConst;
}
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len;
+ (id)stringWithFormat:(NSString *)fmt, ...;
+ (id)stringWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (NSString *)substringWithRange:(NSRange)r;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (const char *)UTF8String;
- (NSUInteger)lengthOfBytesUsingEncoding:(NSUInteger)enc;
- (NSRange)rangeOfCharacterFromSet:(id)set options:(NSUInteger)opt range:(NSRange)r;
- (NSRange)rangeOfCharacterFromSet:(id)set;
@end

@interface MockConstString { Class isa; const char *c_string; unsigned int c_len; }
- (id)retain; - (oneway void)release; - (id)autorelease; - (id)copy; - (id)mutableCopy;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (NSString *)substringWithRange:(NSRange)r;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (const char *)UTF8String;
- (NSUInteger)lengthOfBytesUsingEncoding:(NSUInteger)enc;
@end

@interface NSMutableString : NSString
+ (id)string;
+ (id)stringWithCapacity:(NSUInteger)cap;
+ (id)stringWithString:(NSString *)s;
- (void)appendString:(NSString *)s;
- (void)insertString:(NSString *)s atIndex:(NSUInteger)idx;
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s;
- (void)setString:(NSString *)s;
@end

@interface NSCharacterSet : NSObject { @public NSString *_chars; }
+ (id)characterSetWithCharactersInString:(NSString *)s;
@end

typedef struct {
    unsigned long state;
    id *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
} NSFastEnumerationState;

@interface NSArray : NSObject { @public id *_items; NSUInteger _count; NSUInteger _cap; }
+ (id)array;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)i;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len;
@end
@interface NSMutableArray : NSArray
- (void)addObject:(id)obj;
@end
@interface NSDictionary : NSObject
+ (id)dictionaryWithObjects:(const id *)objs forKeys:(const id *)keys count:(NSUInteger)c;
@end
@interface NSNumber : NSObject { @public int _i; }
+ (id)numberWithInt:(int)v;
@end
@interface NSError : NSObject { @public NSString *_domain; NSInteger _code; }
+ (id)errorWithDomain:(NSString *)d code:(NSInteger)c userInfo:(id)u;
+ (id)_outOfMemoryError;
@end
@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding;
- (id)decodeObjectOfClass:(Class)c forKey:(NSString *)k;
- (int64_t)decodeInt64ForKey:(NSString *)k;
- (void)encodeObject:(id)o forKey:(NSString *)k;
- (void)encodeInt64:(int64_t)i forKey:(NSString *)k;
@end
@interface NSException : NSObject { @public NSString *_name; }
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end
static NSString *const NSInvalidArgumentException = (NSString *)@"NSInvalidArgumentException";
static NSString *const NSRangeException = (NSString *)@"NSRangeException";
static NSString *const NSMallocException = (NSString *)@"NSMallocException";
static NSString *const NSInvalidArchiveOperationException = (NSString *)@"NSInvalidArchiveOperationException";

@interface NSTextCheckingResult : NSObject { @public NSRange *_ranges; NSUInteger _count; }
+ (id)regularExpressionCheckingResultWithRanges:(NSRange *)r count:(NSUInteger)c regularExpression:(id)re;
- (NSRange)range;
- (NSUInteger)numberOfRanges;
- (NSRange)rangeAtIndex:(NSUInteger)i;
@end

@interface NSRegularExpression : NSObject {
@public
    NSString *_pattern;
    NSRegularExpressionOptions _options;
    void *_internal;
    id _reserved1;
    int _checkout;
    int _reserved2;
}
+ (NSRegularExpression *)regularExpressionWithPattern:(NSString *)p options:(NSRegularExpressionOptions)o error:(NSError **)e;
+ (NSString *)escapedPatternForString:(NSString *)s;
- (id)initWithPattern:(NSString *)p options:(NSRegularExpressionOptions)o error:(NSError **)e;
- (id)copyWithZone:(NSZone *)zone;
- (NSString *)pattern;
- (NSRegularExpressionOptions)options;
- (NSUInteger)numberOfCaptureGroups;
@end

static inline const UChar *CFStringGetCharactersPtr(CFStringRef s) {
    if (g_hide_fast_chars || !s) return NULL;
    id obj = (id)s;
    if (*(Class *)(void *)obj == [NSString class] || *(Class *)(void *)obj == [NSMutableString class]) {
        return (const UChar *)((NSString *)obj)->_chars;
    }
    return NULL;
}

#endif
