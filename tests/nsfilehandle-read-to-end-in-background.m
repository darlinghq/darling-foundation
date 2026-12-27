/*
 * Copyright (C) 2026 Darling contributors
 *
 * -readToEndOfFileInBackgroundAndNotify posts NSFileHandleReadToEndOfFileCompletionNotification once, on the
 * thread that asked, with everything up to the end of the file, whether the end comes with data or by itself.
 *
 * Build: clang -target <arch>-apple-macos... -framework Foundation
 *        -lobjc nsfilehandle-read-to-end-in-background.m
 */

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

// Asks for the end of `handle`, runs `then`, and expects one notification with `expected`.
static void readToEnd(const char *what, NSFileHandle *handle, NSData *expected, void (^then)(void))
{
    __block int count = 0;
    __block BOOL sameThread = NO;
    __block NSData *data = nil;
    NSThread *thread = [NSThread currentThread];
    id observer = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSFileHandleReadToEndOfFileCompletionNotification
                    object:handle
                     queue:nil
                usingBlock:^(NSNotification *note) {
                    count++;
                    sameThread = [NSThread currentThread] == thread;
                    data = [[[note userInfo] objectForKey:NSFileHandleNotificationDataItem] retain];
                }];

    [handle readToEndOfFileInBackgroundAndNotify];
    then();
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:3];
    while (count == 0 && [limit timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];

    expect(count == 1 && sameThread && [data isEqual:expected], what);
    [[NSNotificationCenter defaultCenter] removeObserver:observer];
    [data release];
}

int main(void)
{
    @autoreleasepool {
        NSData *text = [@"some text\n" dataUsingEncoding:NSUTF8StringEncoding];
        NSMutableData *big = [NSMutableData dataWithLength:300000];
        for (NSUInteger i = 0; i < [big length]; i++)
            ((char *)[big mutableBytes])[i] = (char)('a' + i % 26);

        NSPipe *pipe = [NSPipe pipe];
        NSFileHandle *writer = [pipe fileHandleForWriting];
        [writer writeData:text];
        [writer closeFile];
        readToEnd("a pipe whose writer has finished", [pipe fileHandleForReading], text, ^{});

        pipe = [NSPipe pipe];
        writer = [pipe fileHandleForWriting];
        readToEnd("a pipe that is written and closed later", [pipe fileHandleForReading], big, ^{
            dispatch_async(dispatch_get_global_queue(0, 0), ^{
                [writer writeData:big];
                usleep(100000);
                [writer closeFile];
            });
        });

        pipe = [NSPipe pipe];
        [[pipe fileHandleForWriting] closeFile];
        readToEnd("a pipe that is closed without data", [pipe fileHandleForReading], [NSData data], ^{});

        const char *directory = getenv("TMPDIR") ? getenv("TMPDIR") : "/tmp";
        NSString *path = [[NSString stringWithUTF8String:directory]
            stringByAppendingPathComponent:[NSString stringWithFormat:@"nsfilehandle-read-to-end-%d", getpid()]];
        [big writeToFile:path atomically:NO];
        readToEnd("a file", [NSFileHandle fileHandleForReadingAtPath:path], big, ^{});
        unlink([path fileSystemRepresentation]);

        pipe = [NSPipe pipe];
        NSTask *task = [[NSTask alloc] init];
        [task setLaunchPath:@"/bin/sh"];
        [task setArguments:@[@"-c", @"echo some; sleep 0.2; echo text"]];
        [task setStandardOutput:pipe];
        readToEnd("the output of a task", [pipe fileHandleForReading],
            [@"some\ntext\n" dataUsingEncoding:NSUTF8StringEncoding], ^{ [task launch]; });
        [task waitUntilExit];
        [task release];
    }
    return failures != 0;
}
