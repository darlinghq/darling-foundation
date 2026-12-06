// SPDX-License-Identifier: GPL-3.0-or-later
// Atomic writes through the public API: -[NSData writeToFile:atomically:], -[NSData writeToURL:atomically:],
// -[NSData writeToFile:options:error:] and -[NSData writeToURL:options:error:] with NSDataWritingAtomic.
// Each call writes a new file, then replaces it with shorter, different content; both times the file must hold
// exactly the bytes written, and the second write must replace the file (a new inode, as a rename does) rather
// than write it in place. A failure prints the error of the write.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;

static void expectOK(BOOL ok, NSString *label, NSError *error) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", [label UTF8String]);
    if (!ok) {
        failures++;
        if (error)
            printf("  error: %s\n", [[error description] UTF8String]);
    }
}

static NSData *payload(char fill, NSUInteger length) {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    memset([data mutableBytes], fill, length);
    return data;
}

typedef BOOL (^Writer)(NSData *data, NSString *path, NSError **error);

int main(void) {
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary *writers = @{
            @"writeToFile:atomically:": [[^BOOL(NSData *d, NSString *p, NSError **e) { return [d writeToFile:p atomically:YES]; } copy] autorelease],
            @"writeToURL:atomically:": [[^BOOL(NSData *d, NSString *p, NSError **e) { return [d writeToURL:[NSURL fileURLWithPath:p] atomically:YES]; } copy] autorelease],
            @"writeToFile:options:NSDataWritingAtomic": [[^BOOL(NSData *d, NSString *p, NSError **e) { return [d writeToFile:p options:NSDataWritingAtomic error:e]; } copy] autorelease],
            @"writeToURL:options:NSDataWritingAtomic": [[^BOOL(NSData *d, NSString *p, NSError **e) { return [d writeToURL:[NSURL fileURLWithPath:p] options:NSDataWritingAtomic error:e]; } copy] autorelease],
        };
        // A fresh directory in each place an application writes to; /private/tmp is /tmp on a Mac.
        NSArray *bases = @[@"/tmp", NSTemporaryDirectory(), @"/private/tmp"];
        for (NSString *base in bases) {
            for (NSNumber *size in @[@16, @(21 * 1024)]) {
                for (NSString *api in [[writers allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                    Writer writer = writers[api];
                    NSString *dir = [base stringByAppendingPathComponent:[NSString stringWithFormat:@"nsdata-atomic-%d", getpid()]];
                    NSString *path = [dir stringByAppendingPathComponent:@"file"];
                    NSString *where = [NSString stringWithFormat:@"%@, %@ bytes, %@", base, size, api];
                    NSData *first = payload('a', [size unsignedIntegerValue]);
                    NSData *second = payload('b', [size unsignedIntegerValue] / 2);
                    NSError *error = nil;
                    [fm removeItemAtPath:dir error:NULL];
                    if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error]) {
                        expectOK(NO, [@"create the directory, " stringByAppendingString:where], error);
                        continue;
                    }

                    error = nil;
                    expectOK(writer(first, path, &error), [@"new file, " stringByAppendingString:where], error);
                    expectOK([[NSData dataWithContentsOfFile:path] isEqualToData:first], [@"new file holds the bytes, " stringByAppendingString:where], nil);
                    struct stat before, after;
                    BOOL statBefore = stat([path fileSystemRepresentation], &before) == 0;
                    error = nil;
                    expectOK(writer(second, path, &error), [@"over a longer file, " stringByAppendingString:where], error);
                    expectOK([[NSData dataWithContentsOfFile:path] isEqualToData:second], [@"replaced file holds exactly the new bytes, " stringByAppendingString:where], nil);
                    // A rename replaces the file by another one, a write in place keeps it.
                    expectOK(statBefore && stat([path fileSystemRepresentation], &after) == 0 && after.st_ino != before.st_ino,
                             [@"the replacing write put a new file in place of the old one, " stringByAppendingString:where], nil);
                    expectOK([[fm contentsOfDirectoryAtPath:dir error:NULL] isEqualToArray:@[@"file"]],
                             [@"no temporary file is left in the directory, " stringByAppendingString:where], nil);
                    [fm removeItemAtPath:dir error:NULL];
                }
            }
        }
    }
    printf(failures ? "FAILED\n" : "PASSED\n");
    return failures != 0;
}
