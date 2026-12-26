// CFLAGS: -fobjc-arc -framework Foundation
// Copyright (C) 2026 Darling Team
//
// Guest test for -[NSXPCConnection _initWithCustomTransport:]: two connections talk through a pair of transports in this process, and each
// transport logs what its connection asks of it. The same test passes on macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <mach/mach.h>
#include <stdio.h>
#include <xpc/xpc.h>

@protocol Callback
- (void)called:(NSString *)string;
@end
@protocol Service
- (void)take:(NSString *)string;
- (void)ask:(NSString *)string reply:(void (^)(NSString *))reply;
- (void)use:(id<Callback>)callback reply:(void (^)(void))reply;
@end

@interface NSXPCConnection (SPI)
- (instancetype)_initWithCustomTransport:(id)transport;
- (void)_setQueue:(dispatch_queue_t)queue;
- (id)_xpcConnection;
- (audit_token_t)auditToken;
@end

@interface Transport : NSObject
@end

@implementation Transport {
@public
	__weak Transport *_peer;
	NSMutableArray<NSString *> *_calls;
	dispatch_queue_t _queue;
	void (^_messageHandler)(id message, id reply);
	void (^_errorHandler)(id error);
	id _failure; // what a request is answered with, if set
	void (^_pending)(id reply); // the request the peer is answering
	id _pendingReply;
}

- (instancetype)init
{
	if ((self = [super init]))
		_calls = [NSMutableArray new];
	return self;
}

- (void)log:(NSString *)call
{
	@synchronized(_calls) {
		[_calls addObject:call];
	}
}

- (BOOL)logged:(NSString *)calls
{
	@synchronized(_calls) {
		BOOL same = [[_calls componentsJoinedByString:@" "] isEqual:calls];
		if (!same)
			printf("  calls: %s\n", [_calls componentsJoinedByString:@" "].UTF8String);
		[_calls removeAllObjects];
		return same;
	}
}

- (void)setTargetQueue:(dispatch_queue_t)queue { [self log:@"queue"]; _queue = queue; }
- (void)setErrorHandler:(void (^)(id))handler { [self log:@"errorHandler"]; _errorHandler = [handler copy]; }
- (void)setMessageHandler:(void (^)(id, id))handler { [self log:@"messageHandler"]; _messageHandler = [handler copy]; }
- (void)activate { [self log:@"activate"]; }
- (void)resume { [self log:@"resume"]; }
- (void)suspend { [self log:@"suspend"]; }
- (void)cancel { [self log:@"cancel"]; }
- (pid_t)processIdentifier { return 4242; }
- (uid_t)effectiveUserIdentifier { return 99; }
- (gid_t)effectiveGroupIdentifier { return 88; }
- (au_asid_t)auditSessionIdentifier { return 77; }
- (audit_token_t)auditToken { return (audit_token_t){ { 1, 2, 3, 4, 5, 6, 7, 8 } }; }

- (void)deliver:(id)message reply:(id)reply
{
	Transport *peer = _peer;
	dispatch_async(peer->_queue, ^{ peer->_messageHandler(message, reply); });
}

- (void)sendMessage:(id)message
{
	Transport *peer = _peer;
	if (peer->_pendingReply == message) { // the answer to the peer's request
		[self log:@"answer"];
		void (^pending)(id) = peer->_pending;
		peer->_pending = nil;
		peer->_pendingReply = nil;
		dispatch_async(peer->_queue, ^{ pending(message); });
		return;
	}
	[self log:@"send"];
	[self deliver:message reply:nil];
}

- (void)sendNotification:(id)message { [self log:@"notify"]; [self deliver:message reply:nil]; }

- (void)sendMessageWithReply:(id)message onQueue:(dispatch_queue_t)queue replyHandler:(void (^)(id))handler
{
	[self log:queue == _queue ? @"request" : @"request-on-another-queue"];
	if (_failure) {
		id failure = _failure;
		handler = [handler copy];
		dispatch_async(queue, ^{ handler(failure); });
		return;
	}
	_pending = [handler copy];
	_pendingReply = xpc_dictionary_create(NULL, NULL, 0);
	[self deliver:message reply:_pendingReply];
}

- (id)sendMessageWithReplySync:(id)message
{
	[self log:@"request-sync"];
	if (_failure)
		return _failure;
	__block id answer;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	_pending = ^(id reply) { answer = reply; dispatch_semaphore_signal(done); };
	_pendingReply = xpc_dictionary_create(NULL, NULL, 0);
	[self deliver:message reply:_pendingReply];
	dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
	return answer ?: (id)XPC_ERROR_CONNECTION_INVALID;
}

- (void)sendBarrierBlock:(void (^)(void))block { [self log:@"barrier"]; block(); }
@end

@interface Exported : NSObject <Service, Callback>
@end
@implementation Exported {
@public
	NSString *_taken;
	dispatch_semaphore_t _signal;
}
- (instancetype)init
{
	if ((self = [super init]))
		_signal = dispatch_semaphore_create(0);
	return self;
}
- (void)take:(NSString *)string { _taken = string; dispatch_semaphore_signal(_signal); }
- (void)called:(NSString *)string { _taken = string; dispatch_semaphore_signal(_signal); }
- (void)ask:(NSString *)string reply:(void (^)(NSString *))reply { reply([string stringByAppendingString:@"!"]); }
- (void)use:(id<Callback>)callback reply:(void (^)(void))reply { [callback called:@"back"]; reply(); }
@end

static int failures;
#define CHECK(...) do { int ok = !!(__VA_ARGS__); printf("%s %s\n", ok ? "PASS" : "FAIL", #__VA_ARGS__); failures += !ok; } while (0)

static BOOL waitFor(dispatch_semaphore_t signal)
{
	return dispatch_semaphore_wait(signal, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0;
}

static NSString *ask(NSXPCConnection *connection, BOOL sync)
{
	__block NSString *result = nil;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	void (^failed)(NSError *) = ^(NSError *error) { result = [NSString stringWithFormat:@"error %ld", (long)error.code]; dispatch_semaphore_signal(done); };
	id<Service> proxy = sync ? [connection synchronousRemoteObjectProxyWithErrorHandler:failed] : [connection remoteObjectProxyWithErrorHandler:failed];
	[proxy ask:@"q" reply:^(NSString *reply) { result = reply; dispatch_semaphore_signal(done); }];
	return waitFor(done) ? result : @"no answer";
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	@autoreleasepool {
		Transport *near = [Transport new], *far = [Transport new];
		near->_peer = far;
		far->_peer = near;
		NSXPCConnection *client = [[NSXPCConnection alloc] _initWithCustomTransport:near];
		NSXPCConnection *server = [[NSXPCConnection alloc] _initWithCustomTransport:far];
		CHECK([near logged:@"queue errorHandler messageHandler"] && near->_queue != nil);

		NSXPCInterface *interface = [NSXPCInterface interfaceWithProtocol:@protocol(Service)];
		[interface setInterface:[NSXPCInterface interfaceWithProtocol:@protocol(Callback)] forSelector:@selector(use:reply:) argumentIndex:0 ofReply:NO];
		client.remoteObjectInterface = server.exportedInterface = interface;
		Exported *exported = [Exported new];
		server.exportedObject = exported;
		dispatch_queue_t queue = dispatch_queue_create("test", DISPATCH_QUEUE_SERIAL);
		[client _setQueue:queue];
		CHECK([near logged:@"queue"] && near->_queue == queue);
		[client resume];
		[client suspend];
		[client activate];
		CHECK([near logged:@"resume suspend activate"]);
		[server resume];
		[far logged:@""];

		audit_token_t token = client.auditToken;
		CHECK(client.processIdentifier == 4242 && client.effectiveUserIdentifier == 99 && client.effectiveGroupIdentifier == 88 && client.auditSessionIdentifier == 77);
		CHECK(token.val[0] == 1 && token.val[7] == 8);
		CHECK(client.serviceName == nil && client.endpoint == nil);
		NSString *reason = nil;
		@try {
			[client _xpcConnection];
		} @catch (NSException *exception) {
			reason = [exception.name stringByAppendingFormat:@": %@", exception.reason];
		}
		CHECK([reason isEqual:@"NSInvalidArgumentException: *** -[NSXPCConnection _xpcConnection]: Custom transports do not support this method."]);

		[[client remoteObjectProxy] take:@"hi"];
		CHECK(waitFor(exported->_signal) && [exported->_taken isEqual:@"hi"] && [near logged:@"send"]);
		CHECK([ask(client, NO) isEqual:@"q!"] && [near logged:@"request"] && [far logged:@"answer"]);
		CHECK([ask(client, YES) isEqual:@"q!"] && [near logged:@"request-sync"] && [far logged:@"answer"]);

		// An object passed by proxy: the far side calls it, then says that it's done with it.
		Exported *callback = [Exported new];
		dispatch_semaphore_t used = dispatch_semaphore_create(0);
		@autoreleasepool {
			[[client remoteObjectProxy] use:callback reply:^{ dispatch_semaphore_signal(used); }];
			CHECK(waitFor(callback->_signal) && waitFor(used) && [callback->_taken isEqual:@"back"] && [near logged:@"request"]);
		}
		[NSThread sleepForTimeInterval:1];
		CHECK([far logged:@"send answer notify"]);

		near->_failure = (id)XPC_ERROR_CONNECTION_INTERRUPTED;
		CHECK([ask(client, NO) isEqual:@"error 4097"] && [ask(client, YES) isEqual:@"error 4097"]);
		near->_failure = (id)XPC_ERROR_CONNECTION_INVALID;
		CHECK([ask(client, NO) isEqual:@"error 4099"] && [ask(client, YES) isEqual:@"error 4099"]);
		near->_failure = xpc_dictionary_create(NULL, NULL, 0); // no answer in it
		CHECK([ask(client, NO) isEqual:@"error 4101"] && [ask(client, YES) isEqual:@"error 4101"]);
		near->_failure = nil;
		CHECK([near logged:@"request request-sync request request-sync request request-sync"]); // and no cancel
		CHECK([ask(client, NO) isEqual:@"q!"] && [near logged:@"request"]);

		__block BOOL ran = NO;
		[client scheduleSendBarrierBlock:^{ ran = YES; }];
		CHECK(ran && [near logged:@"barrier"]);

		__block int interrupted = 0, invalidated = 0;
		client.interruptionHandler = ^{ interrupted++; };
		client.invalidationHandler = ^{ invalidated++; };
		dispatch_sync(queue, ^{ near->_errorHandler((id)XPC_ERROR_CONNECTION_INTERRUPTED); });
		CHECK(interrupted == 1 && invalidated == 0);
		[client invalidate];
		CHECK(invalidated == 0 && [near logged:@"cancel"]);
		dispatch_sync(queue, ^{ near->_errorHandler((id)XPC_ERROR_CONNECTION_INVALID); });
		dispatch_sync(queue, ^{ near->_errorHandler((id)XPC_ERROR_CONNECTION_INVALID); });
		CHECK(interrupted == 1 && invalidated == 1 && [near logged:@""]);

		NSXPCConnection *none = [[NSXPCConnection alloc] _initWithCustomTransport:nil];
		[none resume];
		[none invalidate];
		CHECK(none != nil && none.processIdentifier == 0);
		printf("%d failures\n", failures);
		return failures != 0;
	}
}
