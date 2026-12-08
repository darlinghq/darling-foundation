// Posting a notification does not return until the block of every observer added with
// -addObserverForName:object:queue:usingBlock: has run, also when the block runs on another operation queue (observed on
// macOS 26.7.3 and Mac OS X 10.14.4). A poster that already runs on the observer's queue (also the main queue, from the main
// thread) has the block run in place instead of waiting for itself.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    failures += !ok;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    // nothing here may block for ever: a post that waits for itself must fail the test, not hang it
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{
        printf("FAIL: timed out (a post deadlocked)\n");
        _exit(2);
    });
    @autoreleasepool {
        NSNotificationCenter *center = [[NSNotificationCenter alloc] init];
        NSOperationQueue *queue = [[NSOperationQueue alloc] init];

        // the post returns only after a slow block on another queue has run
        __block int slow = 0;
        __block BOOL slowOffThread = NO;
        NSThread *poster = [NSThread currentThread];
        id slowToken = [center addObserverForName:@"Slow" object:nil queue:queue usingBlock:^(NSNotification *note) {
            usleep(300000);
            slowOffThread = [NSThread currentThread] != poster;
            slow++;
        }];
        NSDate *start = [NSDate date];
        [center postNotificationName:@"Slow" object:nil];
        NSTimeInterval elapsed = -[start timeIntervalSinceNow];
        expect("the block has run when the post returns", slow == 1);
        expect("the post took as long as the block", elapsed >= 0.25);
        expect("the block ran on the observer's queue's thread, not the poster's", slowOffThread);
        // a removal right after the post finds the delivery done
        [center removeObserver:slowToken];
        expect("removing right after the post does not run the block again", slow == 1);
        [center postNotificationName:@"Slow" object:nil];
        expect("a removed observer is not called", slow == 1);

        // the convenience forms and postNotification: wait too
        __block int forms = 0;
        id formsToken = [center addObserverForName:@"Forms" object:nil queue:queue usingBlock:^(NSNotification *note) {
            usleep(50000);
            forms++;
        }];
        [center postNotificationName:@"Forms" object:nil];
        [center postNotificationName:@"Forms" object:nil userInfo:nil];
        [center postNotification:[NSNotification notificationWithName:@"Forms" object:nil]];
        expect("all three post forms wait for the block", forms == 3);
        [center removeObserver:formsToken];

        // a one-shot observer runs once for two back-to-back posts
        __block int once = 0;
        __block id onceToken = nil;
        onceToken = [center addObserverForName:@"Once" object:nil queue:queue usingBlock:^(NSNotification *note) {
            [center removeObserver:onceToken];
            once++;
        }];
        [center postNotificationName:@"Once" object:nil];
        [center postNotificationName:@"Once" object:nil];
        expect("a one-shot observer runs once for two back-to-back posts", once == 1);

        // every observer gets the posted notification itself; observers of one serial queue run in registration order
        NSOperationQueue *serial = [[NSOperationQueue alloc] init];
        serial.maxConcurrentOperationCount = 1;
        NSMutableString *order = [NSMutableString string];
        __block id seenA = nil, seenB = nil, seenC = nil;
        id a = [center addObserverForName:@"Order" object:nil queue:serial usingBlock:^(NSNotification *note) {
            usleep(100000);
            [order appendString:@"a"];
            seenA = note;
        }];
        id b = [center addObserverForName:@"Order" object:nil queue:serial usingBlock:^(NSNotification *note) {
            [order appendString:@"b"];
            seenB = note;
        }];
        id c = [center addObserverForName:@"Order" object:nil queue:nil usingBlock:^(NSNotification *note) {
            seenC = note;
        }];
        NSNotification *posted = [NSNotification notificationWithName:@"Order" object:nil];
        [center postNotification:posted];
        expect("two observers of one serial queue run in registration order", [order isEqualToString:@"ab"]);
        expect("every observer receives the posted notification object", seenA == posted && seenB == posted && seenC == posted);
        [center removeObserver:a];
        [center removeObserver:b];
        [center removeObserver:c];

        // posting from an operation that runs on the observer's own serial queue does not deadlock; the block runs in place
        NSOperationQueue *own = [[NSOperationQueue alloc] init];
        own.maxConcurrentOperationCount = 1;
        __block int ownRan = 0;
        __block NSThread *ownBlockThread = nil, *ownPosterThread = nil;
        __block int ownAfterPost = -1;
        id ownToken = [center addObserverForName:@"Own" object:nil queue:own usingBlock:^(NSNotification *note) {
            ownRan++;
            ownBlockThread = [NSThread currentThread];
        }];
        [own addOperationWithBlock:^{
            ownPosterThread = [NSThread currentThread];
            [center postNotificationName:@"Own" object:nil];
            ownAfterPost = ownRan;
        }];
        [own waitUntilAllOperationsAreFinished];
        expect("posting from the observer's own queue returns with the block run", ownAfterPost == 1);
        expect("the block ran in place on the poster's thread", ownBlockThread != nil && ownBlockThread == ownPosterThread);
        [center removeObserver:ownToken];

        // the main queue, posted to from the main thread: run in place, no run loop needed
        __block int mainRan = 0;
        __block BOOL mainBlockOnMain = NO;
        id mainToken = [center addObserverForName:@"Main" object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            mainRan++;
            mainBlockOnMain = [NSThread isMainThread];
        }];
        [center postNotificationName:@"Main" object:nil];
        expect("a main-queue observer posted to from the main thread has run on return, on the main thread", mainRan == 1 && mainBlockOnMain);

        // the main queue, posted to from another thread while the main thread runs its run loop
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block int mainAtReturn = -1;
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            [center postNotificationName:@"Main" object:nil];
            mainAtReturn = mainRan;
            dispatch_semaphore_signal(done);
        });
        NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
        while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0 && [limit timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        expect("a post from another thread returns after the main-queue block has run", mainAtReturn == 2);
        [center removeObserver:mainToken];
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASS");
    return failures != 0;
}
