// Copyright (C) 2026 Darling Team
//
// Guest test: NSThread leak, priority, sleep, name, exit notification, and
// performSelector edge-case fixes.
#import <Foundation/Foundation.h>
extern id NSThreadSharedInstance(NSString *className);
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <math.h>
#include <unistd.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface ThreadTarget : NSObject {
@public
    BOOL ran;
}
- (void)work:(id)arg;
@end

@implementation ThreadTarget
- (void)work:(id)arg
{
    (void)arg;
    ran = YES;
}
@end

int main(void)
{
    @autoreleasepool {
        [NSThread sleepForTimeInterval:0.0];
        [NSThread sleepForTimeInterval:-1.0];
        [NSThread sleepForTimeInterval:NAN];
        report("sleepForTimeInterval ignores <= 0 and NaN", YES);

        NSThread *cur = [NSThread currentThread];
        report("threadPriority is not NaN", !isnan([cur threadPriority]));
        report("setThreadPriority:NaN returns NO", ![NSThread setThreadPriority:NAN]);

        [cur setName:nil];
        [cur setName:@"guest-test-thread"];
        report("name round-trips", [[cur name] isEqualToString:@"guest-test-thread"]);

        report("callStackReturnAddresses non-empty", [[NSThread callStackReturnAddresses] count] > 0);
        report("callStackSymbols non-empty", [[NSThread callStackSymbols] count] > 0);

        dispatch_semaphore_t exited = dispatch_semaphore_create(0);
        ThreadTarget *tgt = [[ThreadTarget alloc] init];
        NSThread *t = [[NSThread alloc] initWithTarget:tgt selector:@selector(work:) object:nil];
        id obs = [[NSNotificationCenter defaultCenter]
            addObserverForName:NSThreadWillExitNotification
                        object:t
                         queue:nil
                    usingBlock:^(NSNotification *note) {
                        (void)note;
                        dispatch_semaphore_signal(exited);
                    }];
        [t start];
        BOOL gotExit = dispatch_semaphore_wait(exited, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;
        report("thread target ran and NSThreadWillExitNotification posted thread object",
               gotExit && tgt->ran && [t isFinished]);
        [[NSNotificationCenter defaultCenter] removeObserver:obs];
        dispatch_release(exited);
        [t release];
        [tgt release];

        [cur performSelector:@selector(description) onThread:nil withObject:nil waitUntilDone:YES];
        [cur performSelector:@selector(description) onThread:cur withObject:nil waitUntilDone:YES modes:@[]];
        report("performSelector nil thread / empty modes do not deadlock", YES);

        report("NSThreadSharedInstance unknown class returns nil",
               NSThreadSharedInstance(@"NoSuchDarlingTestClass") == nil);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
