//
//  NSNotificationCenter.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSNotification.h>
#include "CFOnce.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import <Foundation/NSOperation.h>
#import "NSNotificationInternal.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <pthread.h>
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

        _observers = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_observers release];
    [super dealloc];
}

- (void)addObserver:(id)observer selector:(SEL)aSelector name:(NSString *)aName object:(id)anObject
{
    _NSNotificationObserver *notifObserver = [[_NSNotificationObserver alloc] initWithObserver:observer selector:aSelector name:aName object:anObject queue:nil block:NULL];
    if (notifObserver == nil)
        return;
    pthread_mutex_lock(&_observersLock);
    [_observers addObject:notifObserver];
    pthread_mutex_unlock(&_observersLock);
    [notifObserver release];
}

- (void)postNotification:(NSNotification *)notification
{
    NSString *name = [notification name];
    id object = [notification object];
    
    pthread_mutex_lock(&_observersLock);
    NSArray *observers = [_observers copy];
    pthread_mutex_unlock(&_observersLock);

    for (_NSNotificationObserver *observer in observers)
    {
        if (name == nil || observer.name == nil || [observer.name isEqualToString:name])
        {
            id obj = observer.object;
            if (object == nil || obj == nil || object == obj)
            {
                [observer postNotification:notification];
            }
        }
    }
    [observers release];
}

- (void)postNotificationName:(NSString *)aName object:(id)anObject
{
    [self postNotificationName:aName object:anObject userInfo:nil];
}

- (void)postNotificationName:(NSString *)aName object:(id)anObject userInfo:(NSDictionary *)aUserInfo
{
    NSConcreteNotification *notif = [NSConcreteNotification newTempNotificationWithName:aName object:anObject userInfo:aUserInfo];
    [self postNotification:notif];
    [notif recycle];
}

- (void)removeObserver:(id)observer
{
    pthread_mutex_lock(&_observersLock);
#if __BLOCKS__
    NSIndexSet *indicies = [_observers indexesOfObjectsPassingTest:^BOOL(_NSNotificationObserver *notifObserver, NSUInteger idx, BOOL *stop) {
        // observer may be a user controlled object, or an instance of _NSNotificationObserver if the block version of 
        // addObserverForName was used
        return notifObserver == observer || [notifObserver matchesObserver:observer];
    }];
    [[_observers objectsAtIndexes:indicies] makeObjectsPerformSelector:@selector(markRemoved)];
    [_observers removeObjectsAtIndexes:indicies];
#else
    for (NSUInteger idx = [_observers count]; idx > 0; idx--)
    {
        _NSNotificationObserver *notifObserver = [_observers objectAtIndex:idx - 1];
        if (notifObserver == observer || [notifObserver matchesObserver:observer])
        {
            [notifObserver markRemoved];
            [_observers removeObjectAtIndex:idx - 1];
        }
    }
#endif
    pthread_mutex_unlock(&_observersLock);
}

- (void)removeObserver:(id)observer name:(NSString *)aName object:(id)anObject
{
    pthread_mutex_lock(&_observersLock);
#if __BLOCKS__
    NSIndexSet *indicies = [_observers indexesOfObjectsPassingTest:^BOOL(_NSNotificationObserver *notifObserver, NSUInteger idx, BOOL *stop) {
        BOOL matchesObject = YES;
        if (anObject != nil)
        {
            matchesObject = notifObserver.object == anObject;
        }
        return [notifObserver matchesObserver:observer] && matchesObject && [notifObserver.name isEqualToString:aName];
    }];
    [[_observers objectsAtIndexes:indicies] makeObjectsPerformSelector:@selector(markRemoved)];
    [_observers removeObjectsAtIndexes:indicies];
#else
    for (NSUInteger idx = [_observers count]; idx > 0; idx--)
    {
        _NSNotificationObserver *notifObserver = [_observers objectAtIndex:idx - 1];
        BOOL matchesObject = YES;
        if (anObject != nil)
        {
            matchesObject = notifObserver.object == anObject;
        }
        if ([notifObserver matchesObserver:observer] && matchesObject && [notifObserver.name isEqualToString:aName])
        {
            [notifObserver markRemoved];
            [_observers removeObjectAtIndex:idx - 1];
        }
    }
#endif
    pthread_mutex_unlock(&_observersLock);
}

#if __BLOCKS__
- (id)addObserverForName:(NSString *)name object:(id)obj queue:(NSOperationQueue *)queue usingBlock:(void (^)(NSNotification *note))block
{
    _NSNotificationObserver *notifObserver = [[_NSNotificationObserver alloc] initWithObserver:nil selector:NULL name:name object:obj queue:queue block:block];
    pthread_mutex_lock(&_observersLock);
    [_observers addObject:notifObserver];
    pthread_mutex_unlock(&_observersLock);
    [notifObserver release];
    return notifObserver;
}
#endif /* __BLOCKS__ */

@end
