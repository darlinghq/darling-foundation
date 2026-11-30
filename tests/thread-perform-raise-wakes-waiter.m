// Guest test: when the selector performed by -performSelector:onThread:withObject:waitUntilDone:
// raises, the caller that waits for it is still woken, and the thread keeps performing later
// selectors. The exception itself belongs to the thread's run loop, which here catches it.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface Probe : NSObject {
@public
    int performed;
}
- (void)raise;
- (void)count;
@end

@implementation Probe
- (void)raise { [NSException raise:@"ProbeException" format:@"raised by the performed selector"]; }
- (void)count { performed++; }
@end

int main(void)
{
    @autoreleasepool {
        Probe *probe = [[Probe alloc] init];
        __block BOOL ready = NO;
        __block BOOL stop = NO;
        __block int caught = 0;
        NSThread *worker = [[NSThread alloc] initWithBlock:^{
            @autoreleasepool {
                [[NSRunLoop currentRunLoop] addPort:[NSMachPort port] forMode:NSDefaultRunLoopMode];
                ready = YES;
                while (!stop) {
                    @try {
                        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
                    } @catch (NSException *exception) {
                        caught++;
                    }
                }
            }
        }];
        [worker start];
        for (int i = 0; i < 200 && !ready; i++)
            usleep(10000);
        report("worker thread is running", ready);

        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            [probe performSelector:@selector(raise)
                          onThread:worker
                        withObject:nil
                     waitUntilDone:YES
                             modes:@[NSDefaultRunLoopMode]];
            [probe performSelector:@selector(count)
                          onThread:worker
                        withObject:nil
                     waitUntilDone:YES
                             modes:@[NSDefaultRunLoopMode]];
            dispatch_semaphore_signal(done);
        });
        BOOL returned = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0;

        report("the caller waiting for a raising selector returned", returned);
        report("the run loop caught the exception", caught == 1);
        report("a later selector is performed", probe->performed == 1);

        stop = YES;
    }
    printf(failures ? "FAILED\n" : "OK\n");
    return failures != 0;
}
