//
//  NSLock.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSLock.h>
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

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutex_init(&_lock, NULL) != 0))
        {
            [self release];
            return nil;
        }
        _isInitialized = YES;
    }
    return self;
}

- (void)dealloc
{
    if (_isInitialized)
    {
        if (UNLIKELY(pthread_mutex_destroy(&_lock) == EBUSY))
        {
            whileLocked(self, _cmd);
        }
    }
    [_name release];
    [super dealloc];
}

- (void)lock
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    if (!_isInitialized)
    {
        _nslockStoreThread(&_thread, selfTid);
        return;
    }

    pthread_mutex_lock(&_lock);
    _nslockStoreThread(&_thread, selfTid);
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&_thread);
    unlockCheck(self, _cmd, owner);

    if (!_isInitialized)
    {
        if (pthread_equal(owner, selfTid) != 0)
            _nslockStoreThread(&_thread, 0);
        return;
    }

    if (pthread_equal(owner, selfTid) == 0)
        return;

    _nslockStoreThread(&_thread, 0);

    if (UNLIKELY(pthread_mutex_unlock(&_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (BOOL)tryLock
{
    if (!_isInitialized)
    {
        return NO;
    }
    BOOL success = pthread_mutex_trylock(&_lock) == 0;
    if (success)
    {
        _nslockStoreThread(&_thread, pthread_self());
    }
    return success;
}

- (BOOL)lockBeforeDate:(NSDate *)limit
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    if (!_isInitialized)
    {
        return NO;
    }
    BOOL success = _nslockTryLockUntil(&_lock, limit);
    if (success)
    {
        _nslockStoreThread(&_thread, selfTid);
    }
    return success;
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&_name, n);
}

- (NSString *)name
{
    return _name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, _name];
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
        _cond = [[NSCondition alloc] init];
        if (_cond == nil)
        {
            [self release];
            return nil;
        }
        _value = condition;
        _locked = NO;
    }
    return self;
}

- (void)dealloc
{
    [_cond release];
    [super dealloc];
}

- (NSString *)name
{
    return [_cond name];
}

- (void)setName:(NSString *)n
{
    [_cond setName:n];
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    // Read _thread atomically without locking _cond: lockCheck/unlockCheck log self while _cond is held.
    pthread_t tid = _nslockLoadThread(&_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, [_cond name]];
}

- (void)unlockWithCondition:(NSInteger)condition
{
    [_cond lock];

    unlockCheck(self, _cmd, _nslockLoadThread(&_thread));

    _value = condition;
    _locked = NO;
    _nslockStoreThread(&_thread, 0);

    [_cond broadcast];
    [_cond unlock];
}

- (void)unlock
{
    [_cond lock];

    unlockCheck(self, _cmd, _nslockLoadThread(&_thread));

    _locked = NO;
    _nslockStoreThread(&_thread, 0);

    [_cond broadcast];
    [_cond unlock];
}

- (BOOL)tryLockWhenCondition:(NSInteger)condition
{
    BOOL gotLock = NO;

    [_cond lock];

    if (!_locked && _value == condition)
    {
        gotLock = YES;
        _locked = YES;
        _nslockStoreThread(&_thread, pthread_self());
    }

    [_cond unlock];
    return gotLock;
}

- (BOOL)tryLock
{
    BOOL gotLock = NO;

    [_cond lock];

    if (!_locked)
    {
        gotLock = YES;
        _locked = YES;
        _nslockStoreThread(&_thread, pthread_self());
    }

    [_cond unlock];
    return gotLock;
}

- (BOOL)lockWhenCondition:(NSInteger)condition beforeDate:(NSDate *)date
{
    BOOL gotLock = NO;

    [_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    do {
        if (!_locked && _value == condition)
        {
            gotLock = YES;
            _locked = YES;
            _nslockStoreThread(&_thread, pthread_self());
            break;
        }
    } while ([_cond waitUntilDate:date]);

    [_cond unlock];
    return gotLock;
}

- (void)lockWhenCondition:(NSInteger)condition
{
    [_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    while (YES)
    {
        if (!_locked && _value == condition)
        {
            _locked = YES;
            _nslockStoreThread(&_thread, pthread_self());
            [_cond unlock];
            return;
        }
        [_cond wait];
    }
}

- (BOOL)lockBeforeDate:(NSDate *)date
{
    BOOL gotLock = NO;

    [_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    do {
        if (!_locked)
        {
            gotLock = YES;
            _locked = YES;
            _nslockStoreThread(&_thread, pthread_self());
            break;
        }
    } while ([_cond waitUntilDate:date]);

    [_cond unlock];
    return gotLock;
}

- (void)lock
{
    [_cond lock];

    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    while (_locked)
    {
        [_cond wait];
    }

    _locked = YES;
    _nslockStoreThread(&_thread, pthread_self());
    [_cond unlock];
    return;
}

- (NSInteger)condition
{
    [_cond lock];
    NSInteger condition = _value;
    [_cond unlock];
    return condition;
}

@end

@implementation NSRecursiveLock

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutexattr_init(&_attrs) != 0))
        {
            [self release];
            return nil;
        }
        _mutexAttrsInitialized = YES;
        if (UNLIKELY(pthread_mutexattr_settype(&_attrs, PTHREAD_MUTEX_RECURSIVE) != 0))
        {
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_mutex_init(&_lock, &_attrs) != 0))
        {
            [self release];
            return nil;
        }
        _lockIsInitialized = YES;
        _thread = 0;
    }
    return self;
}

- (void)dealloc
{
    if (_mutexAttrsInitialized)
    {
        pthread_mutexattr_destroy(&_attrs);
        if (_lockIsInitialized)
        {
            if (UNLIKELY(pthread_mutex_destroy(&_lock) == EBUSY))
            {
                whileLocked(self, _cmd);
            }
        }
    }
    [_name release];
    [super dealloc];
}

- (void)lock
{
    if (!_lockIsInitialized)
        return;

    pthread_mutex_lock(&_lock);
    if (_locks == 0)
    {
        _nslockStoreThread(&_thread, pthread_self());
    }
    _locks++;
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&_thread);
    unlockCheck(self, _cmd, owner);

    if (!_lockIsInitialized)
        return;

    if (pthread_equal(owner, selfTid) == 0 || _locks <= 0)
        return;

    if ((--_locks) == 0)
    {
        _nslockStoreThread(&_thread, 0);
    }

    if (UNLIKELY(pthread_mutex_unlock(&_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (BOOL)tryLock
{
    if (!_lockIsInitialized)
        return NO;

    BOOL success = pthread_mutex_trylock(&_lock) == 0;
    if (success)
    {
        if (_locks == 0)
        {
            _nslockStoreThread(&_thread, pthread_self());
        }
        _locks++;
    }
    return success;
}

- (BOOL)lockBeforeDate:(NSDate *)limit
{
    if (!_lockIsInitialized)
        return NO;

    BOOL success = _nslockTryLockUntil(&_lock, limit);
    if (success)
    {
        if (_locks == 0)
        {
            _nslockStoreThread(&_thread, pthread_self());
        }
        _locks++;
    }
    return success;
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&_name, n);
}

- (NSString *)name
{
    return _name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&_thread);
    return [NSString stringWithFormat:@"%@{locks = %d, thread = %lx, name = %@}", superDesc, _locks, (unsigned long)tid, _name];
}

@end

@implementation NSCondition

- (id)init
{
    self = [super init];
    if (self)
    {
        if (UNLIKELY(pthread_mutexattr_init(&_attrs) != 0))
        {
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_mutexattr_settype(&_attrs, PTHREAD_MUTEX_DEFAULT) != 0) ||
            UNLIKELY(pthread_mutex_init(&_lock, &_attrs) != 0))
        {
            pthread_mutexattr_destroy(&_attrs);
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_condattr_init(&_condAttrs) != 0))
        {
            pthread_mutex_destroy(&_lock);
            pthread_mutexattr_destroy(&_attrs);
            [self release];
            return nil;
        }
        if (UNLIKELY(pthread_cond_init(&_cond, &_condAttrs) != 0))
        {
            pthread_condattr_destroy(&_condAttrs);
            pthread_mutex_destroy(&_lock);
            pthread_mutexattr_destroy(&_attrs);
            [self release];
            return nil;
        }
        _isInitialized = YES;
    }
    return self;
}

- (void)dealloc
{
    if (_isInitialized)
    {
        pthread_condattr_destroy(&_condAttrs);
        if (pthread_cond_destroy(&_cond) == EBUSY)
        {
            whileLocked(self, _cmd);
        }
        pthread_mutexattr_destroy(&_attrs);
        if (pthread_mutex_destroy(&_lock) == EBUSY)
        {
            whileLocked(self, _cmd);
        }
    }
    [_name release];
    [super dealloc];
}

- (void)lock
{
    pthread_t selfTid = pthread_self();
    lockCheck(self, _cmd, _nslockLoadThread(&_thread));

    if (!_isInitialized)
    {
        _nslockStoreThread(&_thread, selfTid);
        return;
    }
    pthread_mutex_lock(&_lock);
    _nslockStoreThread(&_thread, selfTid);
}

- (void)unlock
{
    pthread_t selfTid = pthread_self();
    pthread_t owner = _nslockLoadThread(&_thread);
    unlockCheck(self, _cmd, owner);

    if (!_isInitialized)
    {
        if (pthread_equal(owner, selfTid) != 0)
            _nslockStoreThread(&_thread, 0);
        return;
    }

    if (pthread_equal(owner, selfTid) == 0)
        return;

    _nslockStoreThread(&_thread, 0);
    if (UNLIKELY(pthread_mutex_unlock(&_lock) == EPERM))
    {
        whileUnlocked(self, _cmd);
    }
}

- (void)wait
{
    waitCheck(self, _cmd, _nslockLoadThread(&_thread));

    _nslockStoreThread(&_thread, 0);
    if (!_isInitialized)
    {
        _nslockStoreThread(&_thread, pthread_self());
        return;
    }

    pthread_cond_wait(&_cond, &_lock);
    _nslockStoreThread(&_thread, pthread_self());
}

- (BOOL)waitUntilDate:(NSDate *)limit
{
    waitCheck(self, _cmd, _nslockLoadThread(&_thread));

    if (!_isInitialized)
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

    pthread_t oldThread = _nslockLoadThread(&_thread);
    _nslockStoreThread(&_thread, 0);

    struct timespec timeout = {
        .tv_sec = (time_t)whole,
        .tv_nsec = nsec,
    };
    BOOL success = pthread_cond_timedwait_relative_np(&_cond, &_lock, &timeout) == 0;

    _nslockStoreThread(&_thread, oldThread);

    return success;
}

- (void)signal
{
    if (!_isInitialized)
    {
        return;
    }
    pthread_cond_signal(&_cond);
}

- (void)broadcast
{
    if (!_isInitialized)
    {
        return;
    }
    pthread_cond_broadcast(&_cond);
}

- (void)setName:(NSString *)n
{
    _nslockSetName(&_name, n);
}

- (NSString *)name
{
    return _name;
}

- (NSString *)description
{
    NSString *superDesc = [super description];
    pthread_t tid = _nslockLoadThread(&_thread);
    NSString *locked = pthread_equal(tid, 0) ? @"NO" : @"YES";
    return [NSString stringWithFormat:@"%@{locked = %@, thread = %lx, name = %@}", superDesc, locked, (unsigned long)tid, _name];
}

@end
