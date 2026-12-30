// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef NSTHREAD_HOST_MOCK_H
#define NSTHREAD_HOST_MOCK_H

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdarg.h>
#include <pthread.h>
#include <unistd.h>
#include <sched.h>
#include <errno.h>
#include <math.h>
#include <time.h>

typedef signed char BOOL;
typedef unsigned long NSUInteger;
typedef long NSInteger;
typedef double NSTimeInterval;
typedef void *NSZone;
typedef const void *CFTypeRef;
typedef const void *CFAllocatorRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFNumber *CFNumberRef;
typedef struct __CFRunLoop *CFRunLoopRef;
typedef long CFIndex;
typedef struct __CFRunLoopSource *CFRunLoopSourceRef;
typedef struct {
    long version;
    void *info;
    const void *retain;
    const void *release;
    const void *copyDescription;
    const void *equal;
    const void *hash;
    void (*schedule)(void *info, CFRunLoopRef rl, CFStringRef mode);
    void (*cancel)(void *info, CFRunLoopRef rl, CFStringRef mode);
    void (*perform)(void *info);
} CFRunLoopSourceContext;

#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
#define CF_PRIVATE
#define FOUNDATION_EXPORT
#define kCFAllocatorDefault ((CFAllocatorRef)NULL)
#define kCFNumberLongType 10
#define NSQualityOfServiceDefault (-1)
typedef NSInteger NSQualityOfService;
typedef struct { int unused; } NSFastEnumerationState;

enum {
    NSThreadCreated = 0,
    NSThreadStarted,
    NSThreadRunning,
    NSThreadCancelling,
    NSThreadEnding,
    NSThreadFinished
};
typedef int NSThreadState;

#define NS_AUTORELEASEPOOL_BEGIN {
#define NS_AUTORELEASEPOOL_END }

#if DARLING_NO_LIBDISPATCH
typedef volatile int32_t __CFOnceToken;
#define CF_ONCE_BEGIN(tok) if (__atomic_compare_exchange_n(&(tok), &(int32_t){0}, 1, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED)) {
#define CF_ONCE_END(tok) __atomic_store_n(&(tok), 2, __ATOMIC_RELEASE); } else { while (__atomic_load_n(&(tok), __ATOMIC_ACQUIRE) != 2) {} }
#else
typedef long __CFOnceToken;
static inline void mock_dispatch_once(long *tok, void (^blk)(void)) {
    if (!*tok) { *tok = 1; blk(); }
}
#define CF_ONCE_BEGIN(tok) mock_dispatch_once(&(tok), ^{
#define CF_ONCE_END(tok) })
#endif

extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern Class class_getSuperclass(Class cls);
static void mock_msgSend(id self, SEL sel, id arg);
#define objc_msgSend mock_msgSend

@interface NSObject {
@public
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
- (id)performSelector:(SEL)aSelector withObject:(id)arg;
@end

@interface NSString : NSObject {
@public
    char *_buf;
    NSUInteger _len;
}
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (id)initWithUTF8String:(const char *)s;
- (NSUInteger)length;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (id)copyWithZone:(NSZone *)zone;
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

@interface NSArray : NSObject {
@public
    id *_items;
    NSUInteger _count;
}
+ (id)array;
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)idx;
- (id)lastObject;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len;
- (id)copyWithZone:(NSZone *)zone;
@end

@interface NSMutableArray : NSArray {
@public
    NSUInteger _cap;
}
+ (id)array;
- (void)addObject:(id)obj;
- (void)removeObject:(id)obj;
@end

@interface NSDictionary : NSObject {
@public
    id *_keys;
    id *_vals;
    NSUInteger _count;
    NSUInteger _cap;
}
- (id)objectForKey:(id)key;
- (NSUInteger)count;
@end

@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)obj forKey:(id)key;
- (void)removeObjectForKey:(id)key;
@end

@interface NSDate : NSObject
- (NSTimeInterval)timeIntervalSinceNow;
@end

@interface NSLock : NSObject {
@public
    pthread_mutex_t _m;
}
- (void)lock;
- (void)unlock;
@end

@interface NSCondition : NSObject {
@public
    int _signalled;
}
- (void)lock;
- (void)unlock;
- (void)wait;
- (void)signal;
@end

@interface NSNotificationCenter : NSObject
+ (id)defaultCenter;
- (void)postNotificationName:(NSString *)name object:(id)obj userInfo:(NSDictionary *)info;
@end

@interface NSException : NSObject {
@public
    NSString *_name;
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ...;
- (NSString *)name;
@end

#define NS_EXTRA(cls, obj) (obj)
#define NS_EXTRA_FREE(cls, obj) ((void)(obj))
#define NS_EXTRA_SYNTHESIZE_ASSIGN(cls, prop, ivar, type, getter, setter) \
    - (type)getter { return (self)->ivar; } \
    - (void)setter(type)val { (self)->ivar = val; }

@interface NSThread : NSObject {
@public
    pthread_t _thread;
    pthread_attr_t _attr;
    NSString *_name;
    NSMutableDictionary *_threadDictionary;
    NSThreadState _state;
    NSMutableArray *_performers;
    id _target;
    SEL _selector;
    id _argument;
#if __BLOCKS__
    void (^_block)(void);
#endif
#ifdef DARLING
    NSMutableDictionary *_sharedObjects;
    NSLock *_sharedObjectLock;
#endif
    NSQualityOfService _qualityOfService;
    int _cancelled;
}
@property NSQualityOfService qualityOfService;
@property double threadPriority;
@property (copy) NSString *name;
@property NSUInteger stackSize;
@property (readonly, getter=isExecuting) BOOL executing;
@property (readonly, getter=isFinished) BOOL finished;
@property (readonly, getter=isCancelled) BOOL cancelled;
+ (NSThread *)currentThread;
+ (void)sleepForTimeInterval:(NSTimeInterval)ti;
+ (NSArray *)callStackReturnAddresses;
+ (NSArray *)callStackSymbols;
+ (NSThread *)mainThread;
+ (BOOL)isMultiThreaded;
- (id)init;
- (id)initWithTarget:(id)target selector:(SEL)selector object:(id)argument;
#if __BLOCKS__
- (instancetype)initWithBlock:(void (^)(void))block;
#endif
- (double)threadPriority;
- (BOOL)_setThreadPriority:(double)p;
- (void)setName:(NSString *)n;
- (NSString *)name;
- (BOOL)isMainThread;
- (BOOL)isExecuting;
- (BOOL)isFinished;
- (BOOL)isCancelled;
- (void)cancel;
- (void)start;
- (void)main;
@end

@interface NSObject (NSThreadPerformAdditions)
- (void)performSelectorOnMainThread:(SEL)aSelector withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone;
- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone modes:(NSArray *)modes;
- (void)performSelector:(SEL)aSelector onThread:(NSThread *)thr withObject:(id)arg waitUntilDone:(BOOL)waitUntilDone;
@end

extern NSString * const NSInvalidArgumentException;
extern NSString * const NSInternalInconsistencyException;
extern CFStringRef kCFRunLoopCommonModes;

static CFNumberRef CFNumberCreate(CFAllocatorRef alloc, int type, const void *val);
static void CFRelease(CFTypeRef cf);
static CFRunLoopRef _CFRunLoopGet0(pthread_t t);
static CFRunLoopRef CFRunLoopGetCurrent(void);
static CFRunLoopSourceRef CFRunLoopSourceCreate(CFAllocatorRef alloc, long order, CFRunLoopSourceContext *ctx);
static void CFRunLoopAddSource(CFRunLoopRef rl, CFRunLoopSourceRef src, CFStringRef mode);
static void CFRunLoopRemoveSource(CFRunLoopRef rl, CFRunLoopSourceRef src, CFStringRef mode);
static void CFRunLoopSourceSignal(CFRunLoopSourceRef src);
static void CFRunLoopWakeUp(CFRunLoopRef rl);
static Class NSClassFromString(NSString *name);

#define backtrace mock_backtrace
#define backtrace_symbols mock_backtrace_symbols
#define nanosleep mock_nanosleep
#define usleep mock_usleep
#define pthread_getschedparam mock_pthread_getschedparam
#define pthread_setschedparam mock_pthread_setschedparam
#define sched_get_priority_min mock_sched_get_priority_min
#define sched_get_priority_max mock_sched_get_priority_max
#define pthread_setname_np mock_pthread_setname_np
#define pthread_getname_np mock_pthread_getname_np
#define pthread_create mock_pthread_create

static int mock_backtrace(void **buf, int sz);
static char **mock_backtrace_symbols(void *const *buf, int sz);
static int mock_nanosleep(const struct timespec *req, struct timespec *rem);
static int mock_usleep(useconds_t usec);
static int mock_pthread_getschedparam(pthread_t t, int *pol, struct sched_param *sp);
static int mock_pthread_setschedparam(pthread_t t, int pol, const struct sched_param *sp);
static int mock_sched_get_priority_min(int pol);
static int mock_sched_get_priority_max(int pol);
static int mock_pthread_setname_np(const char *name);
static int mock_pthread_getname_np(pthread_t t, char *buf, size_t len);
static int mock_pthread_create(pthread_t *t, const pthread_attr_t *attr, void *(*fn)(void *), void *arg);

#endif
