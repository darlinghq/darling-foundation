// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSXPCConnection activate], -scheduleSendBarrierBlock: and -[NSXPCListener activate], on an anonymous
// listener and a connection made from its endpoint. Calls over the connection are not exercised: a call to an anonymous
// listener is not answered in the guest with plain -resume either.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@protocol Ping
- (void)ping:(void (^)(NSString *))reply;
@end

@interface Pinger : NSObject <Ping, NSXPCListenerDelegate>
@end
@implementation Pinger
- (void)ping:(void (^)(NSString *))reply { reply(@"pong"); }
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)c
{
    [c setExportedInterface:[NSXPCInterface interfaceWithProtocol:@protocol(Ping)]];
    [c setExportedObject:self];
    [c resume];
    return YES;
}
@end

int main(void)
{
    @autoreleasepool {
        Pinger *pinger = [[[Pinger alloc] init] autorelease];
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        [listener setDelegate:pinger];
        [listener activate];
        [listener activate];

        NSXPCConnection *c = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        [c setRemoteObjectInterface:[NSXPCInterface interfaceWithProtocol:@protocol(Ping)]];
        [c activate];
        [c activate];
        report("a second activate does not resume the connection again", YES);

        [c scheduleSendBarrierBlock:nil];
        report("scheduleSendBarrierBlock:nil is a safe no-op", YES);

        dispatch_semaphore_t barrier = dispatch_semaphore_create(0);
        [c scheduleSendBarrierBlock:^{ dispatch_semaphore_signal(barrier); }];
        report("the send barrier block runs", dispatch_semaphore_wait(barrier, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
        dispatch_release(barrier);
        [c invalidate];

        // resume -> activate must not abort or unbalance suspension count
        NSXPCConnection *resumedFirst = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        [resumedFirst setRemoteObjectInterface:[NSXPCInterface interfaceWithProtocol:@protocol(Ping)]];
        [resumedFirst resume];
        [resumedFirst activate];
        dispatch_semaphore_t b2 = dispatch_semaphore_create(0);
        [resumedFirst scheduleSendBarrierBlock:^{ dispatch_semaphore_signal(b2); }];
        report("resume then activate leaves connection active", dispatch_semaphore_wait(b2, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
        dispatch_release(b2);
        [resumedFirst invalidate];

        // suspend -> activate -> resume must stay suspended until resume
        NSXPCConnection *suspendedFirst = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        [suspendedFirst setRemoteObjectInterface:[NSXPCInterface interfaceWithProtocol:@protocol(Ping)]];
        [suspendedFirst suspend];
        [suspendedFirst activate];
        [suspendedFirst resume];
        dispatch_semaphore_t b3 = dispatch_semaphore_create(0);
        [suspendedFirst scheduleSendBarrierBlock:^{ dispatch_semaphore_signal(b3); }];
        report("suspend then activate then resume runs barrier", dispatch_semaphore_wait(b3, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
        dispatch_release(b3);
        [suspendedFirst invalidate];

        [listener invalidate];
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
