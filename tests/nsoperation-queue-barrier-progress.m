// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSOperationQueue addBarrierBlock:], -[NSOperationQueue progress] and -[NSOperation isAsynchronous].
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSOperationQueue *q = [[[NSOperationQueue alloc] init] autorelease];
        [q setMaxConcurrentOperationCount:4];
        report("NSOperationQueue conforms to NSProgressReporting", [q conformsToProtocol:@protocol(NSProgressReporting)]);

        NSMutableArray *order = [NSMutableArray array];
        NSLock *lock = [[[NSLock alloc] init] autorelease];
        void (^log)(NSString *) = ^(NSString *s) { [lock lock]; [order addObject:s]; [lock unlock]; };

        NSProgress *progress = [q progress];
        report("progress starts at totalUnitCount 0 and completedUnitCount 0", [progress totalUnitCount] == 0 && [progress completedUnitCount] == 0);

        [q addOperationWithBlock:^{ log(@"untracked"); }];
        [q waitUntilAllOperationsAreFinished];
        report("progress does not report before totalUnitCount is set", [progress totalUnitCount] == 0 && [progress completedUnitCount] == 0);
        [order removeAllObjects];

        [progress setTotalUnitCount:4];
        for (int i = 0; i < 3; i++)
            [q addOperationWithBlock:^{ usleep(20000); log(@"before"); }];
        [q addBarrierBlock:^{ log(@"barrier"); }];
        [q addOperationWithBlock:^{ log(@"after"); }];
        [q waitUntilAllOperationsAreFinished];
        report("the barrier runs after earlier operations and before later ones", [order isEqual:@[@"before", @"before", @"before", @"barrier", @"after"]]);
        report("progress keeps caller totalUnitCount and counts only user operations", [progress totalUnitCount] == 4 && [progress completedUnitCount] == 4);

        NSOperationQueue *chained = [[[NSOperationQueue alloc] init] autorelease];
        [chained setMaxConcurrentOperationCount:4];
        NSMutableArray *chainOrder = [NSMutableArray array];
        void (^logChain)(NSString *) = ^(NSString *s) { [lock lock]; [chainOrder addObject:s]; [lock unlock]; };
        [chained setSuspended:YES];
        [chained addOperationWithBlock:^{ usleep(15000); logChain(@"op1"); }];
        [chained addBarrierBlock:^{ logChain(@"b1"); }];
        [chained addOperationWithBlock:^{ usleep(15000); logChain(@"op2"); }];
        [chained addBarrierBlock:^{ logChain(@"b2"); }];
        [chained addOperationWithBlock:^{ logChain(@"op3"); }];
        [chained setSuspended:NO];
        [chained waitUntilAllOperationsAreFinished];
        report("chained barriers serialize consecutive waves", [chainOrder isEqual:@[@"op1", @"b1", @"op2", @"b2", @"op3"]]);

        BOOL nilBarrierRaised = NO;
        @try { [chained addBarrierBlock:nil]; }
        @catch (NSException *e) { nilBarrierRaised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("addBarrierBlock:nil raises NSInvalidArgumentException", nilBarrierRaised);

        NSOperation *baseOp = [[[NSOperation alloc] init] autorelease];
        report("base NSOperation isAsynchronous defaults to NO", ![baseOp isAsynchronous]);
        report("NSBlockOperation isAsynchronous defaults to NO", ![[NSBlockOperation blockOperationWithBlock:^{}] isAsynchronous]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
