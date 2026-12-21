// Copyright (C) 2026 Darling Team
//
// Guest test (manual; tests/ is not wired into the build) for -[NSXPCConnection _setQueue:] (see the QUIRK note in
// src/NSXPCConnection.m): replies run on the given queue, also when it is set after -resume; the connection's events
// (the invalidation handler) run on it too; a NULL queue raises NSInvalidArgumentException and the connection keeps
// working. The same test passes on macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <stdio.h>

@protocol NSXPCSetQueueSvc
- (void)echo:(int)v reply:(void (^)(int))reply;
@end
@interface NSXPCSetQueueImpl : NSObject <NSXPCSetQueueSvc, NSXPCListenerDelegate> @end
@implementation NSXPCSetQueueImpl
- (void)echo:(int)v reply:(void (^)(int))reply { reply(v); }
- (BOOL)listener:(NSXPCListener *)l shouldAcceptNewConnection:(NSXPCConnection *)c {
    c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(NSXPCSetQueueSvc)];
    c.exportedObject = self; [c resume]; return YES; }
@end

@interface NSXPCConnection (NSXPCSetQueueTest)
- (void)_setQueue:(dispatch_queue_t)queue;
@end

static int roundTrip(NSXPCConnection *c, int v, const void *queueKey, BOOL *onQueue) {
    __block int got = -1;
    __block BOOL on = NO;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    id<NSXPCSetQueueSvc> proxy = [c remoteObjectProxyWithErrorHandler:^(NSError *e) { dispatch_semaphore_signal(s); }];
    [proxy echo:v reply:^(int r) { got = r; on = dispatch_get_specific(queueKey) != NULL; dispatch_semaphore_signal(s); }];
    dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC));
    dispatch_release(s);
    *onQueue = on;
    return got;
}

static dispatch_queue_t makeQueue(const char *name, const void *key) {
    dispatch_queue_t q = dispatch_queue_create(name, DISPATCH_QUEUE_SERIAL);
    dispatch_queue_set_specific(q, key, (void *)key, NULL);
    return q;
}

int main(void) {
    @autoreleasepool {
        static char key1, key2;
        NSXPCSetQueueImpl *impl = [[NSXPCSetQueueImpl new] autorelease];
        NSXPCListener *l = [NSXPCListener anonymousListener];
        l.delegate = impl; [l resume];
        NSXPCConnection *c = [[[NSXPCConnection alloc] initWithListenerEndpoint:l.endpoint] autorelease];
        c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(NSXPCSetQueueSvc)];

        if (![c respondsToSelector:@selector(_setQueue:)]) { printf("FAIL _setQueue: missing\n"); return 1; }
        BOOL nullRaised = NO;
        @try { [c _setQueue:NULL]; }
        @catch (NSException *e) { nullRaised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        if (!nullRaised) { printf("FAIL a NULL queue does not raise NSInvalidArgumentException\n"); return 1; }
        dispatch_queue_t q1 = makeQueue("nsxpc.set-queue.1", &key1);
        [c _setQueue:q1];
        [c resume];

        BOOL on1 = NO;
        int r1 = roundTrip(c, 42, &key1, &on1);

        // Swapping after -resume must still take effect for the next reply.
        dispatch_queue_t q2 = makeQueue("nsxpc.set-queue.2", &key2);
        [c _setQueue:q2];
        BOOL on2 = NO;
        int r2 = roundTrip(c, 43, &key2, &on2);

        // Connection events follow the target queue: the invalidation handler runs on q2.
        __block BOOL invOnQueue = NO;
        dispatch_semaphore_t inv = dispatch_semaphore_create(0);
        c.invalidationHandler = ^{ invOnQueue = dispatch_get_specific(&key2) != NULL; dispatch_semaphore_signal(inv); };
        [c invalidate];
        long invTimedOut = dispatch_semaphore_wait(inv, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC));
        dispatch_release(inv);

        int ok = r1 == 42 && on1 && r2 == 43 && on2 && !invTimedOut && invOnQueue;
        printf("%s replies on the given queue (%d/%d, before/after resume), invalidation on it (%d, timeout %ld)\n",
               ok ? "PASS" : "FAIL", on1, on2, invOnQueue, invTimedOut);
        dispatch_release(q1);
        dispatch_release(q2);
        return ok ? 0 : 1;
    }
}
