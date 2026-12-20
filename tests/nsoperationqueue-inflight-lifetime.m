#import <Foundation/Foundation.h>
#undef NDEBUG
#include <assert.h>
#include <stdio.h>
#include <stdatomic.h>
#import <dispatch/dispatch.h>

static atomic_int gQueueDeallocs, gOpDeallocs;

@interface CountedQueue : NSOperationQueue
@end
@implementation CountedQueue
- (void)dealloc { atomic_fetch_add(&gQueueDeallocs, 1); [super dealloc]; }
@end

// start returns while the operation is executing; finishAsync completes it later.
@interface AsyncOp : NSOperation { BOOL _executing, _finished; }
- (void)finishAsync;
@end
@implementation AsyncOp
- (BOOL)isAsynchronous { return YES; }
- (BOOL)isExecuting { return _executing; }
- (BOOL)isFinished { return _finished; }
- (void)start
{
    [self willChangeValueForKey:@"isExecuting"];
    _executing = YES;
    [self didChangeValueForKey:@"isExecuting"];
}
- (void)finishAsync
{
    [self willChangeValueForKey:@"isExecuting"];
    [self willChangeValueForKey:@"isFinished"];
    _executing = NO;
    _finished = YES;
    [self didChangeValueForKey:@"isFinished"];
    [self didChangeValueForKey:@"isExecuting"];
}
- (void)dealloc { atomic_fetch_add(&gOpDeallocs, 1); [super dealloc]; }
@end

@interface SyncOp : NSOperation
@end
@implementation SyncOp
- (void)main { }
- (void)dealloc { atomic_fetch_add(&gOpDeallocs, 1); [super dealloc]; }
@end

static BOOL waitFor(atomic_int *counter, int want)
{
    for (int i = 0; i < 5000; i++) {
        if (atomic_load(counter) == want) return YES;
        usleep(1000);
    }
    return atomic_load(counter) == want;
}

int main(void)
{
    @autoreleasepool {
        // Case 1: the client drops queue and op while the op is executing.
        AsyncOp *volatile unretained = nil;
        @autoreleasepool {
            CountedQueue *queue = [[CountedQueue alloc] init];
            AsyncOp *op = [[AsyncOp alloc] init];
            unretained = op;
            [queue addOperation:op];
            for (int i = 0; i < 5000 && ![op isExecuting]; i++) usleep(1000);
            assert([op isExecuting]);
            [op release];
            [queue release];
        }
        usleep(200 * 1000);
        assert(atomic_load(&gOpDeallocs) == 0 && "executing operation must stay alive");
        assert(atomic_load(&gQueueDeallocs) == 0 && "queue must stay alive while work is in flight");
        [unretained finishAsync];
        assert(waitFor(&gOpDeallocs, 1) && "finished operation is released");
        assert(waitFor(&gQueueDeallocs, 1) && "queue is released after the last operation finishes");

        // Case 2: an operation that finishes inside start.
        @autoreleasepool {
            CountedQueue *queue = [[CountedQueue alloc] init];
            SyncOp *op = [[SyncOp alloc] init];
            [queue addOperation:op];
            [op release];
            [queue release];
        }
        assert(waitFor(&gOpDeallocs, 2) && waitFor(&gQueueDeallocs, 2));

        // Case 3: cancelled before it is started.
        @autoreleasepool {
            CountedQueue *queue = [[CountedQueue alloc] init];
            SyncOp *op = [[SyncOp alloc] init];
            [op cancel];
            [queue addOperation:op];
            [op release];
            [queue release];
        }
        assert(waitFor(&gOpDeallocs, 3) && waitFor(&gQueueDeallocs, 3));

        // Case 4: waiting for the queue keeps working and does not leak it.
        @autoreleasepool {
            CountedQueue *queue = [[CountedQueue alloc] init];
            SyncOp *op = [[SyncOp alloc] init];
            [queue addOperation:op];
            [op release];
            [queue waitUntilAllOperationsAreFinished];
            assert([queue operationCount] == 0);
            [queue release];
        }
        assert(waitFor(&gOpDeallocs, 4) && waitFor(&gQueueDeallocs, 4));
    }
    printf("PASS: in-flight operations keep their queue alive until finished\n");
    return 0;
}
