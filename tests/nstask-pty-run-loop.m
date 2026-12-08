/*
 * NSTask whose standard I/O is a pseudo-terminal, read from the main run loop.
 *
 * An IDE runs the program it builds with the slave side of a pty as the
 * program's stdin, stdout and stderr and reads the master side from its main
 * run loop (NSFileHandle readInBackgroundAndNotify, or readabilityHandler) to
 * fill its console. This checks, with a short shell command as the child:
 *  - the child sees a terminal on stdin, stdout and stderr,
 *  - the master receives what the child wrote, with the terminal's output
 *    processing applied (each "\n" arrives as "\r\n"),
 *  - input written to the master reaches the child (echo and the line),
 *  - the main run loop keeps running (a repeating timer fires) while the child
 *    is alive,
 *  - the task's terminationHandler runs and terminationStatus is the child's
 *    exit status,
 *  - once the child has exited and our copy of the slave is closed, the master
 *    stops delivering data with end of file (macOS returns 0 from read(); a
 *    Linux EIO that reaches NSFileHandle makes availableData raise and fails
 *    the run loudly).
 * Both read styles are exercised.
 *
 * Build: clang -target <arch>-apple-macos... -framework Foundation -lobjc
 *        nstask-pty-run-loop.m
 */

#import <Foundation/Foundation.h>
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
	printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
	if (!ok)
		failures++;
}

typedef enum { ReadNotify, ReadHandler } ReadStyle;

// The instance variables are declared because the i386 slice (the legacy Objective-C runtime) does not synthesize them.
@interface Probe : NSObject {
	NSMutableData *_received;
	int _ticks;
	BOOL _exited;
	BOOL _eof;
	BOOL _wrote;
	NSFileHandle *_master;
}
@property (retain) NSMutableData *received;
@property (assign) int ticks;
@property (assign) BOOL exited;
@property (assign) BOOL eof;
@property (assign) BOOL wrote;
@property (retain) NSFileHandle *master;
- (void)didRead:(NSNotification *)note;
@end

@implementation Probe
@synthesize received = _received;
@synthesize ticks = _ticks;
@synthesize exited = _exited;
@synthesize eof = _eof;
@synthesize wrote = _wrote;
@synthesize master = _master;
- (void)didRead:(NSNotification *)note
{
	NSData *data = [[note userInfo] objectForKey:NSFileHandleNotificationDataItem];
	if ([data length] == 0) {
		self.eof = YES;
		return;
	}
	[self.received appendData:data];
	[self maybeWrite];
	[self.master readInBackgroundAndNotify];
}

- (void)maybeWrite
{
	// The child's first line is its readiness marker; answer it once.
	if (!self.wrote && [self.received length] >= 6 && memmem([self.received bytes], [self.received length], "ready", 5)) {
		self.wrote = YES;
		[self.master writeData:[@"typed\n" dataUsingEncoding:NSUTF8StringEncoding]];
	}
}
@end

static BOOL contains(NSData *data, const char *needle)
{
	return memmem([data bytes], [data length], needle, strlen(needle)) != NULL;
}

static void runOnce(ReadStyle style)
{
	const char *label = style == ReadNotify ? "readInBackgroundAndNotify" : "readabilityHandler";
	char msg[128];

	int mfd = posix_openpt(O_RDWR | O_NOCTTY);
	if (mfd < 0 || grantpt(mfd) != 0 || unlockpt(mfd) != 0) {
		snprintf(msg, sizeof msg, "%s: open a pty master (errno %d)", label, errno);
		expect(NO, msg);
		return;
	}
	const char *slaveName = ptsname(mfd);
	int sfd = slaveName ? open(slaveName, O_RDWR | O_NOCTTY) : -1;
	snprintf(msg, sizeof msg, "%s: open the pty slave (errno %d)", label, errno);
	expect(sfd >= 0, msg);
	if (sfd < 0) {
		close(mfd);
		return;
	}

	Probe *probe = [[Probe alloc] init];
	probe.received = [NSMutableData data];
	NSFileHandle *master = [[NSFileHandle alloc] initWithFileDescriptor:mfd closeOnDealloc:YES];
	NSFileHandle *slave = [[NSFileHandle alloc] initWithFileDescriptor:sfd closeOnDealloc:NO];
	probe.master = master;

	/* ready marker, then read one line from the terminal, then report what
	 * every standard stream is */
	NSString *script = @"printf 'ready\\n'; read line; printf 'got:%s\\n' \"$line\"; "
	                    "[ -t 0 ] && [ -t 1 ] && [ -t 2 ] && echo allttys; sleep 1; exit 7";
	NSTask *task = [[NSTask alloc] init];
	task.launchPath = @"/bin/sh";
	task.arguments = @[@"-c", script];
	task.standardInput = slave;
	task.standardOutput = slave;
	task.standardError = slave;
	task.terminationHandler = ^(NSTask *t) {
		dispatch_async(dispatch_get_main_queue(), ^{
			probe.exited = YES;
		});
	};

	if (style == ReadNotify) {
		[[NSNotificationCenter defaultCenter] addObserver:probe
		                                         selector:@selector(didRead:)
		                                             name:NSFileHandleReadCompletionNotification
		                                           object:master];
		[master readInBackgroundAndNotify];
	} else {
		master.readabilityHandler = ^(NSFileHandle *h) {
			NSData *data = [h availableData];
			dispatch_async(dispatch_get_main_queue(), ^{
				if ([data length] == 0) {
					probe.eof = YES;
					return;
				}
				[probe.received appendData:data];
				[probe maybeWrite];
			});
			if ([data length] == 0)
				h.readabilityHandler = nil;
		};
	}

	NSTimer *ticker = [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
		probe.ticks++;
	}];

	NSError *error = nil;
	BOOL launched = [task launchAndReturnError:&error];
	snprintf(msg, sizeof msg, "%s: the task launches", label);
	expect(launched, msg);
	if (!launched) {
		[ticker invalidate];
		close(sfd);
		return;
	}
	// Our copy of the slave must go, or the master never sees the hangup.
	close(sfd);

	NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:20];
	while ((!probe.exited || !probe.eof) && [deadline timeIntervalSinceNow] > 0)
		[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
	[ticker invalidate];
	if (task.running) {
		// deadline passed: do not leave the child blocked on the terminal for the next run
		[task terminate];
		[task waitUntilExit];
	}

	NSString *text = [[NSString alloc] initWithData:probe.received encoding:NSUTF8StringEncoding];
	printf("  received: %s\n", [[text stringByReplacingOccurrencesOfString:@"\r" withString:@"\\r"]
	                                    stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"].UTF8String);

	snprintf(msg, sizeof msg, "%s: terminationHandler ran", label);
	expect(probe.exited, msg);
	snprintf(msg, sizeof msg, "%s: terminationStatus is the child's exit status 7", label);
	expect(!task.running && task.terminationStatus == 7, msg);
	snprintf(msg, sizeof msg, "%s: the main run loop kept running while the child was alive (ticks=%d)", label, probe.ticks);
	expect(probe.ticks >= 10, msg);
	snprintf(msg, sizeof msg, "%s: output has the ready marker with CR LF", label);
	expect(contains(probe.received, "ready\r\n"), msg);
	snprintf(msg, sizeof msg, "%s: the typed line reached the child", label);
	expect(contains(probe.received, "got:typed\r\n"), msg);
	// the echo comes before the child's answer; "got:typed" alone would also contain "typed\r\n"
	snprintf(msg, sizeof msg, "%s: the typed line was echoed by the terminal before the child's answer", label);
	expect(contains(probe.received, "ready\r\ntyped\r\ngot:typed\r\n"), msg);
	snprintf(msg, sizeof msg, "%s: stdin, stdout and stderr are terminals in the child", label);
	expect(contains(probe.received, "allttys\r\n"), msg);
	snprintf(msg, sizeof msg, "%s: the master stops delivering data after the child exited", label);
	expect(probe.eof, msg);

	if (style == ReadNotify)
		[[NSNotificationCenter defaultCenter] removeObserver:probe];
	else
		master.readabilityHandler = nil;
	probe.master = nil;
}

int main(void)
{
	@autoreleasepool {
		alarm(60);
		runOnce(ReadNotify);
		runOnce(ReadHandler);
	}
	if (failures == 0)
		printf("PASS\n");
	return failures != 0;
}
