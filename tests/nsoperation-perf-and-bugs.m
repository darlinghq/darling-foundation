// Copyright (C) 2026 Darling Team
//
// Guest test: NSOperation dependency KVO spelling, cancel isReady KVO balance,
// mainQueue singleton, and negative priority sorting.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface KeyRecorder : NSObject {
@public
    int willDeps, didDeps, willReady, didReady, typoDeps;
}
@end

@implementation KeyRecorder
- (void)observeValueForKeyPath:(NSString *)kp ofObject:(id)obj change:(NSDictionary *)ch context:(void *)ctx
{
    (void)obj; (void)ctx;
    BOOL isPrior = [[ch objectForKey:NSKeyValueChangeNotificationIsPriorKey] boolValue];
    if ([kp isEqualToString:@"dependencies"]) { if (isPrior) willDeps++; else didDeps++; }
    if ([kp isEqualToString:@"depedencies"]) typoDeps++;
    if ([kp isEqualToString:@"isReady"]) { if (isPrior) willReady++; else didReady++; }
}
@end

@interface OrderOp : NSOperation {
@public
    int tag;
    NSMutableArray *order;
    NSLock *lock;
}
@end

@implementation OrderOp
- (void)main
{
    [lock lock];
    [order addObject:[NSNumber numberWithInt:tag]];
    [lock unlock];
}
@end

int main(void)
{
    @autoreleasepool {
        KeyRecorder *rec = [[[KeyRecorder alloc] init] autorelease];
        NSOperation *a = [[[NSOperation alloc] init] autorelease];
        NSOperation *b = [[[NSOperation alloc] init] autorelease];
        NSKeyValueObservingOptions opts = NSKeyValueObservingOptionPrior;
        [a addObserver:rec forKeyPath:@"dependencies" options:opts context:NULL];
        [a addObserver:rec forKeyPath:@"depedencies" options:opts context:NULL];
        [a addObserver:rec forKeyPath:@"isReady" options:opts context:NULL];

        [a addDependency:nil];
        [a addDependency:a];
        report("addDependency ignores nil and self", [[a dependencies] count] == 0);
        [a addDependency:b];
        report("addDependency emits dependencies key", rec->willDeps == 1 && rec->didDeps == 1 && rec->typoDeps == 0);
        rec->willReady = rec->didReady = 0;
        [a cancel];
        report("cancel balances isReady KVO", rec->willReady == 1 && rec->didReady == 1);
        [a removeObserver:rec forKeyPath:@"isReady"];
        [a removeObserver:rec forKeyPath:@"depedencies"];
        [a removeObserver:rec forKeyPath:@"dependencies"];

        NSOperationQueue *m1 = [NSOperationQueue mainQueue];
        NSOperationQueue *m2 = [NSOperationQueue mainQueue];
        report("mainQueue singleton", m1 != nil && m1 == m2 && [m1 maxConcurrentOperationCount] == 1);

        NSOperationQueue *q = [[[NSOperationQueue alloc] init] autorelease];
        [q setMaxConcurrentOperationCount:1];
        [q setSuspended:YES];
        NSMutableArray *order = [NSMutableArray array];
        NSLock *lock = [[[NSLock alloc] init] autorelease];
        OrderOp *lo = [[[OrderOp alloc] init] autorelease];
        lo->tag = 1; lo->order = order; lo->lock = lock;
        lo.queuePriority = NSOperationQueuePriorityLow;
        OrderOp *hi = [[[OrderOp alloc] init] autorelease];
        hi->tag = 3; hi->order = order; hi->lock = lock;
        hi.queuePriority = NSOperationQueuePriorityHigh;
        [q addOperation:lo];
        [q addOperation:hi];
        [q setSuspended:NO];
        [q waitUntilAllOperationsAreFinished];
        report("priority sorting puts high before low",
               [order count] == 2 && [[order objectAtIndex:0] intValue] == 3 && [[order objectAtIndex:1] intValue] == 1);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
