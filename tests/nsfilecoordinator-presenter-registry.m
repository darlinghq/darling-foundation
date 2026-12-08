// Copyright (C) 2026 Lubos Dolezel
//
// The presenter registry and the relinquish/reacquire cycle, through the public API. Values are those observed on macOS
// 26.7.3 and Mac OS X 10.14.4 (same on both), where the program builds and runs too:
//  - +addFilePresenter: lists the presenter in +filePresenters, also when its presentedItemURL is nil (nothing is thrown
//    and the presenter is listed until +removeFilePresenter:);
//  - another coordinator's read gives the presenter exactly one -relinquishPresentedItemToReader: and runs the
//    reacquirer it passed once; a write likewise gives one -relinquishPresentedItemToWriter: and one reacquirer run;
//    a later access gives a new relinquish and a new reacquirer run, never a second run of the earlier one;
//  - a coordinated write gives -presentedItemDidChange.
#import <Foundation/Foundation.h>
#include <stdlib.h>

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		NSLog(@"FAIL: %@", what);
		exit(1);
	}
}

@interface CountingPresenter : NSObject <NSFilePresenter> {
	NSURL* _url;
	NSOperationQueue* _queue;
@public
	int relinquishedToReader, relinquishedToWriter, reacquired, changed;
}
- (instancetype)initWithURL: (NSURL*)url;
@end

@implementation CountingPresenter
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
- (void)presentedItemDidChange
{
	@synchronized(self) { changed++; }
}
- (void)relinquishPresentedItemToReader: (void (^)(void (^reacquirer)(void)))reader
{
	@synchronized(self) { relinquishedToReader++; }
	reader(^{
		@synchronized(self) { reacquired++; }
	});
}
- (void)relinquishPresentedItemToWriter: (void (^)(void (^reacquirer)(void)))writer
{
	@synchronized(self) { relinquishedToWriter++; }
	writer(^{
		@synchronized(self) { reacquired++; }
	});
}
@end

// a presenter that implements none of the optional methods
@interface RequiredOnlyPresenter : NSObject <NSFilePresenter> {
	NSURL* _url;
	NSOperationQueue* _queue;
}
- (instancetype)initWithURL: (NSURL*)url;
@end

@implementation RequiredOnlyPresenter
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

static void coordinatedWrite(NSURL* url, NSString* text)
{
	NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
	NSError* error = nil;
	[coordinator coordinateWritingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* writeURL) {
		[text writeToURL: writeURL atomically: NO encoding: NSUTF8StringEncoding error: NULL];
	}];
	expect(error == nil, [NSString stringWithFormat: @"coordinated write failed: %@", error]);
}

static void coordinatedRead(NSURL* url)
{
	NSFileCoordinator* coordinator = [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
	NSError* error = nil;
	[coordinator coordinateReadingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* readURL) {
		(void) [NSString stringWithContentsOfURL: readURL encoding: NSUTF8StringEncoding error: NULL];
	}];
	expect(error == nil, [NSString stringWithFormat: @"coordinated read failed: %@", error]);
}

// the notifications are delivered on the presenter's queue, so the counters settle shortly after the access returns
static BOOL waitForCounts(CountingPresenter* presenter, int toReader, int toWriter, int reacquired, int changed)
{
	for (int i = 0; i < 100; i++) {
		@synchronized(presenter) {
			if (presenter->relinquishedToReader == toReader && presenter->relinquishedToWriter == toWriter &&
				presenter->reacquired == reacquired && presenter->changed == changed) {
				return YES;
			}
		}
		[NSThread sleepForTimeInterval: 0.1];
	}
	return NO;
}

static void expectCounts(CountingPresenter* presenter, int toReader, int toWriter, int reacquired, int changed, NSString* when)
{
	// a little more time for a surplus delivery to show up
	BOOL ok = waitForCounts(presenter, toReader, toWriter, reacquired, changed);
	[NSThread sleepForTimeInterval: 0.5];
	@synchronized(presenter) {
		ok = ok && presenter->relinquishedToReader == toReader && presenter->relinquishedToWriter == toWriter &&
			presenter->reacquired == reacquired && presenter->changed == changed;
		expect(ok, [NSString stringWithFormat: @"%@: expected reader/writer/reacquired/changed = %d/%d/%d/%d, got %d/%d/%d/%d",
			when, toReader, toWriter, reacquired, changed,
			presenter->relinquishedToReader, presenter->relinquishedToWriter, presenter->reacquired, presenter->changed]);
	}
}

int main(void)
{
	@autoreleasepool {
		NSString* directory = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		NSString* path = [directory stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]];
		NSURL* url = [NSURL fileURLWithPath: path];
		[@"initial" writeToURL: url atomically: NO encoding: NSUTF8StringEncoding error: NULL];

		CountingPresenter* counting = [[[CountingPresenter alloc] initWithURL: url] autorelease];
		RequiredOnlyPresenter* required = [[[RequiredOnlyPresenter alloc] initWithURL: url] autorelease];
		CountingPresenter* noURL = [[[CountingPresenter alloc] initWithURL: nil] autorelease];

		expect(![[NSFileCoordinator filePresenters] containsObject: counting], @"a presenter not yet added is not listed");
		[NSFileCoordinator addFilePresenter: counting];
		expect([[NSFileCoordinator filePresenters] containsObject: counting], @"the first presenter for a path is listed");
		[NSFileCoordinator addFilePresenter: required];
		expect([[NSFileCoordinator filePresenters] containsObject: counting] && [[NSFileCoordinator filePresenters] containsObject: required],
			@"two presenters for one path are both listed");
		@try {
			[NSFileCoordinator addFilePresenter: noURL];
		} @catch (NSException* e) {
			expect(NO, [NSString stringWithFormat: @"adding a presenter without an item URL threw %@", e]);
		}
		expect([[NSFileCoordinator filePresenters] containsObject: noURL], @"a presenter without an item URL is listed");

		coordinatedRead(url);
		expectCounts(counting, 1, 0, 1, 0, @"after one read");
		coordinatedRead(url);
		expectCounts(counting, 2, 0, 2, 0, @"after two reads");
		coordinatedWrite(url, @"one");
		expectCounts(counting, 2, 1, 3, 1, @"after one write");
		coordinatedWrite(url, @"two");
		expectCounts(counting, 2, 2, 4, 2, @"after two writes");

		[NSFileCoordinator removeFilePresenter: counting];
		[NSFileCoordinator removeFilePresenter: required];
		@try {
			[NSFileCoordinator removeFilePresenter: noURL];
		} @catch (NSException* e) {
			expect(NO, [NSString stringWithFormat: @"removing a presenter without an item URL threw %@", e]);
		}
		expect(![[NSFileCoordinator filePresenters] containsObject: counting] && ![[NSFileCoordinator filePresenters] containsObject: required] &&
			![[NSFileCoordinator filePresenters] containsObject: noURL], @"removed presenters are no longer listed");

		[[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
		NSLog(@"PASS: presenters are listed, also without an item URL; each access relinquishes once and reacquires once");
	}
	return 0;
}
