// SPDX-License-Identifier: GPL-3.0-or-later
// File presenters through the public API. Only -presentedItemURL and -presentedItemOperationQueue are required; the
// coordinator must not send a presenter a message it does not implement, so a presenter with just the two required methods
// survives coordinated reads and writes of its file. The first presenter added for a path is registered like every later
// one: it gets -presentedItemDidChange after a coordinated write. A presenter without an item URL is accepted by
// +addFilePresenter: and +removeFilePresenter: instead of throwing (nsfilecoordinator-presenter-registry.m covers the list).
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		NSLog(@"FAIL: %@", what);
		exit(1);
	}
}

@interface MinimalPresenter : NSObject <NSFilePresenter> {
	NSURL* _url;
	NSOperationQueue* _queue;
}
- (instancetype)initWithURL: (NSURL*)url;
@end

@implementation MinimalPresenter
- (instancetype)initWithURL: (NSURL*)url
{
	if ((self = [super init])) {
		_url = [url retain];
		_queue = [[NSOperationQueue alloc] init];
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
@end

@interface ChangeCountingPresenter : MinimalPresenter {
@public
	dispatch_semaphore_t changed;
}
@end

@implementation ChangeCountingPresenter
- (instancetype)initWithURL: (NSURL*)url
{
	if ((self = [super initWithURL: url])) {
		changed = dispatch_semaphore_create(0);
	}
	return self;
}
- (void)presentedItemDidChange
{
	dispatch_semaphore_signal(changed);
}
@end

static void coordinatedWrite(NSURL* url, NSString* text)
{
	NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
	NSError* error = nil;
	__block BOOL wrote = NO;
	[coordinator coordinateWritingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* writeURL) {
		wrote = [text writeToURL: writeURL atomically: NO encoding: NSUTF8StringEncoding error: NULL];
	}];
	expect(error == nil && wrote, [NSString stringWithFormat: @"coordinated write failed: %@", error]);
}

static void coordinatedRead(NSURL* url, NSString* expected)
{
	NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
	NSError* error = nil;
	__block NSString* read = nil;
	[coordinator coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) {
		read = [NSString stringWithContentsOfURL: readURL encoding: NSUTF8StringEncoding error: NULL];
	}];
	expect(error == nil, [NSString stringWithFormat: @"coordinated read failed: %@", error]);
	expect([read isEqualToString: expected], [NSString stringWithFormat: @"the read accessor saw %@, expected %@", read, expected]);
}

int main(void)
{
	@autoreleasepool {
		// the registry is keyed by the path with symlinks resolved, the notifications carry the path as given
		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSString* path = [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]];
		NSURL* url = [NSURL fileURLWithPath: path];
		[@"initial" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		// the first presenter for the path implements the optional change method; the second only the required ones
		ChangeCountingPresenter* first = [[[ChangeCountingPresenter alloc] initWithURL: url] autorelease];
		MinimalPresenter* second = [[[MinimalPresenter alloc] initWithURL: url] autorelease];
		[NSFileCoordinator addFilePresenter: first];
		[NSFileCoordinator addFilePresenter: second];

		coordinatedWrite(url, @"one");
		coordinatedRead(url, @"one");
		coordinatedWrite(url, @"two");
		coordinatedRead(url, @"two");
		expect(dispatch_semaphore_wait(first->changed, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0,
			@"the first presenter added for a path received presentedItemDidChange after a coordinated write");

		// a path whose only presenter has just the required methods
		NSString* otherPath = [path stringByAppendingString: @"-other"];
		NSURL* otherURL = [NSURL fileURLWithPath: otherPath];
		MinimalPresenter* only = [[[MinimalPresenter alloc] initWithURL: otherURL] autorelease];
		[NSFileCoordinator addFilePresenter: only];
		coordinatedWrite(otherURL, @"alone");
		coordinatedRead(otherURL, @"alone");

		// no item URL: nothing to notify it on, nothing thrown
		MinimalPresenter* noURL = [[[MinimalPresenter alloc] initWithURL: nil] autorelease];
		@try {
			[NSFileCoordinator addFilePresenter: noURL];
			[NSFileCoordinator removeFilePresenter: noURL];
		} @catch (NSException* e) {
			expect(NO, [NSString stringWithFormat: @"adding a presenter without an item URL threw %@", e]);
		}

		[NSFileCoordinator removeFilePresenter: first];
		[NSFileCoordinator removeFilePresenter: second];
		[NSFileCoordinator removeFilePresenter: only];
		[[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
		[[NSFileManager defaultManager] removeItemAtPath: otherPath error: NULL];
		NSLog(@"PASS: presenters with only the required methods survive coordination; the first presenter for a path is registered; a nil URL is accepted");
	}
	return 0;
}
