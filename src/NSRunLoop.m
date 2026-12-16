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

typedef struct {
    id object;
    SEL selector;
    id argument;
    NSArray<NSRunLoopMode> *modes;
    int retainCount;
    NSMutableArray<NSTimer*> *allTimers;
} NSDelayedPerformer;

static const void *NSDelayedPerformerRetain(const void *info)
{
    NSDelayedPerformer *performer = (NSDelayedPerformer *)info;
    performer->retainCount = OSAtomicIncrement32(&performer->retainCount);
    return performer;
}

static void NSDelayedPerformerRelease(const void *info)
{
    NSDelayedPerformer *performer = (NSDelayedPerformer *)info;
    if (OSAtomicDecrement32(&performer->retainCount) <= 0) {
        [performer->modes release];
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
    NSMutableArray *cancelled = nil;
    @synchronized(list) {
        for (NSUInteger i = [list count]; i > 0; i--)
        {
            CFRunLoopTimerRef timer = (CFRunLoopTimerRef)[list objectAtIndex:i - 1];
            CFRunLoopTimerContext ctx;
            CFRunLoopTimerGetContext(timer, &ctx);
            NSDelayedPerformer *performer = (NSDelayedPerformer *)ctx.info;
            if (performer != NULL && NSDelayedPerformerMatches(match, performer))
            {
                if (cancelled == nil)
                    cancelled = [[NSMutableArray alloc] init];
                [cancelled addObject:(id)timer];
                [list removeObjectAtIndex:i - 1];
            }
        }
    }
    for (id timer in cancelled)
        CFRunLoopTimerInvalidate((CFRunLoopTimerRef)timer);
    [cancelled release];
}

@interface _NSRunLoopInfo : NSObject
@property (nonatomic, retain) NSPort *port;
@property (nonatomic, copy) NSRunLoopMode mode;
@end

@implementation _NSRunLoopInfo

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
    rl->_rl = loop;
    rl->_dperf = [[NSMutableArray alloc] init];
    rl->_perft = [[NSMutableArray alloc] init];
    rl->_info = [[NSMutableArray alloc] init];
    rl->_ports = [[NSCountedSet alloc] init];
    return rl;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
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

    if ([mode isEqual:@"NSDefaultRunLoopMode"]) // Forgives mistakes of old APIs
    {
        mode = NSDefaultRunLoopMode;
    }

    CFRunLoopAddTimer(_rl, (CFRunLoopTimerRef)timer, (CFStringRef)mode);
}

#if __BLOCKS__
- (void)_enumerateInfoPairsWithBlock:(BOOL(^)(_NSRunLoopInfo *info))block
{
    // this probably could be done via a faster storage tactic; however it is a NSMutableArray backing so we are somewhat limited
    for (_NSRunLoopInfo *info in _info)
    {
        if (block(info))
        {
            break;
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (BOOL) _containsPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    __block BOOL contained = NO;
    @synchronized(self)
    {
        [self _enumerateInfoPairsWithBlock:^(_NSRunLoopInfo *info){
            contained = (info.port == aPort && [mode isEqualToString:info.mode]);
            return contained;
        }];
    }
    return contained;
}
#else
- (BOOL) _containsPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    BOOL contained = NO;
    @synchronized(self)
    {
        for (_NSRunLoopInfo *info in _info)
        {
            contained = (info.port == aPort && [mode isEqualToString:info.mode]);
            if (contained)
                break;
        }
    }
    return contained;
}
#endif /* __BLOCKS__ */

- (void)_portInvalidated:(NSNotification *)notif
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:[notif object]];
}

- (void) _addPort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    @synchronized(self)
    {
        BOOL scheduled = [self _containsPort:aPort forMode:mode];
        [_ports addObject:aPort];
        if (!scheduled)
        {
            [aPort scheduleInRunLoop:self forMode:mode];
        }
    }
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_portInvalidated:) name:NSPortDidBecomeInvalidNotification object:aPort];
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

    if ([mode isEqual:@"NSDefaultRunLoopMode"])
    {
        mode = NSDefaultRunLoopMode;
    }

    [self _addPort:aPort forMode:mode];
}

#if __BLOCKS__
- (void) _removePort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    @synchronized(self)
    {
        __block _NSRunLoopInfo *found = nil;
        [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
        [self _enumerateInfoPairsWithBlock:^(_NSRunLoopInfo *info){
            BOOL contained = (info.port == aPort && [mode isEqualToString:info.mode]);
            if (contained)
            {
                found = info;
            }
            return contained;
        }];
        [_info removeObject:found];
    }
}
#else
- (void) _removePort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    @synchronized(self)
    {
        _NSRunLoopInfo *found = nil;
        [[NSNotificationCenter defaultCenter] removeObserver:self name:NSPortDidBecomeInvalidNotification object:aPort];
        for (_NSRunLoopInfo *info in _info)
        {
            if (info.port == aPort && [mode isEqualToString:info.mode])
            {
                found = info;
                break;
            }
        }
        [_info removeObject:found];
    }
}
#endif /* __BLOCKS__ */

- (void) removePort: (NSPort *) aPort forMode: (NSRunLoopMode) mode
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return;
    }

    if ([mode isEqual:@"NSDefaultRunLoopMode"])
    {
        mode = NSDefaultRunLoopMode;
    }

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

    if ([mode isEqual:@"NSDefaultRunLoopMode"])
    {
        mode = NSDefaultRunLoopMode;
    }

    CFRunLoopRunInMode((CFStringRef)mode, 0, true);
    if (_CFRunLoopFinished(_rl, (CFStringRef)mode))
    {
        return nil;
    }

    CFAbsoluteTime t = CFRunLoopGetNextTimerFireDate(_rl, (CFStringRef)mode);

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

    if ([mode isEqual:@"NSDefaultRunLoopMode"])
    {
        mode = NSDefaultRunLoopMode;
    }

    CFRunLoopRunInMode((CFStringRef)mode, [limitDate timeIntervalSinceReferenceDate], true);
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
    NSDate *date = [limitDate retain];
    BOOL moreWork = YES;
    while (CFAbsoluteTimeGetCurrent() < [date timeIntervalSinceReferenceDate] && moreWork)
    {
        moreWork = [self runMode:NSDefaultRunLoopMode beforeDate:date];
    }
    [date release];
}

- (BOOL) runMode: (NSRunLoopMode) mode beforeDate: (NSDate *) limitDate
{
    if (mode == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Mode cannot be nil"];
        return NO;
    }

    if ([mode isEqual:@"NSDefaultRunLoopMode"])
    {
        mode = NSDefaultRunLoopMode;
    }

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

@implementation NSObject (NSDelayedPerforming)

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

- (void) performSelector: (SEL) aSelector
              withObject: (id) anArgument
              afterDelay: (NSTimeInterval) delay
                 inModes: (NSArray<NSRunLoopMode> *) modes
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    CFRunLoopRef loop = [rl getCFRunLoop];

    NSDelayedPerformer *performer = malloc(sizeof(NSDelayedPerformer));
    performer->object = [self retain];
    performer->selector = aSelector;
    performer->argument = [anArgument retain];
    performer->modes = [modes copy];
    performer->retainCount = 1;
    performer->allTimers = [rl->_perft retain];

    CFRunLoopTimerContext ctx = {
        0,
        performer,
        &NSDelayedPerformerRetain,
        &NSDelayedPerformerRelease,
        &NSDelayedPerformerCopyDescription
    };

    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + delay, 0, 0, 0, &__NSFireDelayedPerform, &ctx);

    @synchronized(rl->_perft) {
        [rl->_perft addObject:(id)timer];
        for (NSString *mode in modes)
        {
            CFRunLoopAddTimer(loop, timer, (CFStringRef)mode);
        }
    }
    NSDelayedPerformerRelease(performer);
    CFRelease(timer);
}

- (void)performSelector:(SEL)aSelector withObject:(id)anArgument afterDelay:(NSTimeInterval)delay
{
    [self performSelector:aSelector withObject:anArgument afterDelay:delay inModes:[NSArray arrayWithObjects:(id[]){ NSDefaultRunLoopMode } count:1]];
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
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    CFRunLoopRef loop = [rl getCFRunLoop];

    NSDelayedPerformer *performer = malloc(sizeof(NSDelayedPerformer));
    performer->object = [target retain];
    performer->selector = aSelector;
    performer->argument = [arg retain];
    performer->modes = [modes copy];
    performer->retainCount = 1;
    performer->allTimers = [rl->_dperf retain];

    CFRunLoopTimerContext ctx = {
        .version = 0,
        .info = performer,
        .retain = &NSDelayedPerformerRetain,
        .release = &NSDelayedPerformerRelease,
        .copyDescription = &NSDelayedPerformerCopyDescription
    };

    CFRunLoopTimerRef timer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent(), 0.0, 0, order, &__NSFireDelayedPerform, &ctx);

    @synchronized(rl->_dperf) {
        [rl->_dperf addObject:(id)timer];
        for (NSString *mode in modes)
        {
            CFRunLoopAddTimer(loop, timer, (CFStringRef)mode);
        }
    }
    NSDelayedPerformerRelease(performer);
    CFRelease(timer);
}

- (void)cancelPerformSelector:(SEL)aSelector target:(id)target argument:(id)arg
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSDelayedPerformerMatch match = { target, aSelector, arg, YES, NO, YES };
    NSDelayedPerformerCancel(rl->_dperf, &match);
}

- (void)cancelPerformSelectorsWithTarget:(id)target
{
    NSRunLoop *rl = [NSRunLoop currentRunLoop];
    NSDelayedPerformerMatch match = { target, NULL, nil, NO, NO, NO };
    NSDelayedPerformerCancel(rl->_dperf, &match);
}

#if __BLOCKS__
- (void)performInModes:(NSArray<NSRunLoopMode> *)modes block:(void (^)(void))block
{
    CFRunLoopPerformBlock(_rl, (CFArrayRef)modes, block);
    // CFRunLoopPerformBlock does not wake a sleeping run loop, so a block queued from another thread would wait for unrelated input.
    CFRunLoopWakeUp(_rl);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)performBlock:(void (^)(void))block
{
    [self performInModes:[NSArray arrayWithObjects:(id[]){ NSDefaultRunLoopMode } count:1] block:block];
}
#endif /* __BLOCKS__ */

@end
