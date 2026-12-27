// SPDX-License-Identifier: GPL-3.0-or-later
// CFLAGS: -framework Foundation
// Which coordinated accesses wait for each other, accesses to several files, and -cancel. Every case runs in a process
// of its own, so that one that waits forever is only that case's failure. macOS 26 passes all of them.
#import <Foundation/Foundation.h>
#include <mach-o/dyld.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

extern char** environ;
static NSURL* directory;
static NSURL* a;
static NSURL* b;

static void expect(BOOL condition, NSString* what)
{
	if (!condition) {
		printf("  not as on macOS: %s\n", [what UTF8String]);
		exit(1);
	}
}

static NSFileCoordinator* coordinator(void)
{
	return [[[NSFileCoordinator alloc] initWithFilePresenter: nil] autorelease];
}

static BOOL isCancelled(NSError* error)
{
	return [error.domain isEqualToString: NSCocoaErrorDomain] && error.code == NSUserCancelledError;
}

static void later(double seconds, void (^block)(void))
{
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), block);
}

static void writeWithOptions(NSFileCoordinator* writer, NSURL* url, NSFileCoordinatorWritingOptions options, void (^accessor)(void))
{
	__block BOOL ran = NO;
	NSError* error = nil;
	[writer coordinateWritingItemAtURL: url options: options error: &error byAccessor: ^(NSURL* newURL) {
		ran = YES;
		accessor();
	}];
	expect(ran && error == nil, @"the write happens");
}

static void writeTo(NSFileCoordinator* writer, NSURL* url)
{
	writeWithOptions(writer, url, 0, ^{});
}

// An access of another coordinator in the background, until -letGo.
@interface Holder : NSObject {
	dispatch_semaphore_t _held;
	dispatch_semaphore_t _letGo;
	dispatch_group_t _group;
@public
	_Atomic BOOL _ended;
}
@end

@implementation Holder
- (instancetype)init
{
	if ((self = [super init])) {
		_held = dispatch_semaphore_create(0);
		_letGo = dispatch_semaphore_create(0);
		_group = dispatch_group_create();
	}
	return self;
}
- (void)hold
{
	dispatch_semaphore_signal(_held);
	dispatch_semaphore_wait(_letGo, DISPATCH_TIME_FOREVER);
	_ended = YES;
}
- (void)letGo
{
	dispatch_semaphore_signal(_letGo);
	dispatch_group_wait(_group, DISPATCH_TIME_FOREVER);
}
+ (Holder*)holderOf: (NSURL*)url writing: (BOOL)writing options: (NSUInteger)options
{
	Holder* holder = [[[self alloc] init] autorelease];
	dispatch_group_async(holder->_group, dispatch_get_global_queue(0, 0), ^{
		if (writing) {
			[coordinator() coordinateWritingItemAtURL: url options: options error: NULL byAccessor: ^(NSURL* newURL) { [holder hold]; }];
		} else {
			[coordinator() coordinateReadingItemAtURL: url options: options error: NULL byAccessor: ^(NSURL* newURL) { [holder hold]; }];
		}
	});
	dispatch_semaphore_wait(holder->_held, DISPATCH_TIME_FOREVER);
	return holder;
}
@end

static void expectWriteWaits(NSFileCoordinator* writer, NSURL* url, NSFileCoordinatorWritingOptions options, Holder* holder, NSString* what)
{
	later(0.4, ^{ [holder letGo]; });
	writeWithOptions(writer, url, options, ^{ expect(holder->_ended, what); });
}

static void expectCancelled(NSFileCoordinator* writer, NSURL* url)
{
	__block BOOL ran = NO;
	NSError* error = nil;
	[writer coordinateWritingItemAtURL: url options: 0 error: &error byAccessor: ^(NSURL* newURL) { ran = YES; }];
	expect(!ran && isCancelled(error), @"the access of a cancelled coordinator fails");
}

@interface RefusingPresenter : NSObject <NSFilePresenter> {
	NSOperationQueue* _queue;
}
@end

@implementation RefusingPresenter
- (NSURL*)presentedItemURL { return b; }
- (NSOperationQueue*)presentedItemOperationQueue
{
	if (_queue == nil) {
		_queue = [[NSOperationQueue alloc] init];
	}
	return _queue;
}
- (void)savePresentedItemChangesWithCompletionHandler: (void (^)(NSError*))completionHandler
{
	completionHandler([NSError errorWithDomain: @"RefusingPresenter" code: 7 userInfo: nil]);
}
@end

static NSError* accessWithIntents(NSFileCoordinator* accessing, NSArray* intents)
{
	__block int runs = 0;
	__block NSError* result = nil;
	NSOperationQueue* queue = [[[NSOperationQueue alloc] init] autorelease];
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[accessing coordinateAccessWithIntents: intents queue: queue byAccessor: ^(NSError* error) {
		runs++;
		result = [error retain];
		dispatch_semaphore_signal(done);
	}];
	dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
	usleep(200000);
	expect(runs == 1, @"the accessor runs once");
	return [result autorelease];
}

static NSDictionary* allCases(void)
{
	return @{
		@"read and write": ^{
			__block int runs = 0;
			NSThread* thread = [NSThread currentThread];
			NSError* error = nil;
			[coordinator() coordinateReadingItemAtURL: b options: 0 writingItemAtURL: a options: 0 error: &error byAccessor: ^(NSURL* readURL, NSURL* writeURL) {
				runs++;
				expect([readURL isEqual: b] && [writeURL isEqual: a], @"the accessor gets the URLs in the order of the call");
				expect([NSThread currentThread] == thread, @"the accessor runs on the calling thread");
			}];
			expect(runs == 1 && error == nil, @"the accessor runs once");
		},
		@"move": ^{
			__block BOOL moved = NO;
			NSURL* target = [directory URLByAppendingPathComponent: @"target"];
			[coordinator() coordinateWritingItemAtURL: a options: NSFileCoordinatorWritingForMoving writingItemAtURL: target options: NSFileCoordinatorWritingForReplacing error: NULL byAccessor: ^(NSURL* from, NSURL* to) {
				moved = [[NSFileManager defaultManager] moveItemAtURL: from toURL: to error: NULL];
			}];
			expect(moved, @"the accessor moves the file");
		},
		@"one file twice": ^{
			__block int runs = 0;
			[coordinator() coordinateReadingItemAtURL: a options: 0 writingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* readURL, NSURL* writeURL) { runs++; }];
			expect(runs == 1, @"reading and writing one file");
			[coordinator() coordinateWritingItemAtURL: a options: 0 writingItemAtURL: directory options: NSFileCoordinatorWritingForMoving error: NULL byAccessor: ^(NSURL* first, NSURL* second) { runs++; }];
			expect(runs == 2, @"writing a file and its directory");
			[coordinator() coordinateReadingItemAtURL: [NSURL URLWithString: @"https://example.com/x"] options: 0 writingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* first, NSURL* second) { runs++; }];
			expect(runs == 3, @"a web page and a file");
		},
		@"many at once": ^{
			// files in opposite order, a move of their directory, and one of them again inside the access
			__block _Atomic int runs = 0;
			dispatch_group_t group = dispatch_group_create();
			for (int kind = 0; kind < 4; kind++) {
				dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
					for (int i = 0; i < 25; i++) {
						NSFileCoordinator* accessing = coordinator();
						NSURL* first = kind == 0 ? a : kind == 1 ? b : directory;
						NSURL* second = kind == 0 ? b : a;
						NSUInteger options = kind < 2 ? 0 : NSFileCoordinatorWritingForMoving;
						[accessing coordinateWritingItemAtURL: first options: options writingItemAtURL: second options: 0 error: NULL byAccessor: ^(NSURL* firstURL, NSURL* secondURL) {
							writeTo(accessing, a);
							runs++;
						}];
					}
				});
			}
			dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
			expect(runs == 100, @"all accesses run");
		},
		@"nested": ^{
			NSFileCoordinator* outer = coordinator();
			writeWithOptions(outer, a, 0, ^{
				writeTo(outer, a);
				writeWithOptions(outer, directory, NSFileCoordinatorWritingForMoving, ^{});
			});
			[outer coordinateReadingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* newURL) { writeTo(outer, a); }];
		},
		@"nested, others in between": ^{
			// the other one waits for the first access, the nested access must not wait for the other one
			NSFileCoordinator* outer = coordinator();
			dispatch_group_t group = dispatch_group_create();
			writeWithOptions(outer, a, 0, ^{
				dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{ writeTo(coordinator(), a); });
				dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{ writeWithOptions(coordinator(), directory, NSFileCoordinatorWritingForMoving, ^{}); });
				usleep(300000);
				writeTo(outer, a);
				writeTo(outer, b);
			});
			dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
		},
		@"purpose identifier": ^{
			NSFileCoordinator* first = coordinator();
			NSFileCoordinator* second = coordinator();
			first.purposeIdentifier = @"org.darlinghq.test";
			second.purposeIdentifier = @"org.darlinghq.test";
			writeWithOptions(first, a, 0, ^{ writeTo(second, a); });
			NSString* raised = nil;
			@try { first.purposeIdentifier = @"org.darlinghq.other"; } @catch (NSException* exception) { raised = exception.name; }
			expect([raised isEqualToString: NSGenericException], @"a second purpose identifier raises");
			raised = nil;
			@try { coordinator().purposeIdentifier = @""; } @catch (NSException* exception) { raised = exception.name; }
			expect([raised isEqualToString: NSInvalidArgumentException], @"an empty purpose identifier raises");
		},
		@"others wait": ^{
			expectWriteWaits(coordinator(), a, 0, [Holder holderOf: a writing: YES options: 0], @"a writer waits for a writer");
			expectWriteWaits(coordinator(), a, 0, [Holder holderOf: a writing: NO options: 0], @"a writer waits for a reader");
			// a write nested in a read waits for the other reader only
			NSFileCoordinator* reader = coordinator();
			Holder* other = [Holder holderOf: a writing: NO options: 0];
			[reader coordinateReadingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* newURL) {
				expect(!other->_ended, @"two readers at once");
				expectWriteWaits(reader, a, 0, other, @"the nested write waits for the other reader");
				__block BOOL read = NO;
				[coordinator() coordinateReadingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* url) { read = YES; }];
				expect(read, @"a new reader does not wait for the outer read");
			}];
		},
		@"directories": ^{
			Holder* holder = [Holder holderOf: directory writing: YES options: NSFileCoordinatorWritingForMerging];
			writeTo(coordinator(), a);
			[holder letGo];
			holder = [Holder holderOf: a writing: YES options: 0];
			writeTo(coordinator(), directory);
			[holder letGo];
			for (NSNumber* options in @[@(NSFileCoordinatorWritingForDeleting), @(NSFileCoordinatorWritingForMoving), @(NSFileCoordinatorWritingForReplacing)]) {
				NSUInteger value = [options unsignedIntegerValue];
				expectWriteWaits(coordinator(), a, 0, [Holder holderOf: directory writing: YES options: value], @"a file waits until its directory is moved");
				expectWriteWaits(coordinator(), directory, value, [Holder holderOf: a writing: NO options: 0], @"moving a directory waits for its file");
			}
			NSFileCoordinator* reader = coordinator();
			[reader coordinateReadingItemAtURL: directory options: 0 error: NULL byAccessor: ^(NSURL* newURL) {
				expectWriteWaits(reader, directory, NSFileCoordinatorWritingForMoving, [Holder holderOf: a writing: YES options: 0], @"a nested move waits for the file");
			}];
			Holder* other = [Holder holderOf: a writing: NO options: 0];
			[reader coordinateReadingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* newURL) {
				expectWriteWaits(reader, directory, NSFileCoordinatorWritingForMoving, other, @"a nested move waits for the other reader");
			}];
		},
		@"intents": ^{
			NSArray* intents = @[[NSFileAccessIntent writingIntentWithURL: a options: 0], [NSFileAccessIntent writingIntentWithURL: b options: 0]];
			Holder* holder = [[[Holder alloc] init] autorelease];
			dispatch_semaphore_t held = dispatch_semaphore_create(0);
			NSOperationQueue* queue = [[[NSOperationQueue alloc] init] autorelease];
			[coordinator() coordinateAccessWithIntents: intents queue: queue byAccessor: ^(NSError* error) {
				dispatch_semaphore_signal(held);
				[holder hold];
			}];
			dispatch_semaphore_wait(held, DISPATCH_TIME_FOREVER);
			expectWriteWaits(coordinator(), a, 0, holder, @"the files are held while the accessor runs");
			expect(accessWithIntents(coordinator(), @[]) == nil, @"no intents, no error");
		},
		@"refused intents": ^{
			[NSFileCoordinator addFilePresenter: [[RefusingPresenter alloc] init]];
			NSArray* intents = @[[NSFileAccessIntent readingIntentWithURL: b options: 0], [NSFileAccessIntent readingIntentWithURL: a options: 0], [NSFileAccessIntent readingIntentWithURL: b options: 0]];
			expect(accessWithIntents(coordinator(), intents) != nil, @"the accessor gets the error");
			writeTo(coordinator(), a);
			__block BOOL ran = NO;
			NSError* error = nil;
			[coordinator() coordinateReadingItemAtURL: b options: 0 writingItemAtURL: a options: 0 error: &error byAccessor: ^(NSURL* first, NSURL* second) { ran = YES; }];
			expect(!ran && error != nil, @"the accessor for two files does not run");
		},
		@"batch": ^{
			__block int runs = 0;
			NSFileCoordinator* batch = coordinator();
			[batch prepareForReadingItemsAtURLs: @[] options: 0 writingItemsAtURLs: @[] options: 0 error: NULL byAccessor: ^(void (^done)(void)) { runs++; done(); }];
			[batch prepareForReadingItemsAtURLs: @[a] options: 0 writingItemsAtURLs: @[b] options: 0 error: NULL byAccessor: ^(void (^done)(void)) {
				runs++;
				writeTo(batch, b);
				writeTo(coordinator(), b);
				done();
			}];
			expect(runs == 2, @"both batches run");
		},
		@"cancel": ^{
			NSFileCoordinator* cancelled = coordinator();
			Holder* holder = [Holder holderOf: b writing: YES options: 0];
			later(0.3, ^{ [cancelled cancel]; });
			expect(isCancelled(accessWithIntents(cancelled, @[[NSFileAccessIntent writingIntentWithURL: a options: 0], [NSFileAccessIntent writingIntentWithURL: b options: 0]])), @"the accessor gets the error");
			writeTo(coordinator(), a);
			expectCancelled(cancelled, a);
			expectWriteWaits(coordinator(), b, 0, holder, @"the file is still held");
			NSFileCoordinator* running = coordinator();
			writeWithOptions(running, a, 0, ^{ [running cancel]; });
			expectCancelled(running, a);
		},
		@"exception": ^{
			@try {
				[coordinator() coordinateWritingItemAtURL: a options: 0 error: NULL byAccessor: ^(NSURL* newURL) { [NSException raise: @"Test" format: @"test"]; }];
			} @catch (NSException* exception) {}
			writeTo(coordinator(), a);
		},
	};
}

// The only clients end, one inside its accessor and one that waits: the next one gets the file.
static void endInAccessor(void)
{
	writeWithOptions(coordinator(), a, 0, ^{
		dispatch_async(dispatch_get_global_queue(0, 0), ^{ writeTo(coordinator(), a); });
		usleep(300000);
		_exit(77);
	});
}

static int run(const char* program, NSString* name, NSString* path)
{
	char* arguments[] = { (char*)program, (char*)[name UTF8String], (char*)[path UTF8String], NULL };
	pid_t pid;
	int status = -1;
	if (posix_spawn(&pid, program, NULL, NULL, arguments, environ) != 0) {
		return -1;
	}
	waitpid(pid, &status, 0);
	return status;
}

int main(int argc, char** argv)
{
	@autoreleasepool {
		if (argc == 3) {
			alarm(25);
			directory = [[NSURL fileURLWithPath: @(argv[2]) isDirectory: YES] retain];
			a = [[directory URLByAppendingPathComponent: @"a"] retain];
			b = [[directory URLByAppendingPathComponent: @"b"] retain];
			[@"text" writeToURL: a atomically: NO encoding: NSUTF8StringEncoding error: NULL];
			[@"text" writeToURL: b atomically: NO encoding: NSUTF8StringEncoding error: NULL];
			NSString* name = @(argv[1]);
			if ([name isEqualToString: @"end"]) {
				endInAccessor();
			} else if ([name isEqualToString: @"after the end"]) {
				writeTo(coordinator(), a);
			} else {
				((void (^)(void))allCases()[name])();
			}
			return 0;
		}

		char program[4096];
		uint32_t size = sizeof(program);
		_NSGetExecutablePath(program, &size);
		NSString* temporary = [NSTemporaryDirectory() stringByResolvingSymlinksInPath];
		int failures = 0;
		NSArray* names = [[[allCases() allKeys] sortedArrayUsingSelector: @selector(compare:)] arrayByAddingObject: @"after the end"];
		for (NSString* name in names) {
			NSString* path = [temporary stringByAppendingPathComponent: [[NSProcessInfo processInfo] globallyUniqueString]];
			[[NSFileManager defaultManager] createDirectoryAtPath: path withIntermediateDirectories: YES attributes: nil error: NULL];
			int status = 0;
			if ([name isEqualToString: @"after the end"]) {
				int ended = run(program, @"end", path);
				status = WIFEXITED(ended) && WEXITSTATUS(ended) == 77 ? 0 : -1;
			}
			if (status == 0) {
				status = run(program, name, path);
			}
			printf("%s: %s%s\n", status == 0 ? "PASS" : "FAIL", [name UTF8String], WIFSIGNALED(status) && WTERMSIG(status) == SIGALRM ? " (waits forever)" : "");
			fflush(stdout);
			failures += status != 0;
			[[NSFileManager defaultManager] removeItemAtPath: path error: NULL];
		}
		printf("%d failures\n", failures);
		return failures != 0;
	}
}
