#ifndef RUNLOOP_HOST_MOCK_H
#define RUNLOOP_HOST_MOCK_H

#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <limits.h>
#include <math.h>
#include <sched.h>

typedef signed char BOOL;
#define nil ((void *)0)
#define Nil ((Class)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef double CFAbsoluteTime;
typedef double CFTimeInterval;
typedef long CFIndex;
typedef int32_t SInt32;
typedef unsigned char Boolean;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const void *CFStringRef;
typedef const void *CFArrayRef;
typedef struct MockCFRunLoop *CFRunLoopRef;
typedef struct MockCFRunLoopTimer *CFRunLoopTimerRef;
@class NSString;
typedef NSString *NSRunLoopMode;

#ifndef NSIntegerMax
#define NSIntegerMax LONG_MAX
#endif
#ifndef NSNotFound
#define NSNotFound ((NSUInteger)NSIntegerMax)
#endif
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define CF_EXPORT extern
#define CFSTR(s) ((CFStringRef)@"" s)
#define kCFAllocatorDefault NULL
#define kCFRunLoopRunFinished 1
#define kCFRunLoopRunStopped 2
#define kCFRunLoopRunTimedOut 3
#define kCFRunLoopRunHandledSource 4

typedef volatile int32_t __CFOnceToken;
#if DARLING_NO_LIBDISPATCH
static inline int __CFOnceEnter(__CFOnceToken *tok) {
    if (*tok == 2) return 0;
    if (__sync_bool_compare_and_swap(tok, 0, 1)) return 1;
    while (*tok != 2) sched_yield();
    return 0;
}
static inline void __CFOnceLeave(__CFOnceToken *tok) { __sync_synchronize(); *tok = 2; }
#define CF_ONCE_BEGIN(tok) if (__CFOnceEnter(&(tok))) {
#define CF_ONCE_END(tok) __CFOnceLeave(&(tok)); }
#else
static inline void __mock_dispatch_once(__CFOnceToken *tok, void (^blk)(void)) {
    if (*tok == 2) { __sync_synchronize(); return; }
    if (__sync_bool_compare_and_swap(tok, 0, 1)) {
        blk();
        __sync_synchronize();
        *tok = 2;
        return;
    }
    while (*tok != 2) sched_yield();
    __sync_synchronize();
}
#define CF_ONCE_BEGIN(tok) __mock_dispatch_once(&(tok), ^{
#define CF_ONCE_END(tok) })
#endif

#define NS_AUTORELEASEPOOL_BEGIN {
#define NS_AUTORELEASEPOOL_END }

typedef struct {
    unsigned long state;
    id *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
} NSFastEnumerationState;

typedef struct {
    CFIndex version;
    void *info;
    const void *(*retain)(const void *info);
    void (*release)(const void *info);
    CFStringRef (*copyDescription)(const void *info);
} CFRunLoopTimerContext;

typedef void (*CFRunLoopTimerCallBack)(CFRunLoopTimerRef timer, void *info);

/* Runtime helpers (host Linux has no <objc/runtime.h> or libBlocksRuntime). */
typedef struct { Class isa; } MockObjHeader;
extern Class objc_getClass(const char *name);
extern id (*objc_msg_lookup(id receiver, SEL op))(id, SEL, ...);
extern id objc_alloc(Class cls);
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern const char *sel_getName(SEL sel);
extern int objc_msgSend_stubs_unused;
void *_NSConcreteStackBlock[32];
void *_NSConcreteGlobalBlock[32];
void _Block_object_assign(void *dst, const void *src, int flags) { (void)dst; (void)src; (void)flags; }
void _Block_object_dispose(const void *obj, int flags) { (void)obj; (void)flags; }

/* Tracking counters & fault-injection hooks */
static int g_live_mallocs = 0;
static int g_live_timers = 0;
static int g_timer_create_calls = 0;
static int g_timer_create_fail = 0;
static int g_timer_ctx_version_bad = 0;
static int g_add_timer_calls = 0;
static int g_add_timer_null = 0;
static int g_array_allocs = 0;
static int g_run_in_mode_calls = 0;
static double g_last_run_in_mode_timeout = -9999.0;
static int g_throw_in_run_in_mode = 0;
static int g_next_timer_fire_zero = 0;
static int g_mode_finished = 0;
static int g_wakeup_calls = 0;
static int g_perform_block_calls = 0;
static int g_perform_block_was_string = 0;
static int g_perform_block_null = 0;
static int g_race_on_inc = 0;
static int g_obs_add_calls = 0;
static int g_obs_throw_on_add = 0;
static int g_obs_rem_calls = 0;
static int g_obs_rem_nil = 0;
static int g_obs_live = 0;
static int g_live_objs = 0;
static int g_last_timer_order = -1;
static int g_last_add_timer_rl = 0;
static CFStringRef g_last_add_timer_mode = NULL;
static CFStringRef g_last_run_in_mode_mode = NULL;
static NSRunLoopMode g_last_port_sched_mode = nil;
static NSRunLoopMode g_last_port_rem_mode = nil;
static int g_live_entries = 0;

static inline void *mock_malloc(size_t n) {
    void *p = malloc(n);
    if (p) g_live_mallocs++;
    return p;
}
static inline void mock_free(void *p) {
    if (p) { g_live_mallocs--; free(p); }
}

static inline int32_t OSAtomicIncrement32(volatile int32_t *val) {
    int32_t r = __atomic_add_fetch(val, 1, __ATOMIC_SEQ_CST);
    if (g_race_on_inc)
        __atomic_sub_fetch(val, 1, __ATOMIC_SEQ_CST);
    return r;
}
static inline int32_t OSAtomicDecrement32(volatile int32_t *val) {
    return __atomic_sub_fetch(val, 1, __ATOMIC_SEQ_CST);
}
static inline int32_t OSAtomicDecrement32Barrier(volatile int32_t *val) {
    return __atomic_sub_fetch(val, 1, __ATOMIC_SEQ_CST);
}

static CFAbsoluteTime g_now = 800000000.0;
static CFAbsoluteTime CFAbsoluteTimeGetCurrent(void) { return g_now; }

@interface NSObject {
    Class isa;
    int32_t _rc;
}
+ (id)alloc;
+ (Class)class;
- (id)init;
- (id)retain;
- (void)release;
- (id)autorelease;
- (NSUInteger)retainCount;
- (void)dealloc;
- (BOOL)isEqual:(id)other;
- (id)performSelector:(SEL)sel withObject:(id)arg;
@end

@interface NSString : NSObject
- (BOOL)isEqualToString:(NSString *)other;
- (const char *)UTF8String;
- (id)copy;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (void)release;
- (id)autorelease;
- (id)copy;
- (id)copyWithZone:(void *)zone;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)isEqual:(id)other;
@end

@interface NSArray<ObjectType> : NSObject
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt;
+ (id)array;
+ (id)arrayWithObject:(id)obj;
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (NSUInteger)indexOfObjectIdenticalTo:(id)obj;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len;
- (id)copy;
@end

@interface NSMutableArray<ObjectType> : NSArray<ObjectType> {
    id *_items;
    NSUInteger _cnt;
    NSUInteger _cap;
    unsigned long _mut;
}
- (id)initWithCapacity:(NSUInteger)cap;
- (void)addObject:(id)obj;
- (void)removeObjectAtIndex:(NSUInteger)idx;
- (void)removeObject:(id)obj;
- (void)removeAllObjects;
@end

@interface NSCountedSet : NSObject {
    id *_items;
    NSUInteger *_counts;
    NSUInteger _cnt;
}
- (NSUInteger)countForObject:(id)obj;
- (void)addObject:(id)obj;
- (void)removeObject:(id)obj;
@end

@interface NSDate : NSObject {
    CFAbsoluteTime _t;
}
+ (NSDate *)dateWithTimeIntervalSinceReferenceDate:(CFAbsoluteTime)t;
+ (NSDate *)dateWithTimeIntervalSinceNow:(NSTimeInterval)t;
+ (NSDate *)distantFuture;
- (CFAbsoluteTime)timeIntervalSinceReferenceDate;
- (NSTimeInterval)timeIntervalSinceNow;
@end

@interface NSTimer : NSObject
@end

@interface MockCFTimer : NSTimer {
@public
    int valid;
    CFRunLoopTimerCallBack cb;
    CFRunLoopTimerContext ctx;
    CFIndex order;
    CFRunLoopRef addedRL;
}
@end

@interface NSPort : NSObject
- (void)scheduleInRunLoop:(id)rl forMode:(NSRunLoopMode)mode;
- (void)removeFromRunLoop:(id)rl forMode:(NSRunLoopMode)mode;
@end

@interface NSNotification : NSObject {
    id _obj;
}
+ (id)notificationWithObject:(id)obj;
- (id)object;
@end

typedef struct {
    id observer;
    SEL selector;
    NSString *name;
    id object;
} MockObs;

@interface NSNotificationCenter : NSObject
+ (NSNotificationCenter *)defaultCenter;
- (void)addObserver:(id)obs selector:(SEL)sel name:(NSString *)name object:(id)obj;
- (void)removeObserver:(id)obs;
- (void)removeObserver:(id)obs name:(NSString *)name object:(id)obj;
- (void)postNotificationName:(NSString *)name object:(id)obj;
@end

@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
@end

@interface NSRunLoop : NSObject {
@public
    CFRunLoopRef _rl;
    id _dperf;
    id _perft;
    id _info;
    id _ports;
    void *_reserved[6];
}
@end

@interface NSRunLoop (NSRunLoop)
+ (NSRunLoop *)currentRunLoop;
+ (NSRunLoop *)mainRunLoop;
+ (id)_new:(CFRunLoopRef)loop;
- (CFRunLoopRef)getCFRunLoop;
- (void)addTimer:(NSTimer *)timer forMode:(NSRunLoopMode)mode;
- (void)addPort:(NSPort *)aPort forMode:(NSRunLoopMode)mode;
- (void)removePort:(NSPort *)aPort forMode:(NSRunLoopMode)mode;
- (NSDate *)limitDateForMode:(NSRunLoopMode)mode;
- (void)acceptInputForMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limitDate;
@end

@interface NSRunLoop (NSRunLoopConveniences)
- (BOOL)runMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limitDate;
- (void)runUntilDate:(NSDate *)limitDate;
@end

@interface NSObject (NSDelayedPerforming)
- (void)performSelector:(SEL)aSelector withObject:(id)anArgument afterDelay:(NSTimeInterval)delay inModes:(NSArray<NSRunLoopMode> *)modes;
- (void)performSelector:(SEL)aSelector withObject:(id)anArgument afterDelay:(NSTimeInterval)delay;
+ (void)cancelPreviousPerformRequestsWithTarget:(id)aTarget selector:(SEL)aSelector object:(id)anArgument;
+ (void)cancelPreviousPerformRequestsWithTarget:(id)aTarget;
@end

@interface NSRunLoop (NSOrderedPerform)
- (void)performSelector:(SEL)aSelector target:(id)target argument:(id)arg order:(NSUInteger)order modes:(NSArray<NSRunLoopMode> *)modes;
- (void)cancelPerformSelector:(SEL)aSelector target:(id)target argument:(id)arg;
- (void)cancelPerformSelectorsWithTarget:(id)target;
#if __BLOCKS__
- (void)performInModes:(NSArray<NSRunLoopMode> *)modes block:(void (^)(void))block;
- (void)performBlock:(void (^)(void))block;
#endif
@end

static NSRunLoopMode NSDefaultRunLoopMode = (NSRunLoopMode)@"kCFRunLoopDefaultMode";
static NSRunLoopMode NSRunLoopCommonModes = (NSRunLoopMode)@"kCFRunLoopCommonModes";
static NSString *NSInvalidArgumentException = @"NSInvalidArgumentException";
static NSString *NSPortDidBecomeInvalidNotification = @"NSPortDidBecomeInvalidNotification";

#include "mock_cf.h"

#endif
