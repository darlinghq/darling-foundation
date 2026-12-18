// Copyright (C) 2026 Lubos Dolezel
// Guest test: NSThread, NSOperation and NSOperationQueue report a valid QoS
// (NSQualityOfServiceDefault for fresh instances, UserInteractive for the main queue).
// Prints "PASS name" or "FAIL name (got 0x..)" per check; exits 1 on any failure.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(const char *name, NSInteger got, NSInteger want) {
    if (got == want) {
        printf("PASS %s\n", name);
    } else {
        printf("FAIL %s (got 0x%lx)\n", name, (long)got);
        failures++;
    }
}

static int isValid(NSInteger q) {
    return q == NSQualityOfServiceUserInteractive || q == NSQualityOfServiceUserInitiated ||
           q == NSQualityOfServiceUtility || q == NSQualityOfServiceBackground || q == NSQualityOfServiceDefault;
}

static void expectValid(const char *name, NSInteger got) {
    if (isValid(got)) {
        printf("PASS %s\n", name);
    } else {
        printf("FAIL %s (got 0x%lx)\n", name, (long)got);
        failures++;
    }
}

@interface PlainOp : NSOperation
@end
@implementation PlainOp
- (void)main {}
@end

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSInteger def = NSQualityOfServiceDefault;

    NSThread *t = [[NSThread alloc] init];
    expect("thread alloc/init default", t.qualityOfService, def);
    t.qualityOfService = NSQualityOfServiceUtility;
    expect("thread setter round trip", t.qualityOfService, NSQualityOfServiceUtility);
    [t release];

    t = [[NSThread alloc] initWithBlock:^{}];
    expect("thread initWithBlock default", t.qualityOfService, def);
    [t release];

    expectValid("main thread valid", [NSThread mainThread].qualityOfService);
    expectValid("current thread valid", [NSThread currentThread].qualityOfService);

    NSOperation *op = [[PlainOp alloc] init];
    expect("operation subclass default", op.qualityOfService, def);
    op.qualityOfService = NSQualityOfServiceUtility;
    expect("operation setter round trip", op.qualityOfService, NSQualityOfServiceUtility);
    [op release];

    NSBlockOperation *bop = [NSBlockOperation blockOperationWithBlock:^{}];
    expect("block operation default", bop.qualityOfService, def);

    NSOperationQueue *q = [[NSOperationQueue alloc] init];
    expect("queue default", q.qualityOfService, def);
    q.qualityOfService = NSQualityOfServiceUtility;
    expect("queue setter round trip", q.qualityOfService, NSQualityOfServiceUtility);
    [q release];

    expect("main queue user interactive", [NSOperationQueue mainQueue].qualityOfService,
           NSQualityOfServiceUserInteractive);

    [pool release];
    return failures ? 1 : 0;
}
