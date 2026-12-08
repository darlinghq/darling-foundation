/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * Reading the output of a child through NSFileHandle, as an IDE console does: a pipe read to the end of
 * file keeps all of the data, readDataOfLength: stops at its length, availableData answers empty data at
 * end of file, and a pseudo-terminal master drained with readInBackgroundAndNotify on the main run loop
 * and with readabilityHandler sees all of the output and then an end-of-file signal.
 *
 * Build: clang -target <arch>-apple-macos... -framework Foundation
 *        -lobjc nsfilehandle-pipe-pty-reads.m
 */

#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <unistd.h>
#include <util.h>

static int failures;

static void expect(BOOL ok, const char* what)
{
	printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
	if (!ok)
		failures++;
}

static double now(void)
{
	return [NSDate timeIntervalSinceReferenceDate];
}

// Writes `total` bytes of a counting pattern to fd in 1000 byte pieces, then closes it.
static void writeAndClose(int fd, size_t total)
{
	dispatch_async(dispatch_get_global_queue(0, 0), ^{
		char piece[1000];
		size_t done = 0;
		while (done < total) {
			size_t n = MIN(sizeof piece, total - done);
			for (size_t i = 0; i < n; i++)
				piece[i] = (char)('a' + (done + i) % 26);
			ssize_t w = write(fd, piece, n);
			if (w <= 0)
				break;
			done += w;
		}
		close(fd);
	});
}

static BOOL patternOK(NSData* data, size_t offset)
{
	const char* b = [data bytes];
	for (NSUInteger i = 0; i < [data length]; i++) {
		if (b[i] != (char)('a' + (offset + i) % 26))
			return NO;
	}
	return YES;
}

// The numbers 1..count on lines of their own, in order; other lines (the child's stderr shares the terminal) are skipped.
static BOOL numbersInOrder(NSData* data, NSUInteger count)
{
	NSString* text = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
	NSUInteger next = 1, numbers = 0;
	BOOL inOrder = YES;
	for (NSString* raw in [text componentsSeparatedByString:@"\n"]) {
		// A terminal may put more than one CR before the LF (observed on macOS), so every trailing CR is dropped.
		NSString* l = raw;
		while ([l hasSuffix:@"\r"])
			l = [l substringToIndex:[l length] - 1];
		if ([l length] == 0 || [l rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound)
			continue;
		numbers++;
		if ((NSUInteger)[l integerValue] != next++)
			inOrder = NO;
	}
	return numbers == count && inOrder;
}

@interface Collector : NSObject {
@public
	NSMutableData* data;
	BOOL done;
	int errorNumber;
	NSUInteger notifications;
}
- (void)gotData:(NSNotification*)note;
@end

@implementation Collector
- (id)init
{
	if ((self = [super init]))
		data = [[NSMutableData alloc] init];
	return self;
}
- (void)gotData:(NSNotification*)note
{
	NSDictionary* info = [note userInfo];
	NSData* chunk = info[NSFileHandleNotificationDataItem];
	notifications++;
	NSNumber* err = info[@"NSFileHandleError"];
	if (err != nil)
		errorNumber = [err intValue];
	if ([chunk length] == 0 || err != nil) {
		done = YES;
		return;
	}
	[data appendData:chunk];
	[(NSFileHandle*)[note object] readInBackgroundAndNotify];
}
@end

static void runUntil(BOOL (^finished)(void), double seconds)
{
	double end = now() + seconds;
	while (!finished() && now() < end)
		[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

// Starts `seq 1 lines` on the slave side of a new pseudo-terminal and returns the master handle.
static NSFileHandle* startChild(int lines, NSTask** taskOut)
{
	int master, slave;
	if (openpty(&master, &slave, NULL, NULL, NULL) != 0) {
		perror("openpty");
		return nil;
	}
	NSFileHandle* slaveHandle = [[NSFileHandle alloc] initWithFileDescriptor:slave closeOnDealloc:NO];
	NSTask* task = [[NSTask alloc] init];
	task.launchPath = @"/bin/sh";
	task.arguments = @[@"-c", [NSString stringWithFormat:@"seq 1 %d", lines]];
	task.standardOutput = slaveHandle;
	task.standardError = slaveHandle;
	[task launch];
	// NSTask keeps the handle it was given until it is released; the parent's copy of the slave must be closed
	// now, or the master never reaches end of file.
	close(slave);
	[slaveHandle release];
	*taskOut = task;
	return [[NSFileHandle alloc] initWithFileDescriptor:master closeOnDealloc:YES];
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	@autoreleasepool {
		/* a pipe read to the end of file keeps everything past the first 4096 bytes */
		{
			const size_t total = 100000;
			int fds[2];
			if (pipe(fds) != 0) { perror("pipe"); return 2; }
			NSFileHandle* reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
			writeAndClose(fds[1], total);
			NSData* all = [reader readDataToEndOfFile];
			expect([all length] == total, "readDataToEndOfFile on a pipe returns all 100000 bytes");
			expect([all length] == total && patternOK(all, 0), "pipe data is intact");
			[reader release];
		}

		/* readDataOfLength: stops at its length and leaves the rest */
		{
			int fds[2];
			if (pipe(fds) != 0) { perror("pipe"); return 2; }
			NSFileHandle* reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
			writeAndClose(fds[1], 20000);
			NSData* first = [reader readDataOfLength:5000];
			expect([first length] == 5000 && patternOK(first, 0), "readDataOfLength:5000 on a pipe returns 5000 bytes");
			NSData* rest = [reader readDataToEndOfFile];
			expect([rest length] == 15000 && patternOK(rest, 5000), "the remaining 15000 bytes follow");
			NSData* more = [reader readDataOfLength:10];
			expect([more length] == 0, "readDataOfLength: at end of file returns empty data");
			[reader release];
		}

		/* availableData at end of file is empty data, not an exception */
		{
			int fds[2];
			if (pipe(fds) != 0) { perror("pipe"); return 2; }
			NSFileHandle* reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
			close(fds[1]);
			BOOL threw = NO;
			NSData* d = nil;
			@try {
				d = [reader availableData];
			} @catch (NSException* e) {
				threw = YES;
			}
			expect(!threw && d != nil && [d length] == 0, "availableData at end of file on a pipe is empty data");
			[reader release];
		}

		/* pty child read with readInBackgroundAndNotify on the main run loop */
		{
			const int lines = 20000;
			NSTask* task = nil;
			NSFileHandle* master = startChild(lines, &task);
			expect(master != nil, "openpty");
			if (master != nil) {
				Collector* c = [[Collector alloc] init];
				[[NSNotificationCenter defaultCenter] addObserver:c
				                                         selector:@selector(gotData:)
				                                             name:NSFileHandleReadCompletionNotification
				                                           object:master];
				double start = now();
				[master readInBackgroundAndNotify];
				runUntil(^{ return c->done; }, 30);
				double elapsed = now() - start;
				[task waitUntilExit];
				NSString* text = [[[NSString alloc] initWithData:c->data encoding:NSUTF8StringEncoding] autorelease];
				printf("INFO: pty notify: %lu bytes in %lu notifications, %.2f s, error %d\n",
				       (unsigned long)[c->data length], (unsigned long)c->notifications, elapsed, c->errorNumber);
				expect(c->done, "pty master reports end of file after the child exits");
				expect([text hasSuffix:[NSString stringWithFormat:@"%d\r\n", lines]], "pty output ends with the last line");
				expect(numbersInOrder(c->data, lines), "pty output has the numbers 1 to 20000 in order");
				[[NSNotificationCenter defaultCenter] removeObserver:c];
				[c release];
				[master release];
			}
			[task release];
		}

		/* pty child read with readabilityHandler (background queue), handed to the main queue */
		{
			const int lines = 20000;
			NSTask* task = nil;
			NSFileHandle* master = startChild(lines, &task);
			if (master != nil) {
				__block NSMutableData* got = [[NSMutableData alloc] init];
				__block BOOL eof = NO, raised = NO;
				dispatch_queue_t q = dispatch_queue_create("collect", NULL);
				master.readabilityHandler = ^(NSFileHandle* h) {
					NSData* chunk = nil;
					@try {
						chunk = [h availableData];
					} @catch (NSException* e) {
						printf("INFO: availableData raised %s\n", [[e name] UTF8String]);
						raised = YES;
						chunk = nil;
					}
					if ([chunk length] == 0) {
						h.readabilityHandler = nil;
						dispatch_async(q, ^{ eof = YES; });
						return;
					}
					dispatch_async(q, ^{ [got appendData:chunk]; });
				};
				runUntil(^{ __block BOOL e; dispatch_sync(q, ^{ e = eof; }); return e; }, 30);
				BOOL sawEOF;
				NSUInteger bytes;
				__block NSData* gotCopy = nil;
				{
					__block BOOL e;
					__block NSUInteger n;
					dispatch_sync(q, ^{ e = eof; n = [got length]; gotCopy = [[got copy] autorelease]; });
					sawEOF = e;
					bytes = n;
				}
				[task waitUntilExit];
				printf("INFO: pty readabilityHandler: %lu bytes, eof %d\n", (unsigned long)bytes, sawEOF);
				expect(sawEOF, "readabilityHandler sees end of file on the pty master");
				expect(!raised, "availableData at the end of the pty master does not raise");
				expect(numbersInOrder(gotCopy, lines), "readabilityHandler delivered the numbers 1 to 20000 in order");
				master.readabilityHandler = nil;
				dispatch_release(q);
				[master release];
			}
			[task release];
		}
	}
	printf("%s\n", failures ? "FAILED" : "ALL PASSED");
	return failures ? 1 : 0;
}
