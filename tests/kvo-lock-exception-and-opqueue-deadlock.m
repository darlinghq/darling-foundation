// Verifies KVO observer registration lock exception safety and NSOperationQueue
// lock ordering under concurrent KVO and operation completion.
// Built without ARC: clang -framework Foundation kvo-lock-exception-and-opqueue-deadlock.m
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int g_failures;
#define EXPECT(cond) do { \
        if (!(cond)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #cond); g_failures++; } \
    } while (0)

@interface KVOBox : NSObject {
    NSString *_title;
}
@property (nonatomic, copy) NSString *title;
@end

@implementation KVOBox
@synthesize title = _title;
- (void)dealloc {
    [_title release];
    [super dealloc];
}
- (id)valueForUndefinedKey:(NSString *)key {
    [NSException raise:NSUndefinedKeyException format:@"undefined key %@", key];
    return nil;
}
@end

@interface KVOListener : NSObject {
@public
    volatile int count;
    BOOL throwOnObserve;
    NSOperationQueue *inspectedQueue;
    // when set, the callback asks another thread to read the queue and waits for it
    BOOL queryFromOtherThread;
    volatile int queryTimeouts;
}
@end

@implementation KVOListener
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    __sync_fetch_and_add(&count, 1);
    if (inspectedQueue != nil) {
        (void)[inspectedQueue operationCount];
        (void)[[inspectedQueue operations] count];
    }
    if (queryFromOtherThread && inspectedQueue != nil) {
        // A queue that notifies its observers while holding its lock cannot answer
        // another thread here: that thread would wait for the lock this thread holds.
        // The semaphore is kept by the block and intentionally not released here, since
        // after a timeout the block still signals it later.
        NSOperationQueue *q = inspectedQueue;
        dispatch_semaphore_t answered = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            (void)[q operationCount];
            (void)[q operations];
            dispatch_semaphore_signal(answered);
        });
        if (dispatch_semaphore_wait(answered, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0) {
            __sync_fetch_and_add(&queryTimeouts, 1);
        }
    }
    if (throwOnObserve) {
        [NSException raise:NSGenericException format:@"observer boom"];
    }
}
@end

@interface WorkOp : NSOperation
@end

@implementation WorkOp
- (void)main {
    [NSThread sleepForTimeInterval:0.001];
}
@end

int main(void) {
    // a regression of the lock ordering shows up as a hang
    alarm(120);
    @autoreleasepool {
        KVOBox *box = [[KVOBox alloc] init];
        KVOListener *listener = [[KVOListener alloc] init];

        // Prime KVO registration lock initialization before testing exception paths.
        [box addObserver:listener forKeyPath:@"title" options:NSKeyValueObservingOptionNew context:NULL];
        [box removeObserver:listener forKeyPath:@"title"];

        // 1. Removing an unregistered observer raises but must not leak the KVO lock.
        BOOL caught = NO;
        @try {
            [box removeObserver:listener forKeyPath:@"title"];
        } @catch (NSException *e) {
            caught = YES;
        }
        EXPECT(caught);

        // Another thread must be able to register/unregister KVO without deadlocking.
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block BOOL workerOK = NO;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            KVOBox *b2 = [[KVOBox alloc] init];
            KVOListener *l2 = [[KVOListener alloc] init];
            [b2 addObserver:l2 forKeyPath:@"title" options:NSKeyValueObservingOptionNew context:NULL];
            b2.title = @"hello";
            [b2 removeObserver:l2 forKeyPath:@"title"];
            workerOK = (l2->count == 1);
            [l2 release];
            [b2 release];
            dispatch_semaphore_signal(sem);
        });
        long waited = dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
        EXPECT(waited == 0);
        EXPECT(workerOK);
        dispatch_release(sem);

        // 2. Exception during NSKeyValueObservingOptionInitial getter or callback must not leak lock.
        BOOL caughtInitial = NO;
        @try {
            [box addObserver:listener forKeyPath:@"noSuchKey"
                     options:NSKeyValueObservingOptionInitial | NSKeyValueObservingOptionNew
                     context:NULL];
        } @catch (NSException *e) {
            caughtInitial = YES;
        }
        EXPECT(caughtInitial);

        listener->throwOnObserve = YES;
        BOOL caughtCallback = NO;
        @try {
            [box addObserver:listener forKeyPath:@"title"
                     options:NSKeyValueObservingOptionInitial | NSKeyValueObservingOptionNew
                     context:NULL];
        } @catch (NSException *e) {
            caughtCallback = YES;
        }
        EXPECT(caughtCallback);
        listener->throwOnObserve = NO;

        // Verify KVO still works on another thread after initial-option exceptions.
        dispatch_semaphore_t sem2 = dispatch_semaphore_create(0);
        __block BOOL worker2OK = NO;
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            KVOBox *b3 = [[KVOBox alloc] init];
            KVOListener *l3 = [[KVOListener alloc] init];
            [b3 addObserver:l3 forKeyPath:@"title" options:NSKeyValueObservingOptionNew context:NULL];
            b3.title = @"world";
            [b3 removeObserver:l3 forKeyPath:@"title"];
            worker2OK = (l3->count == 1);
            [l3 release];
            [b3 release];
            dispatch_semaphore_signal(sem2);
        });
        EXPECT(dispatch_semaphore_wait(sem2, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        EXPECT(worker2OK);
        dispatch_release(sem2);

        // 3. Concurrent NSOperationQueue add/barrier/finish with KVO observer querying the queue.
        NSOperationQueue *q = [[NSOperationQueue alloc] init];
        [q setMaxConcurrentOperationCount:4];
        KVOListener *qObserver = [[KVOListener alloc] init];
        qObserver->inspectedQueue = q;
        [q addObserver:qObserver forKeyPath:@"operationCount" options:NSKeyValueObservingOptionNew context:NULL];
        for (int i = 0; i < 40; i++) {
            WorkOp *op = [[WorkOp alloc] init];
            [q addOperation:op];
            [op release];
            if (i == 20) {
                [q addBarrierBlock:^{}];
            }
        }
        [q waitUntilAllOperationsAreFinished];
        [q removeObserver:qObserver forKeyPath:@"operationCount"];
        EXPECT(qObserver->count > 0);
        [qObserver release];
        [q release];

        // 4. An observer of the queue that needs another thread to read the queue must not
        // deadlock: the notifications for adding and for finishing an operation are posted
        // without the queue lock held.
        NSOperationQueue *q2 = [[NSOperationQueue alloc] init];
        [q2 setMaxConcurrentOperationCount:2];
        KVOListener *crossObserver = [[KVOListener alloc] init];
        crossObserver->inspectedQueue = q2;
        crossObserver->queryFromOtherThread = YES;
        [q2 addObserver:crossObserver forKeyPath:@"operationCount" options:NSKeyValueObservingOptionNew context:NULL];
        [q2 addObserver:crossObserver forKeyPath:@"operations" options:NSKeyValueObservingOptionNew context:NULL];
        for (int i = 0; i < 4; i++) {
            WorkOp *op = [[WorkOp alloc] init];
            [q2 addOperation:op];
            [op release];
        }
        [q2 addBarrierBlock:^{}];
        [q2 waitUntilAllOperationsAreFinished];
        EXPECT(crossObserver->count > 0);
        EXPECT(crossObserver->queryTimeouts == 0);
        [q2 removeObserver:crossObserver forKeyPath:@"operationCount"];
        [q2 removeObserver:crossObserver forKeyPath:@"operations"];
        [crossObserver release];
        [q2 release];

        [listener release];
        [box release];
    }
    if (g_failures) {
        fprintf(stderr, "FAIL: %d failure(s)\n", g_failures);
        return 1;
    }
    printf("PASS\n");
    return 0;
}
