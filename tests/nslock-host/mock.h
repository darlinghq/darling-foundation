#ifndef NSLOCK_HOST_MOCK_H
#define NSLOCK_HOST_MOCK_H

#include <errno.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <sched.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((void *)0)
#define Nil ((Class)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef double CFAbsoluteTime;
typedef void NSZone;
#ifndef UNLIKELY
#define UNLIKELY(x) __builtin_expect(!!(x), 0)
#endif
#ifndef NSEC_PER_SEC
#define NSEC_PER_SEC 1000000000ULL
#endif

extern Class objc_getClass(const char *name);
extern id class_createInstance(Class cls, size_t extraBytes);
extern id object_dispose(id obj);
extern const char *sel_getName(SEL sel);

/* Tracking counters & fault-injection hooks */
static int g_sched_yield_calls = 0;
static int g_nanosleep_calls = 0;
static int g_nsdate_calls = 0;
static int g_nsstr_copies = 0;
static int g_nslog_calls = 0;
static int g_timedwait_calls = 0;
static struct timespec g_last_timedwait = { 0, 0 };
static int g_mutex_init_fail = 0;
static int g_fail_step = 0;
static int g_bad_destroy = 0;
static int g_force_trylock_busy = 0;
static int g_release_busy_after_n = -1;
static int g_trylock_calls = 0;
static int g_mutex_inits = 0, g_mutex_destroys = 0;
static int g_mattr_inits = 0, g_mattr_destroys = 0;
static int g_cond_inits = 0, g_cond_destroys = 0;
static int g_cattr_inits = 0, g_cattr_destroys = 0;
static int g_call_desc_on_log = 0;
static int g_desc_reentered = 0;
static CFAbsoluteTime g_mock_now = 1000.0;
static pthread_t g_fake_other_tid = (pthread_t)0xdeadbeefUL;
static int g_use_fake_tid = 0;

static CFAbsoluteTime mock_CFAbsoluteTimeGetCurrent(void) { return g_mock_now; }
static int mock_sched_yield(void) { g_sched_yield_calls++; g_mock_now += 0.001; return 0; }
static int mock_nanosleep(const struct timespec *req, struct timespec *rem) {
    (void)rem;
    g_nanosleep_calls++;
    g_mock_now += (double)req->tv_sec + (double)req->tv_nsec / 1e9;
    return 0;
}
static pthread_t mock_pthread_self(void) {
    return g_use_fake_tid ? g_fake_other_tid : pthread_self();
}
static int mock_pthread_mutexattr_init(pthread_mutexattr_t *a) {
    if (g_fail_step == 1) return ENOMEM;
    g_mattr_inits++;
    return pthread_mutexattr_init(a);
}
static int mock_pthread_mutexattr_settype(pthread_mutexattr_t *a, int t) {
    if (g_fail_step == 2) return EINVAL;
    return pthread_mutexattr_settype(a, t);
}
static int mock_pthread_mutexattr_destroy(pthread_mutexattr_t *a) {
    if (g_mattr_destroys >= g_mattr_inits) { g_bad_destroy++; return EINVAL; }
    g_mattr_destroys++;
    return pthread_mutexattr_destroy(a);
}
static int mock_pthread_mutex_init(pthread_mutex_t *m, const pthread_mutexattr_t *a) {
    if (g_mutex_init_fail || g_fail_step == 3) return ENOMEM;
    g_mutex_inits++;
    return pthread_mutex_init(m, a);
}
static int mock_pthread_mutex_destroy(pthread_mutex_t *m) {
    if (g_mutex_destroys >= g_mutex_inits) { g_bad_destroy++; return EINVAL; }
    g_mutex_destroys++;
    return pthread_mutex_destroy(m);
}
static int mock_pthread_mutex_trylock(pthread_mutex_t *m) {
    g_trylock_calls++;
    if (g_force_trylock_busy) {
        if (g_release_busy_after_n >= 0 && g_trylock_calls > g_release_busy_after_n) {
            g_force_trylock_busy = 0;
            return pthread_mutex_trylock(m);
        }
        return EBUSY;
    }
    return pthread_mutex_trylock(m);
}
static int mock_pthread_mutex_unlock(pthread_mutex_t *m) {
    if (g_use_fake_tid) return EPERM;
    return pthread_mutex_unlock(m);
}
static int mock_pthread_condattr_init(pthread_condattr_t *a) {
    if (g_fail_step == 4) return ENOMEM;
    g_cattr_inits++;
    return pthread_condattr_init(a);
}
static int mock_pthread_condattr_destroy(pthread_condattr_t *a) {
    if (g_cattr_destroys >= g_cattr_inits) { g_bad_destroy++; return EINVAL; }
    g_cattr_destroys++;
    return pthread_condattr_destroy(a);
}
static int mock_pthread_cond_init(pthread_cond_t *c, const pthread_condattr_t *a) {
    if (g_fail_step == 5) return ENOMEM;
    g_cond_inits++;
    return pthread_cond_init(c, a);
}
static int mock_pthread_cond_destroy(pthread_cond_t *c) {
    if (g_cond_destroys >= g_cond_inits) { g_bad_destroy++; return EINVAL; }
    g_cond_destroys++;
    return pthread_cond_destroy(c);
}
static int pthread_cond_timedwait_relative_np(pthread_cond_t *c, pthread_mutex_t *m, const struct timespec *rel) {
    (void)c; (void)m;
    g_timedwait_calls++;
    g_last_timedwait = *rel;
    return ETIMEDOUT;
}

@interface NSObject {
    Class isa;
    int32_t _rc;
}
+ (id)alloc;
+ (Class)class;
- (Class)class;
- (id)init;
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (void)dealloc;
- (id)description;
@end

@interface MockConstString {
    Class isa;
    const char *_bytes;
    unsigned int _len;
}
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(id)other;
@end

@interface NSString : NSObject {
@public
    char *_buf;
}
+ (id)stringWithUTF8String:(const char *)s;
+ (id)stringWithFormat:(NSString *)fmt, ...;
- (id)copy;
- (const char *)UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
@end

@interface NSDate : NSObject {
@public
    CFAbsoluteTime _t;
}
+ (NSDate *)dateWithTimeIntervalSinceReferenceDate:(CFAbsoluteTime)t;
+ (NSDate *)dateWithTimeIntervalSinceNow:(NSTimeInterval)t;
+ (NSDate *)distantFuture;
- (CFAbsoluteTime)timeIntervalSinceReferenceDate;
- (NSTimeInterval)timeIntervalSinceNow;
@end

static NSString *NSStringFromSelector(SEL sel) {
    return [NSString stringWithUTF8String:sel ? sel_getName(sel) : ""];
}
static void NSLog(NSString *fmt, ...);

@protocol NSLocking
- (void)lock;
- (void)unlock;
@end

@interface NSLock : NSObject <NSLocking> {
@public
    pthread_t _thread;
    pthread_mutex_t _lock;
    NSString *_name;
    BOOL _isInitialized;
}
- (BOOL)tryLock;
- (BOOL)lockBeforeDate:(NSDate *)limit;
- (void)setName:(NSString *)n;
- (NSString *)name;
@end

@interface NSCondition : NSObject <NSLocking> {
@public
    pthread_mutex_t _lock;
    pthread_mutexattr_t _attrs;
    pthread_cond_t _cond;
    pthread_condattr_t _condAttrs;
    pthread_t _thread;
    NSString *_name;
    BOOL _isInitialized;
}
- (void)wait;
- (BOOL)waitUntilDate:(NSDate *)limit;
- (void)signal;
- (void)broadcast;
- (void)setName:(NSString *)n;
- (NSString *)name;
@end

@interface NSConditionLock : NSObject <NSLocking> {
@public
    NSCondition *_cond;
    NSInteger _value;
    pthread_t _thread;
    BOOL _locked;
}
- (id)initWithCondition:(NSInteger)condition;
- (NSInteger)condition;
- (void)lockWhenCondition:(NSInteger)condition;
- (BOOL)tryLock;
- (BOOL)tryLockWhenCondition:(NSInteger)condition;
- (void)unlockWithCondition:(NSInteger)condition;
- (BOOL)lockBeforeDate:(NSDate *)limit;
- (BOOL)lockWhenCondition:(NSInteger)condition beforeDate:(NSDate *)limit;
- (void)setName:(NSString *)n;
- (NSString *)name;
@end

@interface NSRecursiveLock : NSObject <NSLocking> {
@public
    pthread_mutex_t _lock;
    pthread_mutexattr_t _attrs;
    pthread_t _thread;
    int _locks;
    NSString *_name;
    BOOL _lockIsInitialized;
    BOOL _mutexAttrsInitialized;
}
- (BOOL)tryLock;
- (BOOL)lockBeforeDate:(NSDate *)limit;
- (void)setName:(NSString *)n;
- (NSString *)name;
@end

#endif
