/* Host unit-test mock header for NSUserDefaults.m leak fix and fast reads. */
#pragma once
#include <limits.h>
#include <stdarg.h>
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
typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFStringRef;
typedef const void *CFArrayRef;
typedef void *CFMutableArrayRef;
typedef const void *CFDictionaryRef;
typedef long CFIndex;
typedef CFTypeRef CFPropertyListRef;
static const int kCFTypeArrayCallBacks = 0;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) { return (NSRange){loc, len}; }
typedef struct { unsigned long state; id __unsafe_unretained *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;
typedef void *dispatch_queue_t;
typedef void *dispatch_source_t;

/* Block runtime stubs for -fblocks under -fobjc-runtime=gcc. */
void *_NSConcreteStackBlock[32];
void *_NSConcreteGlobalBlock[32];
void _Block_object_assign(void *dst, const void *src, const int flags) { (void)flags; *(void **)dst = (void *)src; }
void _Block_object_dispose(const void *src, const int flags) { (void)src; (void)flags; }

/* Tracked heap allocations. */
static size_t g_mallocs = 0, g_frees = 0, g_live_allocs = 0;
static int g_fail_malloc_after = -1;
static int g_fail_malloc_at = -1;
static int g_alloc_seq = 0;
static int should_fail_alloc(void) {
    int cur = g_alloc_seq++;
    if (g_fail_malloc_at >= 0 && cur == g_fail_malloc_at) return 1;
    if (g_fail_malloc_after == 0) return 1;
    if (g_fail_malloc_after > 0) g_fail_malloc_after--;
    return 0;
}
static void *raw_malloc(size_t n) { return malloc(n); }
static void *raw_calloc(size_t c, size_t n) { return calloc(c, n); }
static void *raw_realloc(void *p, size_t n) { return realloc(p, n); }
static void raw_free(void *p) { free(p); }
static void *track_malloc(size_t n) { if (should_fail_alloc()) return NULL; void *p = raw_malloc(n); if (p) { g_mallocs++; g_live_allocs++; } return p; }
static void track_free(void *p) { if (!p) return; g_frees++; if (g_live_allocs > 0) g_live_allocs--; raw_free(p); }

/* Counters. */
static NSUInteger g_dispatch_sync_calls = 0, g_deadlocks = 0;
static NSUInteger g_cf_copy_app_calls = 0, g_cf_copy_mult_calls = 0;
static NSUInteger g_allkeys_calls = 0, g_dead_messages = 0;
static NSUInteger g_cf_set_mult_calls = 0, g_cf_last_removed_count = 0;
static long g_live_dicts = 0;
static int g_in_sync_queue = 0;
static int g_cf_mult_returns_null = 0;
static id NSInvalidArgumentException = @"NSInvalidArgumentException";
static id NSUserDefaultsDidChangeNotification = @"NSUserDefaultsDidChangeNotification";

/* Object side table + manual autorelease pool. */
#define MAX_OBJ 8192
#define MAX_POOL 1024
typedef struct { id obj; int rc; int dead; } ObjRec;
static ObjRec g_objs[MAX_OBJ];
static NSUInteger g_nobj = 0;
static int g_table_overflow = 0;
static id g_pool[MAX_POOL];
static NSUInteger g_npool = 0;

static ObjRec *find_rec(id o) {
    if (!o) return nil;
    for (NSUInteger i = 0; i < g_nobj; i++) if (g_objs[i].obj == o) return &g_objs[i];
    return nil;
}
static void track_obj(id o) {
    if (!o) return;
    ObjRec *r = find_rec(o);
    if (r) { r->rc = 1; r->dead = 0; return; }
    if (g_nobj >= MAX_OBJ) { g_table_overflow = 1; return; }
    g_objs[g_nobj++] = (ObjRec){o, 1, 0};
}
static void pool_add(id o) { if (o && g_npool < MAX_POOL) g_pool[g_npool++] = o; }

@interface NSObject { Class isa; }
+ (id)alloc;
+ (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (BOOL)isEqual:(id)other;
- (BOOL)isNSString__;
- (BOOL)isNSArray__;
- (NSUInteger)retainCount;
@end
extern id class_createInstance(Class cls, size_t extra);
@implementation NSObject
+ (id)alloc { id o = class_createInstance(self, 0); track_obj(o); return o; }
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { ObjRec *r = find_rec(self); if (r) { if (r->dead) g_dead_messages++; r->rc++; } return self; }
- (oneway void)release { ObjRec *r = find_rec(self); if (!r) return; if (r->dead) { g_dead_messages++; return; } if (--r->rc == 0) { r->dead = 1; [self dealloc]; } }
- (id)autorelease { pool_add(self); return self; }
- (void)dealloc {}
- (BOOL)isEqual:(id)other { return self == other; }
- (BOOL)isNSString__ { return NO; }
- (BOOL)isNSArray__ { return NO; }
- (NSUInteger)retainCount { ObjRec *r = find_rec(self); return r ? (NSUInteger)r->rc : 1; }
@end

static void drain_pool(void) {
    while (g_npool > 0) { id o = g_pool[--g_npool]; [o release]; }
}

@interface MockConstString { Class isa; char *c_string; unsigned int len; }
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (BOOL)isEqual:(id)other;
- (BOOL)isNSString__;
- (const char *)UTF8String;
@end
@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (BOOL)isEqual:(id)other { return self == other || (other && [other isNSString__] && strcmp(c_string, [(id)other UTF8String]) == 0); }
- (BOOL)isEqualToString:(id)other { return [self isEqual:other]; }
- (BOOL)isNSString__ { return YES; }
- (const char *)UTF8String { return c_string; }
@end
@interface NSString : NSObject
- (BOOL)isEqualToString:(NSString *)other;
@end
@implementation NSString
- (BOOL)isEqualToString:(NSString *)other { return [self isEqual:other]; }
@end

@interface NSException : NSObject { id _name; }
+ (void)raise:(id)name format:(id)fmt, ...;
- (id)name;
@end
@implementation NSException
+ (void)raise:(id)name format:(id)fmt, ... { (void)fmt; NSException *e = [self alloc]; e->_name = name; @throw e; }
- (id)name { return _name; }
@end
static id NSMallocException = @"NSMallocException";
static id NSArgumentDomain = @"NSArgumentDomain";
static id NSRegistrationDomain = @"NSRegistrationDomain";
static id kCFPreferencesCurrentUser = @"curUser";
static id kCFPreferencesAnyHost = @"anyHost";
static id kCFPreferencesCurrentApplication = @"curApp";
static void NSLog(id fmt, ...) { (void)fmt; }

@interface NSArray : NSObject { @public id *_items; NSUInteger _cnt; }
+ (id)array;
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (void)getObjects:(id __unsafe_unretained [])objs range:(NSRange)r;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained [])buf count:(NSUInteger)len;
@end
@implementation NSArray
+ (id)array { return [[[self alloc] initWithObjects:nil count:0] autorelease]; }
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt {
    self = [super init]; _cnt = cnt; _items = cnt ? raw_calloc(cnt, sizeof(id)) : nil;
    for (NSUInteger i = 0; i < cnt; i++) _items[i] = [objs[i] retain];
    return self;
}
- (void)dealloc { for (NSUInteger i = 0; i < _cnt; i++) [_items[i] release]; raw_free(_items); [super dealloc]; }
- (BOOL)isNSArray__ { return YES; }
- (NSUInteger)count { return _cnt; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (void)getObjects:(id __unsafe_unretained [])objs range:(NSRange)r { for (NSUInteger i = 0; i < r.length; i++) objs[i] = _items[r.location + i]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained [])buf count:(NSUInteger)len {
    (void)buf; (void)len;
    if (s->state != 0) return 0;
    s->state = 1; s->itemsPtr = _items; s->mutationsPtr = &s->extra[0];
    return _cnt;
}
@end

@interface NSDictionary<KeyType, ObjectType> : NSObject { @public id *_keys; id *_vals; NSUInteger _cnt, _cap; }
- (NSUInteger)count;
- (id)objectForKey:(id)k;
- (id)objectForKeyedSubscript:(id)k;
- (NSArray *)allKeys;
- (id)mutableCopy;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained [])buf count:(NSUInteger)len;
@end
@interface NSMutableDictionary<KeyType, ObjectType> : NSDictionary<KeyType, ObjectType>
- (id)initWithCapacity:(NSUInteger)cap;
- (void)setObject:(id)v forKeyedSubscript:(id)k;
- (void)setObject:(id)v forKey:(id)k;
- (void)removeObjectForKey:(id)k;
@end
@implementation NSDictionary
- (id)init { return [self initWithCapacity:8]; }
- (id)initWithCapacity:(NSUInteger)cap {
    self = [super init]; _cap = cap ? cap : 8;
    _keys = raw_calloc(_cap, sizeof(id)); _vals = raw_calloc(_cap, sizeof(id));
    g_live_dicts++;
    return self;
}
- (void)dealloc {
    g_live_dicts--;
    for (NSUInteger i = 0; i < _cnt; i++) { [_keys[i] release]; [_vals[i] release]; }
    raw_free(_keys); raw_free(_vals); [super dealloc];
}
- (NSUInteger)count { return _cnt; }
- (id)objectForKey:(id)k {
    for (NSUInteger i = 0; i < _cnt; i++) if ([_keys[i] isEqual:k]) return _vals[i];
    return nil;
}
- (id)objectForKeyedSubscript:(id)k { return [self objectForKey:k]; }
- (NSArray *)allKeys { g_allkeys_calls++; return [[[NSArray alloc] initWithObjects:_keys count:_cnt] autorelease]; }
- (id)mutableCopy {
    NSMutableDictionary *m = [[NSMutableDictionary alloc] initWithCapacity:_cnt ? _cnt : 8];
    for (NSUInteger i = 0; i < _cnt; i++) [m setObject:_vals[i] forKeyedSubscript:_keys[i]];
    return m;
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained [])buf count:(NSUInteger)len {
    (void)buf; (void)len;
    if (s->state != 0) return 0;
    s->state = 1; s->itemsPtr = _keys; s->mutationsPtr = &s->extra[0];
    return _cnt;
}
@end
@implementation NSMutableDictionary
- (id)initWithCapacity:(NSUInteger)cap { return [super initWithCapacity:cap]; }
- (void)removeObjectForKey:(id)k {
    if (k == nil) [NSException raise:NSInvalidArgumentException format:@"nil key"];
    for (NSUInteger i = 0; i < _cnt; i++) {
        if ([_keys[i] isEqual:k]) {
            [_keys[i] release]; [_vals[i] release];
            _keys[i] = _keys[--_cnt]; _vals[i] = _vals[_cnt];
            return;
        }
    }
}
- (void)setObject:(id)v forKey:(id)k {
    if (k == nil || v == nil) [NSException raise:NSInvalidArgumentException format:@"nil key/val"];
    for (NSUInteger i = 0; i < _cnt; i++) {
        if ([_keys[i] isEqual:k]) { id old = _vals[i]; _vals[i] = [v retain]; [old release]; return; }
    }
    if (_cnt == _cap) { _cap *= 2; _keys = raw_realloc(_keys, _cap * sizeof(id)); _vals = raw_realloc(_vals, _cap * sizeof(id)); }
    _keys[_cnt] = [k retain]; _vals[_cnt] = [v retain]; _cnt++;
}
- (void)setObject:(id)v forKeyedSubscript:(id)k {
    if (v == nil) { [self removeObjectForKey:k]; return; }
    [self setObject:v forKey:k];
}
@end

static long g_live_cfarrays = 0;
@interface MockCFArray : NSObject { @public id *_items; NSUInteger _cnt, _cap; } @end
@implementation MockCFArray
- (void)dealloc { g_live_cfarrays--; for (NSUInteger i = 0; i < _cnt; i++) [_items[i] release]; raw_free(_items); [super dealloc]; }
@end
static CFMutableArrayRef CFArrayCreateMutable(void *a, CFIndex cap, const void *cb) {
    (void)a; (void)cb; MockCFArray *m = [[MockCFArray alloc] init]; g_live_cfarrays++;
    m->_cap = cap > 0 ? (NSUInteger)cap : 8; m->_items = raw_calloc(m->_cap, sizeof(id)); return m;
}
static CFIndex CFArrayGetCount(CFArrayRef a) { return (CFIndex)((MockCFArray *)a)->_cnt; }
static const void *CFArrayGetValueAtIndex(CFArrayRef a, CFIndex i) { return ((MockCFArray *)a)->_items[i]; }
static void CFArrayAppendValue(CFMutableArrayRef a, const void *v) {
    MockCFArray *m = (MockCFArray *)a;
    if (m->_cnt == m->_cap) { m->_cap *= 2; m->_items = raw_realloc(m->_items, m->_cap * sizeof(id)); }
    m->_items[m->_cnt++] = [(id)v retain];
}
static void CFRelease(CFTypeRef p) { if (p) [(id)p release]; }

@interface NSNotificationCenter : NSObject
+ (id)defaultCenter;
- (void)postNotificationName:(id)name object:(id)obj userInfo:(id)info;
@end
@implementation NSNotificationCenter
+ (id)defaultCenter { return [self class]; }
+ (void)postNotificationName:(id)name object:(id)obj userInfo:(id)info { (void)name; (void)obj; (void)info; }
- (void)postNotificationName:(id)name object:(id)obj userInfo:(id)info { (void)name; (void)obj; (void)info; }
@end

static int NSIsPlistType(id obj) { return obj != nil; }
static dispatch_queue_t synchronizeQueue = NULL;
static void dispatch_sync(dispatch_queue_t q, void (^block)(void)) {
    (void)q;
    g_dispatch_sync_calls++;
    if (g_in_sync_queue) g_deadlocks++;
    block();
}

/* Mock CFPreferences store. */
static NSMutableDictionary *g_cf_store = nil;
// What CFPreferences does with volatile values is tested in userdefaults-volatile-domains-cfpreferences.m
static void _CFPreferencesReplaceArguments(CFDictionaryRef arguments) {}
static void _CFPreferencesReplaceRegisteredDefaults(CFDictionaryRef defaults) {}
static void _CFXPreferencesRegisterDefaultValues(CFDictionaryRef defaults) {}

static CFPropertyListRef CFPreferencesCopyAppValue(CFStringRef key, CFStringRef app) {
    (void)app;
    g_cf_copy_app_calls++;
    if (key == NULL) return NULL;
    id val = [g_cf_store objectForKey:(id)key];
    return val ? (CFPropertyListRef)[val retain] : NULL;
}
static NSDictionary *CFPreferencesCopyMultiple(id keys, CFStringRef app, id user, id host) {
    (void)keys; (void)app; (void)user; (void)host;
    g_cf_copy_mult_calls++;
    if (g_cf_mult_returns_null) return nil;
    return [g_cf_store mutableCopy];
}

static CFArrayRef CFPreferencesCopyKeyList(CFStringRef app, id user, id host) {
    (void)app; (void)user; (void)host;
    if (!g_cf_store || [g_cf_store count] == 0) return nil;
    CFMutableArrayRef arr = CFArrayCreateMutable(nil, (CFIndex)[g_cf_store count], &kCFTypeArrayCallBacks);
    for (NSUInteger i = 0; i < g_cf_store->_cnt; i++) CFArrayAppendValue(arr, g_cf_store->_keys[i]);
    return arr;
}
static void CFPreferencesSetMultiple(CFDictionaryRef setD, CFArrayRef remA, CFStringRef app, id user, id host) {
    (void)app; (void)user; (void)host;
    g_cf_set_mult_calls++;
    g_cf_last_removed_count = remA ? (NSUInteger)CFArrayGetCount(remA) : 0;
    if (setD) {
        NSDictionary *d = (NSDictionary *)setD;
        for (NSUInteger i = 0; i < d->_cnt; i++) [g_cf_store setObject:d->_vals[i] forKey:d->_keys[i]];
    }
    if (remA) {
        for (CFIndex i = 0; i < CFArrayGetCount(remA); i++) [g_cf_store removeObjectForKey:(id)CFArrayGetValueAtIndex(remA, i)];
    }
}
static int CFPreferencesSynchronize(CFStringRef app, id user, id host) { (void)app; (void)user; (void)host; return 1; }

@interface NSUserDefaults : NSObject {
@public
    NSString *_suiteName;
    NSMutableDictionary *_volatileDomains;
    dispatch_source_t _synchronizeTimer;
}
- (id)_volatileObjectForKey:(NSString *)key inDomain:(NSString *)domainName;
- (id)objectForKey:(NSString *)key;
- (NSArray *)stringArrayForKey:(NSString *)key;
- (NSDictionary *)dictionaryRepresentation;
- (NSDictionary *)volatileDomainForName:(NSString *)domainName;
- (void)setVolatileDomain:(NSDictionary *)domain forName:(NSString *)domainName;
- (void)_addValues:(NSDictionary *)values toVolatileDomain:(NSString *)domainName replacing:(BOOL)replacing;
- (void)setPersistentDomain:(NSDictionary *)domain forName:(NSString *)domainName;
@end
#define APP_NAME (self->_suiteName != nil ? (CFStringRef)self->_suiteName : (CFStringRef)kCFPreferencesCurrentApplication)
