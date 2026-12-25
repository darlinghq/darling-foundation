// SPDX-License-Identifier: GPL-3.0-or-later
// A coordinator made with -initWithFilePresenter: does not send that presenter messages about its own reads and writes
// (Apple's NSFileCoordinator documentation): a document that saves through such a coordinator is not asked to save or to
// relinquish its file, and is not told that the file changed. Other presenters, and coordinators made without the
// presenter, still notify it.
#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <stdatomic.h>

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		NSLog(@"FAIL: %@", what);
		exit(1);
	}
}

@interface CountingPresenter : NSObject <NSFilePresenter> {
@public
	NSURL* _url;
	NSOperationQueue* _queue;
	_Atomic int saves, relinquishes, changes;
}
@end

@implementation CountingPresenter
- (NSURL*)presentedItemURL { return _url; }
- (NSOperationQueue*)presentedItemOperationQueue { return _queue; }
- (void)savePresentedItemChangesWithCompletionHandler: (void (^)(NSError*))completionHandler
{
	atomic_fetch_add(&saves, 1);
	completionHandler(nil);
}
- (void)relinquishPresentedItemToWriter: (void (^)(void (^)(void)))writer
{
	atomic_fetch_add(&relinquishes, 1);
	writer(nil);
}
- (void)relinquishPresentedItemToReader: (void (^)(void (^)(void)))reader
{
	atomic_fetch_add(&relinquishes, 1);
	reader(nil);
}
- (void)presentedItemDidChange
{
	atomic_fetch_add(&changes, 1);
}
@end

static void settle(void)
{
	[NSThread sleepForTimeInterval: 1];
}

int main(void)
{
	@autoreleasepool {
		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSString* path = [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]];
		NSURL* url = [NSURL fileURLWithPath: path];
		[@"initial" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		CountingPresenter* presenter = [[CountingPresenter alloc] init];
		presenter->_url = [url retain];
		presenter->_queue = [[NSOperationQueue alloc] init];
		[NSFileCoordinator addFilePresenter: presenter];

		NSFileCoordinator* own = [[[NSFileCoordinator alloc] initWithFilePresenter: presenter] autorelease];
		NSError* error = nil;
		__block BOOL done = NO;
		[own coordinateWritingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* writeURL) {
			done = [@"own" writeToURL: writeURL atomically: NO encoding: NSUTF8StringEncoding error: NULL];
		}];
		expect(error == nil && done, @"the presenter's own coordinated write runs");
		done = NO;
		[own coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) { done = YES; }];
		expect(error == nil && done, @"the presenter's own coordinated read runs");
		settle();
		expect(presenter->saves == 0 && presenter->relinquishes == 0 && presenter->changes == 0,
			[NSString stringWithFormat: @"the presenter is not told about its own accesses (saves %d, relinquishes %d, changes %d)",
				presenter->saves, presenter->relinquishes, presenter->changes]);

		NSFileCoordinator* other = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
		done = NO;
		[other coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) { done = YES; }];
		expect(error == nil && done, @"another coordinated read runs");
		[other coordinateWritingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* writeURL) {
			[@"other" writeToURL: writeURL atomically: NO encoding: NSUTF8StringEncoding error: NULL];
		}];
		settle();
		expect(presenter->saves >= 1 && presenter->relinquishes >= 1 && presenter->changes >= 1,
			[NSString stringWithFormat: @"another coordinator notifies the presenter (saves %d, relinquishes %d, changes %d)",
				presenter->saves, presenter->relinquishes, presenter->changes]);

		[NSFileCoordinator removeFilePresenter: presenter];
		[[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
		NSLog(@"PASS: a coordinator does not notify its own presenter; other coordinators do");
	}
	return 0;
}
