// CFLAGS: -framework Foundation
/* NSFileCoordinator runs the accessor for a URL that is not a file's, and for no URL, as macOS 26.7.3 does. */
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(condition) do { if (!(condition)) { printf("FAIL line %d: %s\n", __LINE__, #condition); failures++; } } while (0)

static void checkURL(NSURL *url)
{
	NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
	__block int runs = 0;
	__block BOOL same = NO;
	NSError *error = nil;
	[coordinator coordinateWritingItemAtURL:url options:0 error:&error byAccessor:^(NSURL *given) {
		runs++;
		same = given == url || [given isEqual:url];
	}];
	CHECK(runs == 1 && same && error == nil);

	runs = 0;
	same = NO;
	[coordinator coordinateReadingItemAtURL:url options:0 error:&error byAccessor:^(NSURL *given) {
		runs++;
		same = given == url || [given isEqual:url];
	}];
	CHECK(runs == 1 && same && error == nil);

	/* On macOS an intent without a URL raises an exception. */
	if (url == nil)
		return;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	__block BOOL failed = YES;
	NSArray *intents = @[ [NSFileAccessIntent readingIntentWithURL:url options:0], [NSFileAccessIntent writingIntentWithURL:url options:0] ];
	NSOperationQueue *queue = [[NSOperationQueue alloc] init];
	[coordinator coordinateAccessWithIntents:intents queue:queue byAccessor:^(NSError *problem) {
		failed = problem != nil;
		dispatch_semaphore_signal(done);
	}];
	CHECK(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0 && !failed);
}

int main(void)
{
	@autoreleasepool {
		NSURL *none = nil;
		checkURL([NSURL URLWithString:@"https://example.com/a"]);
		/* Has no path, like no URL. */
		checkURL([NSURL URLWithString:@"mailto:someone@example.com"]);
		checkURL(none);
	}
	printf(failures == 0 ? "PASS\n" : "%d checks failed\n", failures);
	return failures != 0;
}
