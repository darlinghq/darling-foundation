// SPDX-License-Identifier: GPL-3.0-or-later
// The error of coordinated accesses that did not happen is autoreleased: the caller can use it after the call.
#import <Foundation/Foundation.h>
#include <malloc/malloc.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		NSLog(@"FAIL: %@", what);
		exit(1);
	}
}

@interface RefusingPresenter : NSObject <NSFilePresenter> {
@public
	NSURL* _url;
	NSOperationQueue* _queue;
}
@end

@implementation RefusingPresenter
- (NSURL*)presentedItemURL { return _url; }
- (NSOperationQueue*)presentedItemOperationQueue { return _queue; }
- (void)savePresentedItemChangesWithCompletionHandler: (void (^)(NSError*))completionHandler
{
	completionHandler([NSError errorWithDomain: @"RefusingPresenter" code: 7 userInfo: nil]);
}
@end

int main(void)
{
	@autoreleasepool {
		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSURL* url = [NSURL fileURLWithPath: [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]]];
		[@"text" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		RefusingPresenter* presenter = [[RefusingPresenter alloc] init];
		presenter->_url = [url retain];
		presenter->_queue = [[NSOperationQueue alloc] init];
		[NSFileCoordinator addFilePresenter: presenter];

		NSError* error = nil;
		__block BOOL ran = NO;
		NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
		[coordinator coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) { ran = YES; }];
		size_t size = malloc_size(error); // before anything can reuse a freed block
		expect(!ran && error != nil, @"a presenter that can't save stops the read");
		expect(size > 0, @"the error still exists after the call");
		NSLog(@"error: %@", error);

		error = nil;
		NSURL* other = [url URLByAppendingPathExtension: @"other"];
		[@"text" writeToURL: other atomically: NO encoding: NSUTF8StringEncoding error: NULL];
		void (^accessor)(void (^)(void)) = ^(void (^completionHandler)(void)) {
			ran = YES;
			completionHandler();
		};
		[coordinator prepareForReadingItemsAtURLs: @[url, other] options: 0 writingItemsAtURLs: @[] options: 0 error: &error byAccessor: accessor];
		size = malloc_size(error);
		expect(!ran && error != nil, @"a presenter that can't save stops the batch");
		expect(size > 0, @"the error of the batch still exists after the call");
		NSLog(@"error of the batch: %@", error);
		[coordinator prepareForReadingItemsAtURLs: @[url] options: 0 writingItemsAtURLs: @[] options: 0 error: NULL byAccessor: accessor];
		expect(!ran, @"the batch is stopped without a place for the error");
		[[NSFileManager defaultManager] removeItemAtURL: other error: NULL];

		[NSFileCoordinator removeFilePresenter: presenter];
		[[NSFileManager defaultManager] removeItemAtURL: url error: NULL];
	}
	NSLog(@"PASS");
	return 0;
}
