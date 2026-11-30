// Guest test: -performSelector:onThread:withObject:waitUntilDone: with waitUntilDone YES does not
// return before the selector has finished, also when the condition the caller waits on is woken
// without the performer being done (condition variables may wake spuriously).
//
// A spurious wakeup cannot be provoked from outside, so the performed method broadcasts the waiting
// caller's condition itself, found through the instance variables of the thread's pending performers
// ("_performers" of NSThread, "waiter" and "target" of its elements), and then keeps working.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static id ivarOf(id object, const char *name)
{
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    return ivar ? object_getIvar(object, ivar) : nil;
}

@interface Probe : NSObject {
@public
    NSThread *worker;
    volatile BOOL finished;
    BOOL woke;
}
- (void)broadcastThenFinishSlowly;
@end

@implementation Probe

- (void)broadcastThenFinishSlowly
{
    // let the caller reach its wait first
    usleep(100000);
    NSArray *pending;
    @synchronized(worker) {
        pending = [ivarOf(worker, "_performers") copy];
    }
    for (id info in pending) {
        if (ivarOf(info, "target") != self)
            continue;
        NSCondition *waiter = ivarOf(info, "waiter");
        [waiter lock];
        [waiter broadcast];
        [waiter unlock];
        woke = YES;
    }
    [pending release];
    // long enough for a caller that was woken to run on and read `finished`
    usleep(300000);
    finished = YES;
}

@end

int main(void)
{
    @autoreleasepool {
        Probe *probe = [[Probe alloc] init];
        __block BOOL ready = NO;
        __block BOOL stop = NO;
        NSThread *worker = [[NSThread alloc] initWithBlock:^{
            @autoreleasepool {
                // a port keeps the run loop from returning without sources
                [[NSRunLoop currentRunLoop] addPort:[NSMachPort port] forMode:NSDefaultRunLoopMode];
                ready = YES;
                while (!stop)
                    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                             beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }
        }];
        probe->worker = worker;
        [worker start];
        for (int i = 0; i < 200 && !ready; i++)
            usleep(10000);
        report("worker thread is running", ready);

        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block BOOL finishedWhenCallerReturned = NO;
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            [probe performSelector:@selector(broadcastThenFinishSlowly)
                          onThread:worker
                        withObject:nil
                     waitUntilDone:YES
                             modes:@[NSDefaultRunLoopMode]];
            finishedWhenCallerReturned = probe->finished;
            dispatch_semaphore_signal(done);
        });
        BOOL returned = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;

        report("the performer woke the waiting caller", probe->woke);
        report("the caller returned", returned);
        report("the caller returned only after the selector finished", finishedWhenCallerReturned);

        stop = YES;
    }
    printf(failures ? "FAILED\n" : "OK\n");
    return failures != 0;
}
