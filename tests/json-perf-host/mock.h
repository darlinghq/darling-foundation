/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Minimal host ObjC mock header for testing real src/NSJSONSerialization.m. */
#ifndef JSON_PERF_HOST_MOCK_H
#define JSON_PERF_HOST_MOCK_H

#include <ctype.h>
#include <limits.h>
#include <math.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef signed char BOOL;
typedef unsigned char Boolean;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef uintptr_t NSUInteger;
typedef intptr_t NSInteger;
typedef intptr_t CFIndex;
typedef uint16_t unichar;
typedef unsigned long NSStringEncoding;
typedef NSUInteger NSJSONReadingOptions;
typedef NSUInteger NSJSONWritingOptions;
typedef NSUInteger NSStreamStatus;
typedef void NSZone;
typedef const void *CFAllocatorRef;
typedef const void *CFBooleanRef;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger l, NSUInteger n) { return (NSRange){l, n}; }
#define NSUTF8StringEncoding ((NSStringEncoding)4)
#define NSUTF16LittleEndianStringEncoding ((NSStringEncoding)0x94000100UL)
#define NSUTF16BigEndianStringEncoding ((NSStringEncoding)0x90000100UL)
#define NSUTF32BigEndianStringEncoding ((NSStringEncoding)0x98000100UL)
#define NSUTF32LittleEndianStringEncoding ((NSStringEncoding)0x9c000100UL)
#define NSJSONReadingMutableContainers (1UL << 0)
#define NSJSONReadingMutableLeaves (1UL << 1)
#define NSJSONReadingFragmentsAllowed (1UL << 2)
#define NSJSONReadingAllowFragments NSJSONReadingFragmentsAllowed
#define NSJSONWritingPrettyPrinted (1UL << 0)
#define NSJSONWritingFragmentsAllowed (1UL << 2)
#define NSPropertyListReadCorruptError 3840
#define NSStreamStatusOpen 2
#define NSStreamStatusError 7
#define kCFAllocatorDefault NULL
#define CF_PRIVATE
#define NSUIntegerMax ((NSUInteger)-1)

extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
static inline Class object_getClass(id obj) { return obj ? *(Class *)(void *)obj : Nil; }
extern BOOL class_respondsToSelector(Class cls, SEL sel);

typedef struct { unsigned long state; id *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;

static long g_mallocs = 0, g_frees = 0, g_live_mallocs = 0;
static long g_live_objs = 0, g_dead_messages = 0, g_exception_raises = 0;
static long g_valid_calls = 0, g_format_calls = 0, g_out_stream_writes = 0;
static long g_max_stream_write_len = 0, g_partial_write_cap = 0, g_stream_write_fail = 0;
static long g_in_stream_fail = 0, g_string_allocs = 0, g_dict_key_live = 0, g_is_array_calls = 0;
static int g_track_dict_keys = 0;

static void reset_counters(void) {
    g_mallocs = 0; g_frees = 0; g_dead_messages = 0; g_exception_raises = 0;
    g_valid_calls = 0; g_format_calls = 0; g_out_stream_writes = 0;
    g_max_stream_write_len = 0; g_string_allocs = 0; g_is_array_calls = 0;
}

static void *raw_malloc(size_t n) { return malloc(n); }
static void *raw_calloc(size_t c, size_t n) { return calloc(c, n); }
static void raw_free(void *p) { free(p); }
static void *track_malloc(size_t n) { g_mallocs++; g_live_mallocs++; return malloc(n); }
static void *track_realloc(void *p, size_t n) {
    if (!p) { g_mallocs++; g_live_mallocs++; }
    return realloc(p, n);
}
static void track_free(void *p) { if (p) { g_frees++; g_live_mallocs--; } free(p); }

@interface NSObject {
@public
    Class isa;
    int _rc;
    int _tracked;
}
+ (id)alloc; + (id)allocWithZone:(NSZone *)z; + (Class)class;
- (id)init; - (id)retain; - (oneway void)release; - (id)autorelease; - (void)dealloc;
- (id)copy; - (id)copyWithZone:(NSZone *)z;
- (BOOL)isEqual:(id)other; - (BOOL)respondsToSelector:(SEL)sel;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isNSString__; - (BOOL)isNSNumber__; - (BOOL)isNSArray__; - (BOOL)isNSDictionary__;
@end

@interface NSObject (MockUnrec)
- (void)doesNotRecognizeSelector:(SEL)cmd;
@end

@interface NSNull : NSObject
+ (NSNull *)null;
@end

@interface NSException : NSObject
+ (void)raise:(id)name format:(id)fmt, ...;
@end
static id NSInvalidArgumentException = nil;
static id NSCocoaErrorDomain = nil;
static id NSLocalizedDescriptionKey = nil;
static id NSStreamDataWrittenToMemoryStreamKey = nil;

@interface NSError : NSObject { id _domain; NSInteger _code; id _info; }
+ (NSError *)errorWithDomain:(id)d code:(NSInteger)c userInfo:(id)u;
- (id)domain; - (NSInteger)code;
@end

@interface NSData : NSObject { uint8_t *_bytes; NSUInteger _len; BOOL _owns; BOOL _noCopy; }
+ (NSData *)data;
+ (NSData *)dataWithBytes:(const void *)b length:(NSUInteger)l;
- (id)initWithBytes:(const void *)b length:(NSUInteger)l;
- (id)initWithBytesNoCopy:(void *)b length:(NSUInteger)l freeWhenDone:(BOOL)fwd;
- (const void *)bytes; - (NSUInteger)length;
- (void)getBytes:(void *)buf length:(NSUInteger)l;
@end

@interface NSMutableData : NSData { NSUInteger _cap; }
- (void)appendBytes:(const void *)b length:(NSUInteger)l;
@end

@interface NSString : NSObject
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)i;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (const char *)UTF8String;
- (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)enc;
- (NSData *)dataUsingEncoding:(NSStringEncoding)enc;
- (NSString *)substringWithRange:(NSRange)r;
- (BOOL)isEqualToString:(NSString *)o;
- (id)initWithData:(NSData *)d encoding:(NSStringEncoding)enc;
- (id)initWithBytes:(const void *)b length:(NSUInteger)l encoding:(NSStringEncoding)enc;
- (id)initWithCharacters:(const unichar *)c length:(NSUInteger)l;
- (id)initWithCharactersNoCopy:(unichar *)c length:(NSUInteger)l freeWhenDone:(BOOL)fwd;
+ (NSString *)stringWithFormat:(id)fmt, ...;
+ (NSString *)stringWithCharacters:(const unichar *)c length:(NSUInteger)l;
@end

@interface NSMutableString : NSString { unichar *_u; NSUInteger _len; NSUInteger _cap; }
+ (NSMutableString *)stringWithCapacity:(NSUInteger)cap;
- (void)appendString:(NSString *)s;
- (void)appendCharacters:(const unichar *)c length:(NSUInteger)l;
@end
typedef NSMutableString *CFMutableStringRef;
static void CFStringAppendCharacters(CFMutableStringRef s, const unichar *c, CFIndex l);

@interface MockConstString { Class isa; const char *c_string; unsigned int c_len; }
- (id)retain; - (oneway void)release; - (id)autorelease; - (id)copy;
- (NSUInteger)length; - (unichar)characterAtIndex:(NSUInteger)i;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (const char *)UTF8String; - (NSUInteger)lengthOfBytesUsingEncoding:(NSStringEncoding)enc;
- (NSData *)dataUsingEncoding:(NSStringEncoding)enc;
- (NSString *)substringWithRange:(NSRange)r;
- (BOOL)isEqual:(id)o; - (BOOL)isEqualToString:(NSString *)o;
- (BOOL)respondsToSelector:(SEL)sel; - (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isNSString__; - (BOOL)isNSNumber__; - (BOOL)isNSArray__; - (BOOL)isNSDictionary__;
@end

@interface MockHeapString : NSString { @public unichar *_u; NSUInteger _len; char *_utf8; BOOL _countedKey; BOOL _trackFree; }
+ (MockHeapString *)withUnichars:(const unichar *)c length:(NSUInteger)l freeBuf:(BOOL)fb;
@end

@interface NSNumber : NSObject { int _kind; long long _ll; unsigned long long _ull; double _d; BOOL _b; }
+ (NSNumber *)numberWithBool:(BOOL)b;
- (id)initWithLongLong:(long long)v;
- (id)initWithUnsignedLongLong:(unsigned long long)v;
- (id)initWithDouble:(double)v;
- (long long)longLongValue; - (unsigned long long)unsignedLongLongValue;
- (double)doubleValue; - (BOOL)boolValue; - (NSString *)stringValue;
@end

@interface NSDecimalNumber : NSNumber { unsigned long long _m; short _e; BOOL _neg; }
- (id)initWithMantissa:(unsigned long long)m exponent:(short)e isNegative:(BOOL)n;
@end

@interface NSArray : NSObject { @public id *_items; NSUInteger _count; NSUInteger _cap; }
- (NSUInteger)count; - (id)objectAtIndex:(NSUInteger)i;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len;
+ (NSArray *)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
@end
@interface NSMutableArray : NSArray
- (void)addObject:(id)o;
@end

@interface NSDictionary : NSObject { @public id *_keys; id *_vals; NSUInteger _count; NSUInteger _cap; }
- (NSUInteger)count; - (id)objectForKey:(id)k;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)st objects:(id *)buf count:(NSUInteger)len;
+ (NSDictionary *)dictionaryWithObjects:(const id *)vs forKeys:(const id *)ks count:(NSUInteger)cnt;
@end
@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)v forKey:(id)k;
@end

typedef struct { CFIndex v; const void *(*ret)(CFAllocatorRef, const void *); void (*rel)(CFAllocatorRef, const void *); } CFArrayCallBacks;
typedef struct { CFIndex v; const void *(*ret)(CFAllocatorRef, const void *); void (*rel)(CFAllocatorRef, const void *); } CFDictionaryKeyCallBacks;
typedef struct { CFIndex v; const void *(*ret)(CFAllocatorRef, const void *); void (*rel)(CFAllocatorRef, const void *); } CFDictionaryValueCallBacks;
typedef NSMutableArray *CFMutableArrayRef;
typedef NSMutableDictionary *CFMutableDictionaryRef;

@interface NSStream : NSObject { @public NSInteger _status; NSError *_err; }
- (NSInteger)streamStatus; - (NSError *)streamError; - (void)open;
@end
@interface NSInputStream : NSStream { NSData *_data; NSUInteger _pos; }
- (id)initWithData:(NSData *)d;
- (BOOL)hasBytesAvailable; - (BOOL)getBuffer:(uint8_t **)buf length:(NSUInteger *)len;
- (NSInteger)read:(uint8_t *)buf maxLength:(NSUInteger)max;
@end
@interface NSOutputStream : NSStream { @public NSMutableData *_out; }
- (id)initToMemory; - (BOOL)hasSpaceAvailable;
- (NSInteger)write:(const uint8_t *)buf maxLength:(NSUInteger)max;
- (id)propertyForKey:(id)k;
@end

@interface NSJSONSerialization : NSObject
+ (BOOL)isValidJSONObject:(id)obj;
+ (NSData *)dataWithJSONObject:(id)obj options:(NSJSONWritingOptions)opt error:(NSError **)error;
+ (id)JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)opt error:(NSError **)error;
+ (NSInteger)writeJSONObject:(id)obj toStream:(NSOutputStream *)stream options:(NSJSONWritingOptions)opt error:(NSError **)error;
+ (id)JSONObjectWithStream:(NSInputStream *)stream options:(NSJSONReadingOptions)opt error:(NSError **)error;
@end

static void _NSDetectEncodingFromBOM(const void *bytes, NSUInteger length, NSStringEncoding *enc, NSUInteger *len) {
    /* Match src/NSBOMEncoding.m: the longer UTF-32 marks first. */
    const unsigned char *b = bytes;
    if (length >= 4 && !b[0] && !b[1] && b[2] == 0xFE && b[3] == 0xFF) { *enc = NSUTF32BigEndianStringEncoding; *len = 4; }
    else if (length >= 4 && b[0] == 0xFF && b[1] == 0xFE && !b[2] && !b[3]) { *enc = NSUTF32LittleEndianStringEncoding; *len = 4; }
    else if (length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) { *enc = NSUTF8StringEncoding; *len = 3; }
    else if (length >= 2 && b[0] == 0xFE && b[1] == 0xFF) { *enc = NSUTF16BigEndianStringEncoding; *len = 2; }
    else if (length >= 2 && b[0] == 0xFF && b[1] == 0xFE) { *enc = NSUTF16LittleEndianStringEncoding; *len = 2; }
}

static inline double _mock_strtod_l(const char *s, char **end, locale_t loc) {
    (void)loc;
    return strtod(s, end);
}
#define strtod_l _mock_strtod_l

#include "mock-impl.inc"

#define malloc track_malloc
#define realloc track_realloc
#define free track_free

#endif
