// A block observer with an operation queue that removes itself in its block (the one-shot pattern, for example a
// notification awaited by a continuation) runs once on a serial queue, however many posts were waiting for the first delivery to
// run: removing an observer drops the deliveries that are still pending for it. A post waits for the delivery, so several
// pending deliveries need several posting threads.
// Two threads posting while the queue is busy: Mac OS X 10.14.4 runs the observer twice, macOS 26.7.3 once, whatever SDK the
// program is linked against (x86_64 builds against SDK 10.6 to 26.0 probed on both; 10.14.4 cannot load programs linked against
// SDK 13 and later). Darling serves both, switched on the linked SDK (QUIRK at _NSNotificationDeliveryRunsAfterRemoval in
// NSNotificationCenter.m; the 10.14 cutoff is a guess): SDK 10.14 and earlier get the Mojave behaviour (twice), later SDKs the
// newer one (once). This test checks the side it is linked against, so build it twice for x86_64 and i386:
//   old side (twice):  -Wl,-platform_version,macos,10.13,10.14   (10.6 gives the same)
//   new side (once):   -Wl,-platform_version,macos,10.13,26.0    (10.15 gives the same)
// An optional argument, "old" or "new", makes the test fail when it is linked against the other side. The sequential cases
// below are the same on both.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failures;
extern uint32_t dyld_get_program_sdk_version(void);

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    failures += !ok;
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    // the same cutoff as the helper in NSNotificationCenter.m
    BOOL oldSide = dyld_get_program_sdk_version() <= 0x000a0e00;
    printf("linked SDK 0x%x: %s side\n", dyld_get_program_sdk_version(), oldSide ? "old" : "new");
    if (argc > 1)
        expect("the program is linked against the expected side", strcmp(argv[1], oldSide ? "old" : "new") == 0);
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
        dispatch_group_t posters = dispatch_group_create();
        for (int i = 0; i < 2; i++)
            dispatch_group_async(posters, dispatch_get_global_queue(0, 0), ^{ [center postNotificationName:@"Once" object:nil]; });
        usleep(300000);
        dispatch_semaphore_signal(gate);
        dispatch_group_wait(posters, DISPATCH_TIME_FOREVER);
        [queue waitUntilAllOperationsAreFinished];
        if (oldSide)
            expect("old SDK: a one-shot observer runs twice for two posts waiting for the first delivery (Mojave)", count == 2);
        else
            expect("new SDK: a one-shot observer runs once for two posts waiting for the first delivery (macOS 26)", count == 1);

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
