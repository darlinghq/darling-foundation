#import <Foundation/Foundation.h>
#include <stdio.h>
#include <pthread.h>
#include <dispatch/dispatch.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failures++; } } while (0)

static BOOL witnessDied;
@interface Witness : NSObject
@end
@implementation Witness
- (void)dealloc { witnessDied = YES; [super dealloc]; }
@end

// Darling and Apple deliver distributed notifications on the main run loop, so the main thread must spin it.
static BOOL spin(double seconds, BOOL (^done)(void))
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [end timeIntervalSinceNow] > 0)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    return done();
}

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
        __block BOOL queuedOnQ = NO, queuedOffPostingThread = NO;
        pthread_t poster = pthread_self();
        NSOperationQueue *q = [[NSOperationQueue alloc] init];

        id tokenA = [c addObserverForName:name object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
            queue:nil usingBlock:^(NSNotification *n) {
                inline_calls++;
                inline_thread = pthread_self();
                seenObject = [[n object] copy];
            }];
        expect(tokenA != nil, "token returned");

        // Delivery is FIFO, so once the sentinel (observed by a registration that is never removed) has
        // been delivered, any earlier wrong delivery has already run.
        NSString *sentinelName = @"org.darlinghq.test.dnc-block-observer.sentinel";
        __block int sentinels = 0;
        id tokenS = [c addObserverForName:sentinelName object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
            queue:nil usingBlock:^(NSNotification *n) { sentinels++; }];
        int sentinelsPosted = 0;

        id tokenB = [c addObserverForName:name object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
            queue:q usingBlock:^(NSNotification *n) {
                queued_calls++;
                queuedOnQ = [NSOperationQueue currentQueue] == q;
                queuedOffPostingThread = !pthread_equal(pthread_self(), poster);
            }];

        post(c, name, @"obj");
        expect(spin(10, ^BOOL{ return queued_calls >= 1 && inline_calls >= 1; }), "both blocks delivered");
        expect(inline_calls == 1, "nil-queue block runs once");
        expect(pthread_equal(inline_thread, pthread_self()), "nil-queue block runs on the main thread");
        expect([seenObject isEqual:@"obj"], "notification object delivered");
        expect(queued_calls == 1, "queued block runs once");
        expect(queuedOnQ, "queued block runs on the given queue");
        expect(queuedOffPostingThread, "queued block does not run on the posting thread");

        [c removeObserver:tokenA];
        post(c, name, @"obj");
        expect(spin(10, ^BOOL{ return queued_calls >= 2; }), "queued block delivered again");
        expect(inline_calls == 1, "removed token no longer called");
        expect(queued_calls == 2, "other token still called");

        [c removeObserver:tokenB name:name object:nil];
        post(c, name, @"obj");
        post(c, sentinelName, nil);
        sentinelsPosted++;
        expect(spin(10, ^BOOL{ return sentinels >= sentinelsPosted; }), "sentinel delivered after removal");
        [q waitUntilAllOperationsAreFinished];
        expect(queued_calls == 2, "removeObserver:name:object: removes token");

        // A block that removes its own token must keep its captures alive until it returns.
        NSString *selfName = @"org.darlinghq.test.dnc-block-observer.self-remove";
        __block id selfToken = nil;
        __block int selfCalls = 0, after = 0;
        __block BOOL diedEarly = YES;
        // Drain the pool before posting, so that only the center holds the registration.
        @autoreleasepool {
            Witness *witness = [[Witness alloc] init];
            selfToken = [c addObserverForName:selfName object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately
                queue:nil usingBlock:^(NSNotification *n) {
                    selfCalls++;
                    [c removeObserver:selfToken];
                    [witness retain]; [witness release];
                    after++;
                    diedEarly = witnessDied;
                }];
            [witness release]; // the block now holds the only reference
        }
        post(c, selfName, nil);
        spin(10, ^BOOL{ return after >= 1; });
        expect(selfCalls == 1 && after == 1, "self-removing block ran to completion");
        expect(!diedEarly, "captured object alive while the block ran");
        post(c, selfName, nil);
        post(c, sentinelName, nil);
        sentinelsPosted++;
        expect(spin(10, ^BOOL{ return sentinels >= sentinelsPosted; }), "sentinel delivered after self-removal");
        expect(selfCalls == 1, "self-removed token not called again");

        [c removeObserver:tokenS];
        [q release];
        [seenObject release];
    }
    if (!failures) printf("PASS\n");
    return failures ? 1 : 0;
}
