// SPDX-License-Identifier: GPL-3.0-or-later
// CFLAGS: -framework Foundation
// When a presenter gives its item up and takes it back, with accesses that are nested or overlap. macOS 26 does the same.
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <unistd.h>

static NSMutableArray* events;
static int failures;

static void note(NSString* event)
{
	@synchronized(events) {
		[events addObject: event];
	}
}

// Waits for the last event, which arrives on the presenter's queue.
static void waitFor(NSString* event)
{
	for (int i = 0; i < 1000; i++) {
		@synchronized(events) {
			if ([events containsObject: event]) {
				return;
			}
		}
		usleep(10000);
	}
}

static void expectEvents(NSString* name, NSString* expected)
{
	@synchronized(events) {
		NSString* found = [events componentsJoinedByString: @", "];
		BOOL same = [found isEqualToString: expected];
		printf("%s: %s: %s\n", same ? "PASS" : "FAIL", [name UTF8String], [found UTF8String]);
		fflush(stdout);
		failures += !same;
		[events removeAllObjects];
	}
}

@interface Presenter : NSObject <NSFilePresenter> {
@public
	NSURL* _url;
	NSOperationQueue* _queue;
}
@end

@implementation Presenter
- (instancetype)initWithURL: (NSURL*)url queue: (NSOperationQueue*)queue
{
	if ((self = [super init])) {
		_url = [url retain];
		_queue = [queue retain];
	}
	return self;
}
- (NSURL*)presentedItemURL { return _url; }
- (NSOperationQueue*)presentedItemOperationQueue { return _queue; }
@end

@interface GivingPresenter : Presenter
@end

@implementation GivingPresenter
- (void)relinquishPresentedItemToReader: (void (^)(void (^)(void)))reader
{
	note(@"to reader");
	reader(^{ note(@"back from readers"); });
}
- (void)relinquishPresentedItemToWriter: (void (^)(void (^)(void)))writer
{
	note(@"to writer");
	writer(^{ note(@"back from writers"); });
}
@end

static NSFileCoordinator* coordinator(void)
{
	return [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
}

static void coordinate(NSFileCoordinator* accessing, NSURL* url, BOOL write, NSString* name, void (^block)(void))
{
	void (^accessor)(NSURL*) = ^(NSURL* newURL) {
		note([name stringByAppendingString: @" in"]);
		block();
		note([name stringByAppendingString: @" out"]);
	};
	if (write) {
		[accessing coordinateWritingItemAtURL: url options: 0 error: NULL byAccessor: accessor];
	} else {
		[accessing coordinateReadingItemAtURL: url options: 0 error: NULL byAccessor: accessor];
	}
}

int main(void)
{
	@autoreleasepool {
		alarm(100);
		events = [[NSMutableArray alloc] init];
		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSURL* url = [NSURL fileURLWithPath: [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]]];
		[@"text" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		// two calls that read and write the same file do not both get to read it
		__block _Atomic int runs = 0;
		dispatch_group_t group = dispatch_group_create();
		for (int thread = 0; thread < 2; thread++) {
			dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
				for (int i = 0; i < 40; i++) {
					[coordinator() coordinateReadingItemAtURL: url options: 0 writingItemAtURL: url options: 0 error: NULL byAccessor: ^(NSURL* readURL, NSURL* writeURL) { runs++; }];
				}
			});
		}
		dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
		note([NSString stringWithFormat: @"%d", runs]);
		expectEvents(@"read and write from two threads", @"80");

		NSOperationQueue* queue = [[NSOperationQueue alloc] init];
		queue.maxConcurrentOperationCount = 1;
		Presenter* presenter = [[GivingPresenter alloc] initWithURL: url queue: queue];
		[NSFileCoordinator addFilePresenter: presenter];
		NSFileCoordinator* outer = coordinator();

		coordinate(outer, url, NO, @"outer", ^{ coordinate(coordinator(), url, NO, @"inner", ^{}); });
		waitFor(@"back from readers");
		expectEvents(@"read in a read", @"to reader, outer in, inner in, inner out, outer out, back from readers");

		coordinate(outer, url, NO, @"outer", ^{ coordinate(outer, url, YES, @"inner", ^{}); usleep(200000); });
		waitFor(@"back from writers");
		expectEvents(@"write in a read", @"to reader, outer in, to writer, inner in, inner out, outer out, back from readers, back from writers");

		coordinate(outer, url, YES, @"outer", ^{ coordinate(outer, url, NO, @"inner", ^{}); waitFor(@"back from readers"); });
		waitFor(@"back from writers");
		expectEvents(@"read in a write", @"to writer, outer in, to reader, inner in, inner out, back from readers, outer out, back from writers");

		coordinate(outer, url, YES, @"outer", ^{ coordinate(outer, url, YES, @"inner", ^{}); usleep(200000); });
		waitFor(@"back from writers");
		expectEvents(@"write in a write", @"to writer, outer in, inner in, inner out, outer out, back from writers");

		// overlapping readers, the first one ends first
		dispatch_semaphore_t secondReads = dispatch_semaphore_create(0);
		dispatch_semaphore_t firstEnded = dispatch_semaphore_create(0);
		coordinate(outer, url, NO, @"first", ^{
			dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
				coordinate(coordinator(), url, NO, @"second", ^{
					dispatch_semaphore_signal(secondReads);
					dispatch_semaphore_wait(firstEnded, DISPATCH_TIME_FOREVER);
					usleep(200000);
				});
			});
			dispatch_semaphore_wait(secondReads, DISPATCH_TIME_FOREVER);
		});
		dispatch_semaphore_signal(firstEnded);
		dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
		waitFor(@"back from readers");
		expectEvents(@"overlapping readers", @"to reader, first in, second in, first out, second out, back from readers");

		// a presenter that is added again starts anew
		coordinate(outer, url, YES, @"first", ^{
			[NSFileCoordinator removeFilePresenter: presenter];
			[NSFileCoordinator addFilePresenter: presenter];
		});
		usleep(200000);
		@synchronized(events) {
			[events removeAllObjects];
		}
		coordinate(outer, url, YES, @"second", ^{});
		waitFor(@"back from writers");
		expectEvents(@"added again", @"to writer, second in, second out, back from writers");
		[NSFileCoordinator removeFilePresenter: presenter];

		// the queue of this one does nothing, but there is nothing to ask it either
		queue.suspended = YES;
		presenter = [[Presenter alloc] initWithURL: url queue: queue];
		[NSFileCoordinator addFilePresenter: presenter];
		coordinate(coordinator(), url, YES, @"first", ^{});
		coordinate(coordinator(), url, YES, @"second", ^{});
		expectEvents(@"presenter without methods", @"first in, first out, second in, second out");
		[NSFileCoordinator removeFilePresenter: presenter];
		[[NSFileManager defaultManager] removeItemAtURL: url error: NULL];
	}
	printf("%d failures\n", failures);
	return failures != 0;
}
