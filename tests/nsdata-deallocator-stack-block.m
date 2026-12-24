// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: NSData keeps the deallocator block of -initWithBytesNoCopy:length:deallocator: alive itself. The block
// passed in may still be on the caller's stack (it captures a local and was never copied), and it has to run when
// the data is released after the function that made it has returned.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int freedLength;

static NSData *makeData(int tag) __attribute__((noinline));
static NSData *makeData(int tag)
{
    void *buffer = malloc(16);
    memset(buffer, tag, 16);
    int captured = tag; // captured, so the block literal is a stack block
    NSData *data = [[NSData alloc] initWithBytesNoCopy:buffer length:16 deallocator:^(void *bytes, NSUInteger length) {
        freedLength = (int)length + captured;
        free(bytes);
    }];
    return data;
}

static void clobberStack(void) __attribute__((noinline));
static void clobberStack(void)
{
    volatile char junk[4096];
    memset((char *)junk, 0xcc, sizeof(junk));
}

int main(void)
{
    @autoreleasepool {
        NSData *data = makeData(7);
        clobberStack();
        BOOL bytesOK = [data length] == 16 && ((const unsigned char *)[data bytes])[15] == 7;
        [data release];
        BOOL ranOK = freedLength == 16 + 7;
        printf("%s: the bytes are the caller's\n", bytesOK ? "PASS" : "FAIL");
        printf("%s: the deallocator runs after its maker returned\n", ranOK ? "PASS" : "FAIL");
        return bytesOK && ranOK ? 0 : 1;
    }
}
