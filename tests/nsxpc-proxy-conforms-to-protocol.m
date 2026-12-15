// Copyright (C) 2026 Darling Team
//
// Guest test: an NSXPCConnection remote object proxy (direct, synchronous,
// cached, or decoded across an XPC reply) must conform to its NSXPCInterface's
// protocol and any inherited protocol, both via -conformsToProtocol: and
// class_conformsToProtocol(). Swift's `as?` cast on
// remoteObjectProxyWithErrorHandler: relies on this. Resetting protocol to nil
// must not attach a NULL protocol or crash protocol queries.
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

@protocol ProxyParentProto
- (void)parentPing:(void (^)(int))reply;
@end

@protocol ProxyChildProto <ProxyParentProto>
- (void)childPing:(void (^)(int))reply;
@end

@protocol ProxyUnrelatedProto
- (void)otherPing:(void (^)(int))reply;
@end

@protocol ProxyFactoryProto
- (void)makeChild:(void (^)(id<ProxyChildProto>))reply;
@end

@interface ProxyChildImpl : NSObject <ProxyChildProto>
@end

@implementation ProxyChildImpl
- (void)parentPing:(void (^)(int))reply { reply(11); }
- (void)childPing:(void (^)(int))reply { reply(42); }
@end

@interface ProxyFactoryImpl : NSObject <ProxyFactoryProto>
@end

@implementation ProxyFactoryImpl
- (void)makeChild:(void (^)(id<ProxyChildProto>))reply {
    ProxyChildImpl *child = [[[ProxyChildImpl alloc] init] autorelease];
    reply(child);
}
@end

@interface ProxyListenerDelegate : NSObject <NSXPCListenerDelegate> {
    ProxyFactoryImpl *_factory;
}
@property (retain) ProxyFactoryImpl *factory;
@end

@implementation ProxyListenerDelegate
@synthesize factory = _factory;
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)newConnection {
    (void)listener;
    NSXPCInterface *serverIface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyFactoryProto)];
    NSXPCInterface *childIface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyChildProto)];
    [serverIface setInterface: childIface forSelector: @selector(makeChild:) argumentIndex: 0 ofReply: YES];
    newConnection.exportedInterface = serverIface;
    newConnection.exportedObject = self.factory;
    [newConnection resume];
    return YES;
}
- (void)dealloc {
    [_factory release];
    [super dealloc];
}
@end

static int failures = 0;

#define CHECK(cond, msg) \
    do { \
        if (!(cond)) { \
            fprintf(stderr, "FAIL line %d: %s\n", __LINE__, msg); \
            failures++; \
        } \
    } while (0)

int main(void) {
    @autoreleasepool {
        NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyChildProto)];
        CHECK(iface != nil, "interfaceWithProtocol: returned nil");

        NSXPCConnection *conn = [[NSXPCConnection alloc] initWithServiceName: @"org.darlinghq.test.proxy-conforms"];
        conn.remoteObjectInterface = iface;

        id proxy = [conn remoteObjectProxyWithErrorHandler: ^(NSError *err) { (void) err; }];
        CHECK(proxy != nil, "remoteObjectProxyWithErrorHandler: returned nil");
        CHECK([proxy conformsToProtocol: @protocol(ProxyChildProto)], "proxy conforms to interface protocol");
        CHECK([proxy conformsToProtocol: @protocol(ProxyParentProto)], "proxy conforms to inherited parent protocol");
        CHECK(![proxy conformsToProtocol: @protocol(ProxyUnrelatedProto)], "proxy does not conform to unrelated protocol");
        CHECK(![proxy conformsToProtocol: nil], "proxy conformsToProtocol:nil returns NO");
        CHECK([[proxy class] conformsToProtocol: @protocol(ProxyChildProto)], "proxy class conforms to interface protocol");
        CHECK(class_conformsToProtocol([proxy class], @protocol(ProxyChildProto)), "class_conformsToProtocol for interface protocol");
        CHECK(class_conformsToProtocol([proxy class], @protocol(ProxyParentProto)), "class_conformsToProtocol for parent protocol");
        CHECK(!class_conformsToProtocol([proxy class], @protocol(ProxyUnrelatedProto)), "class_conformsToProtocol false for unrelated protocol");

        id syncProxy = [conn synchronousRemoteObjectProxyWithErrorHandler: ^(NSError *err) { (void) err; }];
        CHECK(syncProxy != nil, "synchronousRemoteObjectProxyWithErrorHandler: returned nil");
        CHECK([syncProxy conformsToProtocol: @protocol(ProxyChildProto)], "sync proxy conforms to interface protocol");
        CHECK([syncProxy conformsToProtocol: @protocol(ProxyParentProto)], "sync proxy conforms to parent protocol");
        CHECK(![syncProxy conformsToProtocol: @protocol(ProxyUnrelatedProto)], "sync proxy does not conform to unrelated protocol");

        // Second interface for the same protocol exercises the cached NSClassFromString path.
        NSXPCInterface *iface2 = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyChildProto)];
        NSXPCConnection *conn2 = [[NSXPCConnection alloc] initWithServiceName: @"org.darlinghq.test.proxy-conforms.2"];
        conn2.remoteObjectInterface = iface2;
        id proxy2 = [conn2 remoteObjectProxy];
        CHECK([proxy2 class] == [proxy class], "second interface reuses the same proxy class");
        CHECK([proxy2 conformsToProtocol: @protocol(ProxyChildProto)], "cached proxy conforms to interface protocol");

        // Connection without a remoteObjectInterface does not conform to arbitrary protocols.
        NSXPCConnection *plain = [[NSXPCConnection alloc] initWithServiceName: @"org.darlinghq.test.proxy-conforms.plain"];
        id plainProxy = [plain remoteObjectProxy];
        CHECK(plainProxy != nil, "plain remoteObjectProxy returned nil");
        CHECK(![plainProxy conformsToProtocol: @protocol(ProxyChildProto)], "plain proxy does not conform to ProxyChildProto");

        // Resetting protocol to nil must not attach a NULL protocol entry or crash protocol queries.
        NSXPCInterface *resetIface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyChildProto)];
        resetIface.protocol = nil;
        NSXPCConnection *resetConn = [[NSXPCConnection alloc] initWithServiceName: @"org.darlinghq.test.proxy-conforms.reset"];
        resetConn.remoteObjectInterface = resetIface;
        id resetProxy = [resetConn remoteObjectProxy];
        CHECK(resetProxy != nil, "nil-protocol proxy returned nil");
        CHECK(![resetProxy conformsToProtocol: @protocol(ProxyChildProto)], "nil-protocol proxy does not conform to ProxyChildProto");
        CHECK(![resetProxy conformsToProtocol: nil], "nil-protocol proxy conformsToProtocol:nil returns NO");
        unsigned int protoCount = 99;
        Protocol **protos = class_copyProtocolList([resetProxy class], &protoCount);
        CHECK(protoCount == 0, "nil-protocol proxy class has zero attached protocols");
        free(protos);

        // Decoded nested proxy returned via XPC reply must also conform to its argument interface protocol.
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        ProxyListenerDelegate *delegate = [[ProxyListenerDelegate alloc] init];
        delegate.factory = [[[ProxyFactoryImpl alloc] init] autorelease];
        listener.delegate = delegate;
        [listener resume];

        NSXPCConnection *nestedConn = [[NSXPCConnection alloc] initWithListenerEndpoint: [listener endpoint]];
        NSXPCInterface *clientIface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyFactoryProto)];
        NSXPCInterface *childIface = [NSXPCInterface interfaceWithProtocol: @protocol(ProxyChildProto)];
        [clientIface setInterface: childIface forSelector: @selector(makeChild:) argumentIndex: 0 ofReply: YES];
        nestedConn.remoteObjectInterface = clientIface;
        [nestedConn resume];

        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block id decodedProxy = nil;
        __block int pingValue = 0;
        __block NSError *xpcErr = nil;

        id<ProxyFactoryProto> factoryProxy = [nestedConn remoteObjectProxyWithErrorHandler: ^(NSError *err) {
            xpcErr = [err retain];
            dispatch_semaphore_signal(sem);
        }];
        [factoryProxy makeChild: ^(id<ProxyChildProto> childProxy) {
            decodedProxy = [(id)childProxy retain];
            if (childProxy != nil) {
                [childProxy childPing: ^(int val) {
                    pingValue = val;
                    dispatch_semaphore_signal(sem);
                }];
            } else {
                dispatch_semaphore_signal(sem);
            }
        }];

        long timedOut = dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
        CHECK(timedOut == 0, "nested proxy XPC round-trip timed out");
        CHECK(xpcErr == nil, "nested proxy XPC round-trip returned error");
        CHECK(decodedProxy != nil, "decoded nested proxy is nil");
        if (decodedProxy != nil) {
            CHECK([decodedProxy conformsToProtocol: @protocol(ProxyChildProto)], "decoded proxy conforms to interface protocol");
            CHECK([decodedProxy conformsToProtocol: @protocol(ProxyParentProto)], "decoded proxy conforms to inherited parent protocol");
            CHECK(![decodedProxy conformsToProtocol: @protocol(ProxyUnrelatedProto)], "decoded proxy does not conform to unrelated protocol");
            CHECK([[decodedProxy class] conformsToProtocol: @protocol(ProxyChildProto)], "decoded proxy class conforms to interface protocol");
            CHECK(class_conformsToProtocol([decodedProxy class], @protocol(ProxyChildProto)), "decoded proxy class_conformsToProtocol for interface protocol");
            CHECK(class_conformsToProtocol([decodedProxy class], @protocol(ProxyParentProto)), "decoded proxy class_conformsToProtocol for parent protocol");
            CHECK(!class_conformsToProtocol([decodedProxy class], @protocol(ProxyUnrelatedProto)), "decoded proxy class_conformsToProtocol false for unrelated protocol");
            CHECK(pingValue == 42, "decoded nested proxy forwarded childPing: and returned 42");
        }

        [decodedProxy release];
        [xpcErr release];
        dispatch_release(sem);
        [nestedConn invalidate];
        [nestedConn release];
        [listener invalidate];
        [delegate release];

        [resetConn invalidate];
        [resetConn release];
        [conn invalidate];
        [conn release];
        [conn2 invalidate];
        [conn2 release];
        [plain invalidate];
        [plain release];
    }

    if (failures != 0) {
        fprintf(stderr, "FAILED: %d check(s) failed\n", failures);
        return 1;
    }
    printf("PASS: nsxpc-proxy-conforms-to-protocol\n");
    return 0;
}
