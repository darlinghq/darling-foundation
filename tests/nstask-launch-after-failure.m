// Copyright (C) 2026 Darling contributors
//
// A task whose launch failed was not launched: what was wrong can be changed, and the same task launched again. A task that
// was launched can not be launched a second time.
//
// clang -fblocks -framework Foundation -o nstask-launch-after-failure nstask-launch-after-failure.m
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    failures += !ok;
}

// Whether the pipe of the task still works, and the task writes "hello" to it when it is launched now.
static BOOL launches(NSTask *task, NSPipe *pipe) {
    NSError *error = nil;
    task.arguments = @[@"hello"];
    if (![task launchAndReturnError: &error]) {
        printf("  %s %ld\n", [[error domain] UTF8String], (long) [error code]);
        return NO;
    }
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    return [data isEqual: [@"hello\n" dataUsingEncoding: NSUTF8StringEncoding]] && [task terminationStatus] == 0;
}

static NSTask *newTask(NSString *path, NSPipe *pipe) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath: path];
    task.standardOutput = pipe;
    return task;
}

int main(void) {
    alarm(30);
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        NSURL *echo = [NSURL fileURLWithPath: @"/bin/echo"];
        NSError *error = nil;

        NSPipe *pipe = [NSPipe pipe];
        NSTask *task = newTask(@"/nonexistent/program", pipe);
        expect(![task launchAndReturnError: &error] && error != nil, "a program that does not exist is not launched");
        expect(!task.running, "the task does not run");
        task.executableURL = echo;
        expect([task.executableURL isEqual: echo], "the program can be changed");
        expect(launches(task, pipe), "the task is launched with the other program");
        error = nil;
        expect(![task launchAndReturnError: &error] && [[error domain] isEqual: NSCocoaErrorDomain] && [error code] == 3587,
              "a task that was launched is not launched again");

        pipe = [NSPipe pipe];
        task = newTask(@"/bin/echo", pipe);
        task.currentDirectoryURL = [NSURL fileURLWithPath: @"/nonexistent" isDirectory: YES];
        expect(![task launchAndReturnError: &error], "a task is not launched in a directory that does not exist");
        task.currentDirectoryURL = [NSURL fileURLWithPath: @"/" isDirectory: YES];
        expect(launches(task, pipe), "it is launched in another one");

        // An executable file that is no program: only the system finds that out.
        const char *directory = getenv("TMPDIR");
        NSString *path = [[NSString stringWithUTF8String: directory ? directory : "/tmp"] stringByAppendingPathComponent: [[NSUUID UUID] UUIDString]];
        [[NSData dataWithBytes: "\1\2\3\4" length: 4] writeToFile: path atomically: NO];
        chmod([path fileSystemRepresentation], 0700);
        pipe = [NSPipe pipe];
        task = newTask(path, pipe);
        expect(![task launchAndReturnError: &error], "a file that is no program is not launched");
        unlink([path fileSystemRepresentation]);
        // That closed the end of the pipe that the program would have had.
        pipe = [NSPipe pipe];
        task.standardOutput = pipe;
        task.executableURL = echo;
        expect(launches(task, pipe), "the task is launched with a program and another pipe");

        pipe = [NSPipe pipe];
        task = newTask(@"/nonexistent/program", pipe);
        BOOL raised = NO;
        @try {
            [task launch];
        } @catch (NSException *exception) {
            raised = [[exception name] isEqual: NSInvalidArgumentException];
        }
        expect(raised, "-launch raises an exception for a program that does not exist");
        task.executableURL = echo;
        expect(launches(task, pipe), "the task is launched after the exception");
    }
    printf("%d failed\n", failures);
    return failures != 0;
}
