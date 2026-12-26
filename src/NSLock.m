//
//  NSLock.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSLock.h>
#import <Foundation/NSLegacyIvarAccess.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDate.h>
#import <CoreFoundation/CFDate.h>
#import "NSObjectInternal.h"
#import <errno.h>
#import <math.h>
#import <pthread.h>
#import <sched.h>
#import <stdint.h>
#import <time.h>

static inline pthread_t _nslockLoadThread(const pthread_t *slot)
{
    return __atomic_load_n(slot, __ATOMIC_RELAXED);
}

static inline void _nslockStoreThread(pthread_t *slot, pthread_t tid)
{
    __atomic_store_n(slot, tid, __ATOMIC_RELAXED);
}

static inline void _nslockSetName(NSString **slot, NSString *n)
{
    if (*slot == n)
        return;
    if (*slot == nil || ![*slot isEqualToString:n])
    {
        [*slot release];
        *slot = [n copy];
    }
}

static BOOL _nslockTryLockUntil(pthread_mutex_t *mutex, NSDate *limit)
{
    if (pthread_mutex_trylock(mutex) == 0)
        return YES;
    if (limit == nil)
        return NO;

    CFAbsoluteTime deadline = [limit timeIntervalSinceReferenceDate];
    static const long backoffNsec[4] = { 100000L, 250000L, 500000L, 1000000L };
    unsigned int spin = 0;

    for (;;)
    {
        CFAbsoluteTime rem = deadline - CFAbsoluteTimeGetCurrent();
        if (!(rem > 0.0))
            return NO;

        if (spin < 4)
        {
            spin++;
            sched_yield();
        }
        else
        {
            unsigned int idx = spin - 4;
            if (idx > 3)
                idx = 3;
            else
                spin++;
            long slice = backoffNsec[idx];
            if (rem < (double)slice / 1000000000.0)
            {
                long ns = (long)(rem * 1000000000.0);
                slice = (ns > 0) ? ns : 1;
            }
            struct timespec ts = { .tv_sec = 0, .tv_nsec = slice };
            nanosleep(&ts, NULL);
        }

        if (pthread_mutex_trylock(mutex) == 0)
            return YES;
    }
}

static inline void __NSLockError(id lock, SEL cmd, const char *problem)
{
    NSLog(@"Called -[%@ %@] on %@ while %s. Break on %s to debug.", [lock class], NSStringFromSelector(cmd), lock, problem, __FUNCTION__);
}

static inline void whileLocked(id lock, SEL cmd)
{
    __NSLockError(lock, cmd, "locked");
}

static inline void whileUnlocked(id lock, SEL cmd)
{
    __NSLockError(lock, cmd, "not locked");
}

static inline void sameThread(id lock, SEL cmd)
{
    __NSLockError(lock, cmd, "already locked from the same thread");
}

static inline void differentThread(id lock, SEL cmd)
{
    __NSLockError(lock, cmd, "locked from another thread");
}

static inline void lockCheck(id lock, SEL cmd, pthread_t thread)
{
    if (UNLIKELY(pthread_equal(thread, pthread_self()) != 0))
    {
        sameThread(lock, cmd);
    }
}

static inline void unlockCheck(id lock, SEL cmd, pthread_t thread)
{
    if (UNLIKELY(pthread_equal(thread, 0) != 0))
    {
        whileUnlocked(lock, cmd);
    }
    else if (UNLIKELY(pthread_equal(thread, pthread_self()) == 0))
    {
        differentThread(lock, cmd);
    }
}

static inline void waitCheck(id lock, SEL cmd, pthread_t thread)
{
    if (UNLIKELY(pthread_equal(thread, 0) != 0))
    {
        whileUnlocked(lock, cmd);
    }
    else if (UNLIKELY(pthread_equal(thread, pthread_self()) == 0))
    {
        differentThread(lock, cmd);
    }
}

@implementation NSLock
// Declared in the header; the accessors are the methods of this class.
@dynamic name;

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutex_init(&NS_EXTRA(NSLock, self)->_lock, NULL) != 0))
        {
            [self release];
            return nil;
        }
        NS_EXTRA(NSLock, self)->_isInitialized = YES;
    }
    return self;
}

- (void)dealloc
{
    if (NS_EXTRA(NSLock, self)->_isInitialized)
    {
        if (UNLIKELY(pthread_mutex_destroy(&NS_EXTRA(NSLock, self)->_lock) == EBUSY))
        {
            whileLocked(self, _cmd);
        }
    }
    [NS_EXTRA(NSLock, self)->_name release];
    NS_EXTRA_FREE(NSLock, self);
    [super dealloc];
}

- (void)lock
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSLock, self)->_thread));

    if (!NS_EXTRA(NSLock, self)->_isInitialized)
    {
        _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, selfTid);
        return;
    }

    pthread_mutex_lock(&NS_EXTRA(NSLock, self)->_lock);
    _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, selfTid);
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&NS_EXTRA(NSLock, self)->_thread);
    unlockCheck(self, _cmd, owner);

    if (!NS_EXTRA(NSLock, self)->_isInitialized)
    {
        if (pthread_equal(owner, selfTid) != 0)
            _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, 0);
        return;
    }

    _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, 0);

    if (UNLIKELY(pthread_mutex_unlock(&NS_EXTRA(NSLock, self)->_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (BOOL)tryLock
{
    if (!NS_EXTRA(NSLock, self)->_isInitialized)
    {
        return NO;
    }
    BOOL success = pthread_mutex_trylock(&NS_EXTRA(NSLock, self)->_lock) == 0;
    if (success)
    {
        _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, pthread_self());
    }
    return success;
}

- (BOOL)lockBeforeDate:(NSDate *)limit
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSLock, self)->_thread));

    if (!NS_EXTRA(NSLock, self)->_isInitialized)
    {
        return NO;
    }
    BOOL success = _nslockTryLockUntil(&NS_EXTRA(NSLock, self)->_lock, limit);
    if (success)
    {
        _nslockStoreThread(&NS_EXTRA(NSLock, self)->_thread, selfTid);
    }
    return success;
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&NS_EXTRA(NSLock, self)->_name, n);
}

- (NSString *)name
{
    return NS_EXTRA(NSLock, self)->_name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&NS_EXTRA(NSLock, self)->_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, NS_EXTRA(NSLock, self)->_name];
}

@end

// Note that the NSConditionLock being locked does NOT mean that
// internal NSCondition is locked. Rather, the first thread to get the
// NSCondition lock after a broadcast gets to acquire the
// NSConditionLock lock, by writing in its pthread_t id. The _cond
// lock is only ever acquired for a bounded amount of time.

// All reads or writes to _value, _thread, and _locked (outside of
// init) must be guarded by the _cond lock.

@implementation NSConditionLock

- (id)init
{
    return [self initWithCondition:0];
}

- (id)initWithCondition:(NSInteger)condition
{
    self = [super init];
    if (self)
    {
        NS_EXTRA(NSConditionLock, self)->_cond = [[NSCondition alloc] init];
        if (NS_EXTRA(NSConditionLock, self)->_cond == nil)
        {
            [self release];
            return nil;
        }
        NS_EXTRA(NSConditionLock, self)->_value = condition;
        NS_EXTRA(NSConditionLock, self)->_locked = NO;
    }
    return self;
}

- (void)dealloc
{
    [NS_EXTRA(NSConditionLock, self)->_cond release];
    NS_EXTRA_FREE(NSConditionLock, self);
    [super dealloc];
}

- (NSString *)name
{
    return [NS_EXTRA(NSConditionLock, self)->_cond name];
}

- (void)setName:(NSString *)n
{
    [NS_EXTRA(NSConditionLock, self)->_cond setName:n];
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    // Read _thread atomically without locking _cond: lockCheck/unlockCheck log self while _cond is held.
    pthread_t tid = _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, [NS_EXTRA(NSConditionLock, self)->_cond name]];
}

- (void)unlockWithCondition:(NSInteger)condition
{
    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    unlockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    NS_EXTRA(NSConditionLock, self)->_value = condition;
    NS_EXTRA(NSConditionLock, self)->_locked = NO;
    _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, 0);

    [NS_EXTRA(NSConditionLock, self)->_cond broadcast];
    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
}

- (void)unlock
{
    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    unlockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    NS_EXTRA(NSConditionLock, self)->_locked = NO;
    _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, 0);

    [NS_EXTRA(NSConditionLock, self)->_cond broadcast];
    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
}

- (BOOL)tryLockWhenCondition:(NSInteger)condition
{
    BOOL gotLock = NO;

    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    if (!NS_EXTRA(NSConditionLock, self)->_locked && NS_EXTRA(NSConditionLock, self)->_value == condition)
    {
        gotLock = YES;
        NS_EXTRA(NSConditionLock, self)->_locked = YES;
        _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
    }

    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return gotLock;
}

- (BOOL)tryLock
{
    BOOL gotLock = NO;

    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    if (!NS_EXTRA(NSConditionLock, self)->_locked)
    {
        gotLock = YES;
        NS_EXTRA(NSConditionLock, self)->_locked = YES;
        _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
    }

    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return gotLock;
}

- (BOOL)lockWhenCondition:(NSInteger)condition beforeDate:(NSDate *)date
{
    BOOL gotLock = NO;

    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    do {
        if (!NS_EXTRA(NSConditionLock, self)->_locked && NS_EXTRA(NSConditionLock, self)->_value == condition)
        {
            gotLock = YES;
            NS_EXTRA(NSConditionLock, self)->_locked = YES;
            _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
            break;
        }
    } while ([NS_EXTRA(NSConditionLock, self)->_cond waitUntilDate:date]);

    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return gotLock;
}

- (void)lockWhenCondition:(NSInteger)condition
{
    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    while (YES)
    {
        if (!NS_EXTRA(NSConditionLock, self)->_locked && NS_EXTRA(NSConditionLock, self)->_value == condition)
        {
            NS_EXTRA(NSConditionLock, self)->_locked = YES;
            _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
            [NS_EXTRA(NSConditionLock, self)->_cond unlock];
            return;
        }
        [NS_EXTRA(NSConditionLock, self)->_cond wait];
    }
}

- (BOOL)lockBeforeDate:(NSDate *)date
{
    BOOL gotLock = NO;

    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    do {
        if (!NS_EXTRA(NSConditionLock, self)->_locked)
        {
            gotLock = YES;
            NS_EXTRA(NSConditionLock, self)->_locked = YES;
            _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
            break;
        }
    } while ([NS_EXTRA(NSConditionLock, self)->_cond waitUntilDate:date]);

    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return gotLock;
}

- (void)lock
{
    [NS_EXTRA(NSConditionLock, self)->_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSConditionLock, self)->_thread));

    while (NS_EXTRA(NSConditionLock, self)->_locked)
    {
        [NS_EXTRA(NSConditionLock, self)->_cond wait];
    }

    NS_EXTRA(NSConditionLock, self)->_locked = YES;
    _nslockStoreThread(&NS_EXTRA(NSConditionLock, self)->_thread, pthread_self());
    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return;
}

- (NSInteger)condition
{
    [NS_EXTRA(NSConditionLock, self)->_cond lock];
    NSInteger condition = NS_EXTRA(NSConditionLock, self)->_value;
    [NS_EXTRA(NSConditionLock, self)->_cond unlock];
    return condition;
}

@end

@implementation NSRecursiveLock
// Declared in the header; the accessors are the methods of this class.
@dynamic name;

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutexattr_init(&NS_EXTRA(NSRecursiveLock, self)->_attrs) != 0))
        {
            [self release];
            return nil;
        }
        NS_EXTRA(NSRecursiveLock, self)->_mutexAttrsInitialized = YES;
        if (UNLIKELY(pthread_mutexattr_settype(&NS_EXTRA(NSRecursiveLock, self)->_attrs, PTHREAD_MUTEX_RECURSIVE) != 0))
        {
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_mutex_init(&NS_EXTRA(NSRecursiveLock, self)->_lock, &NS_EXTRA(NSRecursiveLock, self)->_attrs) != 0))
        {
            [self release];
            return nil;
        }
        NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized = YES;
        NS_EXTRA(NSRecursiveLock, self)->_thread = 0;
    }
    return self;
}

- (void)dealloc
{
    if (NS_EXTRA(NSRecursiveLock, self)->_mutexAttrsInitialized)
    {
        pthread_mutexattr_destroy(&NS_EXTRA(NSRecursiveLock, self)->_attrs);
        if (NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized)
        {
            if (UNLIKELY(pthread_mutex_destroy(&NS_EXTRA(NSRecursiveLock, self)->_lock) == EBUSY))
            {
                whileLocked(self, _cmd);
            }
        }
    }
    [NS_EXTRA(NSRecursiveLock, self)->_name release];
    NS_EXTRA_FREE(NSRecursiveLock, self);
    [super dealloc];
}

- (void)lock
{
    if (!NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized)
        return;

    pthread_mutex_lock(&NS_EXTRA(NSRecursiveLock, self)->_lock);
    if (NS_EXTRA(NSRecursiveLock, self)->_locks == 0)
    {
        _nslockStoreThread(&NS_EXTRA(NSRecursiveLock, self)->_thread, pthread_self());
    }
    NS_EXTRA(NSRecursiveLock, self)->_locks++;
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&NS_EXTRA(NSRecursiveLock, self)->_thread);
    unlockCheck(self, _cmd, owner);

    if (!NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized)
        return;

    if (pthread_equal(owner, selfTid) == 0 || NS_EXTRA(NSRecursiveLock, self)->_locks <= 0)
        return;

    if ((--NS_EXTRA(NSRecursiveLock, self)->_locks) == 0)
    {
        _nslockStoreThread(&NS_EXTRA(NSRecursiveLock, self)->_thread, 0);
    }

    if (UNLIKELY(pthread_mutex_unlock(&NS_EXTRA(NSRecursiveLock, self)->_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (BOOL)tryLock
{
    if (!NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized)
        return NO;

    BOOL success = pthread_mutex_trylock(&NS_EXTRA(NSRecursiveLock, self)->_lock) == 0;
    if (success)
    {
        if (NS_EXTRA(NSRecursiveLock, self)->_locks == 0)
        {
            _nslockStoreThread(&NS_EXTRA(NSRecursiveLock, self)->_thread, pthread_self());
        }
        NS_EXTRA(NSRecursiveLock, self)->_locks++;
    }
    return success;
}

- (BOOL)lockBeforeDate:(NSDate *)limit
{
    if (!NS_EXTRA(NSRecursiveLock, self)->_lockIsInitialized)
        return NO;

    BOOL success = _nslockTryLockUntil(&NS_EXTRA(NSRecursiveLock, self)->_lock, limit);
    if (success)
    {
        if (NS_EXTRA(NSRecursiveLock, self)->_locks == 0)
        {
            _nslockStoreThread(&NS_EXTRA(NSRecursiveLock, self)->_thread, pthread_self());
        }
        NS_EXTRA(NSRecursiveLock, self)->_locks++;
    }
    return success;
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&NS_EXTRA(NSRecursiveLock, self)->_name, n);
}

- (NSString *)name
{
    return NS_EXTRA(NSRecursiveLock, self)->_name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&NS_EXTRA(NSRecursiveLock, self)->_thread);
    return [NSString stringWithFormat:@"%@{locks = %d, thread = %lx, name = %@}", superDesc, NS_EXTRA(NSRecursiveLock, self)->_locks, (unsigned long)tid, NS_EXTRA(NSRecursiveLock, self)->_name];
}

@end

@implementation NSCondition
// Declared in the header; the accessors are the methods of this class.
@dynamic name;

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutexattr_init(&NS_EXTRA(NSCondition, self)->_attrs) != 0))
        {
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_mutexattr_settype(&NS_EXTRA(NSCondition, self)->_attrs, PTHREAD_MUTEX_DEFAULT) != 0) ||
            UNLIKELY(pthread_mutex_init(&NS_EXTRA(NSCondition, self)->_lock, &NS_EXTRA(NSCondition, self)->_attrs) != 0))
        {
            pthread_mutexattr_destroy(&NS_EXTRA(NSCondition, self)->_attrs);
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_condattr_init(&NS_EXTRA(NSCondition, self)->_condAttrs) != 0))
        {
            pthread_mutex_destroy(&NS_EXTRA(NSCondition, self)->_lock);
            pthread_mutexattr_destroy(&NS_EXTRA(NSCondition, self)->_attrs);
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_cond_init(&NS_EXTRA(NSCondition, self)->_cond, &NS_EXTRA(NSCondition, self)->_condAttrs) != 0))
        {
            pthread_condattr_destroy(&NS_EXTRA(NSCondition, self)->_condAttrs);
            pthread_mutex_destroy(&NS_EXTRA(NSCondition, self)->_lock);
            pthread_mutexattr_destroy(&NS_EXTRA(NSCondition, self)->_attrs);
            [self release];
            return nil;
        }
        NS_EXTRA(NSCondition, self)->_isInitialized = YES;
    }
    return self;
}

- (void)dealloc
{
    if (NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        pthread_condattr_destroy(&NS_EXTRA(NSCondition, self)->_condAttrs);
        if (pthread_cond_destroy(&NS_EXTRA(NSCondition, self)->_cond) == EBUSY)
        {
            whileLocked(self, _cmd);
        }
        pthread_mutexattr_destroy(&NS_EXTRA(NSCondition, self)->_attrs);
        if (pthread_mutex_destroy(&NS_EXTRA(NSCondition, self)->_lock) == EBUSY)
        {
            whileLocked(self, _cmd);
        }
    }
    [NS_EXTRA(NSCondition, self)->_name release];
    NS_EXTRA_FREE(NSCondition, self);
    [super dealloc];
}

- (void)lock
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread));

    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, selfTid);
        return;
    }
    pthread_mutex_lock(&NS_EXTRA(NSCondition, self)->_lock);
    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, selfTid);
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread);
    unlockCheck(self, _cmd, owner);

    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        if (pthread_equal(owner, selfTid) != 0)
            _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, 0);
        return;
    }

    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, 0);
    if (UNLIKELY(pthread_mutex_unlock(&NS_EXTRA(NSCondition, self)->_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (void)wait
{
    waitCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread));

    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, 0);
    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, pthread_self());
        return;
    }

    pthread_cond_wait(&NS_EXTRA(NSCondition, self)->_cond, &NS_EXTRA(NSCondition, self)->_lock);
    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, pthread_self());
}

- (BOOL)waitUntilDate:(NSDate *)limit
{
    waitCheck(self, _cmd, _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread));

    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        return NO;
    }

    NSTimeInterval t = [limit timeIntervalSinceNow];
    if (!(t > 0.0))
    {
        return NO;
    }

    const double maxSec = (double)(INT32_MAX - 1);
    if (t > maxSec)
    {
        t = maxSec;
    }
    double whole = floor(t);
    double frac = t - whole;
    long nsec = (long)(frac * 1000000000.0);
    if (nsec < 0)
        nsec = 0;
    else if (nsec >= 1000000000L)
        nsec = 999999999L;

    pthread_t oldThread = _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread);
    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, 0);

    struct timespec timeout = {
        .tv_sec = (time_t)whole,
        .tv_nsec = nsec,
    };
    BOOL success = pthread_cond_timedwait_relative_np(&NS_EXTRA(NSCondition, self)->_cond, &NS_EXTRA(NSCondition, self)->_lock, &timeout) == 0;

    _nslockStoreThread(&NS_EXTRA(NSCondition, self)->_thread, oldThread);

    return success;
}

- (void)signal
{
    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        return;
    }
    pthread_cond_signal(&NS_EXTRA(NSCondition, self)->_cond);
}

- (void)broadcast
{
    if (!NS_EXTRA(NSCondition, self)->_isInitialized)
    {
        return;
    }
    pthread_cond_broadcast(&NS_EXTRA(NSCondition, self)->_cond);
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&NS_EXTRA(NSCondition, self)->_name, n);
}

- (NSString *)name
{
    return NS_EXTRA(NSCondition, self)->_name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&NS_EXTRA(NSCondition, self)->_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, NS_EXTRA(NSCondition, self)->_name];
}

@end
