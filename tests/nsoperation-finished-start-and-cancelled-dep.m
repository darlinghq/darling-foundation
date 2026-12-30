// Regression tests for NSOperation:
// 1. Calling -start on an already-finished operation (normal or cancelled) is a no-op
//    (does not re-run -main, does not emit duplicate isExecuting/isFinished KVO, does not throw).
// 2. A dependency that is cancelled but not yet finished keeps dependent operations not-ready
//    until the dependency transitions to isFinished == YES.
// Compiled with -fno-objc-arc and without Blocks.

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int g_failures = 0;

static void expect(BOOL cond, const char *what)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", what);
        g_failures++;
    }
}

@interface TrackedOp : NSOperation {
@public
    int runs;
}
- (int)runCount;
@end

@implementation TrackedOp
- (void)main
{
    __atomic_fetch_add(&runs, 1, __ATOMIC_SEQ_CST);
}
- (int)runCount
{
    return __atomic_load_n(&runs, __ATOMIC_SEQ_CST);
}
@end

@interface AsyncFinishOp : NSOperation {
    BOOL _customFinished;
}
- (void)markFinished;
@end

@implementation AsyncFinishOp

- (BOOL)isAsynchronous { return YES; }
- (BOOL)isFinished { return _customFinished; }

- (void)start
{
    if ([self isFinished])
    {
        return;
    }
}

- (void)markFinished
{
    [self willChangeValueForKey:@"isFinished"];
    _customFinished = YES;
    [self didChangeValueForKey:@"isFinished"];
}

@end

@interface StateRecorder : NSObject {
@public
    int finishedChanges;
    int executingChanges;
}
@end

@implementation StateRecorder
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
    (void)object;
    (void)change;
    (void)context;
    if ([keyPath isEqualToString:@"isFinished"])
    {
        finishedChanges++;
    }
    else if ([keyPath isEqualToString:@"isExecuting"])
    {
        executingChanges++;
    }
}
@end

int main(void)
{
    @autoreleasepool {
        // 1. Second -start on a normally finished operation is a no-op.
        TrackedOp *op1 = [[TrackedOp alloc] init];
        StateRecorder *rec1 = [[StateRecorder alloc] init];
        [op1 addObserver:rec1 forKeyPath:@"isFinished" options:0 context:NULL];
        [op1 addObserver:rec1 forKeyPath:@"isExecuting" options:0 context:NULL];

        [op1 start];
        expect([op1 runCount] == 1, "first start runs main once");
        expect([op1 isFinished] && ![op1 isExecuting], "op1 is finished after first start");
        int fin1 = rec1->finishedChanges;
        int exec1 = rec1->executingChanges;

        BOOL threw = NO;
        @try {
            [op1 start];
        } @catch (NSException *exc) {
            (void)exc;
            threw = YES;
        }
        expect(!threw, "second start on finished op does not throw");
        expect([op1 runCount] == 1, "second start on finished op does not re-run main");
        expect(rec1->finishedChanges == fin1 && rec1->executingChanges == exec1,
               "second start on finished op emits no extra KVO");

        [op1 removeObserver:rec1 forKeyPath:@"isFinished"];
        [op1 removeObserver:rec1 forKeyPath:@"isExecuting"];
        [rec1 release];
        [op1 release];

        // 2. Second -start on a cancelled-and-finished operation is also a no-op.
        TrackedOp *op2 = [[TrackedOp alloc] init];
        StateRecorder *rec2 = [[StateRecorder alloc] init];
        [op2 addObserver:rec2 forKeyPath:@"isFinished" options:0 context:NULL];
        [op2 addObserver:rec2 forKeyPath:@"isExecuting" options:0 context:NULL];

        [op2 cancel];
        [op2 start];
        expect([op2 runCount] == 0 && [op2 isFinished], "first start on cancelled op skips main and finishes");
        int fin2 = rec2->finishedChanges;
        int exec2 = rec2->executingChanges;

        [op2 start];
        expect([op2 runCount] == 0, "second start on cancelled finished op does not run main");
        expect(rec2->finishedChanges == fin2 && rec2->executingChanges == exec2,
               "second start on cancelled finished op emits no extra KVO");

        [op2 removeObserver:rec2 forKeyPath:@"isFinished"];
        [op2 removeObserver:rec2 forKeyPath:@"isExecuting"];
        [rec2 release];
        [op2 release];

        // 3. Cancelled-but-not-finished dependency added to dependent keeps dependent NOT ready
        //    until dependency actually finishes.
        TrackedOp *cancelledDep = [[TrackedOp alloc] init];
        [cancelledDep cancel];
        expect([cancelledDep isCancelled] && ![cancelledDep isFinished],
               "cancelled dependency is not yet finished before start");

        TrackedOp *dependent1 = [[TrackedOp alloc] init];
        [dependent1 addDependency:cancelledDep];
        expect(![dependent1 isReady],
               "dependent is not ready when added dependency is cancelled but unfinished");

        threw = NO;
        @try {
            [dependent1 start];
        } @catch (NSException *exc) {
            threw = [[exc name] isEqualToString:NSInvalidArgumentException];
        }
        expect(threw, "starting dependent before cancelled dependency finishes raises NSInvalidArgumentException");
        expect([dependent1 runCount] == 0, "dependent did not execute before cancelled dependency finished");

        [cancelledDep start];
        expect([cancelledDep isFinished], "cancelled dependency transitions to finished on start");
        expect([dependent1 isReady], "dependent becomes ready once cancelled dependency finishes");

        [dependent1 start];
        expect([dependent1 runCount] == 1 && [dependent1 isFinished],
               "dependent executes after cancelled dependency finishes");

        [dependent1 release];
        [cancelledDep release];

        // 4. Async dependency cancelled while unfinished keeps dependent unready until markFinished.
        AsyncFinishOp *asyncDep = [[AsyncFinishOp alloc] init];
        TrackedOp *dependent2 = [[TrackedOp alloc] init];
        [dependent2 addDependency:asyncDep];
        expect(![dependent2 isReady], "dependent2 waits on unfinished async dependency");

        [asyncDep cancel];
        expect([asyncDep isCancelled] && ![asyncDep isFinished], "async dependency is cancelled but still unfinished");
        expect(![dependent2 isReady], "cancelling unfinished async dependency does not make dependent2 ready");

        [asyncDep markFinished];
        expect([asyncDep isFinished], "async dependency is now finished");
        expect([dependent2 isReady], "dependent2 becomes ready when cancelled async dependency finishes");

        [dependent2 start];
        expect([dependent2 runCount] == 1 && [dependent2 isFinished], "dependent2 runs once async dependency finishes");

        [dependent2 release];
        [asyncDep release];

        // 5. Queue execution respects unfinished cancelled dependency ordering.
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];
        [queue setMaxConcurrentOperationCount:2];
        AsyncFinishOp *qDep = [[AsyncFinishOp alloc] init];
        [qDep cancel];
        TrackedOp *qDependent = [[TrackedOp alloc] init];
        [qDependent addDependency:qDep];
        [queue addOperation:qDependent];
        usleep(30000);
        expect([qDependent runCount] == 0 && ![qDependent isFinished],
               "queued dependent does not run while cancelled dependency is unfinished");

        [qDep markFinished];
        [queue waitUntilAllOperationsAreFinished];
        expect([qDependent runCount] == 1 && [qDependent isFinished],
               "queued dependent runs and finishes after cancelled dependency finishes");

        [qDependent release];
        [qDep release];
        [queue release];
    }

    if (g_failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    fprintf(stderr, "FAILED: %d checks\n", g_failures);
    return 1;
}
