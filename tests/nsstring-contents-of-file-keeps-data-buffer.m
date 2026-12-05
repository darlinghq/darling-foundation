// SPDX-License-Identifier: GPL-3.0-or-later
//
// -[NSString initWithContentsOfFile:] and -[NSString initWithContentsOfURL:] read the contents into an NSData and
// create the string from the bytes of that data (documented: developer.apple.com/documentation/foundation/nsstring/
// init(contentsoffile:) and .../init(contentsof:)). The bytes belong to the NSData, whose own release frees them
// (NSData -bytes: "The returned pointer is valid at least until the receiver is deallocated"), so creating the string
// must not free them. Each case runs in a child process: a double free aborts, and the parent reports it as FAIL.
// The last case also checks that the NSData's block is still allocated, with the SPI -_initWithDataOfUnknownEncoding:
// that both public initialisers go through. Run it with MallocErrorAbort=1 so that the allocator aborts on a double free.
// Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

@interface NSString (KeepsDataBufferSPI)
- (id)_initWithDataOfUnknownEncoding:(NSData *)data;
@end

static NSString *writeFile(void)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat:@"keeps-data-buffer-%d.txt", (int)getpid()]];
    [@"hello, world\n" writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    return path;
}

static int caseFile(NSString *path)
{
    NSString *s = [[NSString alloc] initWithContentsOfFile:path];
    int ok = [s isEqualToString:@"hello, world\n"];
    [s release];
    return ok;
}

static int caseURL(NSString *path)
{
    NSString *s = [[NSString alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]];
    int ok = [s isEqualToString:@"hello, world\n"];
    [s release];
    return ok;
}

// Repeated, so that a freed block that gets reused is more likely to be noticed by the allocator.
static int caseURLRepeated(NSString *path)
{
    for (int i = 0; i < 50; i++) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSString *s = [[NSString alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]];
        int ok = [s isEqualToString:@"hello, world\n"];
        [s release];
        [pool drain];
        if (!ok) return 0;
    }
    return 1;
}

// The block behind the NSData's bytes must still be allocated: a new allocation of the same size must not get it.
static int caseBlockStaysAllocated(NSString *path)
{
    NSData *data = [NSData dataWithBytes:"hello, world\n" length:13];
    const void *bytes = [data bytes];
    NSString *s = [[NSString alloc] _initWithDataOfUnknownEncoding:data];
    void *probe[8];
    int reused = 0;
    for (int i = 0; i < 8; i++) {
        probe[i] = malloc(13);
        if (probe[i] == bytes) reused = 1;
    }
    for (int i = 0; i < 8; i++) free(probe[i]);
    int ok = !reused && [s isEqualToString:@"hello, world\n"];
    [s release];
    return ok;
}

static int run(const char *name, int (*fn)(NSString *), NSString *path)
{
    fflush(stdout);
    pid_t pid = fork();
    if (pid == 0) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        int ok = fn(path);
        [pool drain];
        _exit(ok ? 0 : 1);
    }
    int status = 0;
    waitpid(pid, &status, 0);
    int ok = WIFEXITED(status) && WEXITSTATUS(status) == 0;
    if (WIFSIGNALED(status))
        printf("%s: %s (killed by signal %d)\n", ok ? "PASS" : "FAIL", name, WTERMSIG(status));
    else
        printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    return ok;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *path = writeFile();
    int failures = 0;
    failures += !run("initWithContentsOfFile: keeps the data's buffer", caseFile, path);
    failures += !run("initWithContentsOfURL: keeps the data's buffer", caseURL, path);
    failures += !run("initWithContentsOfURL: repeated in autorelease pools", caseURLRepeated, path);
    failures += !run("the NSData's block stays allocated", caseBlockStaysAllocated, path);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [pool drain];
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
