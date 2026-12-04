#import <Foundation/Foundation.h>
#import <xpc/xpc.h>
#include <stdio.h>

static int failures = 0;
#define CHECK(cond) do { \
    if (!(cond)) { \
        printf("FAIL line %d: %s\n", __LINE__, #cond); \
        failures++; \
    } \
} while (0)

@protocol GuardTestSvc
- (void)grantAccessClaim:(NSURL *)claim withReply:(void (^)(NSString *))reply;
- (void)pingWithReply:(void (^)(NSNumber *))reply;
- (void)throwBoomWithReply:(void (^)(NSString *))reply;
@end

@interface NSObject (NSXPCGuardSPI)
- (void)_encodeInvocation:(NSInvocation *)invocation isReply:(BOOL)isReply into:(xpc_object_t)dict;
- (void)_decodeAndInvokeMessageWithEvent:(xpc_object_t)event flags:(NSUInteger)flags;
@end

@interface GuardImpl : NSObject <GuardTestSvc, NSXPCListenerDelegate>
@property (nonatomic, assign) BOOL throwOnAccept;
@property (nonatomic, assign) NSInteger acceptCount;
@property (nonatomic, assign) dispatch_semaphore_t acceptSem;
@property (nonatomic, retain) NSURL *lastClaim;
@property (nonatomic, assign) BOOL sawNonNilReplyBlock;
@property (nonatomic, assign) BOOL sawBoom;
@end

@implementation GuardImpl
- (void)dealloc {
    [_lastClaim release];
    [super dealloc];
}
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)conn {
    self.acceptCount++;
    if (self.throwOnAccept) {
        self.throwOnAccept = NO;
        if (self.acceptSem) {
            dispatch_semaphore_signal(self.acceptSem);
        }
        [NSException raise:NSGenericException format:@"simulated accept exception"];
    }
    if (self.acceptSem) {
        dispatch_semaphore_signal(self.acceptSem);
    }
    conn.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(GuardTestSvc)];
    conn.exportedObject = self;
    [conn resume];
    return YES;
}
- (void)grantAccessClaim:(NSURL *)claim withReply:(void (^)(NSString *))reply {
    self.lastClaim = claim;
    self.sawNonNilReplyBlock = (reply != nil);
}
- (void)pingWithReply:(void (^)(NSNumber *))reply {
    if (reply) reply(@77);
}
- (void)throwBoomWithReply:(void (^)(NSString *))reply {
    self.sawBoom = YES;
    [NSException raise:NSInternalInconsistencyException format:@"simulated dispatch failure"];
}
@end

static xpc_object_t encodeCall(SEL sel, void (^fill)(NSInvocation *inv), NSXPCInterface *iface) {
    NSMethodSignature *sig = [iface _methodSignatureForRemoteSelector:sel];
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    [inv setSelector:sel];
    if (fill) fill(inv);
    id encoder = [[NSClassFromString(@"NSXPCEncoder") new] autorelease];
    xpc_object_t dict = xpc_dictionary_create(NULL, NULL, 0);
    [encoder _encodeInvocation:inv isReply:NO into:dict];
    return dict;
}

int main(void) {
    @autoreleasepool {
        NSXPCInterface *iface = [NSXPCInterface interfaceWithProtocol:@protocol(GuardTestSvc)];
        GuardImpl *impl = [[GuardImpl new] autorelease];

        NSXPCListener *listener = [NSXPCListener anonymousListener];
        listener.delegate = impl;

        NSXPCConnection *conn = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
        conn.exportedInterface = iface;
        conn.exportedObject = impl;
        __block BOOL invalidated = NO;
        dispatch_semaphore_t invSem = dispatch_semaphore_create(0);
        conn.invalidationHandler = ^{
            invalidated = YES;
            dispatch_semaphore_signal(invSem);
        };
        [conn resume];

        // 1. Valid dispatch with ExpectsReply + replysig populates reply block without throwing.
        xpc_object_t claimMsg = encodeCall(@selector(grantAccessClaim:withReply:), ^(NSInvocation *inv) {
            NSURL *u = [NSURL URLWithString:@"https://example.com/dispatch"];
            [inv setArgument:&u atIndex:2];
        }, iface);
        xpc_dictionary_set_uint64(claimMsg, "proxynum", 1);
        xpc_dictionary_set_uint64(claimMsg, "f", 1 | (1 << 5));
        xpc_dictionary_set_uint64(claimMsg, "sequence", 1);
        xpc_dictionary_set_string(claimMsg, "replysig", "v16@?0@8");
        [conn _decodeAndInvokeMessageWithEvent:claimMsg flags:1 | (1 << 5)];
        CHECK([impl.lastClaim isEqual:[NSURL URLWithString:@"https://example.com/dispatch"]]);
        CHECK(impl.sawNonNilReplyBlock);
        CHECK([NSXPCConnection currentConnection] == nil);
        xpc_release(claimMsg);

        // 2. Exported method throws NSException: caught, connection invalidated, TSD cleared.
        xpc_object_t boomMsg = encodeCall(@selector(throwBoomWithReply:), nil, iface);
        xpc_dictionary_set_uint64(boomMsg, "proxynum", 1);
        xpc_dictionary_set_uint64(boomMsg, "f", 1 | (1 << 5));
        xpc_dictionary_set_uint64(boomMsg, "sequence", 2);
        xpc_dictionary_set_string(boomMsg, "replysig", "v16@?0@8");
        BOOL escaped = NO;
        @try {
            [conn _decodeAndInvokeMessageWithEvent:boomMsg flags:1 | (1 << 5)];
        } @catch (NSException *ex) {
            escaped = YES;
        }
        CHECK(!escaped);
        CHECK(impl.sawBoom);
        CHECK([NSXPCConnection currentConnection] == nil);
        CHECK(dispatch_semaphore_wait(invSem, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        CHECK(invalidated);
        xpc_release(boomMsg);
        dispatch_release(invSem);
        [conn release];

        // 3. Malformed replysig in post-decode setup must also invalidate without crashing.
        NSXPCConnection *conn2 = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
        conn2.exportedInterface = iface;
        conn2.exportedObject = impl;
        __block BOOL inv2 = NO;
        dispatch_semaphore_t invSem2 = dispatch_semaphore_create(0);
        conn2.invalidationHandler = ^{
            inv2 = YES;
            dispatch_semaphore_signal(invSem2);
        };
        [conn2 resume];
        xpc_object_t badSigMsg = encodeCall(@selector(pingWithReply:), nil, iface);
        xpc_dictionary_set_uint64(badSigMsg, "proxynum", 1);
        xpc_dictionary_set_uint64(badSigMsg, "f", 1 | (1 << 5));
        xpc_dictionary_set_uint64(badSigMsg, "sequence", 3);
        xpc_dictionary_set_string(badSigMsg, "replysig", "INVALID_OBJC_SIG_{");
        BOOL sigEscaped = NO;
        @try {
            [conn2 _decodeAndInvokeMessageWithEvent:badSigMsg flags:1 | (1 << 5)];
        } @catch (NSException *ex) {
            sigEscaped = YES;
        }
        CHECK(!sigEscaped);
        CHECK(dispatch_semaphore_wait(invSem2, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        CHECK(inv2);
        xpc_release(badSigMsg);
        dispatch_release(invSem2);
        [conn2 release];

        // 4. Listener delegate throwing on accept must not escape listener queue, and listener keeps accepting.
        dispatch_semaphore_t acceptSem = dispatch_semaphore_create(0);
        impl.acceptSem = acceptSem;
        impl.throwOnAccept = YES;
        [listener resume];
        NSXPCConnection *c3 = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
        c3.remoteObjectInterface = iface;
        [c3 resume];
        id<GuardTestSvc> p3 = [c3 remoteObjectProxy];
        [p3 pingWithReply:^(NSNumber *n) {}];
        CHECK(dispatch_semaphore_wait(acceptSem, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
        CHECK(!impl.throwOnAccept);
        CHECK(impl.acceptCount == 1);

        NSXPCConnection *c4 = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
        c4.remoteObjectInterface = iface;
        [c4 resume];
        id<GuardTestSvc> p4 = [c4 remoteObjectProxy];
        [p4 pingWithReply:^(NSNumber *n) {}];
        CHECK(dispatch_semaphore_wait(acceptSem, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0);
        CHECK(impl.acceptCount == 2);

        impl.acceptSem = NULL;
        dispatch_release(acceptSem);
        [c3 invalidate];
        [c3 release];
        [c4 invalidate];
        [c4 release];
        [listener invalidate];

        if (failures == 0) {
            printf("PASS: NSXPCConnection dispatch and listener exception isolation\n");
        }
        return failures == 0 ? 0 : 1;
    }
}
