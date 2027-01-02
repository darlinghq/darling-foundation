// Copyright (C) 2027 Lubos Dolezel
//
// Guest test: which operations the progress of an NSOperationQueue counts, and when. Many operations that end together all
// count. The quirks are marked; macOS 26.7.3 and 27.3 pass.
#import <Foundation/Foundation.h>
#include <assert.h>
#include <pthread.h>
#include <unistd.h>

enum { kRounds = 200, kOperations = 200 };

@interface Recorder : NSObject {
@public
    NSMutableArray *events;
}
@end

@implementation Recorder
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    @synchronized(events) {
        [events addObject:[NSString stringWithFormat:@"%@ %g", key, [[change objectForKey:NSKeyValueChangeNewKey] doubleValue]]];
    }
}
@end

// Waits in its notification for another thread that uses the same progress
@interface WaitingObserver : NSObject {
@public
    BOOL called, otherThreadWentOn;
}
@end

@implementation WaitingObserver
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (called)
        return;
    called = YES;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        (void)[object completedUnitCount];
        dispatch_semaphore_signal(done);
    });
    otherThreadWentOn = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;
    dispatch_release(done);
}
@end

@interface FinishObserver : NSObject {
@public
    NSProgress *progress;
    int64_t seen;
}
@end

@implementation FinishObserver
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    seen = [progress completedUnitCount];
}
@end

@interface OwnStart : NSOperation {
    BOOL done;
}
@end

@implementation OwnStart
- (BOOL)isFinished { return done; }
- (void)start
{
    [self willChangeValueForKey:@"isFinished"];
    done = YES;
    [self didChangeValueForKey:@"isFinished"];
}
@end

static void checkTogether(void)
{
    for (int round = 0; round < kRounds; round++) {
        @autoreleasepool {
            NSOperationQueue *queue = [[[NSOperationQueue alloc] init] autorelease];
            [queue setMaxConcurrentOperationCount:16];
            NSProgress *progress = [queue progress];
            [progress setTotalUnitCount:kOperations + 1];
            // The first ones meet before they end.
            __block int arrived = 0;
            for (int i = 0; i < kOperations; i++)
                [queue addOperationWithBlock:^{
                    if (i < 4) {
                        __sync_fetch_and_add(&arrived, 1);
                        for (int spins = 0; __sync_fetch_and_add(&arrived, 0) < 4 && spins < 1000; spins++)
                            usleep(10);
                    }
                }];
            [queue waitUntilAllOperationsAreFinished];
            assert([progress completedUnitCount] == kOperations);

            NSOperation *last = [NSBlockOperation blockOperationWithBlock:^{}];
            [queue addOperation:last];
            [last waitUntilFinished];
            assert([progress completedUnitCount] == kOperations + 1);
        }
    }
}

static void checkNotifications(void)
{
    NSOperationQueue *queue = [[[NSOperationQueue alloc] init] autorelease];
    NSProgress *progress = [queue progress];
    Recorder *recorder = [[[Recorder alloc] init] autorelease];
    recorder->events = [NSMutableArray array];
    [progress setTotalUnitCount:2];
    [progress addObserver:recorder forKeyPath:@"completedUnitCount" options:NSKeyValueObservingOptionNew context:NULL];
    [progress addObserver:recorder forKeyPath:@"fractionCompleted" options:NSKeyValueObservingOptionNew context:NULL];
    [queue setMaxConcurrentOperationCount:1];
    [queue addOperationWithBlock:^{}];
    [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    NSArray *expected = [NSArray arrayWithObjects:@"completedUnitCount 1", @"fractionCompleted 0.5",
                                                  @"completedUnitCount 2", @"fractionCompleted 1", nil];
    assert([recorder->events isEqual:expected]);
    [progress removeObserver:recorder forKeyPath:@"fractionCompleted"];

    // One notification for each operation, also when they end together. Their order is not defined.
    [recorder->events removeAllObjects];
    [progress setTotalUnitCount:502];
    [queue setMaxConcurrentOperationCount:16];
    for (int i = 0; i < 500; i++)
        [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    assert([progress completedUnitCount] == 502);
    assert([recorder->events count] == 500);
    [progress removeObserver:recorder forKeyPath:@"completedUnitCount"];

    WaitingObserver *waiting = [[[WaitingObserver alloc] init] autorelease];
    [progress addObserver:waiting forKeyPath:@"completedUnitCount" options:0 context:NULL];
    [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    assert(waiting->called && waiting->otherThreadWentOn);
    [progress removeObserver:waiting forKeyPath:@"completedUnitCount"];
}

// quirk: when an operation is counted, and which ones are
static void checkWhichAndWhen(void)
{
    NSOperationQueue *queue = [[[NSOperationQueue alloc] init] autorelease];
    NSProgress *progress = [queue progress];
    [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    assert([progress completedUnitCount] == 0);

    [progress setTotalUnitCount:100];
    FinishObserver *observer = [[[FinishObserver alloc] init] autorelease];
    observer->progress = progress;
    observer->seen = -1;
    __block int64_t inBlock = -1, inCompletion = -1, inDependent = -1;
    dispatch_semaphore_t completed = dispatch_semaphore_create(0);
    NSBlockOperation *first = [NSBlockOperation blockOperationWithBlock:^{ inBlock = [progress completedUnitCount]; }];
    [first setCompletionBlock:^{
        inCompletion = [progress completedUnitCount];
        dispatch_semaphore_signal(completed);
    }];
    [first addObserver:observer forKeyPath:@"isFinished" options:0 context:NULL];
    [queue addOperation:first];
    assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
    dispatch_release(completed);
    [queue waitUntilAllOperationsAreFinished];
    assert(inBlock == 0 && inCompletion == 1 && observer->seen == 1);
    [first removeObserver:observer forKeyPath:@"isFinished"];

    NSBlockOperation *second = [NSBlockOperation blockOperationWithBlock:^{}];
    NSBlockOperation *dependent = [NSBlockOperation blockOperationWithBlock:^{ inDependent = [progress completedUnitCount]; }];
    [dependent addDependency:second];
    [queue addOperations:[NSArray arrayWithObjects:dependent, second, nil] waitUntilFinished:YES];
    assert(inDependent == 2 && [progress completedUnitCount] == 3);

    [queue setSuspended:YES];
    NSBlockOperation *cancelled = [NSBlockOperation blockOperationWithBlock:^{}];
    [queue addOperation:cancelled];
    [cancelled cancel];
    [queue setSuspended:NO];
    [queue waitUntilAllOperationsAreFinished];
    [queue addOperation:[[[OwnStart alloc] init] autorelease]];
    [queue addBarrierBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    usleep(50000);
    assert([progress completedUnitCount] == 3);

    __block NSBlockOperation *running = nil;
    running = [NSBlockOperation blockOperationWithBlock:^{ [running cancel]; }];
    [queue addOperations:[NSArray arrayWithObject:running] waitUntilFinished:YES];
    assert([progress completedUnitCount] == 4);

    [progress setTotalUnitCount:-1];
    [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    assert([progress completedUnitCount] == 5);
}

static void checkAsChild(void)
{
    NSProgress *root = [NSProgress discreteProgressWithTotalUnitCount:10];
    NSOperationQueue *queue = [[[NSOperationQueue alloc] init] autorelease];
    [[queue progress] setTotalUnitCount:200];
    [root addChild:[queue progress] withPendingUnitCount:10];
    for (int i = 0; i < 200; i++)
        [queue addOperationWithBlock:^{}];
    [queue waitUntilAllOperationsAreFinished];
    assert([[queue progress] completedUnitCount] == 200);
    assert([root completedUnitCount] == 10 && [root fractionCompleted] == 1.0);
}

int main(void)
{
    @autoreleasepool {
        checkTogether();
        checkNotifications();
        checkWhichAndWhen();
        checkAsChild();
    }
    return 0;
}
