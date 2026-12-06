// Copyright (C) 2026 Darling Team
//
// Guest test: a peer releasing proxy number 1 (the root proxy, which stands for the connection's own exportedObject
// and exportedInterface) does not remove the connection's export; releasing a proxy that was exported for an object
// passed in a message does remove that entry. Public contract: NSXPCConnection exportedObject / exportedInterface
// stay what the owner set until the owner changes them. The test calls the connection's internal release entry
// point directly because a call over an anonymous listener is not answered in the guest, and reads the root export
// interface through the proxy-number accessor.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@protocol Echo
- (void)echo:(NSString *)s reply:(void (^)(NSString *))reply;
@end

@interface Echoer : NSObject <Echo>
@end
@implementation Echoer
- (void)echo:(NSString *)s reply:(void (^)(NSString *))reply { reply(s); }
@end

@interface NSXPCConnection (ReleaseForTest)
- (void)releaseExportedObject:(NSUInteger)proxyNumber;
- (NSUInteger)proxyNumberForExportedObject:(id)object interface:(NSXPCInterface *)interface;
- (id)_exportedObjectForProxyNumber:(NSUInteger)proxyNumber;
- (NSXPCInterface *)_interfaceForProxyNumber:(NSUInteger)proxyNumber;
@end

int main(void)
{
    @autoreleasepool {
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        NSXPCConnection *c = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
        Echoer *obj = [[[Echoer alloc] init] autorelease];
        [c setExportedInterface:iface];
        [c setExportedObject:obj];

        [c releaseExportedObject:1];
        report("releasing proxy 1 keeps the exported object", [c exportedObject] == obj);
        report("releasing proxy 1 keeps the exported interface", [c _interfaceForProxyNumber:1] == iface);
        [c releaseExportedObject:1];
        report("releasing proxy 1 twice keeps the export", [c exportedObject] == obj && [c _interfaceForProxyNumber:1] == iface);

        Echoer *other = [[[Echoer alloc] init] autorelease];
        NSUInteger n = [c proxyNumberForExportedObject:other interface:iface];
        report("a message-exported object gets a proxy number other than 1", n > 1);
        report("the message-exported object is found by its proxy number", [c _exportedObjectForProxyNumber:n] == other);
        [c releaseExportedObject:n];
        report("releasing that proxy removes it", [c _exportedObjectForProxyNumber:n] == nil);
        report("releasing it leaves the connection's own export", [c exportedObject] == obj);
        [c releaseExportedObject:n];
        [c releaseExportedObject:9999];
        report("releasing unknown proxy numbers is harmless", [c exportedObject] == obj);

        NSXPCConnection *fresh = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        [fresh releaseExportedObject:1];
        report("releasing proxy 1 on a connection with no export is harmless and creates none", [fresh exportedObject] == nil && [fresh _interfaceForProxyNumber:1] == nil);
        [c invalidate];
        [fresh invalidate];
    }
    printf("%s: nsxpc_release_keeps_root_export\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
