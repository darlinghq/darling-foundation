// Copyright (C) 2027 Lubos Dolezel
//
// Guest test: how changes travel up a tree of NSProgress objects. Observers and handlers run without a lock, in the order
// that macOS 10.14.4, 26.7.3 and 27.3 have, and many threads can work on one tree. The quirks are marked.
#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <unistd.h>

#define NEAR(a, b) (fabs((a) - (b)) < 1e-9)

static NSProgress *discrete(int64_t total) { return [NSProgress discreteProgressWithTotalUnitCount:total]; }

// YES if the block ends on another thread while this one waits
static BOOL runsElsewhere(void (^block)(void))
{
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        block();
        dispatch_semaphore_signal(done);
    });
    BOOL ran = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;
    if (ran)
        dispatch_release(done);
    return ran;
}

@interface Recorder : NSObject {
@public
    NSMutableArray *events;
    NSProgress *child, *parent;
}
@end

@implementation Recorder
- (id)init { if ((self = [super init])) events = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [events release]; [super dealloc]; }
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    NSString *event = [NSString stringWithFormat:@"%s %@ %g", (const char *)context, key,
                                                 [[change objectForKey:NSKeyValueChangeNewKey] doubleValue]];
    if (object == child && parent != nil)
        event = [event stringByAppendingFormat:@" (parent %g)", [parent fractionCompleted]];
    @synchronized(events) { [events addObject:event]; }
}
- (void)expect:(NSArray *)expected line:(int)line
{
    if (![events isEqual:expected]) {
        NSLog(@"line %d: %@", line, events);
        abort();
    }
    [events removeAllObjects];
}
@end
#define EXPECT(recorder, ...) [recorder expect:[NSArray arrayWithObjects:__VA_ARGS__, nil] line:__LINE__]

static NSArray *keys(void)
{
    return [NSArray arrayWithObjects:@"completedUnitCount", @"totalUnitCount", @"fractionCompleted", @"finished", @"indeterminate", nil];
}

static void watch(NSProgress *progress, Recorder *recorder, const char *name)
{
    for (NSString *key in keys())
        [progress addObserver:recorder forKeyPath:key options:NSKeyValueObservingOptionNew context:(void *)name];
}

static void unwatch(NSProgress *progress, Recorder *recorder)
{
    for (NSString *key in keys())
        [progress removeObserver:recorder forKeyPath:key];
}

// quirk: a progress has told its observers before the one above it changes
static void checkOrder(void)
{
    NSProgress *root = discrete(10), *parent = discrete(10), *child = discrete(2);
    Recorder *recorder = [[[Recorder alloc] init] autorelease];
    recorder->child = child;
    recorder->parent = parent;
    [root addChild:parent withPendingUnitCount:5];
    watch(child, recorder, "child");
    watch(parent, recorder, "parent");
    watch(root, recorder, "root");

    [parent addChild:child withPendingUnitCount:4];
    assert([recorder->events count] == 0);
    [child setCompletedUnitCount:0];
    [child setTotalUnitCount:2];
    assert([recorder->events count] == 0);

    [child setCompletedUnitCount:1];
    EXPECT(recorder, @"child completedUnitCount 1 (parent 0)", @"child fractionCompleted 0.5 (parent 0)",
           @"parent fractionCompleted 0.2", @"root fractionCompleted 0.1");
    [child setTotalUnitCount:4];
    EXPECT(recorder, @"child totalUnitCount 4 (parent 0.2)", @"child fractionCompleted 0.25 (parent 0.2)",
           @"parent fractionCompleted 0.1", @"root fractionCompleted 0.05");
    [child setCompletedUnitCount:4];
    EXPECT(recorder, @"child finished 1 (parent 0.1)", @"child completedUnitCount 4 (parent 0.1)",
           @"child fractionCompleted 1 (parent 0.1)", @"parent completedUnitCount 4", @"parent fractionCompleted 0.4",
           @"root fractionCompleted 0.2");
    [parent setTotalUnitCount:-1];
    EXPECT(recorder, @"parent totalUnitCount -1", @"parent fractionCompleted 0", @"parent indeterminate 1",
           @"root fractionCompleted 0");
    unwatch(child, recorder);
    unwatch(parent, recorder);
    unwatch(root, recorder);

    // A child that has done something already, and one that is finished
    parent = discrete(10);
    watch(parent, recorder, "parent");
    child = discrete(2);
    [child setCompletedUnitCount:1];
    [parent addChild:child withPendingUnitCount:4];
    EXPECT(recorder, @"parent fractionCompleted 0.2");
    child = discrete(2);
    [child setCompletedUnitCount:2];
    [parent addChild:child withPendingUnitCount:4];
    EXPECT(recorder, @"parent completedUnitCount 4", @"parent fractionCompleted 0.6");

    // A child made while the parent is current, and a parent that gets none
    [parent becomeCurrentWithPendingUnitCount:1];
    child = [NSProgress progressWithTotalUnitCount:2];
    [parent resignCurrent];
    assert([recorder->events count] == 0);
    [child setCompletedUnitCount:2];
    EXPECT(recorder, @"parent completedUnitCount 5", @"parent fractionCompleted 0.7");
    [parent becomeCurrentWithPendingUnitCount:1];
    [parent resignCurrent];
    EXPECT(recorder, @"parent completedUnitCount 6", @"parent fractionCompleted 0.8");

    // The last child finishes the parent.
    child = discrete(1);
    [parent addChild:child withPendingUnitCount:4];
    [child setCompletedUnitCount:1];
    EXPECT(recorder, @"parent finished 1", @"parent completedUnitCount 10", @"parent fractionCompleted 1.2");
    unwatch(parent, recorder);
}

// In each notification, another thread changes a sibling and reads the tree.
@interface WaitingObserver : NSObject {
@public
    NSProgress *root, *parent, *child, *sibling;
    BOOL held, busy;
}
@end

@implementation WaitingObserver
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    // The change of the sibling is notified too, on the other thread.
    if (held || busy)
        return;
    busy = YES;
    held = !runsElsewhere(^{
        [sibling setCompletedUnitCount:[sibling completedUnitCount] + 1];
        (void)[child fractionCompleted];
        (void)[parent userInfo];
        (void)[root fractionCompleted];
    });
    busy = NO;
}
@end

static void checkWaiting(void)
{
    WaitingObserver *observer = [[[WaitingObserver alloc] init] autorelease];
    NSProgress *root = discrete(10), *parent = discrete(20), *child = discrete(2), *sibling = discrete(1000);
    observer->root = root;
    observer->parent = parent;
    observer->child = child;
    observer->sibling = sibling;
    [root addChild:parent withPendingUnitCount:10];
    [parent addChild:sibling withPendingUnitCount:10];
    NSArray *watched = [NSArray arrayWithObjects:root, parent, child, nil];
    NSArray *watchedKeys = [NSArray arrayWithObjects:@"fractionCompleted", @"completedUnitCount", @"totalUnitCount", @"paused",
                                                     @"cancelled", @"userInfo", @"kind", @"localizedDescription", nil];
    void (^step)(const char *, void (^)(void)) = ^(const char *name, void (^change)(void)) {
        for (NSProgress *progress in watched) {
            for (NSString *key in watchedKeys)
                [progress addObserver:observer forKeyPath:key options:0 context:NULL];
            change();
            for (NSString *key in watchedKeys)
                [progress removeObserver:observer forKeyPath:key];
            if (observer->held) {
                NSLog(@"%s: an observer runs with a lock held", name);
                abort();
            }
        }
    };
    [parent addChild:child withPendingUnitCount:4];
    __block int value = 2;
    step("total", ^{ [child setTotalUnitCount:++value]; });
    step("completed", ^{ [child setCompletedUnitCount:[child completedUnitCount] ? 0 : 1]; });
    step("user info", ^{ [parent setUserInfoObject:[NSNumber numberWithInt:++value] forKey:NSProgressThroughputKey]; });
    step("kind", ^{ [parent setKind:[parent kind] ? nil : NSProgressKindFile]; });
    step("description", ^{ [parent setLocalizedDescription:@"text"]; });
    step("resign", ^{ [parent becomeCurrentWithPendingUnitCount:1]; [parent resignCurrent]; });
    step("finish", ^{ [child setCompletedUnitCount:[child totalUnitCount]]; });
    step("add", ^{
        NSProgress *late = discrete(2);
        [late setCompletedUnitCount:1];
        [parent addChild:late withPendingUnitCount:1];
    });
#ifdef DARLING
    // macOS keeps the lock of the parent while it pauses a child, and such an observer hangs there.
    step("pause", ^{ [root pause]; });
    step("resume", ^{ [root resume]; });
    step("cancel", ^{ [root cancel]; });
    assert([root isCancelled] && [parent isCancelled] && [sibling isCancelled]);
#endif
}

@interface CountingProgress : NSProgress {
@public
    int calls;
}
@end

@implementation CountingProgress
- (void)setCompletedUnitCount:(int64_t)count
{
    calls++;
    [super setCompletedUnitCount:count];
}
@end

// quirk: the units of children and of -resignCurrent do not go through the setter of a subclass
static void checkSubclass(void)
{
    CountingProgress *progress = [[[CountingProgress alloc] initWithParent:nil userInfo:nil] autorelease];
    [progress setTotalUnitCount:10];
    [progress becomeCurrentWithPendingUnitCount:2];
    [progress resignCurrent];
    NSProgress *child = discrete(1);
    [progress addChild:child withPendingUnitCount:3];
    [child setCompletedUnitCount:1];
    assert(progress->calls == 0 && [progress completedUnitCount] == 5);
}

static void checkHandlers(void)
{
    NSProgress *parent = discrete(2), *child = discrete(2);
    __block int ran = 0;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    void (^handler)(void) = ^{
        if (runsElsewhere(^{ [child setCompletedUnitCount:1]; (void)[parent fractionCompleted]; }))
            __sync_fetch_and_add(&ran, 1);
        dispatch_semaphore_signal(done);
    };
    for (NSProgress *progress in [NSArray arrayWithObjects:parent, child, nil]) {
        [progress setCancellationHandler:handler];
        [progress setPausingHandler:handler];
        [progress setResumingHandler:handler];
    }
    [parent addChild:child withPendingUnitCount:1];
    [parent pause];
    assert([child isPaused]);
    [parent resume];
    assert(![child isPaused]);
    [parent cancel];
    assert([child isCancelled]);
    for (int i = 0; i < 6; i++)
        assert(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
    usleep(50000);
    assert(ran == 6);

    // A child added later, and a handler set later
    NSProgress *late = discrete(1);
    [parent addChild:late withPendingUnitCount:1];
    assert([late isCancelled]);
    [late setCancellationHandler:handler];
    assert(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
}

@interface LastValue : NSObject {
@public
    int finished, notifications;
}
@end

@implementation LastValue
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    __sync_fetch_and_add(&notifications, 1);
    if ([key isEqualToString:@"finished"] && [object isFinished])
        __sync_fetch_and_add(&finished, 1);
}
@end

enum { kGroups = 4, kChildren = 8, kSteps = 20 };

// With mixed changes, children join while others work, two threads change the same child, and the totals change too. The
// counts of macOS 10.14.4, 26.7.3 and 27.3 come out wrong then now and again, so only the simple case is for them.
static void checkThreads(BOOL mixed)
{
    for (int round = 0; round < 150; round++) {
        @autoreleasepool {
            NSProgress *root = discrete(kGroups * 10);
            NSMutableArray *groups = [NSMutableArray array], *children = [NSMutableArray array];
            for (int i = 0; i < kGroups; i++) {
                NSProgress *group = discrete(kChildren * 3);
                [root addChild:group withPendingUnitCount:10];
                [groups addObject:group];
                for (int k = 0; k < kChildren; k++) {
                    NSProgress *child = discrete(kSteps);
                    if (k % 2 || !mixed)
                        [group addChild:child withPendingUnitCount:3];
                    [children addObject:child];
                }
            }
            LastValue *observer = [[[LastValue alloc] init] autorelease];
            [root addObserver:observer forKeyPath:@"finished" options:0 context:NULL];
            [root addObserver:observer forKeyPath:@"fractionCompleted" options:0 context:NULL];
            dispatch_apply([children count] * 2, dispatch_get_global_queue(0, 0), ^(size_t index) {
                size_t i = index / 2;
                NSProgress *child = [children objectAtIndex:i], *group = [groups objectAtIndex:i / kChildren];
                if (index % 2 && mixed) {
                    for (int k = 1; k < kSteps; k++) {
                        [child setTotalUnitCount:kSteps + k % 2];
                        [group setTotalUnitCount:kChildren * 3 * (1 + k % 2)];
                    }
                    [child setTotalUnitCount:kSteps + 1];
                    [group setTotalUnitCount:kChildren * 3];
                } else if (index % 2 == 0) {
                    for (int k = 1; k < kSteps; k++) {
                        [child setCompletedUnitCount:k];
                        if (mixed && k == kSteps / 2 && i % kChildren % 2 == 0)
                            [group addChild:child withPendingUnitCount:3];
                    }
                }
            });
            assert([root completedUnitCount] == 0 && ![root isFinished]);
            dispatch_apply([children count], dispatch_get_global_queue(0, 0), ^(size_t i) {
                [[children objectAtIndex:i] setCompletedUnitCount:kSteps + mixed];
            });
            for (NSProgress *group in groups)
                assert([group completedUnitCount] == kChildren * 3 && [group isFinished] && NEAR([group fractionCompleted], 1));
            assert([root completedUnitCount] == kGroups * 10 && [root isFinished] && NEAR([root fractionCompleted], 1));
#ifdef DARLING
            // On macOS this notification can get lost when several children end together.
            assert(observer->finished >= 1);
#endif
            assert(observer->notifications > 1);
            [root removeObserver:observer forKeyPath:@"finished"];
            [root removeObserver:observer forKeyPath:@"fractionCompleted"];
        }
    }
}

#ifdef DARLING
// A tree that is paused and resumed by several threads ends in one state.
static void checkPausingThreads(void)
{
    for (int round = 0; round < 300; round++) {
        @autoreleasepool {
            NSProgress *root = discrete(1), *middle = discrete(1), *leaf = discrete(1);
            [root addChild:middle withPendingUnitCount:1];
            [middle addChild:leaf withPendingUnitCount:1];
            dispatch_apply(8, dispatch_get_global_queue(0, 0), ^(size_t i) {
                for (int k = 0; k < 10; k++)
                    (i + k) % 2 ? [root pause] : [root resume];
            });
            assert([middle isPaused] == [root isPaused] && [leaf isPaused] == [root isPaused]);
        }
    }
}
#endif

int main(void)
{
    @autoreleasepool {
        checkWaiting();
        checkOrder();
        checkSubclass();
        checkHandlers();
        checkThreads(NO);
#ifdef DARLING
        checkThreads(YES);
        checkPausingThreads();
#endif
    }
    return 0;
}
