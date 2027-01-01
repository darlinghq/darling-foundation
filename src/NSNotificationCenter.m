//
//  NSNotificationCenter.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSNotification.h>
#include "CFOnce.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import <Foundation/NSOperation.h>
#import <CoreFoundation/CFDictionary.h>
#import "NSNotificationInternal.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#import <objc/objc-internal.h>

#if __BLOCKS__
typedef void (^_NSNotificationBlock)(NSNotification *note);
#else
// Mac OS X 10.5 has no Blocks: the observer never has one
typedef void *_NSNotificationBlock;
#endif

extern uint32_t dyld_get_program_sdk_version(void);

// QUIRK: whether a delivery that is still waiting on the observer's operation queue when the observer is removed runs anyway.
// Not documented. Mac OS X 10.14.4 runs it (a one-shot observer posted to from two threads while its queue is busy runs twice);
// macOS 26.7.3 drops it (the observer runs once). Evidence: black-box observation through the public API on both systems
// (tier 2), x86_64 programs linked against SDK 10.6 to 26.0 (26.7.3; 10.6 to 11.0 on 10.14.4, which cannot load newer ones):
// the result depends on the system, not on the linked SDK, so neither system gates on it. Darling serves both, switched on
// the main executable's linked SDK: programs linked against SDK 10.14 or earlier get the Mojave behaviour, later ones the newer
// one. The 10.14 cutoff is a guess, not an observed boundary.
// Test: nsnotificationcenter-removed-observer (the old and the new side, built against different SDKs).
static BOOL _NSNotificationDeliveryRunsAfterRemoval(void)
{
	// 0 (no SDK recorded) counts as the oldest
	return dyld_get_program_sdk_version() <= 0x000a0e00;
}

@interface _NSNotificationObserver : NSObject
{
	id _observer;
	const void *_observerIdentity;
	BOOL _observerIsUnsafe;
	BOOL _removed;
	SEL _selector;
	NSString* _name;
	id _object;
	NSOperationQueue* _queue;
	_NSNotificationBlock _block;
}

@property (nonatomic, readonly) SEL selector;
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) id object;
@property (nonatomic, readonly) NSOperationQueue *queue;
@property (nonatomic, readonly) _NSNotificationBlock block;

- (id)initWithObserver:(id)observer selector:(SEL)selector name:(NSString *)name object:(id)object queue:(NSOperationQueue *)queue block:(_NSNotificationBlock)block;
- (BOOL)matchesObserver:(id)observer;
- (void)markRemoved;
@end

@implementation _NSNotificationObserver

@synthesize selector = _selector;
@synthesize name = _name;
@synthesize object = _object;
@synthesize queue = _queue;
@synthesize block = _block;

- (id)initWithObserver:(id)observer selector:(SEL)selector name:(NSString *)name object:(id)object queue:(NSOperationQueue *)queue block:(_NSNotificationBlock)block
{
    self = [super init];
    if (self)
    {
        // The observer is not retained, and once it is deallocated it must not be messaged: hold a zeroing weak
        // reference. An object that refuses weak references keeps the plain unretained registration.
        _observerIdentity = observer;
        _observerIsUnsafe = observer != nil && objc_storeWeakOrNil(&_observer, observer) == nil;
        // objc_storeWeakOrNil also returns nil for an object that is already deallocating: never register that one.
        if (_observerIsUnsafe && _objc_rootIsDeallocating(observer))
        {
            [self release];
            return nil;
        }
        if (_observerIsUnsafe)
            _observer = observer;
        _selector = selector;
        _name = [name copy];
        _object = object;
        _queue = [queue retain];
#if __BLOCKS__
        _block = Block_copy(block);
#endif
    }
    return self;
}

// By identity: the weak reference already reads nil while an observer removes itself from its -dealloc.
- (BOOL)matchesObserver:(id)observer
{
    return _observerIdentity == observer;
}

// Set when a remove path drops the observer. For programs linked against a recent SDK a delivery that was queued before that
// (a block observer with an operation queue, posted from several threads at once) is not run afterwards, so an observer that
// removes itself in its block (the one-shot pattern) runs once on a serial queue however many posts were waiting for the first
// delivery to run (see _NSNotificationDeliveryRunsAfterRemoval for the older programs). A concurrent queue can still start two
// deliveries before either one removes the observer. The waiting deliveries of an observer that another thread removes are
// dropped too.
- (void)markRemoved
{
    __atomic_store_n(&_removed, YES, __ATOMIC_SEQ_CST);
}

- (void)dealloc
{
    if (!_observerIsUnsafe)
        objc_storeWeak(&_observer, nil);
    [_name release];
    [_queue release];
#if __BLOCKS__
    [_block release];
#endif
    [super dealloc];
}

- (void)postNotification:(NSNotification *)notif
{
#if __BLOCKS__
    if (_queue != nil && _block != NULL)
    {
        // The poster waits until the block has run, as on macOS, also when the block runs on another operation queue.
        // A poster that is already running on the observer's queue runs the block in place: the queue could not start
        // the delivery while the poster occupies it. The same notification object is handed to every observer.
        if ([NSOperationQueue currentQueue] == _queue)
        {
            _block(notif);
        }
        else
        {
            NSBlockOperation *delivery = [NSBlockOperation blockOperationWithBlock:^{
                if (!__atomic_load_n(&_removed, __ATOMIC_SEQ_CST) || _NSNotificationDeliveryRunsAfterRemoval())
                    _block(notif);
            }];
            [_queue addOperation:delivery];
            [delivery waitUntilFinished];
        }
    }
    else if (_block != NULL)
    {
        _block(notif);
    }
    else
#endif
    if (_selector != NULL)
    {
        // Keep the observer alive while it handles the notification, even if it releases itself.
        id observer = _observerIsUnsafe ? _observer : objc_loadWeakRetained(&_observer);
        [observer performSelector:_selector withObject:notif];
        if (!_observerIsUnsafe)
            [observer release];
    }
}

@end

@interface _NSNotificationRegistry : NSObject
{
@public
    NSMutableDictionary *_byName;
    NSMutableArray *_unnamed;
    CFMutableDictionaryRef _byObserver;
}
@end

@implementation _NSNotificationRegistry

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _byName = [[NSMutableDictionary alloc] init];
        _unnamed = [[NSMutableArray alloc] init];
        _byObserver = CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
        if (_byName == nil || _unnamed == nil || _byObserver == NULL)
        {
            [self release];
            return nil;
        }
    }
    return self;
}

- (void)dealloc
{
    [_byName release];
    [_unnamed release];
    if (_byObserver != NULL)
        CFRelease(_byObserver);
    [super dealloc];
}

@end

static const NSUInteger kNotifStackMatches = 32;

static id *_growNotifBuf(id *buf, id *stackBuf, NSUInteger count, NSUInteger *capIO)
{
    if (*capIO > SIZE_MAX / 2 / sizeof(id))
        return NULL;
    NSUInteger newCap = (*capIO) * 2;
    id *tmp = (buf == stackBuf)
        ? malloc(newCap * sizeof(id))
        : realloc(buf, newCap * sizeof(id));
    if (tmp == NULL)
        return NULL;
    if (buf == stackBuf)
        memcpy(tmp, stackBuf, count * sizeof(id));
    *capIO = newCap;
    return tmp;
}

static void _removeIdentical(NSMutableArray *arr, id target)
{
    for (NSUInteger i = [arr count]; i > 0; i--)
    {
        if ([arr objectAtIndex:i - 1] == target)
        {
            [arr removeObjectAtIndex:i - 1];
            return;
        }
    }
}

static void _removeFromNameBucket(_NSNotificationRegistry *reg, _NSNotificationObserver *rec)
{
    NSString *name = [rec name];
    if (name != nil)
    {
        NSMutableArray *bucket = [reg->_byName objectForKey:name];
        if (bucket != nil)
        {
            _removeIdentical(bucket, rec);
            if ([bucket count] == 0)
                [reg->_byName removeObjectForKey:name];
        }
    }
    else
    {
        _removeIdentical(reg->_unnamed, rec);
    }
}

static void _addObserverRecord(pthread_mutex_t *lock, _NSNotificationRegistry *reg, _NSNotificationObserver *rec, const void *obsKey)
{
    pthread_mutex_lock(lock);
    @try
    {
        NSString *name = [rec name];
        if (name != nil)
        {
            NSMutableArray *bucket = [reg->_byName objectForKey:name];
            if (bucket == nil)
            {
                bucket = [[NSMutableArray alloc] init];
                if (bucket == nil)
                    [NSException raise:NSMallocException format:@"unable to allocate notification bucket"];
                @try
                {
                    [reg->_byName setObject:bucket forKey:name];
                }
                @finally
                {
                    [bucket release];
                }
            }
            [bucket addObject:rec];
        }
        else
        {
            [reg->_unnamed addObject:rec];
        }

        @try
        {
            NSMutableArray *obsList = (NSMutableArray *)CFDictionaryGetValue(reg->_byObserver, obsKey);
            if (obsList == nil)
            {
                obsList = [[NSMutableArray alloc] init];
                if (obsList == nil)
                    [NSException raise:NSMallocException format:@"unable to allocate observer record list"];
                @try
                {
                    CFDictionarySetValue(reg->_byObserver, obsKey, obsList);
                }
                @finally
                {
                    [obsList release];
                }
            }
            [obsList addObject:rec];
        }
        @catch (id e)
        {
            _removeFromNameBucket(reg, rec);
            @throw;
        }
    }
    @finally
    {
        pthread_mutex_unlock(lock);
    }
}

static void _appendMatches(NSMutableArray *bucket, id postObj, id * volatile *outBuf, id *stackBuf, volatile NSUInteger *outCount, NSUInteger *outCap)
{
    if (bucket == nil)
        return;
    for (_NSNotificationObserver *obs in bucket)
    {
        // An observer of one sender does not get a notification without a sender
        // (macOS 26.7.3, tests/nsnotificationcenter-post-without-sender.m).
        id obsObj = [obs object];
        if (obsObj == nil || obsObj == postObj)
        {
            if (*outCount == *outCap)
            {
                id *tmp = _growNotifBuf(*outBuf, stackBuf, *outCount, outCap);
                if (tmp == NULL)
                    [NSException raise:NSMallocException format:@"unable to allocate notification observer buffer"];
                *outBuf = tmp;
            }
            id retained = [obs retain];
            (*outBuf)[*outCount] = retained;
            (*outCount)++;
        }
    }
}

@implementation NSNotificationCenter

+ (NSNotificationCenter *)defaultCenter
{
    static NSNotificationCenter *defaultCenter = nil;
    static __CFOnceToken once = 0L;
    CF_ONCE_BEGIN(once)
        defaultCenter = [[NSNotificationCenter alloc] init];
    CF_ONCE_END(once);
    return defaultCenter;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        pthread_mutexattr_t attrs;
        pthread_mutexattr_init(&attrs);
        pthread_mutexattr_settype(&attrs, PTHREAD_MUTEX_RECURSIVE);
        pthread_mutex_init(&_observersLock, &attrs);
        pthread_mutexattr_destroy(&attrs);

        _observers = (NSMutableArray *)[[_NSNotificationRegistry alloc] init];
        if (_observers == nil)
        {
            [self release];
            return nil;
        }
    }
    return self;
}

- (void)dealloc
{
    [_observers release];
    pthread_mutex_destroy(&_observersLock);
    [super dealloc];
}

- (void)addObserver:(id)observer selector:(SEL)aSelector name:(NSString *)aName object:(id)anObject
{
    if (observer == nil)
        return;
    _NSNotificationObserver *notifObserver = [[_NSNotificationObserver alloc] initWithObserver:observer selector:aSelector name:aName object:anObject queue:nil block:NULL];
    if (notifObserver == nil)
        return;
    @try
    {
        _addObserverRecord(&_observersLock, (_NSNotificationRegistry *)_observers, notifObserver, (const void *)observer);
    }
    @finally
    {
        [notifObserver release];
    }
}

- (void)_addObserver:(id)observer selector:(SEL)aSelector name:(NSString *)aName object:(id)anObject options:(NSUInteger)options
{
    // GUESS: non-zero option bits have not been probed on macOS yet; observed
    // runtime callers pass 0, so delegate to addObserver:selector:name:object:.
    (void)options;
    [self addObserver:observer selector:aSelector name:aName object:anObject];
}

- (void)postNotification:(NSNotification *)notification
{
    NSString *name = [notification name];
    id object = [notification object];

    id stackMatches[kNotifStackMatches];
    id * volatile matches = stackMatches;
    NSUInteger cap = kNotifStackMatches;
    volatile NSUInteger count = 0;
    volatile BOOL locked = YES;

    pthread_mutex_lock(&_observersLock);
    @try
    {
        _NSNotificationRegistry *reg = (_NSNotificationRegistry *)_observers;
        if (name != nil)
        {
            NSMutableArray *bucket = [reg->_byName objectForKey:name];
            _appendMatches(bucket, object, &matches, stackMatches, &count, &cap);
        }
        else
        {
            for (NSString *bucketName in reg->_byName)
            {
                _appendMatches([reg->_byName objectForKey:bucketName], object, &matches, stackMatches, &count, &cap);
            }
        }
        _appendMatches(reg->_unnamed, object, &matches, stackMatches, &count, &cap);

        pthread_mutex_unlock(&_observersLock);
        locked = NO;

        for (NSUInteger i = 0; i < count; i++)
        {
            [matches[i] postNotification:notification];
        }
    }
    @finally
    {
        if (locked)
            pthread_mutex_unlock(&_observersLock);
        for (NSUInteger i = 0; i < count; i++)
            [matches[i] release];
        if (matches != stackMatches)
            free(matches);
    }
}

- (void)postNotificationName:(NSString *)aName object:(id)anObject
{
    [self postNotificationName:aName object:anObject userInfo:nil];
}

- (void)postNotificationName:(NSString *)aName object:(id)anObject userInfo:(NSDictionary *)aUserInfo
{
    // A post without a name reaches no observer and raises nothing (observed on macOS 26.7.3 and 27.3).
    if (aName == nil)
        return;

    NSConcreteNotification *notif = [NSConcreteNotification newTempNotificationWithName:aName object:anObject userInfo:aUserInfo];
    @try
    {
        [self postNotification:notif];
    }
    @finally
    {
        [notif recycle];
    }
}

- (void)removeObserver:(id)observer
{
    if (observer == nil)
        return;

    NSMutableArray * volatile obsList = nil;
    pthread_mutex_lock(&_observersLock);
    @try
    {
        _NSNotificationRegistry *reg = (_NSNotificationRegistry *)_observers;
        NSMutableArray *found = (NSMutableArray *)CFDictionaryGetValue(reg->_byObserver, (const void *)observer);
        if (found != nil)
        {
            obsList = [found retain];
            for (_NSNotificationObserver *rec in found)
            {
                [rec markRemoved];
                _removeFromNameBucket(reg, rec);
            }
            CFDictionaryRemoveValue(reg->_byObserver, (const void *)observer);
        }
    }
    @finally
    {
        pthread_mutex_unlock(&_observersLock);
        [obsList release];
    }
}

- (void)removeObserver:(id)observer name:(NSString *)aName object:(id)anObject
{
    if (observer == nil)
        return;
    if (aName == nil && anObject == nil)
    {
        [self removeObserver:observer];
        return;
    }

    id stackDrop[kNotifStackMatches];
    id * volatile dropped = stackDrop;
    NSUInteger dropCap = kNotifStackMatches;
    volatile NSUInteger dropCount = 0;
    volatile BOOL locked = YES;

    pthread_mutex_lock(&_observersLock);
    @try
    {
        _NSNotificationRegistry *reg = (_NSNotificationRegistry *)_observers;
        NSMutableArray *obsList = (NSMutableArray *)CFDictionaryGetValue(reg->_byObserver, (const void *)observer);
        if (obsList != nil)
        {
            for (NSUInteger idx = [obsList count]; idx > 0; idx--)
            {
                _NSNotificationObserver *rec = [obsList objectAtIndex:idx - 1];
                NSString *recName = [rec name];
                BOOL nameMatches = (aName == nil) || (recName != nil && [recName isEqualToString:aName]);
                BOOL objMatches = (anObject == nil) || ([rec object] == anObject);
                if (nameMatches && objMatches)
                {
                    if (dropCount == dropCap)
                    {
                        id *tmp = _growNotifBuf(dropped, stackDrop, dropCount, &dropCap);
                        if (tmp == NULL)
                            [NSException raise:NSMallocException format:@"unable to allocate removed observer buffer"];
                        dropped = tmp;
                    }
                    [rec markRemoved];
                    id retained = [rec retain];
                    dropped[dropCount] = retained;
                    dropCount++;
                    _removeFromNameBucket(reg, rec);
                    [obsList removeObjectAtIndex:idx - 1];
                }
            }
            if ([obsList count] == 0)
                CFDictionaryRemoveValue(reg->_byObserver, (const void *)observer);
        }
        pthread_mutex_unlock(&_observersLock);
        locked = NO;
    }
    @finally
    {
        if (locked)
            pthread_mutex_unlock(&_observersLock);
        for (NSUInteger i = 0; i < dropCount; i++)
            [dropped[i] release];
        if (dropped != stackDrop)
            free(dropped);
    }
}

#if __BLOCKS__
- (id)addObserverForName:(NSString *)name object:(id)obj queue:(NSOperationQueue *)queue usingBlock:(void (^)(NSNotification *note))block
{
    _NSNotificationObserver *notifObserver = [[_NSNotificationObserver alloc] initWithObserver:nil selector:NULL name:name object:obj queue:queue block:block];
    if (notifObserver == nil)
        return nil;
    @try
    {
        _addObserverRecord(&_observersLock, (_NSNotificationRegistry *)_observers, notifObserver, (const void *)notifObserver);
    }
    @finally
    {
        [notifObserver release];
    }
    return notifObserver;
}
#endif /* __BLOCKS__ */

@end
