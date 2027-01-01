//
//  NSNotificationQueue.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSNotificationQueue.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSSet.h>

static NSString *NSDefaultNotificationQueue = @"NSDefaultNotificationQueue";
static NSString *NSPendingNotificationQueues = @"NSPendingNotificationQueues";

static NSString *copyNormalizedMode(NSString *mode)
{
    if (mode == (NSString *)kCFRunLoopCommonModes ||
        [mode isEqualToString:(NSString *)kCFRunLoopCommonModes])
    {
        return [(NSString *)kCFRunLoopCommonModes retain];
    }
    if (mode == NSDefaultRunLoopMode ||
        [mode isEqualToString:@"NSDefaultRunLoopMode"])
    {
        return [NSDefaultRunLoopMode retain];
    }
    return [mode copy];
}

static NSArray *copyNormalizedModes(NSArray *modes)
{
    if (modes == nil)
    {
        const id defaultMode = NSDefaultRunLoopMode;
        return [[NSArray alloc] initWithObjects:&defaultMode count:1];
    }

    NSUInteger count = [modes count];
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++)
    {
        NSString *norm = copyNormalizedMode([modes objectAtIndex:i]);
        if (norm != nil)
        {
            if (![result containsObject:norm])
            {
                [result addObject:norm];
            }
            [norm release];
        }
    }
    NSArray *immutable = [[NSArray alloc] initWithArray:result];
    [result release];
    return immutable;
}

static NSUInteger lastEntrySequence;

__attribute__((visibility("hidden")))
@interface _NSNotificationQueueEntry : NSObject {
@public
    NSNotification *_notification;
    NSArray *_modes;
    CFRunLoopRef _runLoop;
    NSUInteger _sequence;
}
- (id)initWithNotification:(NSNotification *)notification
                     modes:(NSArray *)normalizedModes
                   runLoop:(CFRunLoopRef)runLoop;
@end

@implementation _NSNotificationQueueEntry

- (id)initWithNotification:(NSNotification *)notification
                     modes:(NSArray *)normalizedModes
                   runLoop:(CFRunLoopRef)runLoop
{
    self = [super init];
    if (self != nil)
    {
        _notification = [notification retain];
        _modes = [normalizedModes retain];
        _runLoop = (CFRunLoopRef)CFRetain(runLoop);
        _sequence = __atomic_add_fetch(&lastEntrySequence, 1, __ATOMIC_RELAXED);
    }
    return self;
}

- (void)dealloc
{
    [_notification release];
    [_modes release];
    if (_runLoop != NULL)
    {
        CFRelease(_runLoop);
        _runLoop = NULL;
    }
    [super dealloc];
}

@end

static BOOL hasEntryAfter(NSMutableArray *queue, CFRunLoopRef rl, NSUInteger sequence)
{
    NSUInteger count = [queue count];
    for (NSUInteger i = 0; i < count; i++)
    {
        _NSNotificationQueueEntry *entry = [queue objectAtIndex:i];
        if (entry->_runLoop == rl && entry->_sequence > sequence)
        {
            return YES;
        }
    }
    return NO;
}

@class _NSNotificationQueueObserver;

@interface NSNotificationQueue (Internal)
- (void)_flushNotificationQueue;
- (void)_syncObserversForIdle:(BOOL)isIdle;
- (void)_handleObserverFired:(_NSNotificationQueueObserver *)obs;
@end

__attribute__((visibility("hidden")))
@interface _NSNotificationQueueObserver : NSObject {
@public
    NSNotificationQueue *_queue;
    CFRunLoopRef _runLoop;
    NSString *_mode;
    CFRunLoopObserverRef _observer;
    BOOL _isIdle;
}
- (id)initWithQueue:(NSNotificationQueue *)queue
            runLoop:(CFRunLoopRef)runLoop
               mode:(NSString *)normalizedMode
             isIdle:(BOOL)isIdle;
- (void)invalidate;
@end

static void notificationQueueObserverCallback(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *info)
{
    (void)observer;
    (void)activity;
    _NSNotificationQueueObserver *obs = (_NSNotificationQueueObserver *)info;
    if (obs == nil)
    {
        return;
    }

    NSNotificationQueue *queue = [obs->_queue retain];
    if (queue == nil)
    {
        return;
    }

    [obs retain];
    @try {
        [queue _handleObserverFired:obs];
    } @finally {
        [obs release];
        [queue release];
    }
}

@implementation _NSNotificationQueueObserver

- (id)initWithQueue:(NSNotificationQueue *)queue
            runLoop:(CFRunLoopRef)runLoop
               mode:(NSString *)normalizedMode
             isIdle:(BOOL)isIdle
{
    self = [super init];
    if (self != nil)
    {
        _queue = queue;
        _runLoop = (CFRunLoopRef)CFRetain(runLoop);
        _mode = [normalizedMode retain];
        _isIdle = isIdle;

        CFRunLoopObserverContext ctx = {
            .version = 0,
            .info = self,
            .retain = &CFRetain,
            .release = &CFRelease,
            .copyDescription = &CFCopyDescription
        };
        CFOptionFlags activities = isIdle ? kCFRunLoopBeforeWaiting : kCFRunLoopAllActivities;
        // Common-mode observers run before concrete-mode observers of the same
        // posting style so interleaved common/concrete entries drain in FIFO order.
        BOOL isCommon = (_mode == (NSString *)kCFRunLoopCommonModes);
        CFIndex order = (isIdle ? 2 : 0) + (isCommon ? 0 : 1);
        _observer = CFRunLoopObserverCreate(kCFAllocatorDefault, activities, false, order, &notificationQueueObserverCallback, &ctx);
        if (_observer == NULL)
        {
            [self release];
            return nil;
        }
        CFRunLoopAddObserver(_runLoop, _observer, (CFStringRef)_mode);
    }
    return self;
}

- (void)invalidate
{
    _queue = nil;
    if (_observer != NULL)
    {
        CFRunLoopObserverRef obs = _observer;
        _observer = NULL;
        CFRunLoopObserverInvalidate(obs);
        CFRelease(obs);
    }
}

- (void)dealloc
{
    [self invalidate];
    if (_runLoop != NULL)
    {
        CFRelease(_runLoop);
        _runLoop = NULL;
    }
    [_mode release];
    [super dealloc];
}

@end

static BOOL notificationMatches(NSNotification *queued, NSNotification *target, NSUInteger coalesceMask)
{
    NSUInteger effectiveMask = coalesceMask & (NSNotificationCoalescingOnName | NSNotificationCoalescingOnSender);
    if (effectiveMask == 0)
    {
        return NO;
    }

    if (effectiveMask & NSNotificationCoalescingOnName)
    {
        NSString *qName = [queued name];
        NSString *tName = [target name];
        if (qName != tName && ![qName isEqualToString:tName])
        {
            return NO;
        }
    }

    if (effectiveMask & NSNotificationCoalescingOnSender)
    {
        if ([queued object] != [target object])
        {
            return NO;
        }
    }

    return YES;
}

static BOOL removeMatchingFromQueue(NSMutableArray *queue, NSNotification *target, NSUInteger coalesceMask)
{
    BOOL removed = NO;
    NSUInteger i = [queue count];
    while (i > 0)
    {
        i--;
        _NSNotificationQueueEntry *entry = [queue objectAtIndex:i];
        if (notificationMatches(entry->_notification, target, coalesceMask))
        {
            [queue removeObjectAtIndex:i];
            removed = YES;
        }
    }
    return removed;
}

static BOOL keepFirstMatchingInQueue(NSMutableArray *queue, NSNotification *target, NSUInteger coalesceMask, BOOL *removedExtraOut)
{
    BOOL foundFirst = NO;
    NSUInteger i = 0;
    while (i < [queue count])
    {
        _NSNotificationQueueEntry *entry = [queue objectAtIndex:i];
        if (notificationMatches(entry->_notification, target, coalesceMask))
        {
            if (!foundFirst)
            {
                foundFirst = YES;
                i++;
            }
            else
            {
                [queue removeObjectAtIndex:i];
                if (removedExtraOut != NULL)
                {
                    *removedExtraOut = YES;
                }
            }
        }
        else
        {
            i++;
        }
    }
    return foundFirst;
}

@implementation NSNotificationQueue

+ (id)defaultQueue
{
    NSMutableDictionary *tls = [[NSThread currentThread] threadDictionary];
    NSNotificationQueue *queue = [tls objectForKey:NSDefaultNotificationQueue];
    if (queue == nil)
    {
        queue = [[NSNotificationQueue alloc] init];
        [tls setObject:queue forKey:NSDefaultNotificationQueue];
        [queue release];
    }
    return queue;
}

- (id)init
{
    return [self initWithNotificationCenter:[NSNotificationCenter defaultCenter]];
}

- (id)initWithNotificationCenter:(NSNotificationCenter *)notificationCenter
{
    self = [super init];
    if (self != nil)
    {
        _notificationCenter = [notificationCenter retain];
        _asapQueue = [[NSMutableArray alloc] init];
        _asapObs = [[NSMutableArray alloc] init];
        _idleQueue = [[NSMutableArray alloc] init];
        _idleObs = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [self _flushNotificationQueue];
    [_notificationCenter release];
    [super dealloc];
}

- (void)enqueueNotification:(NSNotification *)notification postingStyle:(NSPostingStyle)postingStyle
{
    const id defaultMode = NSDefaultRunLoopMode;
    NSArray *defaultModes = [NSArray arrayWithObjects:&defaultMode count:1];
    [self enqueueNotification:notification
                 postingStyle:postingStyle
                 coalesceMask:NSNotificationCoalescingOnName | NSNotificationCoalescingOnSender
                     forModes:defaultModes];
}

- (void)_ensureObserverForRunLoop:(CFRunLoopRef)rl mode:(NSString *)mode isIdle:(BOOL)isIdle
{
    NSMutableArray *obsList = isIdle ? _idleObs : _asapObs;
    if (obsList == nil)
    {
        obsList = [[NSMutableArray alloc] init];
        if (isIdle)
        {
            _idleObs = obsList;
        }
        else
        {
            _asapObs = obsList;
        }
    }

    NSUInteger obsCount = [obsList count];
    for (NSUInteger i = 0; i < obsCount; i++)
    {
        _NSNotificationQueueObserver *existing = [obsList objectAtIndex:i];
        if (existing->_runLoop == rl && [existing->_mode isEqualToString:mode])
        {
            return;
        }
    }

    _NSNotificationQueueObserver *obs = [[_NSNotificationQueueObserver alloc] initWithQueue:self
                                                                                    runLoop:rl
                                                                                       mode:mode
                                                                                     isIdle:isIdle];
    if (obs != nil)
    {
        [obsList addObject:obs];
        [obs release];
    }
}

// A thread holds each queue that has notifications waiting for it, so that they are posted after the caller has
// released the queue and freed when the thread exits. The observers cannot do that: only their run loop frees them.
- (void)_holdWhilePending
{
    CFRunLoopRef rl = CFRunLoopGetCurrent();
    NSMutableDictionary *tls = [[NSThread currentThread] threadDictionary];
    NSMutableSet *held = [tls objectForKey:NSPendingNotificationQueues];
    if (!hasEntryAfter(_idleQueue, rl, 0) && !hasEntryAfter(_asapQueue, rl, 0))
    {
        [held removeObject:self];
        return;
    }
    if (held == nil)
    {
        held = [[[NSMutableSet alloc] init] autorelease];
        [tls setObject:held forKey:NSPendingNotificationQueues];
    }
    [held addObject:self];
}

- (void)_syncObserversForIdle:(BOOL)isIdle
{
    NSMutableArray *obsList = isIdle ? _idleObs : _asapObs;
    NSMutableArray *queue = isIdle ? _idleQueue : _asapQueue;

    // Prune observers that no longer have any matching queued entry.
    NSUInteger i = [obsList count];
    while (i > 0)
    {
        i--;
        _NSNotificationQueueObserver *obs = [obsList objectAtIndex:i];
        BOOL needed = NO;
        NSUInteger qCount = [queue count];
        for (NSUInteger j = 0; j < qCount; j++)
        {
            _NSNotificationQueueEntry *entry = [queue objectAtIndex:j];
            if (entry->_runLoop == obs->_runLoop && [entry->_modes containsObject:obs->_mode])
            {
                needed = YES;
                break;
            }
        }
        if (!needed)
        {
            [obs invalidate];
            [obsList removeObjectAtIndex:i];
        }
    }

    // Ensure an active observer exists for every queued (runLoop, mode) pair.
    NSUInteger qCount = [queue count];
    for (NSUInteger j = 0; j < qCount; j++)
    {
        _NSNotificationQueueEntry *entry = [queue objectAtIndex:j];
        NSUInteger modeCount = [entry->_modes count];
        for (NSUInteger k = 0; k < modeCount; k++)
        {
            [self _ensureObserverForRunLoop:entry->_runLoop
                                       mode:[entry->_modes objectAtIndex:k]
                                     isIdle:isIdle];
        }
    }

    // Last: this can release the final reference to the queue.
    [self _holdWhilePending];
}

static BOOL runLoopModeIsCommon(CFRunLoopRef rl,
                                NSString *currentMode,
                                BOOL alreadyKnownCommon,
                                NSMutableArray *obsList)
{
    if (alreadyKnownCommon)
    {
        return YES;
    }
    if (currentMode == nil)
    {
        return NO;
    }
    if ([currentMode isEqualToString:NSDefaultRunLoopMode])
    {
        return YES;
    }
    NSUInteger count = [obsList count];
    for (NSUInteger i = 0; i < count; i++)
    {
        _NSNotificationQueueObserver *o = [obsList objectAtIndex:i];
        if (o->_runLoop == rl &&
            o->_mode == (NSString *)kCFRunLoopCommonModes &&
            o->_observer != NULL)
        {
            return CFRunLoopContainsObserver(rl, o->_observer, (CFStringRef)currentMode) ? YES : NO;
        }
    }
    return NO;
}

static BOOL entryEligibleForRunLoopMode(_NSNotificationQueueEntry *entry,
                                        CFRunLoopRef rl,
                                        NSString *currentMode,
                                        BOOL isCommonMode)
{
    if (entry->_runLoop != rl)
    {
        return NO;
    }
    if (currentMode != nil && [entry->_modes containsObject:currentMode])
    {
        return YES;
    }
    if (isCommonMode && [entry->_modes containsObject:(NSString *)kCFRunLoopCommonModes])
    {
        return YES;
    }
    return NO;
}

- (void)_handleObserverFired:(_NSNotificationQueueObserver *)obs
{
    BOOL isIdle = obs->_isIdle;
    CFRunLoopRef rl = (CFRunLoopRef)CFRetain(obs->_runLoop);
    BOOL isCommonMode = (obs->_mode == (NSString *)kCFRunLoopCommonModes);
    NSString *fallbackMode = [obs->_mode retain];
    NSMutableArray *obsList = isIdle ? _idleObs : _asapObs;

    // Detach and invalidate the firing one-shot observer before posting so a
    // throwing observer or nested run-loop pass never hits a stuck firing bit.
    [obs invalidate];
    [obsList removeObjectIdenticalTo:obs];

    CFStringRef cfCurrentMode = CFRunLoopCopyCurrentMode(rl);
    NSString *currentMode = (cfCurrentMode != NULL)
        ? (NSString *)cfCurrentMode
        : [fallbackMode retain];

    // A handler that enqueues again must not keep this callout going.
    NSUInteger batchEnd = __atomic_load_n(&lastEntrySequence, __ATOMIC_RELAXED);

    @try {
        while (YES)
        {
            NSMutableArray *queue = isIdle ? _idleQueue : _asapQueue;
            if (queue == nil)
            {
                break;
            }

            NSMutableArray *curObsList = isIdle ? _idleObs : _asapObs;
            BOOL modeIsCommon = runLoopModeIsCommon(rl, currentMode, isCommonMode, curObsList);
            NSUInteger matchIdx = NSNotFound;
            NSUInteger count = [queue count];
            for (NSUInteger i = 0; i < count; i++)
            {
                _NSNotificationQueueEntry *candidate = [queue objectAtIndex:i];
                if (candidate->_sequence <= batchEnd &&
                    entryEligibleForRunLoopMode(candidate, rl, currentMode, modeIsCommon))
                {
                    matchIdx = i;
                    break;
                }
            }
            if (matchIdx == NSNotFound)
            {
                break;
            }

            _NSNotificationQueueEntry *entry = [[queue objectAtIndex:matchIdx] retain];
            [queue removeObjectAtIndex:matchIdx];

            // Install fresh observers for remaining entries before invoking user
            // observers so nested run loops or throws can still drain them.
            if ([queue count] > 0)
            {
                [self _syncObserversForIdle:isIdle];
            }

            NSNotificationCenter *center = [_notificationCenter retain];
            @try {
                [center postNotification:entry->_notification];
            } @finally {
                [center release];
                [entry release];
            }
        }
    } @finally {
        [self _syncObserversForIdle:isIdle];
        // The run loop may be about to sleep with later entries still waiting.
        if (hasEntryAfter(_idleQueue, rl, batchEnd) || hasEntryAfter(_asapQueue, rl, batchEnd))
        {
            CFRunLoopWakeUp(rl);
        }
        [currentMode release];
        [fallbackMode release];
        CFRelease(rl);
    }
}

- (void)enqueueNotification:(NSNotification *)notification
               postingStyle:(NSPostingStyle)postingStyle
               coalesceMask:(NSUInteger)coalesceMask
                   forModes:(NSArray *)modes
{
    if (notification == nil)
    {
        return;
    }

    if (_asapQueue == nil)
    {
        _asapQueue = [[NSMutableArray alloc] init];
    }

    if (_idleQueue == nil)
    {
        _idleQueue = [[NSMutableArray alloc] init];
    }

    if (postingStyle == NSPostNow)
    {
        BOOL removedAsap = removeMatchingFromQueue(_asapQueue, notification, coalesceMask);
        BOOL removedIdle = removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
        if (removedAsap)
        {
            [self _syncObserversForIdle:NO];
        }
        if (removedIdle)
        {
            [self _syncObserversForIdle:YES];
        }

        NSNotificationCenter *center = [_notificationCenter retain];
        [notification retain];
        @try {
            [center postNotification:notification];
        } @finally {
            [notification release];
            [center release];
        }
        return;
    }

    if (postingStyle != NSPostWhenIdle && postingStyle != NSPostASAP)
    {
        return;
    }

    NSArray *normalizedModes = copyNormalizedModes(modes);
    if ([normalizedModes count] == 0)
    {
        [normalizedModes release];
        return;
    }

    if (postingStyle == NSPostWhenIdle)
    {
        BOOL removedAsapExtra = NO;
        BOOL removedIdleExtra = NO;
        if (keepFirstMatchingInQueue(_asapQueue, notification, coalesceMask, &removedAsapExtra))
        {
            BOOL removedIdle = removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
            if (removedAsapExtra)
            {
                [self _syncObserversForIdle:NO];
            }
            if (removedIdle)
            {
                [self _syncObserversForIdle:YES];
            }
            [normalizedModes release];
            return;
        }
        if (keepFirstMatchingInQueue(_idleQueue, notification, coalesceMask, &removedIdleExtra))
        {
            if (removedIdleExtra)
            {
                [self _syncObserversForIdle:YES];
            }
            [normalizedModes release];
            return;
        }
    }
    else
    {
        BOOL removedIdle = removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
        if (removedIdle)
        {
            [self _syncObserversForIdle:YES];
        }
        BOOL removedAsapExtra = NO;
        if (keepFirstMatchingInQueue(_asapQueue, notification, coalesceMask, &removedAsapExtra))
        {
            if (removedAsapExtra)
            {
                [self _syncObserversForIdle:NO];
            }
            [normalizedModes release];
            return;
        }
    }

    CFRunLoopRef rl = CFRunLoopGetCurrent();
    _NSNotificationQueueEntry *entry = [[_NSNotificationQueueEntry alloc] initWithNotification:notification
                                                                                         modes:normalizedModes
                                                                                       runLoop:rl];
    [normalizedModes release];
    if (postingStyle == NSPostWhenIdle)
    {
        [_idleQueue addObject:entry];
        [entry release];
        [self _syncObserversForIdle:YES];
    }
    else
    {
        [_asapQueue addObject:entry];
        [entry release];
        [self _syncObserversForIdle:NO];
    }
}

- (void)dequeueNotificationsMatching:(NSNotification *)notification coalesceMask:(NSUInteger)coalesceMask
{
    if (notification == nil)
    {
        return;
    }
    BOOL removedAsap = removeMatchingFromQueue(_asapQueue, notification, coalesceMask);
    BOOL removedIdle = removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
    if (removedAsap)
    {
        [self _syncObserversForIdle:NO];
    }
    if (removedIdle)
    {
        [self _syncObserversForIdle:YES];
    }
}

- (void)_flushNotificationQueue
{
    NSUInteger i;
    for (i = 0; i < [_asapObs count]; i++)
    {
        [[_asapObs objectAtIndex:i] invalidate];
    }
    for (i = 0; i < [_idleObs count]; i++)
    {
        [[_idleObs objectAtIndex:i] invalidate];
    }
    [_asapObs release];
    [_idleObs release];
    _asapObs = nil;
    _idleObs = nil;

    [_asapQueue release];
    [_idleQueue release];
    _asapQueue = nil;
    _idleQueue = nil;
}

@end
