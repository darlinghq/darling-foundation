// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "mock_extra.inc"

#define malloc mock_malloc
#define free mock_free
#define pthread_mutex_init mock_mutex_init
#define pthread_mutex_destroy mock_mutex_destroy
#define pthread_cond_init mock_cond_init
#define pthread_cond_destroy mock_cond_destroy
#define pthread_create mock_pthread_create
#define usleep mock_usleep
#include "nsop_body.inc"
#undef usleep
#undef pthread_create
#undef pthread_cond_destroy
#undef pthread_cond_init
#undef pthread_mutex_destroy
#undef pthread_mutex_init
#undef free
#undef malloc

@interface TrackedOp : NSOperation { @public int _ran; }
@end
@implementation TrackedOp
- (void)main { _ran++; }
- (void)dealloc { g_op_deallocs++; [super dealloc]; }
@end

@interface ThrowingOp : NSOperation
@end
@implementation ThrowingOp
- (void)main { [NSException raise:NSInvalidArgumentException format:@"boom"]; }
- (void)dealloc { g_op_deallocs++; [super dealloc]; }
@end

static int g_pass = 0, g_fail = 0;
static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; fprintf(stderr, "FAIL: %s\n", name); }
}

int main(void) {
    /* 1. Lazy deps + dealloc destroys mutex/cond/completionBlock */
    g_mutex_live = g_cond_live = g_block_live = 0;
    TrackedOp *op = [[TrackedOp alloc] init];
    _NSOperationInternal *opi = op->_internal;
    check(opi->_dependencies == nil && opi->_inverse_dependencies == nil && opi->_dependencyLock == nil,
          "deps and dependencyLock are lazy");
#if defined(__BLOCKS__)
    int x = 1;
    [op setCompletionBlock:^{ (void)x; }];
    check(g_block_live == 1, "completionBlock copied on heap");
#endif
    [op release];
    check(g_mutex_live == 0 && g_cond_live == 0 && g_block_live == 0,
          "dealloc destroys mutex, cond, and completionBlock");

    /* 2. addDependency:/removeDependency: key spelling, nil/self guards, and cancel KVO balance */
    TrackedOp *a = [[TrackedOp alloc] init];
    TrackedOp *b = [[TrackedOp alloc] init];
    mock_reset_kvo();
    [a addDependency:nil];
    [a addDependency:a];
    check([[a dependencies] count] == 0, "addDependency ignores nil and self");
    [a addDependency:b];
    check(mock_count_kvo("will", "dependencies") == 1 && mock_count_kvo("did", "dependencies") == 1 &&
          mock_count_kvo("will", "depedencies") == 0,
          "addDependency posts dependencies KVO key");
    check(![a isReady], "dependent op is not ready");

    mock_reset_kvo();
    [a cancel];
    check(mock_count_kvo("will", "isReady") == 1 && mock_count_kvo("did", "isReady") == 1,
          "cancel on not-ready op balances isReady KVO");
    [a removeDependency:b];
    [a release];
    [b release];

    /* 3. removeDependency: restores readiness + immediate finish/remove + sole-ref safety */
    a = [[TrackedOp alloc] init];
    b = [[TrackedOp alloc] init];
    [a addDependency:b];
    [a removeDependency:nil];
    mock_reset_kvo();
    [a removeDependency:b];
    check([a isReady] && mock_count_kvo("will", "dependencies") == 1 && mock_count_kvo("did", "dependencies") == 1,
          "removeDependency restores readiness and posts dependencies KVO");
    [a release];
    [b release];

    a = [[TrackedOp alloc] init];
    b = [[TrackedOp alloc] init];
    [a addDependency:b];
    [b start];
    [a removeDependency:b];
    check([a isReady], "immediate removeDependency after finish keeps dependent ready");
    [a start];
    check(a->_ran == 1 && [a isFinished], "dependent runs after immediate removeDependency");
    mock_drain_dispatch();
    [a release];
    [b release];

    a = [[TrackedOp alloc] init];
    b = [[TrackedOp alloc] init];
    [a addDependency:b];
    [b release];
    [a removeDependency:b];
    check([a isReady], "sole-ref removeDependency avoids UAF");
    [a release];

    /* 4. Standalone finished op dispatches 0 background tasks; queued op removes without 6ms delay */
    g_dispatch_async_calls = g_dispatch_after_calls = g_usleep_calls = 0;
    a = [[TrackedOp alloc] init];
    [a start];
    check(g_dispatch_async_calls == 0 && g_dispatch_after_calls == 0 && g_usleep_calls == 0,
          "standalone finished op dispatches 0 background jobs");
    [a release];

    NSOperationQueue *q = [[NSOperationQueue alloc] init];
    g_dispatch_async_calls = g_dispatch_after_calls = g_usleep_calls = 0;
    a = [[TrackedOp alloc] init];
    [q addOperation:a];
    mock_drain_dispatch();
    check([a isFinished] && [q operationCount] == 0 && g_dispatch_after_calls == 0 && g_usleep_calls == 0,
          "queued finished op removes immediately without 6ms delay");
    [a release];
    [q release];

    /* 5. setMaxConcurrentOperationCount updates ivar before scheduling */
    q = [[NSOperationQueue alloc] init];
    [q setMaxConcurrentOperationCount:0];
    a = [[TrackedOp alloc] init];
    [q addOperation:a];
    mock_drain_dispatch();
    check(![a isFinished] && [q operationCount] == 1, "maxConcurrent=0 keeps op pending");
    [q setMaxConcurrentOperationCount:3];
    mock_drain_dispatch();
    check([q maxConcurrentOperationCount] == 3 && [a isFinished] && [q operationCount] == 0,
          "raising maxConcurrent 0->3 updates ivar before scheduling pending op");
    [q setMaxConcurrentOperationCount:NSOperationQueueDefaultMaxConcurrentOperationCount];
    check([q maxConcurrentOperationCount] == NSOperationQueueDefaultMaxConcurrentOperationCount,
          "maxConcurrent updates to Default");
    [a release];
    [q release];

    q = [[NSOperationQueue alloc] init];
    [q setMaxConcurrentOperationCount:0];
    a = [[TrackedOp alloc] init];
    [q addOperation:a];
    [q setMaxConcurrentOperationCount:NSOperationQueueDefaultMaxConcurrentOperationCount];
    mock_drain_dispatch();
    check([a isFinished] && [q operationCount] == 0,
          "raising maxConcurrent 0->Default schedules pending op");
    [a release];
    [q release];

    q = [[NSOperationQueue alloc] init];
    [q setMaxConcurrentOperationCount:3];
    g_dispatch_async_calls = 0;
    [q setMaxConcurrentOperationCount:1];
    check(g_dispatch_async_calls == 0, "lowering maxConcurrent 3->1 does not schedule");
    [q release];

    /* 6. _sortPendingOperations skips sort on uniform priorities and sorts mixed priorities */
    q = [[NSOperationQueue alloc] init];
    [q setSuspended:YES];
    TrackedOp *p1 = [[TrackedOp alloc] init];
    TrackedOp *p2 = [[TrackedOp alloc] init];
    TrackedOp *p3 = [[TrackedOp alloc] init];
    [q addOperation:p1];
    [q addOperation:p2];
    [q addOperation:p3];
    g_cfsort_calls = g_sort_func_calls = 0;
    [q _sortPendingOperations];
    check(g_cfsort_calls == 0 && g_sort_func_calls == 0,
          "uniform priorities skip sort");
    [p1 setQueuePriority:NSOperationQueuePriorityLow];
    [p3 setQueuePriority:NSOperationQueuePriorityHigh];
    [q _sortPendingOperations];
    check([q->_pendingOperations objectAtIndex:0] == p3 &&
          [q->_pendingOperations objectAtIndex:1] == p2 &&
          [q->_pendingOperations objectAtIndex:2] == p1,
          "mixed priorities sort descending without negative wrap");
    [q setSuspended:NO];
    mock_drain_dispatch();
    [p1 release]; [p2 release]; [p3 release];
    [q release];

    /* 7. +mainQueue singleton avoids threadDictionary writes; +currentQueue returns mainQueue */
    g_thread_dict_sets = 0;
    NSOperationQueue *m1 = [NSOperationQueue mainQueue];
    NSOperationQueue *m2 = [NSOperationQueue mainQueue];
    check(m1 != nil && m1 == m2 && [m1 maxConcurrentOperationCount] == 1 && g_thread_dict_sets == 0 &&
          [NSOperationQueue currentQueue] == m1,
          "mainQueue is CF_ONCE singleton without threadDictionary writes");

    /* 8. Throwing operation and pre-main start throw behave cleanly */
    g_op_deallocs = 0;
    ThrowingOp *th = [[ThrowingOp alloc] init];
    int caught = 0;
    @try { [th start]; } @catch (NSException *e) { caught = 1; }
    [th release];
    check(caught && g_op_deallocs == 1, "start exception releases operation cleanly");

    a = [[TrackedOp alloc] init];
    b = [[TrackedOp alloc] init];
    [a addDependency:b];
    caught = 0;
    @try { [a start]; } @catch (NSException *e) { caught = 1; }
    check(caught && ![a isReady] && ![a isFinished], "pre-main start throw leaves op not ready");
    [a removeDependency:b];
    [a release];
    [b release];

#if defined(__BLOCKS__)
    /* 9. completionBlock replace/clear + NSBlockOperation stack (<=8) and heap (>8) cleanup */
    g_block_live = 0;
    int cap = 7;
    TrackedOp *co = [[TrackedOp alloc] init];
    [co setCompletionBlock:^{ (void)cap; }];
    [co setCompletionBlock:^{ (void)cap; }];
    [co setCompletionBlock:nil];
    [co release];
    check(g_block_live == 0, "completionBlock replace and clear leak 0 blocks");

    g_malloc_calls = g_malloc_live = g_block_live = 0;
    __block int ran = 0;
    NSBlockOperation *bo = [[NSBlockOperation alloc] initWithBlock:^{ ran++; }];
    [bo addExecutionBlock:^{ ran++; }];
    [bo addExecutionBlock:^{ [NSException raise:NSInvalidArgumentException format:@"blk"]; }];
    int bcaught = 0;
    g_malloc_calls = 0;
    @try { [bo main]; } @catch (NSException *e) { bcaught = 1; }
    [bo release];
    check(bcaught && ran == 2 && g_malloc_calls == 0 && g_malloc_live == 0 && g_block_live == 0,
          "NSBlockOperation uses stack buffer and frees blocks on throw");

    g_malloc_calls = g_malloc_live = g_block_live = 0;
    __block int ranHeap = 0;
    NSBlockOperation *bh = [[NSBlockOperation alloc] initWithBlock:^{ ranHeap++; }];
    for (int i = 0; i < 10; i++) [bh addExecutionBlock:^{ ranHeap++; }];
    [bh main];
    [bh release];
    check(ranHeap == 11 && g_malloc_calls > 0 && g_malloc_live == 0 && g_block_live == 0,
          "NSBlockOperation heap fallback (>8 blocks) frees cleanly");
#endif

    mock_drain_pool();
    printf("PASS=%d FAIL=%d mutex_live=%d cond_live=%d block_live=%d malloc_live=%d\n",
           g_pass, g_fail, g_mutex_live, g_cond_live, g_block_live, g_malloc_live);
    return g_fail ? 1 : 0;
}
