// CFLAGS: -framework Foundation -DDARLING=1
// Copyright (C) 2026 Lubos Dolezel
//
// NSUserScriptTask and NSUserUnixTask run a script file itself, with its arguments as they are, the streams it is
// given (/dev/null otherwise), and call the completion handler once, with an error if the script did not exit with 0.
// The errors, the second execution and the removed script are as observed with NSUserUnixTask on macOS 26.7.3.
// Works in a directory of its own under the temporary directory, and removes it.
//
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;
static NSString *base;

// A subclass with its script built into -init.
@interface TrueTask : NSUserUnixTask
@end
@implementation TrueTask
- (instancetype)init
{
    return [self initWithURL:[NSURL fileURLWithPath:@"/usr/bin/true"] error:NULL];
}
@end

static void expect(BOOL ok, NSString *what)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
    if (!ok)
        failures++;
}

static NSURL *script(NSString *name, NSString *body, mode_t mode)
{
    NSString *path = [base stringByAppendingPathComponent:name];
    [body writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    chmod([path fileSystemRepresentation], mode);
    return [NSURL fileURLWithPath:path];
}

#ifdef DARLING
static void expectNoTask(Class class, NSURL *url, NSInteger code, NSString *what)
{
    NSError *error = nil;
    id task = [[[class alloc] initWithURL:url error:&error] autorelease];
    expect(task == nil && [error.domain isEqual:NSCocoaErrorDomain] && error.code == code,
           [NSString stringWithFormat:@"no task for %@ (%@, %@)", what, task, error]);
}
#endif

// Runs the task and waits for the handler: the number of calls it got, negated if the last one was on the caller's
// (the main) thread, and the error of the last.
static int run(NSUserUnixTask *task, NSArray *arguments, NSError **error)
{
    if (task == nil)
        return 0; // no handler to wait for
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block int calls = 0;
    __block NSError *got = nil;
    __block BOOL onMain = NO;
    [task executeWithArguments:arguments completionHandler:^(NSError *e) {
        calls++;
        got = [e retain];
        onMain = [NSThread isMainThread];
        dispatch_semaphore_signal(done);
    }];
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) != 0)
        return 0;
    usleep(200000); // time for a second call
    if (error)
        *error = [got autorelease];
    dispatch_release(done);
    return onMain ? -calls : calls;
}

static NSString *contents(NSPipe *pipe)
{
    [[pipe fileHandleForWriting] closeFile];
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    return [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}

static NSUserUnixTask *unixTask(NSURL *url)
{
    return [[[NSUserUnixTask alloc] initWithURL:url error:NULL] autorelease];
}

int main(void)
{
    // The scripts inherit this, and their loader would then write to the captured standard error.
    unsetenv("DYLD_PRINT_LIBRARIES");
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        base = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"script-task-%d", getpid()]];
        [fm createDirectoryAtPath:[base stringByAppendingPathComponent:@"flow.workflow"] withIntermediateDirectories:YES attributes:nil error:NULL];
        NSError *error = nil;

        // the arguments as they are, and all three streams
        NSURL *echo = script(@"echo script", @"#!/bin/sh\nfor a in \"$@\"; do printf '[%s]' \"$a\"; done\ncat\necho oops >&2\n", 0755);
        id any = [[[NSUserScriptTask alloc] initWithURL:echo error:&error] autorelease];
        expect([any isKindOfClass:[NSUserUnixTask class]] && [[any scriptURL] isEqual:echo], [NSString stringWithFormat:@"a Unix task for a script (%@, %@)", any, error]);
        NSUserUnixTask *task = unixTask(echo);
        NSPipe *input = [NSPipe pipe], *output = [NSPipe pipe], *errors = [NSPipe pipe];
        [[input fileHandleForWriting] writeData:[@"from stdin" dataUsingEncoding:NSUTF8StringEncoding]];
        [[input fileHandleForWriting] closeFile];
        task.standardInput = [input fileHandleForReading];
        task.standardOutput = [output fileHandleForWriting];
        task.standardError = [errors fileHandleForWriting];
        int calls = run(task, [NSArray arrayWithObjects:@"two words", @"", @"$HOME", @"a;exit 9", @"\"q\"", nil], &error);
        expect(calls == 1 && error == nil, [NSString stringWithFormat:@"the script succeeds, one call (%d, %@)", calls, error]);
        NSString *out = contents(output);
        expect([out isEqual:@"[two words][][$HOME][a;exit 9][\"q\"]from stdin"], [@"arguments and input: " stringByAppendingString:out]);
        expect([contents(errors) isEqual:@"oops\n"], @"standard error");

        // nil streams are /dev/null: reading ends at once and writing works
        NSURL *quiet = script(@"quiet", @"#!/bin/sh\nif read line; then exit 3; fi\necho out && echo err >&2 || exit 4\nexit 0\n", 0755);
        calls = run(unixTask(quiet), nil, &error);
        expect(calls == 1 && error == nil, [NSString stringWithFormat:@"no streams given (%d, %@)", calls, error]);

        // failures
        calls = run(unixTask(script(@"seven", @"#!/bin/sh\nexit 7\n", 0755)), nil, &error);
        // QUIRK: code 2 for every status
        expect(calls == 1 && [error.domain isEqual:NSPOSIXErrorDomain] && error.code == 2 && error.userInfo.count == 2
               && [error.localizedFailureReason isEqual:@"Script task exited with status 7"] && error.userInfo[NSURLErrorKey] != nil,
               [NSString stringWithFormat:@"exit status (%d, %@)", calls, error]);
        calls = run(unixTask(script(@"killed", @"#!/bin/sh\nkill -TERM $$\n", 0755)), nil, &error);
        expect(calls == 1 && [error.domain isEqual:NSPOSIXErrorDomain] && error.code == 15
               && error.userInfo.count == 1 && error.userInfo[NSURLErrorKey] != nil, [NSString stringWithFormat:@"signal (%d, %@)", calls, error]);
        calls = run(unixTask(script(@"nointerpreter", @"#!/no/such/interpreter\n", 0755)), nil, &error);
        // not the status of a child that was started and could not execute the script
        expect(calls == 1 && error != nil && ![[error localizedFailureReason] hasPrefix:@"Script task exited "],
               [NSString stringWithFormat:@"a script that cannot be launched (%d, %@)", calls, error]);
        NSURL *gone = script(@"gone", @"#!/bin/sh\n", 0755);
        task = unixTask(gone);
        [fm removeItemAtURL:gone error:NULL];
        calls = run(task, nil, &error);
        // QUIRK: one call on the calling thread, which is waiting only after execute returned, so from inside execute
        expect(calls == -1 && [error.domain isEqual:NSPOSIXErrorDomain] && error.code == 2 && error.userInfo.count == 1
               && error.userInfo[NSURLErrorKey] != nil, [NSString stringWithFormat:@"a script removed meanwhile (%d, %@)", calls, error]);

        // ".." after a symbolic link is the file system's: here it leads into real/, not back to the directory itself
        [fm createDirectoryAtPath:[base stringByAppendingPathComponent:@"real/sub"] withIntermediateDirectories:YES attributes:nil error:NULL];
        [fm createSymbolicLinkAtPath:[base stringByAppendingPathComponent:@"link"] withDestinationPath:@"real/sub" error:NULL];
        script(@"real/tool", @"#!/bin/sh\nexit 0\n", 0755);
        script(@"tool", @"#!/bin/sh\nexit 5\n", 0755);
        calls = run(unixTask([NSURL fileURLWithPath:[base stringByAppendingString:@"/link/../tool"]]), nil, &error);
        expect(calls == 1 && error == nil, [NSString stringWithFormat:@"the file the URL names is run (%d, %@)", calls, error]);

        // a script that is a symbolic link sees the link's name: macOS under the path as given, Darling under the
        // canonical path of its directory
        script(@"name", @"#!/bin/sh\nprintf '%s' \"$0\"\n", 0755);
        [fm createSymbolicLinkAtPath:[base stringByAppendingPathComponent:@"named"] withDestinationPath:@"name" error:NULL];
        task = unixTask([NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"named"]]);
        NSPipe *name = [NSPipe pipe];
        task.standardOutput = [name fileHandleForWriting];
        calls = run(task, nil, &error);
#ifdef DARLING
        char canonical[PATH_MAX];
        NSString *named = realpath([base fileSystemRepresentation], canonical) != NULL
            ? [[NSString stringWithUTF8String:canonical] stringByAppendingPathComponent:@"named"] : nil;
#else
        NSString *named = [base stringByAppendingPathComponent:@"named"];
#endif
        NSString *seen = calls == 1 ? contents(name) : nil;
        expect(calls == 1 && error == nil && [seen isEqual:named], [NSString stringWithFormat:@"$0 through a link (%@, %@)", seen, error]);

        // once only
        NSString *log = [base stringByAppendingPathComponent:@"log"];
        NSURL *append = script(@"append", @"#!/bin/sh\necho ran >> \"$1\"\n", 0755);
        task = unixTask(append);
        run(task, [NSArray arrayWithObject:log], NULL);
        NSException *raised = nil;
        @try {
            run(task, [NSArray arrayWithObject:log], NULL);
        } @catch (NSException *e) {
            raised = e;
        }
        // QUIRK
        expect([raised.name isEqual:NSInternalInconsistencyException]
               && [raised.reason isEqual:[NSString stringWithFormat:@"NSUserUnixTask %p has already been executed.", task]],
               [NSString stringWithFormat:@"a second execution raises (%@)", raised]);
        expect([[NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:NULL] isEqual:@"ran\n"], @"the script ran once");

        // no handler, and a task released while its script runs
        NSString *marker = [base stringByAppendingPathComponent:@"marker"];
        NSUserUnixTask *released = [[NSUserUnixTask alloc] initWithURL:append error:NULL];
        [released executeWithArguments:[NSArray arrayWithObject:marker] completionHandler:nil];
        [released release];
        for (int i = 0; released != nil && i < 100 && ![fm fileExistsAtPath:marker]; i++)
            usleep(100000);
        expect([fm fileExistsAtPath:marker], @"runs without a handler");

        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        NSUserScriptTask *plain = [[NSUserScriptTask alloc] initWithURL:script(@"slow", @"#!/bin/sh\nsleep 1\n", 0755) error:NULL];
        [plain executeWithCompletionHandler:^(NSError *e) {
            if (e == nil)
                dispatch_semaphore_signal(done);
        }];
        [plain release];
        expect(plain != nil && dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) == 0, @"executeWithCompletionHandler: on a released task");

        TrueTask *own = [[[TrueTask alloc] init] autorelease];
        calls = run(own, nil, &error);
        expect([[[own scriptURL] path] isEqual:@"/usr/bin/true"] && calls == 1 && error == nil,
               [NSString stringWithFormat:@"a subclass whose -init calls initWithURL:error: (%d, %@)", calls, error]);

#ifdef DARLING
        // files that get no task
        expectNoTask([NSUserScriptTask class], [NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"missing"]], NSFileReadNoSuchFileError, @"a missing file");
        expectNoTask([NSUserScriptTask class], script(@"text", @"text\n", 0644), NSFeatureUnsupportedError, @"a file that is not executable");
        expectNoTask([NSUserScriptTask class], [NSURL fileURLWithPath:base], NSFeatureUnsupportedError, @"a directory");
        expectNoTask([NSUserScriptTask class], script(@"apple.scpt", @"#!/bin/sh\n", 0755), NSFeatureUnsupportedError, @"an AppleScript");
        expectNoTask([NSUserScriptTask class], [NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"flow.workflow"]], NSFeatureUnsupportedError, @"a workflow");
        expectNoTask([NSUserAppleScriptTask class], echo, NSFeatureUnsupportedError, @"a Unix script as AppleScript");
        expectNoTask([NSUserAutomatorTask class], echo, NSFeatureUnsupportedError, @"a Unix script as workflow");
        expectNoTask([NSUserUnixTask class], [NSURL URLWithString:@"https://example.com/a"], NSFileReadUnsupportedSchemeError, @"a web URL");
#endif

        [fm removeItemAtPath:base error:NULL];
    }
    if (failures)
        printf("FAILED %d\n", failures);
    else
        printf("ALL PASSED\n");
    return failures != 0;
}
