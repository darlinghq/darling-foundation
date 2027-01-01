// Regression tests for NSNotificationQueue:
// - posts to the queue's configured NSNotificationCenter (not hardcoded defaultCenter)
// - removes ALL matching queued notifications on dequeue/coalesce
// - removes entry and detaches one-shot observer before posting (reentrancy & throw-unwind safe)
// - respects per-notification run-loop modes and NSRunLoopCommonModes FIFO ordering
// - still posts what is pending after the queue is released
// - frees what is pending when its thread exits
// - posts what a handler enqueues in a later run-loop callout, not in the one that is running
// Compiled with -fno-objc-arc and without Blocks.

#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

static int g_failures = 0;

static void expect(BOOL cond, const char *what)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", what);
        g_failures++;
    }
}

static void noopTimerCallback(CFRunLoopTimerRef timer, void *info)
{
    (void)timer;
    (void)info;
}

@interface RecordingObserver : NSObject {
    NSMutableArray *_received;
    BOOL _throwOnFirst;
    BOOL _threw;
    BOOL _pumpRunLoopOnReceive;
    int _pumped;
    NSUInteger _countAfterNestedPump;
    NSNotificationQueue *_queueToRelease;
}
- (NSArray *)received;
- (void)reset;
- (void)setThrowOnFirst:(BOOL)flag;
- (void)setPumpRunLoopOnReceive:(BOOL)flag;
- (NSUInteger)countAfterNestedPump;
- (void)setQueueToRelease:(NSNotificationQueue *)q;
- (void)onNote:(NSNotification *)note;
@end

@implementation RecordingObserver

- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _received = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_received release];
    [super dealloc];
}

- (NSArray *)received { return _received; }

- (void)reset
{
    [_received removeAllObjects];
    _threw = NO;
    _pumped = 0;
    _countAfterNestedPump = 0;
}

- (void)setThrowOnFirst:(BOOL)flag { _throwOnFirst = flag; }
- (void)setPumpRunLoopOnReceive:(BOOL)flag { _pumpRunLoopOnReceive = flag; }
- (NSUInteger)countAfterNestedPump { return _countAfterNestedPump; }
- (void)setQueueToRelease:(NSNotificationQueue *)q { _queueToRelease = q; }

- (void)onNote:(NSNotification *)note
{
    id tag = [[note userInfo] objectForKey:@"tag"];
    [_received addObject:(tag != nil ? tag : [note name])];

    if (_queueToRelease != nil)
    {
        NSNotificationQueue *toDrop = _queueToRelease;
        _queueToRelease = nil;
        [toDrop release];
    }

    if (_throwOnFirst && !_threw)
    {
        _threw = YES;
        [NSException raise:@"TestQueueException" format:@"observer threw"];
    }

    if (_pumpRunLoopOnReceive && _pumped == 0)
    {
        _pumped++;
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, false);
        _countAfterNestedPump = [_received count];
    }
}

@end

static int g_callout = 0;

static void countCallout(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *info)
{
    (void)observer;
    (void)activity;
    (void)info;
    g_callout++;
}

// Enqueues its notification again from the handler, up to a limit so that a failure cannot hang.
@interface Repeater : NSObject {
@public
    NSNotificationQueue *_queue;
    NSPostingStyle _style;
    int _posts;
    int _lastCallout;
    int _sameCallout;
}
- (void)onNote:(NSNotification *)note;
@end

@implementation Repeater
- (void)onNote:(NSNotification *)note
{
    if (_posts > 0 && _lastCallout == g_callout)
    {
        _sameCallout++;
    }
    _lastCallout = g_callout;
    if (++_posts < 20)
    {
        [_queue enqueueNotification:note postingStyle:_style];
    }
}
@end

@interface DeallocTrackedSender : NSObject {
    int *_deallocCount;
}
- (id)initWithDeallocCount:(int *)count;
@end

@implementation DeallocTrackedSender
- (id)initWithDeallocCount:(int *)count
{
    self = [super init];
    if (self != nil)
    {
        _deallocCount = count;
    }
    return self;
}
- (void)dealloc
{
    if (_deallocCount != NULL)
    {
        (*_deallocCount)++;
    }
    [super dealloc];
}
@end

static NSNotification *makeNote(NSString *name, id sender, NSString *tag)
{
    return [NSNotification notificationWithName:name
                                         object:sender
                                       userInfo:[NSDictionary dictionaryWithObject:tag forKey:@"tag"]];
}

struct pendingThread {
    int *deallocCount;
    BOOL useDefaultQueue;
};

// Enqueues and returns without ever running its run loop.
static void *enqueueAndExit(void *context)
{
    const struct pendingThread *args = context;
    @autoreleasepool {
        NSNotificationQueue *queue = args->useDefaultQueue
            ? [[NSNotificationQueue defaultQueue] retain]
            : [[NSNotificationQueue alloc] init];
        DeallocTrackedSender *sender = [[DeallocTrackedSender alloc] initWithDeallocCount:args->deallocCount];
        [queue enqueueNotification:makeNote(@"TestThreadExit", sender, @"never") postingStyle:NSPostWhenIdle];
        [sender release];
        [queue release];
    }
    return NULL;
}

int main(void)
{
    @autoreleasepool {
        NSNotificationCenter *custom = [[NSNotificationCenter alloc] init];
        NSNotificationQueue *q = [[NSNotificationQueue alloc] initWithNotificationCenter:custom];

        RecordingObserver *customObs = [[RecordingObserver alloc] init];
        RecordingObserver *defaultObs = [[RecordingObserver alloc] init];
        [custom addObserver:customObs selector:@selector(onNote:) name:@"TestCustomCenter" object:nil];
        [custom addObserver:customObs selector:@selector(onNote:) name:@"TestOtherName" object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:defaultObs selector:@selector(onNote:) name:@"TestCustomCenter" object:nil];

        // 1. Custom NSNotificationCenter is used for NSPostNow, NSPostASAP, and NSPostWhenIdle.
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"now")
                  postingStyle:NSPostNow
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:nil];
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"now"],
               "NSPostNow delivers to custom center");
        expect([[defaultObs received] count] == 0,
               "NSPostNow does not deliver to defaultCenter");

        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"idle")
                  postingStyle:NSPostWhenIdle
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"asap")
                  postingStyle:NSPostASAP
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:nil];
        expect([[customObs received] count] == 1, "ASAP and Idle notifications wait for run loop");

        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 3, "ASAP and Idle notifications delivered on run loop pass");
        if ([[customObs received] count] == 3)
        {
            expect([[[customObs received] objectAtIndex:1] isEqualToString:@"asap"], "NSPostASAP delivered before NSPostWhenIdle");
            expect([[[customObs received] objectAtIndex:2] isEqualToString:@"idle"], "NSPostWhenIdle delivered after NSPostASAP");
        }
        expect([[defaultObs received] count] == 0, "defaultCenter stayed empty for custom queue");

        // 2. dequeueNotificationsMatching: removes ALL matching entries across both queues,
        // and supports single-flag Name-only / Sender-only masks.
        [customObs reset];
        NSObject *senderA = [[NSObject alloc] init];
        NSObject *senderB = [[NSObject alloc] init];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"a1") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"a2") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"a3-idle") postingStyle:NSPostWhenIdle coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderB, @"b1") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestOtherName", senderA, @"other-a") postingStyle:NSPostWhenIdle coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q dequeueNotificationsMatching:[NSNotification notificationWithName:@"TestCustomCenter" object:senderA]
                           coalesceMask:NSNotificationCoalescingOnName | NSNotificationCoalescingOnSender];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 2 &&
               [[[customObs received] objectAtIndex:0] isEqualToString:@"b1"] &&
               [[[customObs received] objectAtIndex:1] isEqualToString:@"other-a"],
               "dequeueNotificationsMatching removes all matches across ASAP and Idle queues");

        [customObs reset];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"sA1") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestOtherName", senderA, @"sA2") postingStyle:NSPostWhenIdle coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderB, @"sB1") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q dequeueNotificationsMatching:[NSNotification notificationWithName:@"IgnoredName" object:senderA]
                           coalesceMask:NSNotificationCoalescingOnSender];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"sB1"],
               "Sender-only dequeue removes all notifications for matching sender");

        // 3. Cross-queue coalescing, duplicate cleanup, and empty modes safety.
        [customObs reset];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"idle-keep") postingStyle:NSPostWhenIdle coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"asap-empty")
                  postingStyle:NSPostASAP
                  coalesceMask:NSNotificationCoalescingOnName
                      forModes:[NSArray array]];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"idle-keep"],
               "empty forModes does not strip idle notifications");

        [customObs reset];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"first-asap") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"dup-asap") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderA, @"dup-idle") postingStyle:NSPostWhenIdle coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", senderB, @"coalesce-trigger")
                  postingStyle:NSPostWhenIdle
                  coalesceMask:NSNotificationCoalescingOnName
                      forModes:nil];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"first-asap"],
               "NSPostWhenIdle coalescing keeps first ASAP match and removes extra ASAP/Idle duplicates");

        // 4. Reentrant run-loop pumping delivers remaining entry inside nested pump and never redelivers popped entry.
        [customObs reset];
        [customObs setPumpRunLoopOnReceive:YES];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"reenter1") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"reenter2") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        [customObs setPumpRunLoopOnReceive:NO];
        expect([customObs countAfterNestedPump] == 2,
               "nested run-loop pump delivers remaining notification immediately without redelivering popped entry");
        expect([[customObs received] count] == 2 &&
               [[[customObs received] objectAtIndex:0] isEqualToString:@"reenter1"] &&
               [[[customObs received] objectAtIndex:1] isEqualToString:@"reenter2"],
               "reentrant run-loop pump delivers each queued notification once in order");

        // 5. Throwing observer pops the notification and does not wedge the run-loop observer.
        [customObs reset];
        [customObs setThrowOnFirst:YES];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"boom") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"afterboom") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        BOOL caught = NO;
        @try {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        } @catch (NSException *exc) {
            caught = [[exc name] isEqualToString:@"TestQueueException"];
        }
        expect(caught, "observer exception propagated");
        [customObs setThrowOnFirst:NO];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 2 &&
               [[[customObs received] objectAtIndex:0] isEqualToString:@"boom"] &&
               [[[customObs received] objectAtIndex:1] isEqualToString:@"afterboom"],
               "throwing notification was popped and subsequent notification delivered on next pass");

        // 6. Per-notification run-loop mode filtering (with active timer in custom mode) and mutable mode string copy.
        [customObs reset];
        NSMutableString *customMode = [NSMutableString stringWithString:@"TestCustomQueueMode"];
        CFRunLoopTimerRef modeTimer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 0.01, 0, 0, 0, &noopTimerCallback, NULL);
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), modeTimer, (CFStringRef)@"TestCustomQueueMode");
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"onlyCustomMode")
                  postingStyle:NSPostASAP
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:[NSArray arrayWithObject:customMode]];
        [customMode setString:@"MutatedAfterEnqueue"];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 0, "notification enqueued for custom mode does not fire in default mode");
        CFRunLoopRunInMode((CFStringRef)@"TestCustomQueueMode", 0.05, false);
        CFRunLoopTimerInvalidate(modeTimer);
        CFRelease(modeTimer);
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"onlyCustomMode"],
               "notification enqueued for custom mode fires when custom mode runs despite caller mutating mode string");

        // 7. Interleaved NSDefaultRunLoopMode and NSRunLoopCommonModes preserve FIFO order (including mutable common mode string).
        [customObs reset];
        NSMutableString *mutableCommon = [NSMutableString stringWithString:(NSString *)kCFRunLoopCommonModes];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"n1-def") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"n2-common") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:[NSArray arrayWithObject:mutableCommon]];
        [q enqueueNotification:makeNote(@"TestCustomCenter", nil, @"n3-def") postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        expect([[customObs received] count] == 3 &&
               [[[customObs received] objectAtIndex:0] isEqualToString:@"n1-def"] &&
               [[[customObs received] objectAtIndex:1] isEqualToString:@"n2-common"] &&
               [[[customObs received] objectAtIndex:2] isEqualToString:@"n3-def"],
               "interleaved default and common-mode notifications drain in strict FIFO order");

        // 8. A released queue still posts what is pending and then lets go of the sender,
        // and NSPostNow survives releasing the queue (and its only reference to a custom center) inside observer.
        [customObs reset];
        int senderDeallocs = 0;
        @autoreleasepool {
            NSNotificationQueue *tempQ = [[NSNotificationQueue alloc] initWithNotificationCenter:custom];
            DeallocTrackedSender *tracked = [[DeallocTrackedSender alloc] initWithDeallocCount:&senderDeallocs];
            [tempQ enqueueNotification:makeNote(@"TestCustomCenter", tracked, @"orphan")
                          postingStyle:NSPostWhenIdle
                          coalesceMask:NSNotificationNoCoalescing
                              forModes:nil];
            [tracked release];
            [tempQ release];
        }
        expect(senderDeallocs == 0, "a pending notification keeps its sender");
        @autoreleasepool {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, false);
        }
        expect([[customObs received] count] == 1, "a released queue still posts its pending notification");
        expect(senderDeallocs == 1, "the sender is released after the post");

        [customObs reset];
        NSNotificationCenter *ephemeralCenter = [[NSNotificationCenter alloc] init];
        [ephemeralCenter addObserver:customObs selector:@selector(onNote:) name:@"TestEphemeral" object:nil];
        NSNotificationQueue *ephemeralQ = [[NSNotificationQueue alloc] initWithNotificationCenter:ephemeralCenter];
        [ephemeralCenter release];
        [customObs setQueueToRelease:ephemeralQ];
        [ephemeralQ enqueueNotification:makeNote(@"TestEphemeral", nil, @"survive-dealloc")
                           postingStyle:NSPostNow
                           coalesceMask:NSNotificationNoCoalescing
                               forModes:nil];
        expect([[customObs received] count] == 1 && [[[customObs received] objectAtIndex:0] isEqualToString:@"survive-dealloc"],
               "NSPostNow survives queue and custom center deallocation inside observer");

        // 9. Nil notification is safely ignored.
        [q enqueueNotification:nil postingStyle:NSPostNow coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q enqueueNotification:nil postingStyle:NSPostASAP coalesceMask:NSNotificationNoCoalescing forModes:nil];
        [q dequeueNotificationsMatching:nil coalesceMask:NSNotificationCoalescingOnName];

        // 10. A handler that enqueues its own notification again gets one post per callout, and the run
        // loop is woken for the next one.
        CFRunLoopObserverRef calloutCounter = CFRunLoopObserverCreate(kCFAllocatorDefault, kCFRunLoopAllActivities,
                                                                      true, -1000, &countCallout, NULL);
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), calloutCounter, kCFRunLoopDefaultMode);
        // Only keeps the mode from being empty; it does not fire during the test.
        CFRunLoopTimerRef farTimer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 100, 0, 0, 0, &noopTimerCallback, NULL);
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), farTimer, kCFRunLoopDefaultMode);
        const NSPostingStyle styles[] = { NSPostWhenIdle, NSPostASAP };
        for (int i = 0; i < 2; i++)
        {
            const char *style = styles[i] == NSPostWhenIdle ? "idle" : "ASAP";
            Repeater *repeater = [[Repeater alloc] init];
            repeater->_queue = q;
            repeater->_style = styles[i];
            [custom addObserver:repeater selector:@selector(onNote:) name:@"TestRepeat" object:nil];
            [q enqueueNotification:[NSNotification notificationWithName:@"TestRepeat" object:nil] postingStyle:styles[i]];
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1.0, false);
            printf("%s: %d posts, %d in a callout that had posted before\n", style, repeater->_posts, repeater->_sameCallout);
            expect(repeater->_sameCallout == 0, "a re-enqueued notification waits for a later callout");
            expect(repeater->_posts == 20, "the run loop is woken until every re-enqueued notification is posted");
            [custom removeObserver:repeater];
            [repeater release];
        }
        CFRunLoopTimerInvalidate(farTimer);
        CFRelease(farTimer);
        CFRunLoopObserverInvalidate(calloutCounter);
        CFRelease(calloutCounter);

        // 11. A thread that exits with a notification pending frees it, with the default queue and with a
        // queue its caller has already released.
        for (int i = 0; i < 2; i++)
        {
            int exitDeallocs = 0;
            struct pendingThread args = { &exitDeallocs, i == 0 };
            pthread_t thread;
            BOOL started = pthread_create(&thread, NULL, &enqueueAndExit, &args) == 0;
            expect(started && pthread_join(thread, NULL) == 0, "the enqueuing thread ran");
            expect(exitDeallocs == 1, i == 0
                   ? "thread exit frees what is pending on the default queue"
                   : "thread exit frees what is pending on a released queue");
        }

        [senderA release];
        [senderB release];
        [custom removeObserver:customObs];
        [[NSNotificationCenter defaultCenter] removeObserver:defaultObs];
        [customObs release];
        [defaultObs release];
        [q release];
        [custom release];
    }

    if (g_failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    fprintf(stderr, "FAILED: %d checks\n", g_failures);
    return 1;
}
