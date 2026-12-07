// A block observer with an operation queue that removes itself in its block (the one-shot pattern, for example a
// notification awaited by a continuation) runs once on a serial queue, however many posts were queued before the first delivery ran:
// removing an observer drops the deliveries that are still pending for it.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    failures += !ok;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSNotificationCenter *center = [[NSNotificationCenter alloc] init];
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 1;

        // the queue is busy while the posts happen, so both deliveries are pending before the first one runs
        dispatch_semaphore_t gate = dispatch_semaphore_create(0);
        [queue addOperationWithBlock:^{ dispatch_semaphore_wait(gate, DISPATCH_TIME_FOREVER); }];
        __block int count = 0;
        __block id token = nil;
        token = [center addObserverForName:@"Once" object:nil queue:queue usingBlock:^(NSNotification *note) {
            [center removeObserver:token];
            __sync_fetch_and_add(&count, 1);
        }];
        [center postNotificationName:@"Once" object:nil];
        [center postNotificationName:@"Once" object:nil];
        dispatch_semaphore_signal(gate);
        [queue waitUntilAllOperationsAreFinished];
        expect("a one-shot observer runs once for two posts queued before the first delivery", count == 1);

        // the same without the gate: two posts back to back, the observer removes itself in its block
        __block int plain = 0;
        __block id plainToken = nil;
        plainToken = [center addObserverForName:@"Plain" object:nil queue:queue usingBlock:^(NSNotification *note) {
            [center removeObserver:plainToken];
            __sync_fetch_and_add(&plain, 1);
        }];
        [center postNotificationName:@"Plain" object:nil];
        [center postNotificationName:@"Plain" object:nil];
        [queue waitUntilAllOperationsAreFinished];
        expect("a one-shot observer runs once for two back-to-back posts", plain == 1);

        // an observer that stays registered still gets every post
        __block int kept = 0;
        id keptToken = [center addObserverForName:@"Kept" object:nil queue:queue usingBlock:^(NSNotification *note) {
            __sync_fetch_and_add(&kept, 1);
        }];
        [center postNotificationName:@"Kept" object:nil];
        [center postNotificationName:@"Kept" object:nil];
        [queue waitUntilAllOperationsAreFinished];
        expect("a registered observer gets both posts", kept == 2);
        [center removeObserver:keptToken];
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASS");
    return failures != 0;
}
