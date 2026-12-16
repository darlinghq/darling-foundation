/* Copyright (C) 2026 Lubos Dolezel. */
#import <Foundation/NSArray.h>
#import <Foundation/NSError.h>
#import <Foundation/NSTask.h>
#import <Foundation/NSURL.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <unistd.h>

static int waitForTask(int stopRunLoop)
{
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/sleep"];
    task.arguments = @[@"0.4"];
    if (![task launchAndReturnError:NULL])
        return 2;

    __block BOOL timerFired = NO;
    CFRunLoopRef loop = CFRunLoopGetCurrent();
    CFRunLoopTimerRef timer = NULL;
    if (stopRunLoop) {
        timer = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 0.02, 0, 0, 0,
            ^(CFRunLoopTimerRef timer) {
                (void)timer;
                timerFired = YES;
                CFRunLoopStop(loop);
            });
        CFRunLoopAddTimer(loop, timer, kCFRunLoopDefaultMode);
    }

    [task waitUntilExit];
    BOOL stillRunning = task.isRunning;
    if (timer) {
        CFRunLoopTimerInvalidate(timer);
        CFRelease(timer);
    }
    if (stillRunning)
        [task waitUntilExit];
    printf("stopped=%d timer-fired=%d early-return=%d status=%d\n",
        stopRunLoop, timerFired, stillRunning, task.terminationStatus);
    return stillRunning || (stopRunLoop && !timerFired) || task.terminationStatus != 0;
}

int main(void)
{
    alarm(10);
    @autoreleasepool {
        int normal = waitForTask(0);
        int interrupted = waitForTask(1);
        return normal || interrupted;
    }
}
