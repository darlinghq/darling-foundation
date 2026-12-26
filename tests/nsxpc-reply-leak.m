// CFLAGS: -framework Foundation
/* A message that wants a reply must not leave anything behind once it is answered, at once or later. The peers are in one
 * process, and the memory in use after many calls is compared with that after a few. */
#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdio.h>

@protocol Echo
- (void)echo:(int)value reply:(void (^)(int))reply;
@end

@interface Service : NSObject <Echo, NSXPCListenerDelegate>
@end
@implementation Service
- (void)echo:(int)value reply:(void (^)(int))reply
{
	if (value % 2 == 0)
		reply(value);
	else /* from another thread, usually after this method has returned */
		dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ reply(value); });
}
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection
{
	connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
	connection.exportedObject = self;
	[connection resume];
	return YES;
}
@end

static int answered;

static BOOL calls(NSXPCConnection *connection, int count)
{
	for (int i = 0; i < count; i++) {
		@autoreleasepool {
			dispatch_semaphore_t done = dispatch_semaphore_create(0);
			id<Echo> proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *error) {
				printf("error: %s\n", error.description.UTF8String);
			}];
			[proxy echo:i reply:^(int value) { answered += value == i; dispatch_semaphore_signal(done); }];
			long late = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
			dispatch_release(done);
			if (late)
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

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	@autoreleasepool {
		Service *service = [Service new];
		NSXPCListener *listener = [NSXPCListener anonymousListener];
		listener.delegate = service;
		[listener resume];
		NSXPCConnection *connection = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
		connection.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
		[connection resume];

		const int warmup = 500, count = 5000;
		BOOL ok = calls(connection, warmup);
		size_t before = inUse();
		ok = ok && calls(connection, count);
		size_t after = inUse();
		double perCall = ((double)after - (double)before) / count;
		printf("%s %d of %d calls answered\n", ok && answered == warmup + count ? "PASS" : "FAIL", answered, warmup + count);
		printf("%s %.1f bytes kept per call\n", perCall < 100 ? "PASS" : "FAIL", perCall);
		return !(ok && answered == warmup + count && perCall < 100);
	}
}
