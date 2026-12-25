/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Minimal ObjC/Foundation/CFDictionary mocks for notification-center-index-host.
#ifndef NOTIFICATION_CENTER_INDEX_HOST_MOCK_H
#define NOTIFICATION_CENTER_INDEX_HOST_MOCK_H

#include <pthread.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void *_NSConcreteStackBlock[32];
void *_NSConcreteGlobalBlock[32];
void _Block_object_assign(void *dst, const void *src, const int flags) { (void)dst; (void)src; (void)flags; }
void _Block_object_dispose(const void *obj, const int flags) { (void)obj; (void)flags; }
static void *mock_Block_copy(const void *b) { return (void *)b; }
#define Block_copy(b) ((__typeof__(b))mock_Block_copy((const void *)(b)))

typedef id (*IMP)(id, SEL, ...);
extern id class_createInstance(Class cls, size_t extra);
extern Class class_getSuperclass(Class cls);
extern IMP objc_msg_lookup(id obj, SEL sel);
static inline Class host_object_class(id obj) { return *(Class *)(void *)obj; }

typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef signed char BOOL;
typedef unsigned long CFHashCode;
typedef struct { unsigned long state; id *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;
#define YES ((BOOL)1)
#define NO  ((BOOL)0)
#define nil ((id)0)
#define CF_ONCE_BEGIN(t) do { if (!(t)) { (t) = 1;
#define CF_ONCE_END(t) } } while (0)
typedef long __CFOnceToken;
static uint32_t dyld_get_program_sdk_version(void) { return 0x001a0000; }

static int g_failures, g_name_eq_calls, g_array_copy_calls;
static int g_malloc_calls, g_free_calls, g_dead_messages, g_array_enum_calls;
static int g_table_overflow;

static void check(const char *label, int ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    if (!ok) g_failures++;
}

static void *tracked_malloc(size_t sz) { __atomic_fetch_add(&g_malloc_calls, 1, __ATOMIC_RELAXED); return malloc(sz); }
static void *tracked_realloc(void *p, size_t sz) { if (!p) __atomic_fetch_add(&g_malloc_calls, 1, __ATOMIC_RELAXED); return realloc(p, sz); }
static void tracked_free(void *p) { if (p) __atomic_fetch_add(&g_free_calls, 1, __ATOMIC_RELAXED); free(p); }

enum { MAX_OBJ = 8192 };
static struct { void *obj; int rc; int dead; } g_objs[MAX_OBJ];
static int g_obj_count;
static id store_obj(id o)
{
    if (g_obj_count < MAX_OBJ) { g_objs[g_obj_count].obj = o; g_objs[g_obj_count].rc = 1; g_objs[g_obj_count].dead = 0; g_obj_count++; }
    else g_table_overflow = 1;
    return o;
}

static int slot_for(void *o) { for (int i = 0; i < g_obj_count; i++) if (g_objs[i].obj == o) return i; return -1; }
static int is_dead(id o) { int i = slot_for(o); return i >= 0 && g_objs[i].dead; }
@interface NSObject { @public Class isa; }
+ (id)alloc;
+ (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (void)dealloc;
- (id)performSelector:(SEL)sel withObject:(id)obj;
- (BOOL)isKindOfClass:(Class)cls;
@end
@implementation NSObject
+ (id)alloc { return store_obj(class_createInstance(self, 0)); }
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { int i = slot_for(self); if (i >= 0) { if (g_objs[i].dead) g_dead_messages++; g_objs[i].rc++; } return self; }
- (oneway void)release
{
    int i = slot_for(self);
    if (i < 0) return;
    if (g_objs[i].dead) { g_dead_messages++; return; }
    if (--g_objs[i].rc == 0) { g_objs[i].dead = 1; [self dealloc]; }
}
- (id)autorelease { return self; }
- (id)copy { return [self retain]; }
- (void)dealloc {}
- (id)performSelector:(SEL)sel withObject:(id)obj
{
    if (is_dead(self)) { g_dead_messages++; return nil; }
    IMP imp = objc_msg_lookup(self, sel);
    return ((id (*)(id, SEL, id))imp)(self, sel, obj);
}
- (BOOL)isKindOfClass:(Class)cls
{
    for (Class c = host_object_class(self); c != (Class)0; c = class_getSuperclass(c)) if (c == cls) return YES;
    return NO;
}
@end

static id mock_storeWeakOrNil(id *loc, id obj) { *loc = is_dead(obj) ? nil : obj; return *loc; }
static id mock_storeWeak(id *loc, id obj) { *loc = obj; return obj; }
static id mock_loadWeakRetained(id *loc) { return is_dead(*loc) ? nil : [*loc retain]; }
static BOOL _objc_rootIsDeallocating(id obj) { return is_dead(obj); }
#define objc_storeWeakOrNil mock_storeWeakOrNil
#define objc_storeWeak mock_storeWeak
#define objc_loadWeakRetained mock_loadWeakRetained

@interface NSString : NSObject { @public char _s[64]; }
+ (id)stringWithUTF8String:(const char *)s;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
@end
@implementation NSString
+ (id)stringWithUTF8String:(const char *)s
{
    NSString *st = [[self alloc] init];
    strncpy(st->_s, s, sizeof(st->_s) - 1);
    st->_s[sizeof(st->_s) - 1] = '\0';
    return st;
}
- (const char *)UTF8String { return _s; }
- (BOOL)isEqualToString:(NSString *)other
{
    g_name_eq_calls++;
    if (other == nil) return NO;
    return strcmp([self UTF8String], [other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (NSUInteger)hash
{
    NSUInteger h = 5381;
    for (const char *p = [self UTF8String]; *p; p++) h = h * 33 + (unsigned char)*p;
    return h;
}
@end

@interface MockConstString { Class isa; const char *_s; unsigned int _len; }
- (id)retain;
- (oneway void)release;
- (id)copy;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
@end
@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)copy { return self; }
- (const char *)UTF8String { return _s; }
- (BOOL)isEqualToString:(NSString *)other
{
    g_name_eq_calls++;
    if (other == nil) return NO;
    return strcmp(_s, [other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other { return [self isEqualToString:other]; }
- (NSUInteger)hash
{
    NSUInteger h = 5381;
    for (const char *p = _s; *p; p++) h = h * 33 + (unsigned char)*p;
    return h;
}
@end

@interface NSIndexSet : NSObject { @public unsigned char _set[512]; } @end
@implementation NSIndexSet @end

@interface NSArray : NSObject { @public id *_items; NSUInteger _count, _cap; unsigned long _mut; }
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (id)objectsAtIndexes:(NSIndexSet *)idxs;
- (id)indexesOfObjectsPassingTest:(BOOL (^)(id obj, NSUInteger idx, BOOL *stop))pred;
- (void)makeObjectsPerformSelector:(SEL)sel;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len;
@end
@implementation NSArray
- (id)init { self = [super init]; _cap = 8; _items = calloc(_cap, sizeof(id)); _count = 0; return self; }
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (id)copy
{
    g_array_copy_calls++;
    NSArray *c = [[NSArray alloc] init];
    if (_count > c->_cap) { c->_cap = _count; c->_items = realloc(c->_items, c->_cap * sizeof(id)); }
    for (NSUInteger i = 0; i < _count; i++) c->_items[i] = [_items[i] retain];
    c->_count = _count;
    return c;
}
- (id)objectsAtIndexes:(NSIndexSet *)idxs
{
    NSArray *a = [[NSArray alloc] init];
    for (NSUInteger i = 0; i < _count && i < 512; i++) if (idxs->_set[i]) {
        if (a->_count == a->_cap) { a->_cap *= 2; a->_items = realloc(a->_items, a->_cap * sizeof(id)); }
        a->_items[a->_count++] = [_items[i] retain];
    }
    return a;
}
- (id)indexesOfObjectsPassingTest:(BOOL (^)(id obj, NSUInteger idx, BOOL *stop))pred
{
    NSIndexSet *s = [[NSIndexSet alloc] init];
    g_array_enum_calls++;
    BOOL stop = NO;
    for (NSUInteger i = 0; i < _count && !stop && i < 512; i++) s->_set[i] = pred(_items[i], i, &stop);
    return s;
}
- (void)makeObjectsPerformSelector:(SEL)sel
{
    for (NSUInteger i = 0; i < _count; i++) {
        IMP imp = objc_msg_lookup(_items[i], sel);
        ((void (*)(id, SEL))imp)(_items[i], sel);
    }
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len
{
    (void)buf; (void)len;
    if (state->state++) return 0;
    g_array_enum_calls++;
    state->itemsPtr = _items; state->mutationsPtr = &_mut;
    return _count;
}
@end

@interface NSMutableArray : NSArray
- (void)addObject:(id)obj;
- (void)removeObjectAtIndex:(NSUInteger)idx;
- (void)removeObjectsAtIndexes:(NSIndexSet *)idxs;
@end
@implementation NSMutableArray
- (void)addObject:(id)obj
{
    if (_count == _cap) { _cap *= 2; _items = realloc(_items, _cap * sizeof(id)); }
    _items[_count++] = [obj retain]; _mut++;
}
- (void)removeObjectAtIndex:(NSUInteger)idx
{
    id old = _items[idx];
    for (NSUInteger i = idx + 1; i < _count; i++) _items[i - 1] = _items[i];
    _count--; _mut++; [old release];
}
- (void)removeObjectsAtIndexes:(NSIndexSet *)idxs
{
    NSUInteger kept = 0;
    for (NSUInteger i = 0; i < _count; i++) {
        if (i < 512 && idxs->_set[i]) [_items[i] release];
        else _items[kept++] = _items[i];
    }
    _count = kept; _mut++;
}
@end

// Bucketed hash table mock so name lookup is genuinely O(1), not linear scan.
enum { NBUCKETS = 256 };
struct dict_ent { id k; id v; struct dict_ent *next; };
@interface NSMutableDictionary : NSObject {
@public
    struct dict_ent *_b[NBUCKETS];
    id _keys[512];
    NSUInteger _count;
    unsigned long _mut;
}
- (id)objectForKey:(id)k;
- (void)setObject:(id)v forKey:(id)k;
- (void)removeObjectForKey:(id)k;
- (NSUInteger)count;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len;
@end
@implementation NSMutableDictionary
- (NSUInteger)count { return _count; }
- (id)objectForKey:(id)k
{
    NSUInteger h = [k hash] % NBUCKETS;
    for (struct dict_ent *e = _b[h]; e; e = e->next) if (e->k == k || [e->k isEqualToString:k]) return e->v;
    return nil;
}
- (void)setObject:(id)v forKey:(id)k
{
    NSUInteger h = [k hash] % NBUCKETS;
    for (struct dict_ent *e = _b[h]; e; e = e->next) {
        if (e->k == k || [e->k isEqualToString:k]) { id old = e->v; e->v = [v retain]; [old release]; return; }
    }
    struct dict_ent *e = calloc(1, sizeof(*e));
    e->k = [k copy]; e->v = [v retain]; e->next = _b[h]; _b[h] = e;
    _keys[_count++] = e->k; _mut++;
}
- (void)removeObjectForKey:(id)k
{
    NSUInteger h = [k hash] % NBUCKETS;
    for (struct dict_ent **ep = &_b[h]; *ep; ep = &(*ep)->next) {
        struct dict_ent *e = *ep;
        if (e->k == k || [e->k isEqualToString:k]) {
            *ep = e->next;
            for (NSUInteger i = 0; i < _count; i++) if (_keys[i] == e->k) { _keys[i] = _keys[--_count]; break; }
            _mut++; [e->k release]; [e->v release]; free(e); return;
        }
    }
}
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len
{
    (void)buf; (void)len;
    if (state->state++) return 0;
    state->itemsPtr = _keys; state->mutationsPtr = &_mut;
    return _count;
}
- (void)dealloc
{
    for (int i = 0; i < NBUCKETS; i++) {
        for (struct dict_ent *e = _b[i], *n; e; e = n) { n = e->next; [e->k release]; [e->v release]; free(e); }
    }
    [super dealloc];
}
@end

typedef struct _CFMockDict *CFMutableDictionaryRef;
static int kCFTypeDictionaryValueCallBacks;
struct _CFMockDict { const void *keys[512]; id vals[512]; NSUInteger count; };
static CFMutableDictionaryRef CFDictionaryCreateMutable(void *a, long cap, const void *kcb, const void *vcb)
{
    (void)a; (void)cap; (void)kcb; (void)vcb;
    return calloc(1, sizeof(struct _CFMockDict));
}
static const void *CFDictionaryGetValue(CFMutableDictionaryRef d, const void *k)
{
    for (NSUInteger i = 0; i < d->count; i++) if (d->keys[i] == k) return d->vals[i];
    return NULL;
}
static void CFDictionarySetValue(CFMutableDictionaryRef d, const void *k, const void *v)
{
    for (NSUInteger i = 0; i < d->count; i++) {
        if (d->keys[i] == k) { id old = d->vals[i]; d->vals[i] = [(id)v retain]; [old release]; return; }
    }
    d->keys[d->count] = k; d->vals[d->count] = [(id)v retain]; d->count++;
}
static void CFDictionaryRemoveValue(CFMutableDictionaryRef d, const void *k)
{
    for (NSUInteger i = 0; i < d->count; i++) {
        if (d->keys[i] == k) {
            id old = d->vals[i]; d->keys[i] = d->keys[d->count - 1]; d->vals[i] = d->vals[d->count - 1];
            d->count--; [old release]; return;
        }
    }
}
static void CFRelease(CFMutableDictionaryRef d) { for (NSUInteger i = 0; i < d->count; i++) [d->vals[i] release]; free(d); }

@interface NSOperation : NSObject - (void)waitUntilFinished; @end
@implementation NSOperation - (void)waitUntilFinished {} @end
@interface NSBlockOperation : NSOperation + (id)blockOperationWithBlock:(void (^)(void))b; @end
@implementation NSBlockOperation + (id)blockOperationWithBlock:(void (^)(void))b { (void)b; return [[self alloc] init]; } @end
@interface NSOperationQueue : NSObject + (id)currentQueue; - (void)addOperation:(NSOperation *)op; @end
@implementation NSOperationQueue + (id)currentQueue { return nil; } - (void)addOperation:(NSOperation *)op { (void)op; } @end

@interface NSNotification : NSObject - (NSString *)name; - (id)object; @end
@implementation NSNotification - (NSString *)name { return nil; } - (id)object { return nil; } @end
@interface NSConcreteNotification : NSNotification { NSString *name; id object; }
+ (id)newTempNotificationWithName:(NSString *)n object:(id)o userInfo:(id)u;
- (void)recycle;
@end
@implementation NSConcreteNotification
+ (id)newTempNotificationWithName:(NSString *)n object:(id)o userInfo:(id)u { (void)u; NSConcreteNotification *x = [[self alloc] init]; x->name = n; x->object = o; return x; }
- (NSString *)name { return name; }
- (id)object { return object; }
- (void)recycle { [self release]; }
@end

@class NSDictionary;
@interface NSException : NSObject + (void)raise:(id)name format:(id)fmt, ...; @end
@implementation NSException + (void)raise:(id)name format:(id)fmt, ... { (void)name; (void)fmt; @throw [[self alloc] init]; } @end
static id NSMallocException = nil;
@interface NSNotificationCenter : NSObject { @public NSMutableArray *_observers; pthread_mutex_t _observersLock; }
- (void)addObserver:(id)observer selector:(SEL)sel name:(NSString *)name object:(id)obj;
- (void)postNotificationName:(NSString *)name object:(id)obj;
- (void)removeObserver:(id)observer;
- (void)removeObserver:(id)observer name:(NSString *)name object:(id)obj;
- (id)addObserverForName:(NSString *)name object:(id)obj queue:(NSOperationQueue *)q usingBlock:(void (^)(NSNotification *note))block;
@end

#define malloc(sz)     tracked_malloc(sz)
#define realloc(p, sz) tracked_realloc(p, sz)
#define free(p)        tracked_free(p)
#include "source.inc"
#undef malloc
#undef realloc
#undef free

#endif
