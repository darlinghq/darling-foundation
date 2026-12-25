//
//  NSRunLoop.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSRunLoop.h>
#include "CFOnce.h"
#import <Foundation/NSException.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSPort.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSTimer.h>
#import "CFInternal.h"
#import <libkern/OSAtomic.h>

CF_EXPORT CFTypeRef _CFRunLoopGet2(CFRunLoopRef rl); //locking version
CF_EXPORT CFTypeRef _CFRunLoopGet2b(CFRunLoopRef rl); //non locking version
CF_EXPORT CFTypeRef _CFRunLoopSet2(CFRunLoopRef rl, CFTypeRef (*counterpartProvider)(CFRunLoopRef));
CF_EXPORT Boolean _CFRunLoopFinished(CFRunLoopRef rl, CFStringRef modeName);

static inline NSRunLoopMode NSNormalizeRunLoopMode(NSRunLoopMode mode)
{
    if (mode == NSDefaultRunLoopMode || mode == NSRunLoopCommonModes)
        return mode;
    if ([mode isEqual:@"NSDefaultRunLoopMode"]) // Forgives mistakes of old APIs
        return NSDefaultRunLoopMode;
    return mode;
}

static NSArray<NSRunLoopMode> *NSDefaultRunLoopModesArray(void)
{
    static __CFOnceToken once = 0;
    static NSArray<NSRunLoopMode> *defaultModes = nil;
    CF_ONCE_BEGIN(once)
        const id mode = NSDefaultRunLoopMode;
        defaultModes = [[NSArray alloc] initWithObjects:&mode count:1];
    CF_ONCE_END(once);
    return defaultModes;
}

typedef struct {
    id object;
    SEL selector;
    id argument;
    int32_t retainCount;
    NSMutableArray<NSTimer*> *allTimers;
} NSDelayedPerformer;

static const void *NSDelayedPerformerRetain(const void *info)
{
    NSDelayedPerformer *performer = (NSDelayedPerformer *)info;
    OSAtomicIncrement32(&performer->retainCount);
    return performer;
}

static void NSDelayedPerformerRelease(const void *info)
{
    NSDelayedPerformer *performer = (NSDelayedPerformer *)info;
    if (OSAtomicDecrement32Barrier(&performer->retainCount) <= 0) {
        [performer->object release];
        [performer->argument release];
        [performer->allTimers release];
        free(performer);
    }
}

static CFStringRef NSDelayedPerformerCopyDescription(const void *info)
{
    return CFSTR("NSDelayedPerformer");
}

// What the performers to cancel are matched by: the target, and as asked also the selector and the argument, which is
// compared by pointer or, with matchArgumentByEquality, also with -isEqual:. A function and a record rather than a block: the
// PowerPC slice of this file is built by a compiler that has no blocks.
typedef struct {
    id target;
    SEL selector;
    id argument;
    BOOL matchSelector;
    BOOL matchArgumentByEquality;
    BOOL matchArgument;
} NSDelayedPerformerMatch;

static BOOL NSDelayedPerformerMatches(const NSDelayedPerformerMatch *m, NSDelayedPerformer *performer)
{
    if (performer->object != m->target)
        return NO;
    if (m->matchSelector && performer->selector != m->selector)
        return NO;
    if (m->matchArgument)
    {
        if (performer->argument != m->argument && !(m->matchArgumentByEquality && [performer->argument isEqual:m->argument]))
            return NO;
    }
    return YES;
}

// Removes the timers in `list` whose performer satisfies `match`, then invalidates them. The match may call -isEqual: under
// the lock; that is fine because the list belongs to one thread's run loop. Invalidation drops the last reference to the
// performer, whose target may run arbitrary -dealloc code, so it happens outside the lock.
static void NSDelayedPerformerCancel(NSMutableArray *list, const NSDelayedPerformerMatch *match)
{
    if (list == nil)
        return;

    enum { STACK_CAP = 8 };
    CFRunLoopTimerRef stackCancelled[STACK_CAP];
    volatile NSUInteger stackCount = 0;
    NSMutableArray * volatile overflow = nil;
    @try {
        @synchronized(list) {
            for (NSUInteger i = [list count]; i > 0; i--)
            {
                CFRunLoopTimerRef timer = (CFRunLoopTimerRef)[list objectAtIndex:i - 1];
                CFRunLoopTimerContext ctx = { 0 };
                CFRunLoopTimerGetContext(timer, &ctx);
                NSDelayedPerformer *performer = (NSDelayedPerformer *)ctx.info;
                if (performer != NULL && NSDelayedPerformerMatches(match, performer))
                {
                    if (stackCount < STACK_CAP) {
                        CFRetain(timer);
                        stackCancelled[stackCount++] = timer;
                    } else {
                        if (overflow == nil)
                            overflow = [[NSMutableArray alloc] init];
                        [overflow addObject:(id)timer];
                    }
                    [list removeObjectAtIndex:i - 1];
                }
            }
        }
    } @finally {
        NSUInteger count = stackCount;
        NSMutableArray *extra = overflow;
        for (NSUInteger i = 0; i < count; i++) {
            CFRunLoopTimerInvalidate(stackCancelled[i]);
            CFRelease(stackCancelled[i]);
        }
        for (id timer in extra)
            CFRunLoopTimerInvalidate((CFRunLoopTimerRef)timer);
        [extra release];
    }
}

@interface _NSRunLoopInfo : NSObject
{
    NSPort *_port;
    NSRunLoopMode _mode;
}
@property (nonatomic, retain) NSPort *port;
@property (nonatomic, copy) NSRunLoopMode mode;
@end

@implementation _NSRunLoopInfo

// The 32-bit (fragile) runtime does not synthesize properties by itself.
@synthesize port = _port;
@synthesize mode = _mode;

- (void)dealloc
{
    self.port = nil;
    self.mode = nil;
    [super dealloc];
}

@end

@implementation NSRunLoop (NSRunLoop)

static CFTypeRef NSRunLoopProvider(CFRunLoopRef rl)
{
    return [NSRunLoop _new:rl];
}

+ (NSRunLoop *)currentRunLoop
{
    NSRunLoop *runLoop = nil;
    NS_AUTORELEASEPOOL_BEGIN
        CFRunLoopRef rl = CFRunLoopGetCurrent();
        runLoop = (NSRunLoop *)_CFRunLoopSet2(rl, &NSRunLoopProvider);
    NS_AUTORELEASEPOOL_END
    return runLoop;
}

+ (NSRunLoop *)mainRunLoop
{
    NSRunLoop *runLoop = nil;
    NS_AUTORELEASEPOOL_BEGIN
        CFRunLoopRef rl = CFRunLoopGetMain();
        runLoop = (NSRunLoop *)_CFRunLoopSet2(rl, &NSRunLoopProvider);
    NS_AUTORELEASEPOOL_END
    return runLoop;
}

+ (id)_new:(CFRunLoopRef)loop
{
    NSRunLoop *rl = [NSRunLoop alloc];
    if (rl == nil)
        return nil;
    rl->_rl = loop;
    rl->_dperf = [[NSMutableArray alloc] init];
    rl->_perft = [[NSMutableArray alloc] init];
    rl->_info = [[NSMutableArray alloc] init];
    rl->_ports = [[NSCountedSet alloc] init];
    return rl;
}

static void NSRunLoopInvalidateList(NSMutableArray *list)
{
    if (list == nil)
        return;

    NSArray *snapshot = nil;
    @synchronized(list) {
        if ([list count] > 0) {
            snapshot = [list copy];
            [list removeAllObjects];
        }
    }
    for (id timer in snapshot)
        CFRunLoopTimerInvalidate((CFRunLoopTimerRef)timer);
    [snapshot release];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    NSRunLoopInvalidateList(_dperf);
    NSRunLoopInvalidateList(_perft);
    [_dperf release];
    _dperf = nil;
    [_perft release];
    _perft = nil;
    [_info release];
    _info = nil;
    [_ports release];
    _ports = nil;
    [super dealloc];
}

- (NSRunLoopMode) currentMode
{
    return [(NSString *) CFRunLoopCopyCurrentMode(_rl) autorelease];
}

- (NSArray<NSRunLoopMode> *) allModes
{
    return [(NSArray<NSRunLoopMode> *) CFRunLoopCopyAllModes(_rl) autorelease];
}

- (void)_wakeup
{
    CFRunLoopStop(_rl);
    CFRunLoopWakeUp(_rl);
}

- (CFRunLoopRef)getCFRunLoop
{
    return _rl;
}

- (void) addTimer: (NSTimer *) timer forMode: (NSRunLoopMode) mode
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return;
    }
    if (timer == nil)
        return;

    mode = NSNormalizeRunLoopMode(mode);
    CFRunLoopAddTimer(_rl, (CFRunLoopTimerRef)timer, (CFStringRef)mode);
}

- (NSUInteger)_indexOfPortLocked:(NSPort *)aPort forMode:(NSRunLoopMode)mode
{
    NSUInteger count = [_info count];
    for (NSUInteger i = 0; i < count; i++)
    {
        _NSRunLoopInfo *info = [_info objectAtIndex:i];
        if (info.port == aPort && [mode isEqualToString:info.mode])
            return i;
    }
    return NSNotFound;
}

- (BOOL) _containsPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (aPort == nil || mode == nil)
        return NO;

    BOOL contained;
    @synchronized(self)
    {
        contained = ([self _indexOfPortLocked:aPort forMode:mode] != NSNotFound);
    }
    return contained;
}

- (void)_portInvalidated:(NSNotification *)notif
{
    NSPort *aPort = [notif object];
    if (aPort == nil)
        return;

    [aPort retain];
    @synchronized(self)
    {
        for (NSUInteger i = [_info count]; i > 0; i--)
        {
            _NSRunLoopInfo *info = [_info objectAtIndex:i - 1];
            if (info.port == aPort)
                [_info removeObjectAtIndex:i - 1];
        }
        while ([_ports countForObject:aPort] > 0)
            [_ports removeObject:aPort];
    }
    // CFMachPort/CFSocket invalidate their CF sources right after posting this notification; custom non-CF subclasses must remove theirs in -invalidate.
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
    [aPort release];
}

- (void) _addPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (aPort == nil || mode == nil)
        return;

    BOOL shouldSchedule = NO;
    BOOL firstForPort = NO;
    _NSRunLoopInfo *entry = nil;
    @synchronized(self)
    {
        if ([self _indexOfPortLocked:aPort forMode:mode] == NSNotFound)
        {
            entry = [[_NSRunLoopInfo alloc] init];
            @try {
                entry.port = aPort;
                entry.mode = mode;
            } @catch (id exc) {
                [entry release];
                @throw;
            }
            firstForPort = ([_ports countForObject:aPort] == 0);
            [_info addObject:entry];
            [_ports addObject:aPort];
            shouldSchedule = YES;
        }
    }
    if (!shouldSchedule)
        return;

    @try {
        if (firstForPort)
        {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_portInvalidated:) name:NSPortDidBecomeInvalidNotification object:aPort];
            BOOL entryPresent;
            BOOL stillPresent;
            @synchronized(self)
            {
                entryPresent = ([_info indexOfObjectIdenticalTo:entry] != NSNotFound);
                stillPresent = ([_ports countForObject:aPort] > 0);
            }
            if (!stillPresent)
                [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
            if (!entryPresent)
            {
                [entry release];
                return;
            }
        }

        [aPort scheduleInRunLoop:self forMode:mode];
    } @catch (id exc) {
        BOOL removeObs = NO;
        @synchronized(self)
        {
            NSUInteger idx = [_info indexOfObjectIdenticalTo:entry];
            if (idx != NSNotFound)
            {
                [_info removeObjectAtIndex:idx];
                [_ports removeObject:aPort];
                removeObs = ([_ports countForObject:aPort] == 0);
            }
        }
        if (removeObs)
            [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
        [entry release];
        @throw;
    }
    [entry release];
}

- (void) addPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return;
    }

    if (aPort == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"port cannot be nil"];
        return;
    }

    mode = NSNormalizeRunLoopMode(mode);
    [self _addPort:aPort forMode:mode];
}

- (void) _removePort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (aPort == nil || mode == nil)
        return;

    BOOL found = NO;
    BOOL lastForPort = NO;
    @synchronized(self)
    {
        NSUInteger idx = [self _indexOfPortLocked:aPort forMode:mode];
        if (idx != NSNotFound)
        {
            [aPort retain];
            [_info removeObjectAtIndex:idx];
            [_ports removeObject:aPort];
            lastForPort = ([_ports countForObject:aPort] == 0);
            found = YES;
        }
    }
    if (found)
    {
        if (lastForPort)
            [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
        @try {
            [aPort removeFromRunLoop:self forMode:mode];
        } @finally {
            [aPort release];
        }
    }
}

- (void) removePort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return;
    }

    mode = NSNormalizeRunLoopMode(mode);
    [self _removePort:aPort forMode:mode];
}

- (NSDate *) limitDateForMode: (NSRunLoopMode) mode
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return nil;
    }

    if (CFRunLoopGetCurrent() != _rl) // Tsk tsk... sweeping errors under the rug?
    {
        return nil;
    }

    mode = NSNormalizeRunLoopMode(mode);

    CFRunLoopRunInMode((CFStringRef)mode, 0, true);
    if (_CFRunLoopFinished(_rl, (CFStringRef)mode))
    {
        return nil;
    }

    CFAbsoluteTime t = CFRunLoopGetNextTimerFireDate(_rl, (CFStringRef)mode);
    // CFRunLoopGetNextTimerFireDate returns 0.0 when no timers exist (sentinel).
    if (t == 0.0)
    {
        return [NSDate distantFuture];
    }

    return [NSDate dateWithTimeIntervalSinceReferenceDate:t];
}

- (void) acceptInputForMode: (NSRunLoopMode) mode beforeDate: (NSDate *) limitDate
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return;
    }

    if (CFRunLoopGetCurrent() != _rl)
    {
        return;
    }

    mode = NSNormalizeRunLoopMode(mode);
    CFTimeInterval t = [limitDate timeIntervalSinceNow];
    CFRunLoopRunInMode((CFStringRef)mode, t, true);
}


@end

@implementation NSRunLoop (NSRunLoopConveniences)

- (void)run
{
    BOOL moreWork = YES;
    do {
        moreWork = [self runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]];
    } while (moreWork);

}

- (void)runUntilDate:(NSDate *)limitDate
{
    if (limitDate == nil)
        return;

    NSDate *date = [limitDate retain];
    @try {
        CFAbsoluteTime limit = [date timeIntervalSinceReferenceDate];
        BOOL moreWork = YES;
        while (CFAbsoluteTimeGetCurrent() < limit && moreWork)
        {
            moreWork = [self runMode:NSDefaultRunLoopMode beforeDate:date];
        }
    } @finally {
        [date release];
    }
}

- (BOOL) runMode: (NSRunLoopMode) mode beforeDate: (NSDate *) limitDate
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return NO;
    }

    if (CFRunLoopGetCurrent() != _rl)
    {
        return NO;
    }

    mode = NSNormalizeRunLoopMode(mode);

    if (_CFRunLoopFinished(_rl, (CFStringRef) mode))
    {
        return NO;
    }

    CFTimeInterval t = [limitDate timeIntervalSinceNow];

    SInt32 result;
    NS_AUTORELEASEPOOL_BEGIN
        result = CFRunLoopRunInMode((CFStringRef)mode, t, true);
    NS_AUTORELEASEPOOL_END

    return result != kCFRunLoopRunFinished;
}

@end

/*
 1) These methods mutate in a thread safe manner; it seems that they are synchronized to the array of performer timers.
 2) There is no class that contains the performer (it appears to be just a struct)
 3) There looks to be exception swallowing here too; perhaps it is handled somehow?
 4) delayed performers and timed performers do not contend on each other
 */

// A request fires once. It leaves its run loop's list and is invalidated before the selector runs, so a selector that
// reschedules or cancels itself behaves. CF holds a reference to `info` for the duration of the callout.
static void __NSFireDelayedPerform(CFRunLoopTimerRef timer, void *info)
{
    NSDelayedPerformer *performer = (NSDelayedPerformer *)info;
    NSMutableArray *list = performer->allTimers;
    @synchronized(list) {
        NSUInteger idx = [list indexOfObjectIdenticalTo:(id)timer];
        if (idx != NSNotFound)
            [list removeObjectAtIndex:idx];
    }
    CFRunLoopTimerInvalidate(timer);
    NS_AUTORELEASEPOOL_BEGIN
        [performer->object performSelector:performer->selector withObject:performer->argument];
    NS_AUTORELEASEPOOL_END
}

static void NSDelayedPerformerSchedule(NSRunLoop *rl, NSMutableArray *list, id target, SEL selector, id argument, CFAbsoluteTime fireDate, CFIndex order, NSArray<NSRunLoopMode> *modes)
{
    if (rl == nil || list == nil || [modes count] == 0)
        return;

    CFRunLoopRef loop = [rl getCFRunLoop];
    if (loop == NULL)
        return;

    NSDelayedPerformer *performer = malloc(sizeof(NSDelayedPerformer));
    if (performer == NULL)
        return;

    performer->object = [target retain];
    performer->selector = selector;
    performer->argument = [argument retain];
    performer->retainCount = 1;
    performer->allTimers = [list retain];

    CFRunLoopTimerContext ctx = {
        .version = 0,
        .info = performer,
        .retain = &NSDelayedPerformerRetain,
        .release = &NSDelayedPerformerRelease,
        .copyDescription = &NSDelayedPerformerCopyDescription
    };

    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(kCFAllocatorDefault, fireDate, 0.0, 0, order, &__NSFireDelayedPerform, &ctx);
    if (timer == NULL)
    {
        NSDelayedPerformerRelease(performer);
        return;
    }

    @try {
        @synchronized(list) {
            [list addObject:(id)timer];
            for (NSRunLoopMode mode in modes)
            {
                CFRunLoopAddTimer(loop, timer, (CFStringRef)NSNormalizeRunLoopMode(mode));
            }
        }
        if (loop != CFRunLoopGetCurrent())
            CFRunLoopWakeUp(loop);
    } @catch (id exc) {
        @synchronized(list) {
            NSUInteger idx = [list indexOfObjectIdenticalTo:(id)timer];
            if (idx != NSNotFound)
                [list removeObjectAtIndex:idx];
        }
        CFRunLoopTimerInvalidate(timer);
        NSDelayedPerformerRelease(performer);
        CFRelease(timer);
        @throw;
    }

    NSDelayedPerformerRelease(performer);
    CFRelease(timer);
}

@implementation NSObject (NSDelayedPerforming)

- (void) performSelector: (SEL) aSelector
              withObject: (id) anArgument
              afterDelay: (NSTimeInterval) delay
                 inModes: (NSArray<NSRunLoopMode> *) modes
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSDelayedPerformerSchedule(rl, rl->_perft, self, aSelector, anArgument, CFAbsoluteTimeGetCurrent() + delay, 0, modes);
}

- (void)performSelector:(SEL)aSelector withObject:(id)anArgument afterDelay:(NSTimeInterval)delay
{
    [self performSelector:aSelector withObject:anArgument afterDelay:delay inModes:NSDefaultRunLoopModesArray()];
}

+ (void)cancelPreviousPerformRequestsWithTarget:(id)aTarget selector:(SEL)aSelector object:(id)anArgument
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSDelayedPerformerMatch match = { aTarget, aSelector, anArgument, YES, YES, YES };
    NSDelayedPerformerCancel(rl->_perft, &match);
}

+ (void)cancelPreviousPerformRequestsWithTarget:(id)aTarget
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSDelayedPerformerMatch match = { aTarget, NULL, nil, NO, NO, NO };
    NSDelayedPerformerCancel(rl->_perft, &match);
}

@end

@implementation NSRunLoop (NSOrderedPerform)

- (void) performSelector: (SEL) aSelector
                  target: (id) target
                argument: (id) arg
                   order: (NSUInteger) order
                   modes: (NSArray<NSRunLoopMode> *) modes
{
    CFIndex cfOrder = (order > (NSUInteger)NSIntegerMax) ? (CFIndex)NSIntegerMax : (CFIndex)order;
    NSDelayedPerformerSchedule(self, _dperf, target, aSelector, arg, CFAbsoluteTimeGetCurrent(), cfOrder, modes);
}

- (void)cancelPerformSelector:(SEL)aSelector target:(id)target argument:(id)arg
{
    NSDelayedPerformerMatch match = { target, aSelector, arg, YES, NO, YES };
    NSDelayedPerformerCancel(_dperf, &match);
}

- (void)cancelPerformSelectorsWithTarget:(id)target
{
    NSDelayedPerformerMatch match = { target, NULL, nil, NO, NO, NO };
    NSDelayedPerformerCancel(_dperf, &match);
}

#if __BLOCKS__
- (void)performInModes:(NSArray<NSRunLoopMode> *)modes block:(void (^)(void))block
{
    if (block == nil)
        return;
    NSUInteger count = [modes count];
    if (count == 0)
        return;

    CFTypeRef cfModes = NULL;
    NSMutableArray *normalized = nil;
    if (count == 1)
    {
        cfModes = (CFTypeRef)NSNormalizeRunLoopMode([modes objectAtIndex:0]);
    }
    else
    {
        for (NSUInteger i = 0; i < count; i++)
        {
            NSRunLoopMode m = [modes objectAtIndex:i];
            NSRunLoopMode norm = NSNormalizeRunLoopMode(m);
            if (norm != m && normalized == nil)
            {
                normalized = [[NSMutableArray alloc] initWithCapacity:count];
                for (NSUInteger j = 0; j < i; j++)
                    [normalized addObject:[modes objectAtIndex:j]];
            }
            if (normalized != nil)
                [normalized addObject:norm];
        }
        cfModes = (CFTypeRef)(normalized != nil ? normalized : modes);
    }

    CFRunLoopPerformBlock(_rl, cfModes, block);
    [normalized release];
    // CFRunLoopPerformBlock does not wake a sleeping run loop, so a block queued from another thread would wait for unrelated input.
    CFRunLoopWakeUp(_rl);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)performBlock:(void (^)(void))block
{
    [self performInModes:NSDefaultRunLoopModesArray() block:block];
}
#endif /* __BLOCKS__ */

@end
