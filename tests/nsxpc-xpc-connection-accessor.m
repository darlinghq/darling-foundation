// Copyright (C) 2026 Darling Team
//
// Guest test for the private accessor -[NSXPCConnection _xpcConnection] (QUIRK, see src/NSXPCConnection.m): it returns the
// underlying xpc_connection_t. After a round trip over an anonymous listener in this process, the returned object must be
// an XPC connection whose peer is this process; a listener-accepted connection and a mach-service connection carry one too.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <xpc/xpc.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

@protocol AccessorSvc
- (void)echo:(int)v reply:(void (^)(int))reply;
@end

@interface NSXPCConnection (XPCConnectionAccessorTest)
- (xpc_connection_t)_xpcConnection;
@end

static xpc_connection_t acceptedXPC;

@interface AccessorImpl : NSObject <AccessorSvc, NSXPCListenerDelegate>
@end
@implementation AccessorImpl
- (void)echo:(int)v reply:(void (^)(int))reply { reply(v); }
- (BOOL)listener:(NSXPCListener *)l shouldAcceptNewConnection:(NSXPCConnection *)c
{
    acceptedXPC = [c _xpcConnection];
    c.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(AccessorSvc)];
    c.exportedObject = self;
    [c resume];
    return YES;
}
@end

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        AccessorImpl *impl = [[AccessorImpl new] autorelease];
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        listener.delegate = impl;
        [listener resume];
        NSXPCConnection *c = [[[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint] autorelease];
        c.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(AccessorSvc)];
        [c resume];

        if (![c respondsToSelector:@selector(_xpcConnection)]) {
            report("NSXPCConnection responds to _xpcConnection", NO);
            return 1;
        }
        report("NSXPCConnection responds to _xpcConnection", YES);

        __block int got = -1;
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        id<AccessorSvc> proxy = [c remoteObjectProxyWithErrorHandler:^(NSError *e) { dispatch_semaphore_signal(done); }];
        [proxy echo:7 reply:^(int r) { got = r; dispatch_semaphore_signal(done); }];
        dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC));
        report("the connection is established (round trip)", got == 7);

        xpc_connection_t x = [c _xpcConnection];
        report("it returns a non-NULL object", x != NULL);
        report("it returns an XPC connection", x != NULL && xpc_get_type(x) == XPC_TYPE_CONNECTION);
        report("two calls return the same object", [c _xpcConnection] == x);
        report("its peer is this process", x != NULL && xpc_connection_get_pid(x) == getpid());

        report("a listener-accepted connection has a non-NULL XPC connection",
               acceptedXPC != NULL && xpc_get_type(acceptedXPC) == XPC_TYPE_CONNECTION);

        NSXPCConnection *mach = [[[NSXPCConnection alloc] initWithMachServiceName:@"org.darlinghq.test.xpc-connection-accessor"] autorelease];
        xpc_connection_t mx = [mach _xpcConnection];
        const char *name = mx ? xpc_connection_get_name(mx) : NULL;
        report("a mach-service connection's XPC connection carries the service name",
               name != NULL && strcmp(name, "org.darlinghq.test.xpc-connection-accessor") == 0);

        [c invalidate];
    }
    return failures ? 1 : 0;
}
