// SPDX-License-Identifier: GPL-3.0-or-later
// Atomic writes through the public API (-[NSData writeToFile:options:error:] with NSDataWritingAtomic) never
// write through, truncate or move an existing file or link that happens to sit beside the destination, and several
// processes writing the same destination at once each succeed and leave a file holding exactly one writer's bytes.
//
// Part 1 plants symbolic links next to the destination under the names a counter-based auxiliary file name
// would take (<dest>.tmp1, <dest>.tmp2, ...), all pointing at a victim file. An implementation that opens a
// predictable name without exclusive creation writes the data into the victim and moves the link to the
// destination. Part 2 starts four processes of this binary, holds them at a start gate and releases them together, and each writes the same destination 60 times.
#import <Foundation/Foundation.h>
#include <crt_externs.h>
#include <mach-o/dyld.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static int failures;

static void expectTrue(BOOL ok, NSString *label, NSString *detail) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", [label UTF8String]);
    if (!ok) {
        failures++;
        if (detail)
            printf("  %s\n", [detail UTF8String]);
    }
}

static NSData *payload(char fill, NSUInteger length) {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    memset([data mutableBytes], fill, length);
    return data;
}

enum { kRounds = 60, kPayload = 256 * 1024, kChildren = 4 };

static int childMain(const char *dest, char id) {
    // wait for the parent to have started every writer, so that they all write at the same time (stdin is a
    // pipe whose write end the parent closes then)
    char go;
    (void)read(0, &go, 1);
    @autoreleasepool {
        NSString *path = [NSString stringWithUTF8String:dest];
        for (int i = 0; i < kRounds; i++) {
            NSError *error = nil;
            if (![payload(id, kPayload) writeToFile:path options:NSDataWritingAtomic error:&error]) {
                fprintf(stderr, "child %c round %d: %s\n", id, i, [[error description] UTF8String]);
                return 1;
            }
        }
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc == 4 && strcmp(argv[1], "child") == 0)
        return childMain(argv[2], argv[3][0]);

    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"atomic-excl-%d", getpid()]];
        [fm removeItemAtPath:dir error:NULL];
        NSError *error = nil;
        if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error]) {
            expectTrue(NO, @"create the test directory", [error description]);
            return 1;
        }

        // Part 1: links planted beside the destination
        NSString *victim = [dir stringByAppendingPathComponent:@"victim"];
        NSData *sentinel = [@"VICTIM CONTENT" dataUsingEncoding:NSUTF8StringEncoding];
        [sentinel writeToFile:victim atomically:NO];
        NSString *dest = [dir stringByAppendingPathComponent:@"dest"];
        NSMutableArray *planted = [NSMutableArray array];
        for (int n = 0; n < 32; n++) {
            NSString *link = [dest stringByAppendingFormat:@".tmp%d", n];
            symlink([victim fileSystemRepresentation], [link fileSystemRepresentation]);
            [planted addObject:[link lastPathComponent]];
        }
        NSData *first = payload('a', 21 * 1024);
        NSData *second = payload('b', 7);
        error = nil;
        expectTrue([first writeToFile:dest options:NSDataWritingAtomic error:&error], @"atomic write beside planted links succeeds", [error description]);
        error = nil;
        expectTrue([second writeToURL:[NSURL fileURLWithPath:dest] options:NSDataWritingAtomic error:&error], @"second atomic write (URL) beside planted links succeeds", [error description]);
        expectTrue([[NSData dataWithContentsOfFile:victim] isEqualToData:sentinel], @"the file a planted link points at is untouched", nil);
        struct stat st;
        expectTrue(lstat([dest fileSystemRepresentation], &st) == 0 && S_ISREG(st.st_mode), @"the destination is a regular file, not a moved link", nil);
        expectTrue([[NSData dataWithContentsOfFile:dest] isEqualToData:second], @"the destination holds the last bytes written", nil);
        BOOL linksKept = YES;
        for (NSString *name in planted)
            if (lstat([[dir stringByAppendingPathComponent:name] fileSystemRepresentation], &st) != 0 || !S_ISLNK(st.st_mode))
                linksKept = NO;
        expectTrue(linksKept, @"every planted link is still in place", nil);
        NSMutableSet *expected = [NSMutableSet setWithArray:planted];
        [expected addObject:@"victim"];
        [expected addObject:@"dest"];
        expectTrue([expected isEqualToSet:[NSSet setWithArray:[fm contentsOfDirectoryAtPath:dir error:NULL]]], @"no auxiliary file is left in the directory", nil);

        // Part 2: several processes write the same destination
        NSString *shared = [dir stringByAppendingPathComponent:@"shared"];
        char exe[4096];
        uint32_t exeSize = sizeof exe;
        if (_NSGetExecutablePath(exe, &exeSize) != 0) {
            expectTrue(NO, @"find the test executable", nil);
            return 1;
        }
        pid_t pids[kChildren];
        int gate[2];
        if (pipe(gate) != 0) {
            expectTrue(NO, @"create the start pipe", nil);
            return 1;
        }
        posix_spawn_file_actions_t actions;
        posix_spawn_file_actions_init(&actions);
        posix_spawn_file_actions_adddup2(&actions, gate[0], 0);
        posix_spawn_file_actions_addclose(&actions, gate[0]);
        posix_spawn_file_actions_addclose(&actions, gate[1]);
        for (int c = 0; c < kChildren; c++) {
            char idArg[2] = { (char)('A' + c), 0 };
            char *args[] = { exe, "child", (char *)[shared fileSystemRepresentation], idArg, NULL };
            int rc = posix_spawn(&pids[c], exe, &actions, NULL, args, *_NSGetEnviron());
            if (rc != 0) {
                expectTrue(NO, @"start a writer process", [NSString stringWithFormat:@"posix_spawn: %d", rc]);
                pids[c] = 0;
            }
        }
        close(gate[0]);
        close(gate[1]);   // releases every writer
        posix_spawn_file_actions_destroy(&actions);
        int succeeded = 0, started = 0;
        for (int c = 0; c < kChildren; c++) {
            if (pids[c] == 0)
                continue;
            started++;
            int status = 0;
            waitpid(pids[c], &status, 0);
            if (WIFEXITED(status) && WEXITSTATUS(status) == 0)
                succeeded++;
        }
        expectTrue(started == kChildren && succeeded == kChildren, @"every concurrent writer finished all its writes",
              [NSString stringWithFormat:@"%d of %d writers succeeded", succeeded, started]);
        NSData *result = [NSData dataWithContentsOfFile:shared];
        BOOL uniform = [result length] == kPayload;
        if (uniform) {
            const char *bytes = [result bytes];
            for (NSUInteger i = 1; i < kPayload && uniform; i++)
                uniform = bytes[i] == bytes[0];
            uniform = uniform && bytes[0] >= 'A' && bytes[0] < 'A' + kChildren;
        }
        expectTrue(uniform, @"the shared file holds exactly one writer's complete bytes", [NSString stringWithFormat:@"length %lu", (unsigned long)[result length]]);
        NSMutableSet *rest = [NSMutableSet setWithArray:[fm contentsOfDirectoryAtPath:dir error:NULL]];
        [rest minusSet:expected];
        [rest removeObject:@"shared"];
        expectTrue([rest count] == 0, @"the concurrent writers left no auxiliary file", [rest description]);
        [fm removeItemAtPath:dir error:NULL];
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
