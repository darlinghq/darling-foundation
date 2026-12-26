// CFLAGS: -framework Foundation
/* A message with an XPC object in it, here a listener's endpoint, must not leave anything behind once it is delivered. The
 * peers are in one process, and the memory in use after many messages is compared with that after a few. */
#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdio.h>

@protocol Receiver
- (void)take:(NSXPCListenerEndpoint *)endpoint;
@end

static int delivered;
static dispatch_semaphore_t arrived;
static NSXPCListenerEndpoint *kept;

@interface Service : NSObject <Receiver, NSXPCListenerDelegate>
@end
@implementation Service
- (void)take:(NSXPCListenerEndpoint *)endpoint
{
	delivered += [endpoint isKindOfClass:[NSXPCListenerEndpoint class]];
	if (!kept)
		kept = [endpoint retain];
	dispatch_semaphore_signal(arrived);
}
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection
{
	connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Receiver)];
	connection.exportedObject = self;
	[connection resume];
	return YES;
}
@end

static BOOL messages(NSXPCConnection *connection, NSXPCListener *listener, int count)
{
	for (int i = 0; i < count; i++) {
		@autoreleasepool {
			id<Receiver> proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
				printf("error: %s\n", error.description.UTF8String);
			}];
			[proxy take:listener.endpoint]; /* a new object each time */
			if (dispatch_semaphore_wait(arrived, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)))
				return NO;
		}
	}
	return YES;
}

static size_t inUse(void)
{
	malloc_statistics_t statistics;
	usleep(300000);
	malloc_zone_statistics(NULL, &statistics);
	return statistics.size_in_use;
}

static NSXPCConnection *connect(NSXPCListenerEndpoint *endpoint)
{
	NSXPCConnection *connection = [[NSXPCConnection alloc] initWithListenerEndpoint:endpoint];
	connection.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Receiver)];
	[connection resume];
	return connection;
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	@autoreleasepool {
		arrived = dispatch_semaphore_create(0);
		Service *service = [Service new];
		NSXPCListener *listener = [NSXPCListener anonymousListener];
		listener.delegate = service;
		[listener resume];
		NSXPCConnection *connection = connect(listener.endpoint);

		const int warmup = 500, count = 40000;
		BOOL ok = messages(connection, listener, warmup);
		size_t before = inUse();
		ok = ok && messages(connection, listener, count);
		size_t after = inUse();
		double perMessage = ((double)after - (double)before) / count;
		ok = ok && delivered == warmup + count;
		printf("%s %d of %d messages delivered\n", ok ? "PASS" : "FAIL", delivered, warmup + count);
		printf("%s %.1f bytes kept per message\n", perMessage < 20 ? "PASS" : "FAIL", perMessage);

		/* An endpoint the receiver keeps still works after its message is gone. */
		BOOL works = kept && messages(connect(kept), listener, 1);
		printf("%s a received endpoint can be connected to later\n", works ? "PASS" : "FAIL");
		return !(ok && perMessage < 20 && works);
	}
}
