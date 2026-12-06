/*
 * A task that a signal ended reports NSTaskTerminationReasonUncaughtSignal and
 * the number of that signal as terminationStatus; a task that exited reports
 * NSTaskTerminationReasonExit and its exit code. Both the exit code and the
 * signal number come from the same wait status, so each case also checks that
 * the other reading does not leak into it (an exit code of 0 for a killed task
 * is the failure this test exists for).
 *
 * Build: clang -target <arch>-apple-macos... -framework Foundation
 *        -lobjc nstask-termination-signal.m
 */

#import <Foundation/Foundation.h>
#include <signal.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char* what)
{
	printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
	if (!ok)
		failures++;
}

static NSTask* runShell(NSString* script)
{
	NSTask* task = [[NSTask alloc] init];
	task.launchPath = @"/bin/sh";
	task.arguments = @[@"-c", script];
	[task launch];
	[task waitUntilExit];
	return task;
}

static void checkSignal(NSString* name, int signo)
{
	NSTask* task = runShell([NSString stringWithFormat: @"ulimit -c 0; kill -%@ $$", name]);
	NSString* what = [NSString stringWithFormat: @"SIG%@: reason is UncaughtSignal", name];
	expect(task.terminationReason == NSTaskTerminationReasonUncaughtSignal, what.UTF8String);
	what = [NSString stringWithFormat: @"SIG%@: status is %d, got %d", name, signo, task.terminationStatus];
	expect(task.terminationStatus == signo, what.UTF8String);
	what = [NSString stringWithFormat: @"SIG%@: task is no longer running", name];
	expect(!task.isRunning, what.UTF8String);
}

static void checkExit(int code)
{
	NSTask* task = runShell([NSString stringWithFormat: @"exit %d", code]);
	NSString* what = [NSString stringWithFormat: @"exit %d: reason is Exit", code];
	expect(task.terminationReason == NSTaskTerminationReasonExit, what.UTF8String);
	what = [NSString stringWithFormat: @"exit %d: status is %d, got %d", code, code, task.terminationStatus];
	expect(task.terminationStatus == code, what.UTF8String);
}

int main(void)
{
	@autoreleasepool {
		checkSignal(@"KILL", SIGKILL);
		checkSignal(@"SEGV", SIGSEGV);
		checkSignal(@"TERM", SIGTERM);
		// The number differs between BSD (30) and Linux (10): the value must be the BSD one.
		checkSignal(@"USR1", SIGUSR1);
		checkExit(0);
		checkExit(3);
	}
	printf("%s\n", failures ? "FAILED" : "ALL PASS");
	return failures ? 1 : 0;
}
