// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test: a reply carrying an object of a class the caller's interface does not allow must invalidate the
// connection and reach the proxy's error handler with NSXPCConnectionReplyInvalid; the process must survive.
// Build: clang -fobjc-arc -framework Foundation nsxpc-invalid-reply.m -o nsxpc-invalid-reply
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface Unexpected : NSObject <NSSecureCoding>
@end
@implementation Unexpected
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder {}
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
@end

@protocol Svc
- (void)fetchWithReply:(void (^)(id))reply;
@end

@interface Impl : NSObject <Svc, NSXPCListenerDelegate>
@end
@implementation Impl
- (void)fetchWithReply:(void (^)(id))reply { reply([Unexpected new]); }
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection {
    connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Svc)];
    connection.exportedObject = self;
    [connection resume];
    return YES;
}
@end

int main(void) {
    @autoreleasepool {
        Impl *impl = [Impl new];
        NSXPCListener *listener = [NSXPCListener anonymousListener];
        listener.delegate = impl;
        [listener resume];

        NSXPCConnection *connection = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
        NSXPCInterface *interface = [NSXPCInterface interfaceWithProtocol:@protocol(Svc)];
        // without an allowed set the decoder accepts every class
        [interface setClasses:[NSSet setWithObject:[NSString class]]
                  forSelector:@selector(fetchWithReply:)
                argumentIndex:0
                      ofReply:YES];
        connection.remoteObjectInterface = interface;
        dispatch_semaphore_t invalidated = dispatch_semaphore_create(0);
        connection.invalidationHandler = ^{ dispatch_semaphore_signal(invalidated); };
        [connection resume];

        __block NSInteger code = 0;
        __block BOOL replied = NO;
        dispatch_semaphore_t failed = dispatch_semaphore_create(0);
        id<Svc> proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
            code = error.code;
            dispatch_semaphore_signal(failed);
        }];
        [proxy fetchWithReply:^(id object) { replied = YES; }];

        dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC);
        BOOL ok = dispatch_semaphore_wait(failed, deadline) == 0 && code == NSXPCConnectionReplyInvalid && !replied;
        BOOL gone = dispatch_semaphore_wait(invalidated, deadline) == 0;
        printf("%s error code %ld, reply block ran %d, invalidation handler ran %d\n", ok && gone ? "PASS" : "FAIL",
               (long)code, replied, gone);
        [listener invalidate];
        return ok && gone ? 0 : 1;
    }
}
