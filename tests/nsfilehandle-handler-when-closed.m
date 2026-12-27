// Copyright (C) 2026 Lubos Dolezel
//
// A handler set on a file handle that is closed already, or whose descriptor is, is kept, and nothing raises.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void check_that(BOOL condition, const char *what) {
    printf("%s: %s\n", condition ? "PASS" : "FAIL", what);
    failures += !condition;
}

int main(void) {
    @autoreleasepool {
        setbuf(stdout, NULL);
        int ends[2];
        __block int calls = 0;
        pipe(ends);

        NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor: ends[0] closeOnDealloc: YES];
        [reader closeFile];
        [reader setReadabilityHandler: ^(NSFileHandle *handle) { calls++; }];
        check_that([reader readabilityHandler] != nil, "a closed handle keeps a read handler");
        usleep(200000);
        check_that(calls == 0, "and does not call it");
        [reader closeFile];
        [reader setReadabilityHandler: ^(NSFileHandle *handle) { calls++; }];
        check_that([reader readabilityHandler] != nil, "also when it is replaced after another close");
        [reader setReadabilityHandler: nil];
        check_that([reader readabilityHandler] == nil, "the read handler can be removed");

        NSFileHandle *writer = [[NSFileHandle alloc] initWithFileDescriptor: ends[1] closeOnDealloc: YES];
        [writer closeFile];
        [writer setWriteabilityHandler: ^(NSFileHandle *handle) { }];
        check_that([writer writeabilityHandler] != nil, "a closed handle keeps a write handler");
        [writer setWriteabilityHandler: nil];
        check_that([writer writeabilityHandler] == nil, "the write handler can be removed");

        // An open one still calls its handlers.
        dispatch_semaphore_t called = dispatch_semaphore_create(0);
        pipe(ends);
        reader = [[NSFileHandle alloc] initWithFileDescriptor: ends[0] closeOnDealloc: YES];
        [reader setReadabilityHandler: ^(NSFileHandle *handle) {
            [handle setReadabilityHandler: nil];
            dispatch_semaphore_signal(called);
        }];
        write(ends[1], "x", 1);
        check_that(dispatch_semaphore_wait(called, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0,
                   "the read handler of an open handle is called");
        writer = [[NSFileHandle alloc] initWithFileDescriptor: ends[1] closeOnDealloc: YES];
        [writer setWriteabilityHandler: ^(NSFileHandle *handle) {
            [handle setWriteabilityHandler: nil];
            dispatch_semaphore_signal(called);
        }];
        check_that(dispatch_semaphore_wait(called, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0,
                   "the write handler of an open handle is called");

        // The descriptor is closed with close(), not through the handle.
        pipe(ends);
        reader = [[NSFileHandle alloc] initWithFileDescriptor: ends[0] closeOnDealloc: NO];
        writer = [[NSFileHandle alloc] initWithFileDescriptor: ends[1] closeOnDealloc: NO];
        calls = 0;
        [reader setReadabilityHandler: ^(NSFileHandle *handle) { }];
        close(ends[0]);
        close(ends[1]);
        [reader setReadabilityHandler: ^(NSFileHandle *handle) { calls++; }];
        check_that([reader readabilityHandler] != nil, "a read handler is replaced after close()");
        [writer setWriteabilityHandler: ^(NSFileHandle *handle) { calls++; }];
        check_that([writer writeabilityHandler] != nil, "a write handler is kept after close()");
        usleep(200000);
        check_that(calls == 0, "neither is called");
        [reader setReadabilityHandler: nil];
        [writer setWriteabilityHandler: nil];
        check_that([reader readabilityHandler] == nil && [writer writeabilityHandler] == nil, "both can be removed");

        pipe(ends);
        reader = [[NSFileHandle alloc] initWithFileDescriptor: ends[0] closeOnDealloc: NO];
        [reader setReadabilityHandler: ^(NSFileHandle *handle) { }];
        close(ends[0]);
        [reader setReadabilityHandler: nil];
        check_that([reader readabilityHandler] == nil, "a read handler set before close() can be removed");
    }
    printf("%d failures\n", failures);
    return failures != 0;
}
