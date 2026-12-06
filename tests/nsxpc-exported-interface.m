// Copyright (C) 2026 Darling Team
//
// Guest test: -[NSXPCConnection exportedInterface] returns the interface that was set, not the exported object, and
// the two settings do not disturb each other. Public contract: NSXPCConnection exportedInterface / exportedObject.
// The interface is used after setting it (setClasses:forSelector:argumentIndex:ofReply:), which fails on the wrong object.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@protocol Echo
- (void)echo:(NSArray *)items reply:(void (^)(NSArray *))reply;
@end

@interface Echoer : NSObject <Echo>
@end
@implementation Echoer
- (void)echo:(NSArray *)items reply:(void (^)(NSArray *))reply { reply(items); }
@end

int main(void)
{
    @autoreleasepool {
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        NSXPCConnection *c = [[[NSXPCConnection alloc] initWithListenerEndpoint:[listener endpoint]] autorelease];
        report("a new connection has no exported interface", [c exportedInterface] == nil);
        report("a new connection has no exported object", [c exportedObject] == nil);

        NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
        [c setExportedInterface:iface];
        report("exportedInterface returns the interface that was set", [c exportedInterface] == iface);
        report("setting the interface does not create an exported object", [c exportedObject] == nil);

        Echoer *obj = [[[Echoer alloc] init] autorelease];
        [c setExportedObject:obj];
        report("exportedObject returns the object that was set", [c exportedObject] == obj);
        report("exportedInterface is unchanged after setting the object", [c exportedInterface] == iface);

        BOOL ok = YES;
        @try {
            [[c exportedInterface] setClasses:[NSSet setWithObject:[NSString class]] forSelector:@selector(echo:reply:) argumentIndex:0 ofReply:NO];
        } @catch (id e) {
            printf("exception: %s\n", [[e description] UTF8String]);
            ok = NO;
        }
        report("the interface read back accepts setClasses:forSelector:argumentIndex:ofReply:", ok);

        NSXPCInterface *other = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
        [c setExportedInterface:other];
        report("replacing the interface is reflected, the object stays", [c exportedInterface] == other && [c exportedObject] == obj);
        [c invalidate];
        [listener invalidate];
    }
    if (failures) return 1;
    printf("PASS: nsxpc_exported_interface\n");
    return 0;
}
