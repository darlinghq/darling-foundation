/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Minimal ObjC/POSIX mocks for nsfileattributes-lazy-host.
#ifndef NSFILEATTRIBUTES_LAZY_HOST_MOCK_H
#define NSFILEATTRIBUTES_LAZY_HOST_MOCK_H

#include <errno.h>
#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

extern id class_createInstance(Class cls, size_t extra);
extern Class class_getSuperclass(Class cls);
static inline Class host_object_class(id obj) { return *(Class *)(void *)obj; }

typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef double NSTimeInterval;
typedef unsigned int OSType;
typedef unsigned int mode_t;
typedef unsigned int uid_t;
typedef unsigned int gid_t;
typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO  ((BOOL)0)
#define nil ((id)0)
#define kUnknownType 0
#define NSEC_PER_SEC 1000000000ull

#define S_IFMT   0170000
#define S_IFIFO  0010000
#define S_IFCHR  0020000
#define S_IFDIR  0040000
#define S_IFBLK  0060000
#define S_IFREG  0100000
#define S_IFLNK  0120000
#define S_IFSOCK 0140000
#define S_ISDIR(m) (((m) & S_IFMT) == S_IFDIR)

struct stat {
    unsigned long long st_dev;
    unsigned long long st_ino;
    mode_t st_mode;
    uid_t st_uid;
    gid_t st_gid;
    long long st_size;
    long st_ctime;
    struct timespec st_ctimespec;
    long st_mtime;
    struct timespec st_mtimespec;
};

struct passwd { char *pw_name; };
struct group { char *gr_name; };

static int g_pw_calls, g_gr_calls, g_pwr_calls, g_grr_calls;
static int g_pwr_erange_injected, g_grr_erange_injected;
static int g_pwr_always_erange, g_pwr_eio, g_pwr_null_name, g_pwr_eintr_once;
static int g_dict_allocs, g_mutable_dict_allocs, g_dict_deallocs;
static int g_failures;
static int g_race_barrier_enable;
static pthread_barrier_t g_race_barrier;

static void check(const char *label, int ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    if (!ok) g_failures++;
}

static struct passwd *mock_getpwuid(uid_t uid)
{
    static struct passwd p;
    static char name[32];
    __atomic_fetch_add(&g_pw_calls, 1, __ATOMIC_RELAXED);
    if (uid == 9999) return NULL;
    snprintf(name, sizeof(name), "user%u", uid);
    p.pw_name = name;
    return &p;
}

static struct group *mock_getgrgid(gid_t gid)
{
    static struct group g;
    static char name[32];
    __atomic_fetch_add(&g_gr_calls, 1, __ATOMIC_RELAXED);
    if (gid == 9999) return NULL;
    snprintf(name, sizeof(name), "group%u", gid);
    g.gr_name = name;
    return &g;
}

static int mock_getpwuid_r(uid_t uid, struct passwd *pwd, char *buf, size_t buflen, struct passwd **result)
{
    __atomic_fetch_add(&g_pwr_calls, 1, __ATOMIC_RELAXED);
    if (g_race_barrier_enable) pthread_barrier_wait(&g_race_barrier);
    if (g_pwr_eintr_once) {
        g_pwr_eintr_once = 0;
        *result = NULL;
        return EINTR;
    }
    if (g_pwr_eio) { *result = NULL; return EIO; }
    if (g_pwr_always_erange) { *result = NULL; return ERANGE; }
    if (g_pwr_erange_injected && buflen < 2048) { *result = NULL; return ERANGE; }
    if (uid == 9999) { *result = NULL; return 0; }
    if (g_pwr_null_name) { pwd->pw_name = NULL; *result = pwd; return 0; }
    if (buflen < 32) { *result = NULL; return ERANGE; }
    snprintf(buf, buflen, "user%u", uid);
    pwd->pw_name = buf;
    *result = pwd;
    return 0;
}

static int mock_getgrgid_r(gid_t gid, struct group *grp, char *buf, size_t buflen, struct group **result)
{
    __atomic_fetch_add(&g_grr_calls, 1, __ATOMIC_RELAXED);
    if (g_grr_erange_injected && buflen < 2048) { *result = NULL; return ERANGE; }
    if (gid == 9999) { *result = NULL; return 0; }
    if (buflen < 32) { *result = NULL; return ERANGE; }
    snprintf(buf, buflen, "group%u", gid);
    grp->gr_name = buf;
    *result = grp;
    return 0;
}

#define getpwuid   mock_getpwuid
#define getgrgid   mock_getgrgid
#define getpwuid_r mock_getpwuid_r
#define getgrgid_r mock_getgrgid_r

@interface NSObject
{
@public
    Class isa;
    int _rc;
}
+ (id)alloc;
+ (Class)class;
- (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
@end

@implementation NSObject
+ (id)alloc
{
    NSObject *o = class_createInstance(self, 0);
    o->_rc = 1;
    return o;
}
+ (Class)class { return self; }
- (Class)class { return host_object_class(self); }
- (id)init { return self; }
- (id)retain { __atomic_fetch_add(&_rc, 1, __ATOMIC_RELAXED); return self; }
- (oneway void)release
{
    if (__atomic_sub_fetch(&_rc, 1, __ATOMIC_ACQ_REL) == 0) {
        [self dealloc];
    }
}
- (id)autorelease { return self; }
- (void)dealloc {}
- (BOOL)isKindOfClass:(Class)cls
{
    for (Class c = [self class]; c != (Class)0; c = class_getSuperclass(c)) {
        if (c == cls) return YES;
    }
    return NO;
}
- (BOOL)isEqual:(id)other { return self == other; }
- (NSUInteger)hash { return (NSUInteger)(uintptr_t)self; }
@end

@interface NSString : NSObject
{
@public
    char buf[64];
}
+ (id)stringWithUTF8String:(const char *)s;
- (BOOL)isEqualToString:(NSString *)other;
@end
@implementation NSString
+ (id)stringWithUTF8String:(const char *)s
{
    NSString *st = [[self alloc] init];
    strncpy(st->buf, s, sizeof(st->buf) - 1);
    st->buf[sizeof(st->buf) - 1] = '\0';
    return st;
}
- (BOOL)isEqualToString:(NSString *)other
{
    if (other == nil) return NO;
    return strcmp(buf, other->buf) == 0;
}
- (BOOL)isEqual:(id)other
{
    if (self == other) return YES;
    if (![other isKindOfClass:[NSString class]]) return NO;
    return [self isEqualToString:(NSString *)other];
}
- (NSUInteger)hash
{
    NSUInteger h = 5381;
    for (const char *p = buf; *p; p++) h = h * 33 + (unsigned char)*p;
    return h;
}
@end

@interface NSNumber : NSObject
{
@public
    long long val;
}
+ (id)numberWithLongLong:(long long)v;
+ (id)numberWithUnsignedLongLong:(unsigned long long)v;
+ (id)numberWithLong:(long)v;
+ (id)numberWithInt:(int)v;
- (long long)longLongValue;
@end
@implementation NSNumber
+ (id)numberWithLongLong:(long long)v { NSNumber *n = [[self alloc] init]; n->val = v; return n; }
+ (id)numberWithUnsignedLongLong:(unsigned long long)v { return [self numberWithLongLong:(long long)v]; }
+ (id)numberWithLong:(long)v { return [self numberWithLongLong:(long long)v]; }
+ (id)numberWithInt:(int)v { return [self numberWithLongLong:(long long)v]; }
- (long long)longLongValue { return val; }
- (BOOL)isEqual:(id)other
{
    if (![other isKindOfClass:[NSNumber class]]) return NO;
    return val == ((NSNumber *)other)->val;
}
- (NSUInteger)hash { return (NSUInteger)val; }
@end

@interface NSDate : NSObject
{
@public
    NSTimeInterval t;
}
+ (id)dateWithTimeIntervalSince1970:(NSTimeInterval)secs;
- (NSTimeInterval)timeIntervalSince1970;
@end
@implementation NSDate
+ (id)dateWithTimeIntervalSince1970:(NSTimeInterval)secs { NSDate *d = [[self alloc] init]; d->t = secs; return d; }
- (NSTimeInterval)timeIntervalSince1970 { return t; }
- (BOOL)isEqual:(id)other
{
    if (![other isKindOfClass:[NSDate class]]) return NO;
    return t == ((NSDate *)other)->t;
}
- (NSUInteger)hash { return (NSUInteger)(t * 1000.0); }
@end

@interface FakeKey : NSObject
{
@public
    NSString *_match;
}
@end
@implementation FakeKey
- (BOOL)isEqual:(id)other { return [_match isEqual:other]; }
- (NSUInteger)hash { return [_match hash]; }
@end

@interface NSDictionary : NSObject
{
@public
    id _keys[32];
    id _vals[32];
    NSUInteger _count;
    NSUInteger _enum_idx;
}
- (id)initWithObjects:(const id [])objects forKeys:(const id [])ks count:(NSUInteger)cnt;
- (id)objectForKey:(id)key;
- (NSUInteger)count;
- (id)keyEnumerator;
- (id)nextObject;
@end
@implementation NSDictionary
+ (id)alloc
{
    if (self == [NSDictionary class]) {
        __atomic_fetch_add(&g_dict_allocs, 1, __ATOMIC_RELAXED);
    }
    NSObject *o = class_createInstance(self, 0);
    o->_rc = 1;
    return (id)o;
}
- (id)initWithObjects:(const id [])objects forKeys:(const id [])ks count:(NSUInteger)cnt
{
    self = [super init];
    _count = cnt;
    for (NSUInteger i = 0; i < cnt; i++) { _keys[i] = ks[i]; _vals[i] = objects[i]; }
    return self;
}
- (id)objectForKey:(id)key
{
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key] || (key != nil && [key isEqual:_keys[i]])) return _vals[i];
    }
    return nil;
}
- (NSUInteger)count { return _count; }
- (id)keyEnumerator { _enum_idx = 0; return self; }
- (id)nextObject { return _enum_idx < _count ? _keys[_enum_idx++] : nil; }
- (void)dealloc
{
    if (host_object_class(self) == [NSDictionary class]) {
        __atomic_fetch_add(&g_dict_deallocs, 1, __ATOMIC_RELAXED);
    }
    [super dealloc];
}
- (BOOL)isEqual:(id)other
{
    if (self == other) return YES;
    if (![other isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *o = (NSDictionary *)other;
    if ([self count] != [o count]) return NO;
    for (NSUInteger i = 0; i < _count; i++) {
        id v = [o objectForKey:_keys[i]];
        if (v == nil || ![_vals[i] isEqual:v]) return NO;
    }
    return YES;
}
- (NSUInteger)hash
{
    NSUInteger h = 0;
    for (NSUInteger i = 0; i < _count; i++) h ^= [_keys[i] hash] ^ [_vals[i] hash];
    return h;
}
@end

@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)obj forKey:(id)key;
- (void)setObject:(id)obj forKeyedSubscript:(id)key;
@end
@implementation NSMutableDictionary
+ (id)alloc
{
    __atomic_fetch_add(&g_mutable_dict_allocs, 1, __ATOMIC_RELAXED);
    NSObject *o = class_createInstance(self, 0);
    o->_rc = 1;
    return (id)o;
}
- (void)setObject:(id)obj forKey:(id)key
{
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) { _vals[i] = obj; return; }
    }
    _keys[_count] = key;
    _vals[_count] = obj;
    _count++;
}
- (void)setObject:(id)obj forKeyedSubscript:(id)key { [self setObject:obj forKey:key]; }
@end

static NSString *NSFileType, *NSFileTypeRegular, *NSFileTypeDirectory;
static NSString *NSFileTypeSymbolicLink, *NSFileTypeSocket, *NSFileTypeBlockSpecial;
static NSString *NSFileTypeCharacterSpecial, *NSFileTypeUnknown, *NSFileSize;
static NSString *NSFileCreationDate, *NSFileModificationDate, *NSFileDeviceIdentifier;
static NSString *NSFileSystemNumber, *NSFileSystemFileNumber, *NSFileOwnerAccountID;
static NSString *NSFileOwnerAccountName, *NSFileGroupOwnerAccountID, *NSFileGroupOwnerAccountName;
static NSString *NSFilePosixPermissions;

@interface NSFileAttributes : NSDictionary
{
    NSDictionary *dict;
    struct stat statInfo;
}
+ (id)attributesWithStat:(struct stat *)info;
- (id)initWithStat:(struct stat *)info;
- (NSDate *)fileModificationDate;
- (NSDate *)fileCreationDate;
- (NSString *)fileType;
- (NSString *)fileOwnerAccountName;
- (NSString *)fileGroupOwnerAccountName;
- (NSNumber *)fileOwnerAccountID;
- (NSNumber *)fileGroupOwnerAccountID;
@end

#endif
