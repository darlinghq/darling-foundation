/*
 * Copyright (C) 2026 Lubos Dolezel
 *
 * Closing an NSFileHandle while its readabilityHandler or writeabilityHandler runs. Not documented; observed on macOS
 * 26.7.3: the close does not wait for the handler, the handle stays usable until the handler returns, and then the
 * descriptor is closed. A handler does not start after the close. A handle with no handler running closes at once.
 *
 * Build: clang -target <arch>-apple-macos... -framework Foundation
 *        -lobjc nsfilehandle-close-in-handler.m
 */

#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char* what)
{
	printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
	if (!ok)
		failures++;
}

static BOOL isOpen(int fd)
{
	return fcntl(fd, F_GETFD) != -1;
}

static BOOL closesSoon(int fd)
{
	for (int i = 0; i < 200 && isOpen(fd); i++)
		usleep(10000);
	return !isOpen(fd);
}

static BOOL waitFor(dispatch_semaphore_t semaphore)
{
	return dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) == 0;
}

// What the handle reads, as text; nil when it raises.
static NSString* available(NSFileHandle* handle)
{
	@try {
		return [[[NSString alloc] initWithData:[handle availableData] encoding:NSUTF8StringEncoding] autorelease];
	} @catch (NSException* e) {
		printf("  raised: %s\n", [[e reason] UTF8String]);
		return nil;
	}
}

static NSPipe* pipeWith(const char* text)
{
	NSPipe* pipe = [NSPipe pipe];
	write([[pipe fileHandleForWriting] fileDescriptor], text, strlen(text));
	return pipe;
}

enum { CloseOutside, ClearAndCloseOutside, CloseReturningError, CloseInside };

static void testRead(int how, const char* name)
{
	NSPipe* pipe = pipeWith("hello");
	NSFileHandle* reader = [pipe fileHandleForReading];
	int fd = [reader fileDescriptor];
	dispatch_semaphore_t started = dispatch_semaphore_create(0), closed = dispatch_semaphore_create(0),
		done = dispatch_semaphore_create(0);
	__block int calls = 0;
	__block BOOL openInHandler = NO;
	__block NSString* text = nil;

	reader.readabilityHandler = ^(NSFileHandle* handle) {
		if (calls++ != 0)
			return;
		if (how == CloseInside)
			[handle closeFile];
		dispatch_semaphore_signal(started);
		waitFor(closed);
		openInHandler = isOpen(fd);
		text = [available(handle) copy];
		dispatch_semaphore_signal(done);
	};
	waitFor(started);
	if (how == ClearAndCloseOutside)
		reader.readabilityHandler = nil;
	if (how == CloseReturningError)
		[reader closeAndReturnError:NULL];
	else if (how != CloseInside)
		[reader closeFile];
	// Reached before the handler has returned: closing did not wait for it.
	dispatch_semaphore_signal(closed);
	waitFor(done);

	printf("-- %s\n", name);
	expect(openInHandler, "the descriptor is open while the handler runs");
	expect([text isEqualToString:@"hello"], "the handler reads the data");
	expect(closesSoon(fd), "the descriptor closes when the handler has returned");
	expect(available(reader) == nil, "the closed handle raises");
	expect(calls == 1, "the handler ran once");
	[text release];
}

static void testWrite(void)
{
	NSPipe* pipe = [NSPipe pipe];
	NSFileHandle* writer = [pipe fileHandleForWriting];
	int fd = [writer fileDescriptor];
	dispatch_semaphore_t started = dispatch_semaphore_create(0), closed = dispatch_semaphore_create(0),
		done = dispatch_semaphore_create(0);
	__block int calls = 0;
	__block BOOL wrote = NO;

	writer.writeabilityHandler = ^(NSFileHandle* handle) {
		if (calls++ != 0)
			return;
		dispatch_semaphore_signal(started);
		waitFor(closed);
		@try {
			[handle writeData:[NSData dataWithBytes:"abc" length:3]];
			wrote = YES;
		} @catch (NSException* e) {
			printf("  raised: %s\n", [[e reason] UTF8String]);
		}
		dispatch_semaphore_signal(done);
	};
	waitFor(started);
	[writer closeFile];
	dispatch_semaphore_signal(closed);
	waitFor(done);

	printf("-- a writeability handler\n");
	expect(wrote, "the handler writes after the close");
	expect(closesSoon(fd), "the descriptor closes when the handler has returned");
	if (wrote)
		expect([available([pipe fileHandleForReading]) isEqualToString:@"abc"], "the reader gets what it wrote");
}

static void testQueuedEvent(void)
{
	NSPipe* pipe = pipeWith("one");
	NSFileHandle* reader = [pipe fileHandleForReading];
	dispatch_semaphore_t started = dispatch_semaphore_create(0), closed = dispatch_semaphore_create(0);
	__block int calls = 0;

	reader.readabilityHandler = ^(NSFileHandle* handle) {
		if (calls++ != 0)
			return;
		available(handle);
		dispatch_semaphore_signal(started);
		waitFor(closed);
	};
	waitFor(started);
	write([[pipe fileHandleForWriting] fileDescriptor], "two", 3);
	usleep(100000);
	[reader closeFile];
	dispatch_semaphore_signal(closed);
	usleep(200000);
	printf("-- data that came while the handler ran\n");
	expect(calls == 1, "the handler is not called again after the close");
}

// Handles closed as soon as their handler has started. The next pipe gets the lowest free descriptors, so a handler
// whose descriptor was closed under it would read the data of a later pipe.
static void testRace(void)
{
	enum { Count = 2000 };
	__block int raised = 0, wrong = 0;
	int missing = 0;
	dispatch_group_t handlers = dispatch_group_create();

	for (int i = 0; i < Count && missing == 0; i++) {
		@autoreleasepool {
			NSString* text = [NSString stringWithFormat:@"%d", i];
			NSPipe* pipe = pipeWith([text UTF8String]);
			dispatch_semaphore_t started = dispatch_semaphore_create(0);
			__block BOOL first = YES;
			dispatch_group_enter(handlers);
			[pipe fileHandleForReading].readabilityHandler = ^(NSFileHandle* handle) {
				if (!first)
					return;
				first = NO;
				dispatch_semaphore_signal(started);
				NSString* got = nil;
				@try {
					got = [[[NSString alloc] initWithData:[handle availableData] encoding:NSUTF8StringEncoding] autorelease];
				} @catch (NSException* e) {
					__sync_fetch_and_add(&raised, 1);
				}
				if (got != nil && ![got isEqualToString:text])
					__sync_fetch_and_add(&wrong, 1);
				dispatch_group_leave(handlers);
			};
			if (dispatch_semaphore_wait(started, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) != 0)
				missing++;
			[[pipe fileHandleForReading] closeFile];
			[[pipe fileHandleForWriting] closeFile];
		}
	}
	if (missing == 0)
		dispatch_group_wait(handlers, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
	printf("-- %d handles closed as their handler starts: raised %d, read another pipe's data %d, handler never called %d\n",
		Count, raised, wrong, missing);
	expect(raised == 0 && wrong == 0 && missing == 0, "every handler reads its own data");
}

int main(void)
{
	@autoreleasepool {
		setbuf(stdout, NULL);
		testRead(CloseOutside, "closed by another thread");
		testRead(ClearAndCloseOutside, "handler removed, then closed by another thread");
		testRead(CloseReturningError, "closed with closeAndReturnError:");
		testRead(CloseInside, "closed by the handler itself");
		testWrite();
		testQueuedEvent();
		testRace();
		printf("%d failures\n", failures);
	}
	return failures != 0;
}
