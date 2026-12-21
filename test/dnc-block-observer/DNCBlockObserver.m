#import <Foundation/Foundation.h>
#include <stdio.h>
#include <pthread.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failures++; } } while (0)

static void post(NSDistributedNotificationCenter *c, NSString *name, NSString *object)
{
    [c postNotificationName:name object:object userInfo:nil deliverImmediately:YES];
}

int main(void)
{
    @autoreleasepool {
        NSDistributedNotificationCenter *c = [NSDistributedNotificationCenter defaultCenter];
        NSString *name = @"org.darlinghq.test.dnc-block-observer";
        __block int inline_calls = 0, queued_calls = 0;
        __block pthread_t inline_thread;
        __block NSString *seenObject = nil;

        id tokenA = [c addObserverForName:name object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
            queue:nil usingBlock:^(NSNotification *n) {
                inline_calls++;
                inline_thread = pthread_self();
                seenObject = [[n object] copy];
            }];
        expect(tokenA != nil, "token returned");

        NSOperationQueue *q = [[NSOperationQueue alloc] init];
        id tokenB = [c addObserverForName:name object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
            queue:q usingBlock:^(NSNotification *n) { queued_calls++; }];

        post(c, name, @"obj");
        [q waitUntilAllOperationsAreFinished];
        expect(inline_calls == 1, "nil-queue block runs once");
        expect(pthread_equal(inline_thread, pthread_self()), "nil-queue block runs on the posting thread");
        expect([seenObject isEqual:@"obj"], "notification object delivered");
        expect(queued_calls == 1, "queued block runs once");

        [c removeObserver:tokenA];
        post(c, name, @"obj");
        [q waitUntilAllOperationsAreFinished];
        expect(inline_calls == 1, "removed token no longer called");
        expect(queued_calls == 2, "other token still called");

        [c removeObserver:tokenB name:name object:nil];
        post(c, name, @"obj");
        [q waitUntilAllOperationsAreFinished];
        expect(queued_calls == 2, "removeObserver:name:object: removes token");
        [q release];
        [seenObject release];
    }
    if (!failures) printf("PASS\n");
    return failures ? 1 : 0;
}
