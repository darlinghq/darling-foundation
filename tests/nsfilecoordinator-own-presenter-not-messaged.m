// SPDX-License-Identifier: GPL-3.0-or-later
// A coordinator created with -initWithFilePresenter: does not message that presenter: the presenter is the one doing
// the coordinating, and its operation queue may be the very queue that is blocked in the coordination call. Here the
// presenter's queue is the main queue and the coordinated read runs on the main thread, so a relinquish request sent to
// the coordinator's own presenter could never run and the read would never be granted. A different presenter of the same
// file is still asked to relinquish. Public API only. A watchdog turns a hang into a FAIL.
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <unistd.h>
#include <signal.h>

static void watchdog(int sig)
{
	(void)sig;
	static const char message[] = "FAIL watchdog: the coordinated read on the main thread never completed\n";
	write(STDERR_FILENO, message, sizeof(message) - 1);
	_exit(1);
}

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		NSLog(@"FAIL: %@", what);
		exit(1);
	}
}

@interface RecordingPresenter : NSObject <NSFilePresenter> {
	NSURL* _url;
	NSOperationQueue* _queue;
@public
	int relinquishCalls;
}
- (instancetype)initWithURL: (NSURL*)url queue: (NSOperationQueue*)queue;
@end

@implementation RecordingPresenter
- (instancetype)initWithURL: (NSURL*)url queue: (NSOperationQueue*)queue
{
	if ((self = [super init])) {
		_url = [url retain];
		_queue = [queue retain];
	}
	return self;
}
- (void)dealloc
{
	[_url release];
	[_queue release];
	[super dealloc];
}
- (NSURL*)presentedItemURL
{
	return _url;
}
- (NSOperationQueue*)presentedItemOperationQueue
{
	return _queue;
}
- (void)relinquishPresentedItemToReader: (void (^)(void (^reacquirer)(void)))reader
{
	__sync_fetch_and_add(&relinquishCalls, 1);
	reader(nil);
}
@end

int main(void)
{
	@autoreleasepool {
		signal(SIGALRM, watchdog);
		alarm(60);

		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSString* path = [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]];
		NSURL* url = [NSURL fileURLWithPath: path];
		[@"initial" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		NSOperationQueue* backgroundQueue = [[[NSOperationQueue alloc] init] autorelease];
		RecordingPresenter* own = [[[RecordingPresenter alloc] initWithURL: url queue: [NSOperationQueue mainQueue]] autorelease];
		RecordingPresenter* other = [[[RecordingPresenter alloc] initWithURL: url queue: backgroundQueue] autorelease];
		[NSFileCoordinator addFilePresenter: own];
		[NSFileCoordinator addFilePresenter: other];

		NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: own] autorelease];
		NSError* error = nil;
		__block BOOL ran = NO;
		[coordinator coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) {
			ran = YES;
		}];

		expect(error == nil, [NSString stringWithFormat: @"coordinated read failed: %@", error]);
		expect(ran, @"the read accessor ran");
		expect(own->relinquishCalls == 0, @"the coordinator's own presenter was not asked to relinquish");
		expect(other->relinquishCalls == 1, [NSString stringWithFormat: @"another presenter of the file was asked to relinquish once, got %d", other->relinquishCalls]);

		[NSFileCoordinator removeFilePresenter: own];
		[NSFileCoordinator removeFilePresenter: other];
		[[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
		NSLog(@"PASS: the coordinator's own presenter is not messaged; other presenters still are");
	}
	return 0;
}
