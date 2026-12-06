// Copyright (C) 2026 Lubos Dolezel
//
// Atomic writes (-[NSData writeToFile:options:error:] with NSDataWritingAtomic, -[NSData writeToURL:atomically:])
// succeed for every destination file name up to NAME_MAX (255 bytes), and for a relative path with no directory
// component, leaving only the destination with the written bytes. Black-box observation: macOS 26.7.3 and
// Mac OS X 10.14.4 write names of 200 to 255 bytes atomically without error.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void expectTrue(BOOL ok, NSString *label, NSError *error)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", [label UTF8String]);
    if (!ok) {
        failures++;
        if (error)
            printf("  error: %s\n", [[error description] UTF8String]);
    }
}

static BOOL onlyEntry(NSString *dir, NSString *name)
{
    return [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL] isEqualToArray:@[name]];
}

int main(void)
{
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"atomic-long-%d", getpid()]];
        [fm removeItemAtPath:dir error:NULL];
        NSError *error = nil;
        if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error]) {
            expectTrue(NO, @"create the test directory", error);
            return 1;
        }
        NSData *data = [@"atomic contents" dataUsingEncoding:NSUTF8StringEncoding];
        int lengths[] = { 200, 243, 244, 247, 250, 251, 254, 255 };
        for (unsigned i = 0; i < sizeof lengths / sizeof lengths[0]; i++) {
            NSString *name = [@"" stringByPaddingToLength:lengths[i] withString:@"n" startingAtIndex:0];
            NSString *path = [dir stringByAppendingPathComponent:name];

            error = nil;
            BOOL ok = [data writeToFile:path options:NSDataWritingAtomic error:&error];
            expectTrue(ok && [[NSData dataWithContentsOfFile:path] isEqualToData:data] && onlyEntry(dir, name),
                       [NSString stringWithFormat:@"writeToFile:options:NSDataWritingAtomic, %d-byte name", lengths[i]], error);
            [fm removeItemAtPath:path error:NULL];

            ok = [data writeToURL:[NSURL fileURLWithPath:path] atomically:YES];
            expectTrue(ok && [[NSData dataWithContentsOfFile:path] isEqualToData:data] && onlyEntry(dir, name),
                       [NSString stringWithFormat:@"writeToURL:atomically:, %d-byte name", lengths[i]], nil);
            [fm removeItemAtPath:path error:NULL];
        }

        // a relative path without a directory component goes to the current directory
        NSString *cwd = [fm currentDirectoryPath];
        [fm changeCurrentDirectoryPath:dir];
        error = nil;
        BOOL ok = [data writeToFile:@"relative" options:NSDataWritingAtomic error:&error];
        [fm changeCurrentDirectoryPath:cwd];
        NSString *rel = [dir stringByAppendingPathComponent:@"relative"];
        expectTrue(ok && [[NSData dataWithContentsOfFile:rel] isEqualToData:data] && onlyEntry(dir, @"relative"),
                   @"atomic write of a relative path in the current directory", error);
        [fm removeItemAtPath:dir error:NULL];
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
