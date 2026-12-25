// CFLAGS: -framework Foundation
// Guest test: -performSelector:onThread: and -performSelectorOnMainThread: calls made by one thread
// are performed in the order they were made, also when performs of several run loop modes are
// pending at once.
#import <Foundation/Foundation.h>

#define PERFORMS 200

static NSString * const customMode = @"PerformOrderTestMode";
static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface Recorder : NSObject {
@public
    int count;
    int values[2 * PERFORMS];
}
- (void)record:(NSNumber *)value;
@end

@implementation Recorder
- (void)record:(NSNumber *)value
{
    if (count < 2 * PERFORMS)
        values[count] = [value intValue];
    count++;
}
@end

static void post(Recorder *recorder, NSThread *thread, NSString *mode, int first)
{
    for (int i = first; i < first + PERFORMS; i++)
        [recorder performSelector:@selector(record:) onThread:thread withObject:@(i) waitUntilDone:NO
                            modes:@[mode]];
}

static void runUntilCount(Recorder *recorder, NSString *mode, int count)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5];
    while (recorder->count < count && [end timeIntervalSinceNow] > 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        [[NSRunLoop currentRunLoop] runMode:mode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        [pool drain];
    }
}

static BOOL inOrder(Recorder *recorder, int count)
{
    if (recorder->count != count)
        return NO;
    for (int i = 0; i < count; i++)
        if (recorder->values[i] != i)
            return NO;
    return YES;
}

static BOOL await(dispatch_semaphore_t semaphore)
{
    return dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0;
}

@interface Target : NSObject {
@public
    Recorder *recorder;
    dispatch_semaphore_t posted;
    dispatch_semaphore_t finished;
}
- (void)run;
@end

@implementation Target
// the run loop starts only once every perform is pending
- (void)run
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if (await(posted))
        runUntilCount(recorder, NSDefaultRunLoopMode, PERFORMS);
    dispatch_semaphore_signal(finished);
    [pool drain];
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSThread *mainThread = [NSThread mainThread];

    Recorder *own = [[Recorder alloc] init];
    for (int i = 0; i < PERFORMS; i++)
        [own performSelectorOnMainThread:@selector(record:) withObject:@(i) waitUntilDone:NO];
    runUntilCount(own, NSDefaultRunLoopMode, PERFORMS);
    report("main thread to itself", inOrder(own, PERFORMS));

    Recorder *fromThread = [[Recorder alloc] init];
    dispatch_semaphore_t queued = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSAutoreleasePool *blockPool = [[NSAutoreleasePool alloc] init];
        post(fromThread, mainThread, NSDefaultRunLoopMode, 0);
        dispatch_semaphore_signal(queued);
        [blockPool drain];
    });
    BOOL ok = await(queued);
    if (ok)
        runUntilCount(fromThread, NSDefaultRunLoopMode, PERFORMS);
    report("second thread to the main thread", ok && inOrder(fromThread, PERFORMS));

    Target *target = [[Target alloc] init];
    target->recorder = [[Recorder alloc] init];
    target->posted = dispatch_semaphore_create(0);
    target->finished = dispatch_semaphore_create(0);
    NSThread *thread = [[NSThread alloc] initWithTarget:target selector:@selector(run) object:nil];
    [thread start];
    post(target->recorder, thread, NSDefaultRunLoopMode, 0);
    dispatch_semaphore_signal(target->posted);
    ok = await(target->finished);
    report("main thread to a second thread", ok && inOrder(target->recorder, PERFORMS));

    // the default mode drains while the custom mode's performs stay pending, then both get more
    Recorder *inDefault = [[Recorder alloc] init];
    Recorder *inCustom = [[Recorder alloc] init];
    for (int round = 0; round < 2; round++) {
        for (int i = round * PERFORMS; i < (round + 1) * PERFORMS; i++) {
            [inDefault performSelector:@selector(record:) onThread:mainThread withObject:@(i)
                         waitUntilDone:NO modes:@[NSDefaultRunLoopMode]];
            [inCustom performSelector:@selector(record:) onThread:mainThread withObject:@(i)
                        waitUntilDone:NO modes:@[customMode]];
        }
        runUntilCount(inDefault, NSDefaultRunLoopMode, (round + 1) * PERFORMS);
    }
    report("default mode among custom mode performs", inOrder(inDefault, 2 * PERFORMS));
    report("custom mode performs wait for their mode", inCustom->count == 0);
    runUntilCount(inCustom, customMode, 2 * PERFORMS);
    report("custom mode", inOrder(inCustom, 2 * PERFORMS));

    [pool drain];
    printf(failures ? "FAILED\n" : "OK\n");
    return failures != 0;
}
