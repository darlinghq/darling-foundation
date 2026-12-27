/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Minimal ObjC/Foundation mocks for nspathstore-fast-host.
#ifndef NSPATHSTORE_FAST_HOST_MOCK_H
#define NSPATHSTORE_FAST_HOST_MOCK_H

#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern id class_createInstance(Class cls, size_t extra);
extern Class class_getSuperclass(Class cls);
static inline Class host_object_class(id obj) { return *(Class *)(void *)obj; }

typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef unsigned short unichar;
typedef signed char BOOL;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
typedef struct { unsigned long state; id *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;
typedef void NSZone;
#define YES ((BOOL)1)
#define NO  ((BOOL)0)
#define nil ((id)0)
#define NSUIntegerMax (~(NSUInteger)0)
#define NSNotFound ((NSInteger)(NSUIntegerMax >> 1))
#define PATH_MAX 1024
#define PATH_SEP '/'
#define PATH_DOT '.'
#define PATH_HOME '~'
#define NSMakeRange(loc, len) ((NSRange){ (loc), (len) })
#define NSMaxRange(r) ((r).location + (r).length)
#define NSDefaultMallocZone() ((NSZone *)0)
#define NSAssert(cond, msg, ...) do { (void)(cond); } while (0)

static int g_failures, g_malloc_calls, g_free_calls;
static int g_marray_allocs, g_array_allocs, g_array_deallocs;
static int g_string_allocs, g_format_calls, g_split_calls;
static int g_race_enable, g_exceptions_raised, g_throw_on_raise;
static pthread_barrier_t g_race_barrier;

static void check(const char *label, int ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    if (!ok) g_failures++;
}

static void *tracked_malloc(size_t sz) { __atomic_fetch_add(&g_malloc_calls, 1, __ATOMIC_RELAXED); return malloc(sz); }
static void *tracked_realloc(void *p, size_t sz) { if (!p) __atomic_fetch_add(&g_malloc_calls, 1, __ATOMIC_RELAXED); return realloc(p, sz); }
static void tracked_free(void *p) { if (p) __atomic_fetch_add(&g_free_calls, 1, __ATOMIC_RELAXED); free(p); }

@interface NSObject { @public Class isa; int _rc; }
+ (id)alloc;
+ (Class)class;
- (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isMemberOfClass:(Class)cls;
- (BOOL)isNSArray__;
@end
@implementation NSObject
+ (id)alloc { NSObject *o = class_createInstance(self, 0); o->_rc = 1; return o; }
+ (Class)class { return self; }
- (Class)class { return host_object_class(self); }
- (id)init { return self; }
- (id)retain { __atomic_fetch_add(&_rc, 1, __ATOMIC_RELAXED); return self; }
- (oneway void)release { if (__atomic_sub_fetch(&_rc, 1, __ATOMIC_ACQ_REL) == 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc {}
- (BOOL)isKindOfClass:(Class)cls
{
    for (Class c = [self class]; c != (Class)0; c = class_getSuperclass(c)) {
        if (c == cls) return YES;
    }
    return NO;
}
- (BOOL)isMemberOfClass:(Class)cls { return host_object_class(self) == cls; }
- (BOOL)isNSArray__ { return NO; }
@end

static id NSAllocateObject(Class cls, size_t extra, NSZone *zone)
{
    (void)zone; NSObject *o = class_createInstance(cls, extra); o->_rc = 1; return o;
}

@interface NSException : NSObject
+ (void)raise:(id)name format:(id)fmt, ...;
@end
@implementation NSException
+ (void)raise:(id)name format:(id)fmt, ...
{
    (void)name; (void)fmt; g_exceptions_raised++;
    if (g_throw_on_raise) @throw [[self alloc] init];
}
@end
static id NSMallocException = nil, NSInvalidArgumentException = nil, NSRangeException = nil;

@interface NSString : NSObject { @public unichar *_buf; NSUInteger _len; }
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len;
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(id)fmt, ...;
- (id)initWithCharacters:(const unichar *)chars length:(NSUInteger)len;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (BOOL)hasPrefix:(NSString *)p;
- (BOOL)hasSuffix:(NSString *)s;
- (NSString *)substringToIndex:(NSUInteger)idx;
- (NSString *)substringWithRange:(NSRange)r;
- (id)componentsSeparatedByString:(NSString *)sep;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (NSString *)_stringByStandardizingPathUsingCache:(BOOL)useCache;
@end

// Used with -fconstant-string-class=MockConstString to avoid colliding with libobjc's NXConstantString.
@interface MockConstString { Class isa; char *c_string; unsigned int len; }
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)idx;
- (void)getCharacters:(unichar *)buf range:(NSRange)r;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (NSString *)substringWithRange:(NSRange)r;
- (BOOL)hasPrefix:(NSString *)p;
- (NSString *)_stringByStandardizingPathUsingCache:(BOOL)useCache;
@end
@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (NSUInteger)length { return len; }
- (unichar)characterAtIndex:(NSUInteger)idx { return (unsigned char)c_string[idx]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r
{
    for (NSUInteger i = 0; i < r.length; i++) buf[i] = (unsigned char)c_string[r.location + i];
}
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == host_object_class(self); }
- (BOOL)isEqualToString:(NSString *)other
{
    if (self == (id)other) return YES;
    if (other == nil || [other length] != len) return NO;
    for (NSUInteger i = 0; i < len; i++) if ((unsigned char)c_string[i] != [other characterAtIndex:i]) return NO;
    return YES;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (NSString *)substringWithRange:(NSRange)r
{
    unichar *b = r.length ? malloc(r.length * sizeof(unichar)) : NULL;
    if (r.length) [self getCharacters:b range:r];
    NSString *st = [NSString stringWithCharacters:b length:r.length];
    free(b);
    return st;
}
- (BOOL)hasPrefix:(NSString *)p
{
    NSUInteger pl = [p length];
    if (pl > len) return NO;
    for (NSUInteger i = 0; i < pl; i++) if ((unsigned char)c_string[i] != [p characterAtIndex:i]) return NO;
    return YES;
}
- (NSString *)_stringByStandardizingPathUsingCache:(BOOL)useCache { (void)useCache; return (NSString *)self; }
@end

@interface NSArray : NSObject { @public id *_items; NSUInteger _count; unsigned long _mut; }
+ (id)array;
- (id)initWithArray:(NSArray *)a;
- (id)initWithObjects:(const id [])objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (id)lastObject;
- (NSArray *)arrayByAddingObject:(id)obj;
- (NSArray *)subarrayWithRange:(NSRange)r;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len;
@end

@implementation NSString
+ (id)stringWithCharacters:(const unichar *)chars length:(NSUInteger)len
{
    return [[[self alloc] initWithCharacters:chars length:len] autorelease];
}
+ (id)stringWithUTF8String:(const char *)s
{
    NSUInteger n = strlen(s);
    unichar *b = malloc(n * sizeof(unichar));
    for (NSUInteger i = 0; i < n; i++) b[i] = (unsigned char)s[i];
    NSString *st = [[[self alloc] initWithCharacters:b length:n] autorelease];
    free(b);
    return st;
}
+ (id)stringWithFormat:(id)fmt, ...
{
    __atomic_fetch_add(&g_format_calls, 1, __ATOMIC_RELAXED);
    va_list ap;
    va_start(ap, fmt);
    char fbuf[128];
    NSUInteger flen = [fmt length];
    for (NSUInteger i = 0; i < flen && i < sizeof(fbuf) - 1; i++) fbuf[i] = (char)[fmt characterAtIndex:i];
    fbuf[flen < sizeof(fbuf) ? flen : sizeof(fbuf) - 1] = '\0';
    unichar out[1024];
    NSUInteger n = 0;
    for (const char *p = fbuf; *p && n < 1023; p++) {
        if (*p == '%' && p[1] == 'c') { out[n++] = (unichar)va_arg(ap, int); p++; }
        else if (*p == '%' && p[1] == '@') {
            NSString *arg = va_arg(ap, NSString *);
            NSUInteger al = [arg length];
            if (n + al > 1023) al = 1023 - n;
            [arg getCharacters:out + n range:NSMakeRange(0, al)];
            n += al; p++;
        } else { out[n++] = (unsigned char)*p; }
    }
    va_end(ap);
    return [NSString stringWithCharacters:out length:n];
}
- (id)initWithCharacters:(const unichar *)chars length:(NSUInteger)len
{
    __atomic_fetch_add(&g_string_allocs, 1, __ATOMIC_RELAXED);
    _len = len;
    _buf = len ? malloc(len * sizeof(unichar)) : NULL;
    if (len) memcpy(_buf, chars, len * sizeof(unichar));
    return self;
}
- (void)dealloc { free(_buf); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (unichar)characterAtIndex:(NSUInteger)idx { return _buf[idx]; }
- (void)getCharacters:(unichar *)buf range:(NSRange)r { if (r.length) memcpy(buf, _buf + r.location, r.length * sizeof(unichar)); }
- (BOOL)hasPrefix:(NSString *)p
{
    NSUInteger pl = [p length], sl = [self length];
    if (pl > sl) return NO;
    for (NSUInteger i = 0; i < pl; i++) if ([self characterAtIndex:i] != [p characterAtIndex:i]) return NO;
    return YES;
}
- (BOOL)hasSuffix:(NSString *)s
{
    NSUInteger xl = [s length], sl = [self length];
    if (xl > sl) return NO;
    for (NSUInteger i = 0; i < xl; i++) if ([self characterAtIndex:sl - xl + i] != [s characterAtIndex:i]) return NO;
    return YES;
}
- (NSString *)substringToIndex:(NSUInteger)idx { return [self substringWithRange:NSMakeRange(0, idx)]; }
- (NSString *)substringWithRange:(NSRange)r
{
    unichar *b = r.length ? malloc(r.length * sizeof(unichar)) : NULL;
    if (r.length) [self getCharacters:b range:r];
    NSString *st = [NSString stringWithCharacters:b length:r.length];
    free(b);
    return st;
}
- (id)componentsSeparatedByString:(NSString *)sep
{
    (void)sep;
    __atomic_fetch_add(&g_split_calls, 1, __ATOMIC_RELAXED);
    NSUInteger sl = [self length];
    unichar *b = sl ? malloc(sl * sizeof(unichar)) : NULL;
    if (sl) [self getCharacters:b range:NSMakeRange(0, sl)];
    id items[64]; NSUInteger cnt = 0, start = 0;
    for (NSUInteger i = 0; i <= sl && cnt < 64; i++) {
        if (i == sl || b[i] == '/') {
            items[cnt++] = [NSString stringWithCharacters:b + start length:i - start];
            start = i + 1;
        }
    }
    free(b);
    return [[[NSArray alloc] initWithObjects:items count:cnt] autorelease];
}
- (BOOL)isEqualToString:(NSString *)other
{
    if (self == other) return YES;
    if (other == nil) return NO;
    NSUInteger l = [self length];
    if (l != [other length]) return NO;
    for (NSUInteger i = 0; i < l; i++) if ([self characterAtIndex:i] != [other characterAtIndex:i]) return NO;
    return YES;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (NSString *)_stringByStandardizingPathUsingCache:(BOOL)useCache { (void)useCache; return self; }
@end

@implementation NSArray
+ (id)array { return [[[self alloc] initWithObjects:NULL count:0] autorelease]; }
- (BOOL)isNSArray__ { return YES; }
- (id)initWithArray:(NSArray *)a { return [self initWithObjects:a->_items count:a->_count]; }
- (id)initWithObjects:(const id [])objs count:(NSUInteger)cnt
{
    if (g_race_enable) pthread_barrier_wait(&g_race_barrier);
    __atomic_fetch_add(&g_array_allocs, 1, __ATOMIC_RELAXED);
    _count = cnt;
    _items = cnt ? malloc(cnt * sizeof(id)) : NULL;
    for (NSUInteger i = 0; i < cnt; i++) _items[i] = [objs[i] retain];
    return self;
}
- (void)dealloc
{
    __atomic_fetch_add(&g_array_deallocs, 1, __ATOMIC_RELAXED);
    for (NSUInteger i = 0; i < _count; i++) [_items[i] release];
    free(_items);
    [super dealloc];
}
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (id)lastObject { return _count ? _items[_count - 1] : nil; }
- (NSArray *)arrayByAddingObject:(id)obj
{
    if (obj == nil) [NSException raise:NSInvalidArgumentException format:@"nil object"];
    id *b = malloc((_count + 1) * sizeof(id));
    for (NSUInteger i = 0; i < _count; i++) b[i] = _items[i];
    b[_count] = obj;
    NSArray *a = [[[NSArray alloc] initWithObjects:b count:_count + 1] autorelease];
    free(b);
    return a;
}
- (NSArray *)subarrayWithRange:(NSRange)r
{
    return [[[NSArray alloc] initWithObjects:_items + r.location count:r.length] autorelease];
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len
{
    (void)buf; (void)len;
    if (state->state != 0) return 0;
    state->state = 1;
    state->itemsPtr = _items;
    state->mutationsPtr = &_mut;
    return _count;
}
@end

@interface NSMutableArray : NSArray { NSUInteger _cap; }
- (void)addObject:(id)obj;
@end
@implementation NSMutableArray
- (id)init
{
    __atomic_fetch_add(&g_marray_allocs, 1, __ATOMIC_RELAXED);
    _cap = 16; _items = malloc(_cap * sizeof(id)); _count = 0;
    return self;
}
+ (id)array { return [[[self alloc] init] autorelease]; }
- (void)addObject:(id)obj
{
    if (_count == _cap) { _cap *= 2; _items = realloc(_items, _cap * sizeof(id)); }
    _items[_count++] = [obj retain];
}
@end

static NSString *g_home_dir;
static NSString *NSHomeDirectory(void) { return g_home_dir; }
#define NSPathSep  @"/"
#define NSPathHome @"~"

@interface NSPathStore2 : NSString {
@public
    NSArray *_components;
    NSUInteger _lengthAndRefCount;
    unichar _characters[0];
}
+ (NSPathStore2 *)pathWithComponents:(NSArray *)components;
+ (id)pathStoreWithCharacters:(const unichar *)chars length:(NSUInteger)len;
- (NSString *)stringByAppendingPathExtension:(NSString *)ext;
- (NSString *)stringByAppendingPathComponent:(NSString *)comp;
- (NSString *)stringByDeletingLastPathComponent;
- (NSString *)lastPathComponent;
- (NSArray *)pathComponents;
- (BOOL)isEqualToString:(NSString *)other;
@end

#define malloc(sz)     tracked_malloc(sz)
#define realloc(p, sz) tracked_realloc(p, sz)
#define free(p)        tracked_free(p)
#include "shared-helpers.inc"
#include "pathstore-helpers.inc"
@implementation NSPathStore2
#include "pathstore-methods.inc"
@end

#include "pathutils-helpers.inc"
@implementation NSString (NSStringPathExtensions)
#include "pathutils-methods.inc"
@end
#undef malloc
#undef realloc
#undef free

#endif
