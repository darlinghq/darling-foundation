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

static NSString *NSDefaultNotificationQueue = @"NSDefaultNotificationQueue";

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

__attribute__((visibility("hidden")))
@interface _NSNotificationQueueEntry : NSObject {
@public
    NSNotification *_notification;
    NSArray *_modes;
    CFRunLoopRef _runLoop;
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

static void postNotifications(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *info)
{
    (void)observer;
    (void)activity;
    NSMutableArray *queue = (NSMutableArray *)info;
    while ([queue count])
    {
        _NSNotificationQueueEntry *entry = [[queue objectAtIndex:0] retain];
        [queue removeObjectAtIndex:0];
        @try {
            [[NSNotificationCenter defaultCenter] postNotification:entry->_notification];
        } @finally {
            [entry release];
        }
    }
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
        removeMatchingFromQueue(_asapQueue, notification, coalesceMask);
        removeMatchingFromQueue(_idleQueue, notification, coalesceMask);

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
        if (keepFirstMatchingInQueue(_asapQueue, notification, coalesceMask, NULL))
        {
            removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
            [normalizedModes release];
            return;
        }
        if (keepFirstMatchingInQueue(_idleQueue, notification, coalesceMask, NULL))
        {
            [normalizedModes release];
            return;
        }
    }
    else
    {
        removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
        if (keepFirstMatchingInQueue(_asapQueue, notification, coalesceMask, NULL))
        {
            [normalizedModes release];
            return;
        }
    }

    CFRunLoopRef rl = CFRunLoopGetCurrent();
    _NSNotificationQueueEntry *entry = [[_NSNotificationQueueEntry alloc] initWithNotification:notification
                                                                                         modes:normalizedModes
                                                                                       runLoop:rl];
    CFRunLoopObserverRef observer = NULL;
    CFRunLoopObserverContext ctx = {
        .version = 0,
        .retain = &CFRetain,
        .release = &CFRelease,
        .copyDescription = &CFCopyDescription
    };
    if (postingStyle == NSPostWhenIdle)
    {
        ctx.info = _idleQueue;
        [_idleQueue addObject:entry];
        observer = CFRunLoopObserverCreate(kCFAllocatorDefault, kCFRunLoopBeforeWaiting, false, 0, &postNotifications, &ctx);
    }
    else
    {
        ctx.info = _asapQueue;
        [_asapQueue addObject:entry];
        observer = CFRunLoopObserverCreate(kCFAllocatorDefault, kCFRunLoopAllActivities, false, 0, &postNotifications, &ctx);
    }
    [entry release];
    if (observer != NULL)
    {
        NSUInteger modeCount = [normalizedModes count];
        for (NSUInteger i = 0; i < modeCount; i++)
        {
            CFRunLoopAddObserver(rl, observer, (CFStringRef)[normalizedModes objectAtIndex:i]);
        }
        CFRelease(observer);
    }
    [normalizedModes release];
}

- (void)dequeueNotificationsMatching:(NSNotification *)notification coalesceMask:(NSUInteger)coalesceMask
{
    if (notification == nil)
    {
        return;
    }
    removeMatchingFromQueue(_asapQueue, notification, coalesceMask);
    removeMatchingFromQueue(_idleQueue, notification, coalesceMask);
}

- (void)_flushNotificationQueue
{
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
