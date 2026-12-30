// Regression tests for NSThread cancellation orthogonal to lifecycle state:
// 1. Cancelling a running thread keeps isExecuting == YES and isFinished == NO.
// 2. When a cancelled thread finishes, isCancelled remains YES while isFinished == YES and isExecuting == NO.
// 3. Cancelling an already-finished thread keeps isFinished == YES and isExecuting == NO.
// 4. Cancelling a thread before -start still allows -start to run -main with isCancelled == YES
//    and isExecuting == YES, and a second -start still raises NSInvalidArgumentException.
// 5. Exiting a cancelled thread via [NSThread exit] preserves isCancelled == YES with isFinished == YES.
// Compiled with -fno-objc-arc and without Blocks.

#import <Foundation/Foundation.h>
#include <stdio.h>

static int g_failures = 0;

static void expect(BOOL cond, const char *what)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", what);
        g_failures++;
    }
}

static void waitUntilFinishedBounded(NSThread *t)
{
    int i;
    for (i = 0; i < 5000 && ![t isFinished]; i++)
    {
        [NSThread sleepForTimeInterval:0.001];
    }
}

@interface CancelCheckThread : NSThread {
@public
    NSCondition *_cond;
    BOOL _entered;
    BOOL _releaseWorker;
    BOOL _exitEarly;
    BOOL _sawExecutingBeforeCancel;
    BOOL _sawCancelledBeforeCancel;
    BOOL _sawExecutingAfterCancel;
    BOOL _sawCancelledAfterCancel;
    BOOL _sawFinishedInsideMain;
}
- (id)initWithCondition:(NSCondition *)cond;
@end

@implementation CancelCheckThread

- (id)initWithCondition:(NSCondition *)cond
{
    self = [super init];
    if (self != nil)
    {
        _cond = [cond retain];
    }
    return self;
}

- (void)dealloc
{
    [_cond release];
    [super dealloc];
}

- (void)main
{
    [_cond lock];
    _sawExecutingBeforeCancel = [self isExecuting];
    _sawCancelledBeforeCancel = [self isCancelled];
    _entered = YES;
    [_cond broadcast];
    while (!_releaseWorker)
    {
        [_cond wait];
    }
    _sawExecutingAfterCancel = [self isExecuting];
    _sawCancelledAfterCancel = [self isCancelled];
    _sawFinishedInsideMain = [self isFinished];
    BOOL shouldExitEarly = _exitEarly;
    [_cond unlock];

    if (shouldExitEarly)
    {
        [NSThread exit];
    }
}

@end

@interface ExitWaiter : NSObject {
    NSCondition *_cond;
    BOOL _done;
}
- (id)initWithCondition:(NSCondition *)cond;
- (void)onExit:(NSNotification *)note;
- (void)waitForExit;
@end

@implementation ExitWaiter

- (id)initWithCondition:(NSCondition *)cond
{
    self = [super init];
    if (self != nil)
    {
        _cond = [cond retain];
    }
    return self;
}

- (void)dealloc
{
    [_cond release];
    [super dealloc];
}

- (void)onExit:(NSNotification *)note
{
    (void)note;
    [_cond lock];
    _done = YES;
    [_cond broadcast];
    [_cond unlock];
}

- (void)waitForExit
{
    [_cond lock];
    while (!_done)
    {
        [_cond wait];
    }
    [_cond unlock];
}

@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

    // 1 & 2. Cancel while executing, then let thread finish.
    NSCondition *cond1 = [[NSCondition alloc] init];
    CancelCheckThread *t1 = [[CancelCheckThread alloc] initWithCondition:cond1];
    ExitWaiter *w1 = [[ExitWaiter alloc] initWithCondition:cond1];
    [nc addObserver:w1 selector:@selector(onExit:) name:NSThreadWillExitNotification object:t1];

    expect(![t1 isExecuting] && ![t1 isFinished] && ![t1 isCancelled],
           "fresh thread is neither executing, finished, nor cancelled");

    [t1 start];
    [cond1 lock];
    while (!t1->_entered)
    {
        [cond1 wait];
    }
    [t1 cancel];
    BOOL executingWhileCancelled = [t1 isExecuting];
    BOOL cancelledWhileExecuting = [t1 isCancelled];
    BOOL finishedWhileExecuting = [t1 isFinished];
    t1->_releaseWorker = YES;
    [cond1 broadcast];
    [cond1 unlock];

    [w1 waitForExit];
    waitUntilFinishedBounded(t1);

    expect(t1->_sawExecutingBeforeCancel && !t1->_sawCancelledBeforeCancel,
           "worker saw executing=YES, cancelled=NO before cancel");
    expect(executingWhileCancelled && cancelledWhileExecuting && !finishedWhileExecuting,
           "cancelling running thread preserves isExecuting=YES and isFinished=NO");
    expect(t1->_sawExecutingAfterCancel && t1->_sawCancelledAfterCancel && !t1->_sawFinishedInsideMain,
           "worker still sees isExecuting=YES and isCancelled=YES after cancel");
    expect([t1 isFinished] && [t1 isCancelled] && ![t1 isExecuting],
           "finished cancelled thread keeps isCancelled=YES with isFinished=YES and isExecuting=NO");

    [nc removeObserver:w1];
    [w1 release];
    [t1 release];
    [cond1 release];

    // 3. Cancel an already-finished thread: isFinished must stay YES.
    NSCondition *cond2 = [[NSCondition alloc] init];
    CancelCheckThread *t2 = [[CancelCheckThread alloc] initWithCondition:cond2];
    ExitWaiter *w2 = [[ExitWaiter alloc] initWithCondition:cond2];
    [nc addObserver:w2 selector:@selector(onExit:) name:NSThreadWillExitNotification object:t2];

    t2->_releaseWorker = YES;
    [t2 start];
    [w2 waitForExit];
    waitUntilFinishedBounded(t2);
    expect([t2 isFinished] && ![t2 isCancelled] && ![t2 isExecuting],
           "normal finished thread has isFinished=YES, isCancelled=NO");

    [t2 cancel];
    expect([t2 isFinished] && [t2 isCancelled] && ![t2 isExecuting],
           "cancelling already-finished thread preserves isFinished=YES and sets isCancelled=YES");

    [nc removeObserver:w2];
    [w2 release];
    [t2 release];
    [cond2 release];

    // 4. Cancel BEFORE -start: -start succeeds, worker observes isCancelled=YES and isExecuting=YES,
    //    and a second -start still raises NSInvalidArgumentException.
    NSCondition *cond3 = [[NSCondition alloc] init];
    CancelCheckThread *t3 = [[CancelCheckThread alloc] initWithCondition:cond3];
    ExitWaiter *w3 = [[ExitWaiter alloc] initWithCondition:cond3];
    [nc addObserver:w3 selector:@selector(onExit:) name:NSThreadWillExitNotification object:t3];

    [t3 cancel];
    expect([t3 isCancelled] && ![t3 isExecuting] && ![t3 isFinished],
           "cancelled-before-start thread has isCancelled=YES, isExecuting=NO, isFinished=NO");

    t3->_releaseWorker = YES;
    BOOL startThrew = NO;
    @try {
        [t3 start];
    } @catch (NSException *exc) {
        (void)exc;
        startThrew = YES;
    }
    expect(!startThrew, "starting a pre-cancelled thread does not raise");
    if (!startThrew)
    {
        [w3 waitForExit];
        waitUntilFinishedBounded(t3);
        expect(t3->_entered && t3->_sawExecutingBeforeCancel && t3->_sawCancelledBeforeCancel,
               "pre-cancelled thread runs main with isExecuting=YES and isCancelled=YES");
        expect([t3 isFinished] && [t3 isCancelled] && ![t3 isExecuting],
               "pre-cancelled thread finishes with isFinished=YES and isCancelled=YES");

        BOOL secondStartThrew = NO;
        @try {
            [t3 start];
        } @catch (NSException *exc) {
            secondStartThrew = [[exc name] isEqualToString:NSInvalidArgumentException];
        }
        expect(secondStartThrew, "second start on finished pre-cancelled thread raises NSInvalidArgumentException");
    }

    [nc removeObserver:w3];
    [w3 release];
    [t3 release];
    [cond3 release];

    // 5. Cancelled thread exiting via [NSThread exit] exercises NSThreadEnd path.
    NSCondition *cond4 = [[NSCondition alloc] init];
    CancelCheckThread *t4 = [[CancelCheckThread alloc] initWithCondition:cond4];
    ExitWaiter *w4 = [[ExitWaiter alloc] initWithCondition:cond4];
    [nc addObserver:w4 selector:@selector(onExit:) name:NSThreadWillExitNotification object:t4];

    t4->_exitEarly = YES;
    [t4 start];
    [cond4 lock];
    while (!t4->_entered)
    {
        [cond4 wait];
    }
    [t4 cancel];
    t4->_releaseWorker = YES;
    [cond4 broadcast];
    [cond4 unlock];

    [w4 waitForExit];
    waitUntilFinishedBounded(t4);
    expect([t4 isFinished] && [t4 isCancelled] && ![t4 isExecuting],
           "cancelled thread exiting via [NSThread exit] finishes with isCancelled=YES and isExecuting=NO");

    [nc removeObserver:w4];
    [w4 release];
    [t4 release];
    [cond4 release];

    [pool drain];

    if (g_failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    fprintf(stderr, "FAILED: %d checks\n", g_failures);
    return 1;
}
