// Copyright (C) 2026 Darling Team
//
// -[NSMapTable initWithKeyPointerFunctions:valuePointerFunctions:capacity:] with nil key or value pointer
// functions raises NSInvalidArgumentException, and the reason names the method. No ARC.
// Build: clang -target <arch>-apple-macos... -framework Foundation nsmaptable-nil-pointer-functions.m
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond, message) do { if (!(cond)) { printf("FAIL %s: line %d: %s\n", label, __LINE__, message); failures++; } } while (0)

static void checkRaises(const char *label, NSPointerFunctions *keys, NSPointerFunctions *values) {
    NSException *raised = nil;
    @try {
        [[NSMapTable alloc] initWithKeyPointerFunctions: keys valuePointerFunctions: values capacity: 0];
    } @catch (NSException *exception) {
        raised = exception;
    }
    CHECK(raised != nil, "no exception");
    CHECK([[raised name] isEqualToString: NSInvalidArgumentException], "not NSInvalidArgumentException");
    CHECK([[raised reason] rangeOfString: @"initWithKeyPointerFunctions:valuePointerFunctions:capacity:"].length > 0,
          "the reason does not name the method");
}

int main(void) {
    @autoreleasepool {
        NSPointerFunctions *functions = [NSPointerFunctions pointerFunctionsWithOptions: NSPointerFunctionsStrongMemory];
        checkRaises("nil key functions", nil, functions);
        checkRaises("nil value functions", functions, nil);
    }
    printf(failures ? "FAILED fails=%d\n" : "PASSED fails=%d\n", failures);
    return failures != 0;
}
