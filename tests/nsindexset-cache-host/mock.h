/* Host unit-test mock header for src/NSIndexSet.m. */
#pragma once
#include <assert.h>
#include <limits.h>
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
typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef long CFIndex;
typedef unsigned long CFComparisonResult;
typedef void *NSZone;
typedef void *CFAllocatorRef;
typedef const void *CFTypeRef;
typedef struct { NSUInteger location; NSUInteger length; } NSRange;
typedef NSRange *NSRangePointer;
typedef struct { CFIndex location; CFIndex length; } CFRange;
static inline NSRange NSMakeRange(NSUInteger loc, NSUInteger len) { return (NSRange){loc, len}; }
static inline NSUInteger NSMaxRange(NSRange r) { return r.location + r.length; }
static inline BOOL NSEqualRanges(NSRange a, NSRange b) { return a.location == b.location && a.length == b.length; }
static inline BOOL NSLocationInRange(NSUInteger loc, NSRange r) { return loc >= r.location && (loc - r.location) < r.length; }
static inline NSRange NSIntersectionRange(NSRange a, NSRange b) {
    NSUInteger lo = a.location > b.location ? a.location : b.location;
    NSUInteger aEnd = a.location + a.length, bEnd = b.location + b.length;
    NSUInteger hi = aEnd < bEnd ? aEnd : bEnd;
    return hi > lo ? NSMakeRange(lo, hi - lo) : NSMakeRange(0, 0);
}
static inline CFRange CFRangeMake(CFIndex loc, CFIndex len) { return (CFRange){loc, len}; }
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#define NSNotFound ((NSUInteger)LONG_MAX)
#define NSUIntegerMax ((NSUInteger)-1)
#define kCFNotFound ((CFIndex)-1)
#define kCFCompareLessThan ((CFComparisonResult)-1L)
#define kCFCompareEqualTo ((CFComparisonResult)0L)
#define kCFCompareGreaterThan ((CFComparisonResult)1L)
#define kCFAllocatorDefault NULL
#define SINGLETON_RR() - (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; } - (NSUInteger)retainCount { return NSUIntegerMax; }
#define __BLOCKS__ 1
#define NS_BLOCKS_AVAILABLE 1
typedef NSUInteger NSEnumerationOptions;
#define NSEnumerationConcurrent (1UL << 0)
#define NSEnumerationReverse (1UL << 1)
typedef CFComparisonResult (*CFComparatorFunction)(const void *val1, const void *val2, void *context);
typedef struct {
    CFIndex version;
    const void *(*retain)(CFAllocatorRef, const void *);
    void (*release)(CFAllocatorRef, const void *);
} CFArrayCallBacks;

void *_NSConcreteStackBlock[32];
void *_NSConcreteGlobalBlock[32];
void _Block_object_assign(void *dst, const void *src, const int flags) { (void)flags; *(void **)dst = (void *)src; }
void _Block_object_dispose(const void *src, const int flags) { (void)src; (void)flags; }

/* Tracked heap allocations. */
static size_t g_mallocs = 0, g_frees = 0, g_live_allocs = 0;
static int g_fail_alloc = 0;
static void *raw_malloc(size_t n) { return malloc(n); }
static void *raw_calloc(size_t c, size_t n) { return calloc(c, n); }
static void raw_free(void *p) { free(p); }
static void *track_malloc(size_t n) { if (g_fail_alloc) return NULL; void *p = raw_malloc(n); if (p) { g_mallocs++; g_live_allocs++; } return p; }
static void track_free(void *p) { if (!p) return; g_frees++; if (g_live_allocs > 0) g_live_allocs--; raw_free(p); }

/* Tracked CFArray mock (used only by orig NSIndexSet.m). */
static size_t g_cfarray_creates = 0, g_cfarray_live = 0, g_dead_messages = 0;
typedef struct MockCFArray { const void **items; CFIndex count; } MockCFArray;
typedef const MockCFArray *CFArrayRef;
static CFArrayRef CFArrayCreate(CFAllocatorRef a, const void **vals, CFIndex cnt, const CFArrayCallBacks *cb) {
    (void)a; (void)cb;
    MockCFArray *arr = (MockCFArray *)raw_calloc(1, sizeof(MockCFArray));
    arr->count = cnt;
    arr->items = (const void **)raw_calloc(cnt ? (size_t)cnt : 1, sizeof(void *));
    if (cnt) memcpy(arr->items, vals, (size_t)cnt * sizeof(void *));
    g_cfarray_creates++; g_cfarray_live++;
    return arr;
}
static const void *CFArrayGetValueAtIndex(CFArrayRef arr, CFIndex idx) { return arr->items[idx]; }
static CFIndex CFArrayBSearchValues(CFArrayRef arr, CFRange range, const void *val, CFComparatorFunction cmp, void *ctx) {
    CFIndex lo = range.location, hi = range.location + range.length;
    while (lo < hi) {
        CFIndex mid = lo + (hi - lo) / 2;
        CFComparisonResult r = cmp(arr->items[mid], val, ctx);
        if (r == kCFCompareEqualTo) return mid;
        if (r == kCFCompareLessThan) lo = mid + 1;
        else hi = mid;
    }
    return kCFNotFound;
}
static void CFRelease(CFTypeRef p) {
    if (!p) return;
    MockCFArray *arr = (MockCFArray *)p;
    raw_free(arr->items);
    raw_free(arr);
    if (g_cfarray_live > 0) g_cfarray_live--;
}

/* ObjC runtime & NSObject mock with RC tracking. */
extern id class_createInstance(Class cls, size_t extra);
extern void object_dispose(id obj);
static id NSAllocateObject(Class cls, size_t extra, NSZone *z) { (void)z; return class_createInstance(cls, extra); }
#define MAX_OBJ 4096
typedef struct { id obj; int rc; int dead; } ObjRec;
static ObjRec g_objs[MAX_OBJ];
static NSUInteger g_nobj = 0;
static ObjRec *find_rec(id o) { for (NSUInteger i = 0; i < g_nobj; i++) if (g_objs[i].obj == o) return &g_objs[i]; return NULL; }
static void track_obj(id o) {
    if (!o) return;
    ObjRec *r = find_rec(o);
    if (r) { r->rc = 1; r->dead = 0; return; }
    assert(g_nobj < MAX_OBJ);
    g_objs[g_nobj++] = (ObjRec){o, 1, 0};
}

@interface NSObject { Class isa; }
+ (id)alloc; + (id)allocWithZone:(NSZone *)z; + (Class)class;
- (Class)class; - (id)init; - (id)retain; - (oneway void)release; - (id)autorelease; - (void)dealloc;
- (BOOL)isKindOfClass:(Class)cls; - (NSUInteger)retainCount;
- (id)copy; - (id)mutableCopy; - (id)copyWithZone:(NSZone *)z; - (id)mutableCopyWithZone:(NSZone *)z;
@end
@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)z { (void)z; id o = class_createInstance(self, 0); track_obj(o); return o; }
+ (Class)class { return self; }
- (Class)class { return *(Class *)(void *)self; }
- (id)init { return self; }
- (id)retain { ObjRec *r = find_rec(self); if (r) { if (r->dead) g_dead_messages++; r->rc++; } return self; }
- (oneway void)release { ObjRec *r = find_rec(self); if (!r) return; if (r->dead) { g_dead_messages++; return; } if (--r->rc == 0) { r->dead = 1; [self dealloc]; } }
- (id)autorelease { return self; }
- (void)dealloc { object_dispose(self); }
- (BOOL)isKindOfClass:(Class)cls { return *(Class *)(void *)self == cls; }
- (NSUInteger)retainCount { ObjRec *r = find_rec(self); return r ? (NSUInteger)r->rc : 1; }
- (id)copy { return [self copyWithZone:NULL]; }
- (id)mutableCopy { return [self mutableCopyWithZone:NULL]; }
- (id)copyWithZone:(NSZone *)z { (void)z; return [self retain]; }
- (id)mutableCopyWithZone:(NSZone *)z { (void)z; return [self retain]; }
@end

@interface MockConstString { Class isa; char *c_string; unsigned int len; }
- (id)retain; - (oneway void)release; - (id)autorelease; - (const char *)UTF8String; - (id)mutableCopy;
@end
@implementation MockConstString
- (id)retain { return self; } - (oneway void)release {} - (id)autorelease { return self; } - (const char *)UTF8String { return c_string; }
- (id)mutableCopy { return self; }
@end

@interface NSException : NSObject { id _name; }
+ (void)raise:(id)name format:(id)fmt, ...;
- (id)name;
@end
@implementation NSException
+ (void)raise:(id)name format:(id)fmt, ... { (void)fmt; NSException *e = [self alloc]; e->_name = name; @throw e; }
- (id)name { return _name; }
@end
static id NSRangeException = @"NSRangeException", NSInvalidArgumentException = @"NSInvalidArgumentException", NSMallocException = @"NSMallocException";
#define NSCAssert(cond, fmt, ...) assert(cond)

@interface NSData : NSObject
- (const void *)bytes; - (NSUInteger)length;
@end
@implementation NSData
- (const void *)bytes { return NULL; } - (NSUInteger)length { return 0; }
@end
@interface NSMutableData : NSData
+ (id)data; - (void)appendBytes:(const void *)b length:(NSUInteger)l;
@end
@implementation NSMutableData
+ (id)data { return [self alloc]; } - (void)appendBytes:(const void *)b length:(NSUInteger)l { (void)b; (void)l; }
@end
@interface NSString : NSObject
+ (id)stringWithFormat:(id)fmt, ...;
@end
@implementation NSString
+ (id)stringWithFormat:(id)fmt, ... { (void)fmt; return @"str"; }
@end
@interface NSMutableString : NSString
- (void)appendFormat:(id)fmt, ...;
@end
@implementation NSMutableString
- (void)appendFormat:(id)fmt, ... { (void)fmt; }
@end
@interface NSCoder : NSObject
- (BOOL)allowsKeyedCoding; - (void)encodeInt64:(int64_t)v forKey:(id)k; - (void)encodeObject:(id)o forKey:(id)k;
- (int64_t)decodeInt64ForKey:(id)k; - (id)decodeObjectOfClass:(Class)c forKey:(id)k;
@end
@implementation NSCoder
- (BOOL)allowsKeyedCoding { return YES; } - (void)encodeInt64:(int64_t)v forKey:(id)k { (void)v; (void)k; }
- (void)encodeObject:(id)o forKey:(id)k { (void)o; (void)k; } - (int64_t)decodeInt64ForKey:(id)k { (void)k; return 0; }
- (id)decodeObjectOfClass:(Class)c forKey:(id)k { (void)c; (void)k; return nil; }
@end

typedef void *dispatch_queue_t;
#define DISPATCH_QUEUE_PRIORITY_DEFAULT 0
static dispatch_queue_t dispatch_get_global_queue(long p, unsigned long f) { (void)p; (void)f; return NULL; }
static void dispatch_apply(size_t n, dispatch_queue_t q, void (^b)(size_t)) { (void)q; for (size_t i = 0; i < n; i++) b(i); }

/* Stub NSIndexSet header layout matching include/Foundation/NSIndexSet.h. */
typedef struct RangeList RangeList;
typedef struct NSIndexSetCache NSIndexSetCache;
@interface NSIndexSet : NSObject {
@package
    struct { unsigned int _isEmpty:1; unsigned int _hasSingleRange:1; unsigned int _cacheValid:1; unsigned int _arrayBinderController:29; } _indexSetFlags;
    union {
        struct { NSRange _range; } _singleRange;
        struct { RangeList *_data; NSIndexSetCache *_cache; } _multipleRanges;
    } _internal;
}
+ (id)indexSet; + (id)indexSetWithIndex:(NSUInteger)v; + (id)indexSetWithIndexesInRange:(NSRange)r;
- (id)init; - (id)initWithIndex:(NSUInteger)v; - (id)initWithIndexesInRange:(NSRange)r; - (id)initWithIndexSet:(NSIndexSet *)s;
- (id)copyWithZone:(NSZone *)z; - (id)mutableCopyWithZone:(NSZone *)z;
- (BOOL)isEqualToIndexSet:(NSIndexSet *)s; - (NSUInteger)count; - (NSUInteger)rangeCount; - (NSRange)rangeAtIndex:(NSUInteger)i;
- (NSUInteger)firstIndex; - (NSUInteger)lastIndex;
- (NSUInteger)indexGreaterThanIndex:(NSUInteger)v; - (NSUInteger)indexLessThanIndex:(NSUInteger)v;
- (NSUInteger)indexGreaterThanOrEqualToIndex:(NSUInteger)v; - (NSUInteger)indexLessThanOrEqualToIndex:(NSUInteger)v;
- (NSUInteger)getIndexes:(NSUInteger *)buf maxCount:(NSUInteger)sz inIndexRange:(NSRangePointer)r;
- (NSUInteger)countOfIndexesInRange:(NSRange)r; - (BOOL)containsIndex:(NSUInteger)v;
- (BOOL)containsIndexesInRange:(NSRange)r; - (BOOL)containsIndexes:(NSIndexSet *)s; - (BOOL)intersectsIndexesInRange:(NSRange)r;
- (void)enumerateIndexesUsingBlock:(void (^)(NSUInteger, BOOL *))b;
- (void)enumerateIndexesWithOptions:(NSEnumerationOptions)o usingBlock:(void (^)(NSUInteger, BOOL *))b;
- (void)enumerateIndexesInRange:(NSRange)r options:(NSEnumerationOptions)o usingBlock:(void (^)(NSUInteger, BOOL *))b;
- (NSUInteger)indexWithOptions:(NSEnumerationOptions)o passingTest:(BOOL (^)(NSUInteger, BOOL *))p;
- (NSUInteger)indexInRange:(NSRange)r options:(NSEnumerationOptions)o passingTest:(BOOL (^)(NSUInteger, BOOL *))p;
- (NSIndexSet *)indexesWithOptions:(NSEnumerationOptions)o passingTest:(BOOL (^)(NSUInteger, BOOL *))p;
- (NSIndexSet *)indexesInRange:(NSRange)r options:(NSEnumerationOptions)o passingTest:(BOOL (^)(NSUInteger, BOOL *))p;
- (void)enumerateRangesUsingBlock:(void (^)(NSRange, BOOL *))b;
- (void)enumerateRangesWithOptions:(NSEnumerationOptions)o usingBlock:(void (^)(NSRange, BOOL *))b;
- (void)enumerateRangesInRange:(NSRange)r options:(NSEnumerationOptions)o usingBlock:(void (^)(NSRange, BOOL *))b;
- (BOOL)_isEmpty; - (BOOL)_hasSingleRange; - (NSRange)_singleRange; - (RangeList *)_multipleRangeData;
- (RangeList *)_pointerToRangeBeforeOrContainingIndex:(NSUInteger)i;
- (void)_mergeOverlappingRangesStartingAtIndex:(RangeList *)p;
- (void)_setContentToContentFromIndexSet:(NSIndexSet *)o;
@end
@interface NSMutableIndexSet : NSIndexSet
- (void)addIndexes:(NSIndexSet *)s; - (void)removeIndexes:(NSIndexSet *)s; - (void)removeAllIndexes;
- (void)addIndex:(NSUInteger)v; - (void)removeIndex:(NSUInteger)v;
- (void)addIndexesInRange:(NSRange)r; - (void)removeIndexesInRange:(NSRange)r;
- (void)shiftIndexesStartingAtIndex:(NSUInteger)i by:(NSInteger)d;
@end
