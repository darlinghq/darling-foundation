// Copyright (C) 2026 Darling Team
//
// +[NSData _newZeroingDataWithBytes:length:] returns a copy of the bytes that the caller owns.
// That the copy is cleared before it is freed is not checked: it would mean reading freed memory. No ARC.
// Build: clang -target <arch>-apple-macos... -framework Foundation nsdata-zeroing-copy.m
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;
#define CHECK(cond, message) do { if (!(cond)) { printf("FAIL length %zu line %d: %s\n", length, __LINE__, message); failures++; } } while (0)

static void checkCopy(size_t length) {
    unsigned char *source = malloc(length + 1);
    unsigned char *expected = malloc(length + 1);
    for (size_t i = 0; i < length; i++)
        source[i] = expected[i] = (unsigned char)(i * 7 + 1);

    NSData *data;
    @autoreleasepool {
        data = [NSData _newZeroingDataWithBytes: source length: length];
    }
    CHECK(data != nil, "no data");
    CHECK([data length] == length, "wrong length");
    memset(source, 0xee, length);
    CHECK(length == 0 || [data bytes] != source, "the source buffer is used, not a copy");
    CHECK(length == 0 || memcmp([data bytes], expected, length) == 0, "wrong content after the source changed");
    // The empty data may be a shared instance, whose retain count says nothing.
    CHECK(length == 0 || [data retainCount] == 1, "the caller is not the only owner");
    [data release];
    free(source);
    free(expected);
}

int main(void) {
    @autoreleasepool {
        checkCopy(0);
        checkCopy(5);
        checkCopy(64 * 1024);
    }
    printf(failures ? "FAILED fails=%d\n" : "PASSED fails=%d\n", failures);
    return failures != 0;
}
