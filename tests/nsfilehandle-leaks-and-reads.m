/*
 * Regression tests for NSFileHandle descriptor ownership, NSPipe autorelease,
 * open error mapping, readDataOfLength:buffer:, failed truncate offset, and
 * background activity cleanup.
 */

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

@interface NSFileHandle (PrivateReadBuffer)
- (NSUInteger)readDataOfLength:(NSUInteger)length buffer:(char *)buffer;
@end

@interface MySubPipe : NSPipe
@end
@implementation MySubPipe
@end

static volatile int gDeallocCount = 0;
static dispatch_semaphore_t gDeallocSem = NULL;

@interface DeallocTracker : NSObject
@end
@implementation DeallocTracker
- (void)dealloc
{
    __sync_add_and_fetch(&gDeallocCount, 1);
    if (gDeallocSem != NULL)
    {
        dispatch_semaphore_signal(gDeallocSem);
    }
    [super dealloc];
}
@end

static int failures = 0;
#define CHECK(cond, ...) do { \
    if (cond) { \
        printf("PASS: "); \
    } else { \
        printf("FAIL: "); \
        failures++; \
    } \
    printf(__VA_ARGS__); \
    printf("\n"); \
} while (0)

static BOOL fdIsOpen(int fd)
{
    return fd >= 0 && fcntl(fd, F_GETFD) != -1;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"fh-leaks-reads-%d", getpid()]];
        NSString *dirPath = [base stringByAppendingString:@".dir"];
        NSString *filePath = [base stringByAppendingString:@".txt"];
        NSString *missingPath = [base stringByAppendingString:@".missing"];

        NSFileManager *fm = [NSFileManager defaultManager];
        [fm removeItemAtPath:filePath error:NULL];
        [fm removeItemAtPath:dirPath error:NULL];
        [fm removeItemAtPath:missingPath error:NULL];
        [fm createDirectoryAtPath:dirPath withIntermediateDirectories:YES attributes:nil error:NULL];
        [@"hello world" writeToFile:filePath atomically:NO encoding:NSUTF8StringEncoding error:NULL];

        /* 1. Path- and URL-opened handles must close their fd on dealloc */
        {
            int fd = -1;
            @autoreleasepool {
                NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:filePath];
                fd = [h fileDescriptor];
                CHECK(fdIsOpen(fd), "fileHandleForReadingAtPath: opens fd %d", fd);
            }
            CHECK(!fdIsOpen(fd) && errno == EBADF, "fileHandleForReadingAtPath: closes fd on dealloc");

            fd = -1;
            @autoreleasepool {
                NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:filePath];
                fd = [h fileDescriptor];
                CHECK(fdIsOpen(fd), "fileHandleForWritingAtPath: opens fd %d", fd);
            }
            CHECK(!fdIsOpen(fd) && errno == EBADF, "fileHandleForWritingAtPath: closes fd on dealloc");

            fd = -1;
            @autoreleasepool {
                NSFileHandle *h = [NSFileHandle fileHandleForUpdatingAtPath:filePath];
                fd = [h fileDescriptor];
                CHECK(fdIsOpen(fd), "fileHandleForUpdatingAtPath: opens fd %d", fd);
            }
            CHECK(!fdIsOpen(fd) && errno == EBADF, "fileHandleForUpdatingAtPath: closes fd on dealloc");

            fd = -1;
            @autoreleasepool {
                NSError *err = nil;
                NSFileHandle *h = [NSFileHandle fileHandleForReadingFromURL:[NSURL fileURLWithPath:filePath] error:&err];
                fd = [h fileDescriptor];
                CHECK(h != nil && err == nil && fdIsOpen(fd), "fileHandleForReadingFromURL: opens fd %d", fd);
            }
            CHECK(!fdIsOpen(fd) && errno == EBADF, "fileHandleForReadingFromURL: closes fd on dealloc");

            /* Closing explicitly before dealloc must not double-close a reused fd number */
            int reusedFd = -1;
            @autoreleasepool {
                NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:filePath];
                int origFd = [h fileDescriptor];
                [h closeFile];
                CHECK(!fdIsOpen(origFd), "explicit closeFile closes fd immediately");
                reusedFd = open([filePath fileSystemRepresentation], O_RDONLY);
                CHECK(reusedFd >= 0, "opened sentinel fd %d (orig %d)", reusedFd, origFd);
            }
            CHECK(fdIsOpen(reusedFd), "dealloc after closeFile does not double-close reused fd");
            if (reusedFd >= 0) {
                close(reusedFd);
            }

            /* closeOnDealloc:NO still leaves fd open */
            int rawFd = open([filePath fileSystemRepresentation], O_RDONLY);
            @autoreleasepool {
                NSFileHandle *h = [[[NSFileHandle alloc] initWithFileDescriptor:rawFd closeOnDealloc:NO] autorelease];
                CHECK([h fileDescriptor] == rawFd, "initWithFileDescriptor:closeOnDealloc:NO keeps fd");
            }
            CHECK(fdIsOpen(rawFd), "initWithFileDescriptor:closeOnDealloc:NO does not close fd on dealloc");
            if (rawFd >= 0) {
                close(rawFd);
            }
        }

        /* 2. NSPipe +pipe is autoreleased, closes both fds on pool drain, and respects subclass */
        {
            int rfd = -1, wfd = -1;
            @autoreleasepool {
                NSPipe *p = [NSPipe pipe];
                rfd = [[p fileHandleForReading] fileDescriptor];
                wfd = [[p fileHandleForWriting] fileDescriptor];
                CHECK(fdIsOpen(rfd) && fdIsOpen(wfd), "NSPipe +pipe opens both fds (%d, %d)", rfd, wfd);
            }
            CHECK(!fdIsOpen(rfd) && !fdIsOpen(wfd), "NSPipe +pipe autoreleases and closes both fds");

            @autoreleasepool {
                MySubPipe *sub = (MySubPipe *)[MySubPipe pipe];
                CHECK([sub isKindOfClass:[MySubPipe class]], "NSPipe +pipe instantiates receiver subclass");
            }
        }

        /* 3. Error codes and non-file URL / directory / empty path handling */
        {
            NSError *err = nil;
            NSFileHandle *h = [NSFileHandle fileHandleForReadingFromURL:[NSURL fileURLWithPath:missingPath] error:&err];
            NSError *underlying = [[err userInfo] objectForKey:NSUnderlyingErrorKey];
            CHECK(h == nil && [[err domain] isEqualToString:NSCocoaErrorDomain] &&
                  [err code] == NSFileReadNoSuchFileError &&
                  [[underlying domain] isEqualToString:NSPOSIXErrorDomain] && [underlying code] == ENOENT,
                  "missing file read URL gives NSFileReadNoSuchFileError + ENOENT (got %s %ld / %s %ld)",
                  [[err domain] UTF8String] ?: "(nil)", (long)[err code],
                  [[underlying domain] UTF8String] ?: "(nil)", (long)[underlying code]);

            err = nil;
            h = [NSFileHandle fileHandleForWritingToURL:[NSURL fileURLWithPath:missingPath] error:&err];
            underlying = [[err userInfo] objectForKey:NSUnderlyingErrorKey];
            CHECK(h == nil && [[err domain] isEqualToString:NSCocoaErrorDomain] &&
                  [err code] == NSFileNoSuchFileError &&
                  [[underlying domain] isEqualToString:NSPOSIXErrorDomain] && [underlying code] == ENOENT,
                  "missing file write URL gives NSFileNoSuchFileError + ENOENT");

            err = nil;
            h = [NSFileHandle fileHandleForReadingFromURL:[NSURL fileURLWithPath:dirPath] error:&err];
            underlying = [[err userInfo] objectForKey:NSUnderlyingErrorKey];
            CHECK(h == nil && [[err domain] isEqualToString:NSCocoaErrorDomain] &&
                  [err code] == NSFileReadUnknownError &&
                  [[underlying domain] isEqualToString:NSPOSIXErrorDomain] && [underlying code] == EISDIR,
                  "directory read URL gives EISDIR underlying error (got %ld)", (long)[underlying code]);

            /* Non-file URL whose path happens to exist locally must NOT open the local file */
            NSURL *webURL = [NSURL URLWithString:[@"https://example.com" stringByAppendingString:filePath]];
            err = nil;
            h = [NSFileHandle fileHandleForReadingFromURL:webURL error:&err];
            CHECK(h == nil && [[err domain] isEqualToString:NSCocoaErrorDomain] &&
                  [err code] == NSFileReadUnsupportedSchemeError &&
                  [[[err userInfo] objectForKey:NSURLErrorKey] isEqual:webURL],
                  "non-file URL read fails with NSFileReadUnsupportedSchemeError");

            err = nil;
            h = [NSFileHandle fileHandleForWritingToURL:webURL error:&err];
            CHECK(h == nil && [[err domain] isEqualToString:NSCocoaErrorDomain] &&
                  [err code] == NSFileWriteUnsupportedSchemeError,
                  "non-file URL write fails with NSFileWriteUnsupportedSchemeError");

            NSString *nilPath = nil;
            CHECK([NSFileHandle fileHandleForReadingAtPath:nilPath] == nil, "nil path returns nil");
            CHECK([NSFileHandle fileHandleForReadingAtPath:@""] == nil, "empty path returns nil");
            CHECK([[NSFileHandle alloc] init] == nil, "bare NSFileHandle init returns nil");
        }

        /* 4. readDataOfLength:buffer: on regular files and pipes */
        {
            NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:filePath];
            char buf[32];
            memset(buf, 0, sizeof(buf));
            NSUInteger n1 = [h readDataOfLength:5 buffer:buf];
            CHECK(n1 == 5 && memcmp(buf, "hello", 5) == 0,
                  "readDataOfLength:buffer: regular file first read returns 5 (got %lu)", (unsigned long)n1);
            NSUInteger n2 = [h readDataOfLength:32 buffer:buf];
            CHECK(n2 == 6 && memcmp(buf, " world", 6) == 0,
                  "readDataOfLength:buffer: regular file remainder returns 6 (got %lu)", (unsigned long)n2);
            NSUInteger n3 = [h readDataOfLength:10 buffer:buf];
            CHECK(n3 == 0, "readDataOfLength:buffer: at EOF returns 0");
            [h closeFile];

            int fds[2] = { -1, -1 };
            BOOL pipeOk = (pipe(fds) == 0);
            CHECK(pipeOk, "pipe created for buffer read test");
            if (pipeOk)
            {
                NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
                int writeFd = fds[1];
                const size_t total = 5000;
                dispatch_async(dispatch_get_global_queue(0, 0), ^{
                    char wbuf[5000];
                    for (size_t i = 0; i < total; i++) {
                        wbuf[i] = (char)('A' + (i % 26));
                    }
                    size_t sent = 0;
                    while (sent < total) {
                        ssize_t w = write(writeFd, wbuf + sent, total - sent);
                        if (w <= 0) {
                            break;
                        }
                        sent += (size_t)w;
                    }
                    close(writeFd);
                });
                char rbuf[5000];
                memset(rbuf, 0, sizeof(rbuf));
                NSUInteger got = [reader readDataOfLength:total buffer:rbuf];
                BOOL ok = (got == total);
                for (size_t i = 0; ok && i < total; i++) {
                    if (rbuf[i] != (char)('A' + (i % 26))) {
                        ok = NO;
                    }
                }
                CHECK(ok, "readDataOfLength:buffer: pipe reads all 5000 bytes (got %lu)", (unsigned long)got);
                CHECK([reader readDataOfLength:16 buffer:rbuf] == 0, "readDataOfLength:buffer: pipe EOF returns 0");
                [reader release];
            }
        }

        /* 5. Failed truncate must not corrupt file offset */
        {
            NSFileHandle *ro = [NSFileHandle fileHandleForReadingAtPath:filePath];
            [ro seekToFileOffset:5];
            NSError *err = nil;
            BOOL ok = [ro truncateAtOffset:0 error:&err];
            CHECK(!ok && [ro offsetInFile] == 5,
                  "failed truncate on read-only handle preserves offset 5 (got %llu)", [ro offsetInFile]);
            [ro closeFile];
        }

        /* 6. Closed-handle performActivity: must not wedge _activity; closeFile during waitForData must not UAF/leak */
        {
            NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:filePath];
            [h closeFile];
            NSString *ex1 = nil, *ex2 = nil;
            @try {
                [h waitForDataInBackgroundAndNotify];
            } @catch (NSException *e) {
                ex1 = [e name];
            }
            @try {
                [h readInBackgroundAndNotify];
            } @catch (NSException *e) {
                ex2 = [e name];
            }
            CHECK([ex1 isEqualToString:NSFileHandleOperationException] &&
                  [ex2 isEqualToString:NSFileHandleOperationException],
                  "closed-handle background activity raises OperationException without wedging (%s, %s)",
                  [ex1 UTF8String] ?: "(nil)", [ex2 UTF8String] ?: "(nil)");

            static char kTrackerKey;
            gDeallocSem = dispatch_semaphore_create(0);
            gDeallocCount = 0;
            int wfd = -1;
            @autoreleasepool {
                int fds[2] = { -1, -1 };
                BOOL pipeOk = (pipe(fds) == 0);
                CHECK(pipeOk, "pipe created for cancel test");
                if (pipeOk)
                {
                    wfd = fds[1];
                    NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
                    DeallocTracker *tracker = [[DeallocTracker alloc] init];
                    objc_setAssociatedObject(reader, &kTrackerKey, tracker, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [tracker release];

                    [reader waitForDataInBackgroundAndNotify];
                    [reader closeFile];
                    /* Second closeFile + release without sleep tests both UAF and _fhQueue re-entrant dealloc */
                    [reader closeFile];
                    [reader release];
                }
            }
            long waited = dispatch_semaphore_wait(gDeallocSem, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
            if (wfd >= 0) {
                close(wfd);
            }
            CHECK(waited == 0 && gDeallocCount == 1,
                  "handle closed during waitForDataInBackgroundAndNotify deallocates cleanly (waited=%ld count=%d)",
                  waited, gDeallocCount);

            /* Stress rapid wait + closeFile + immediate release (no sleep) to catch _fhQueue dealloc deadlock */
            gDeallocCount = 0;
            const int rapidCount = 20;
            int rapidCreated = 0;
            for (int i = 0; i < rapidCount; i++) {
                int fds[2] = { -1, -1 };
                if (pipe(fds) != 0) {
                    break;
                }
                rapidCreated++;
                @autoreleasepool {
                    NSFileHandle *reader = [[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
                    DeallocTracker *tracker = [[DeallocTracker alloc] init];
                    objc_setAssociatedObject(reader, &kTrackerKey, tracker, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [tracker release];
                    [reader waitForDataInBackgroundAndNotify];
                    [reader closeFile];
                    [reader release];
                }
                close(fds[1]);
            }
            int rapidDealloced = 0;
            for (int i = 0; i < rapidCreated; i++) {
                if (dispatch_semaphore_wait(gDeallocSem, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0) {
                    rapidDealloced++;
                }
            }
            CHECK(rapidCreated == rapidCount && rapidDealloced == rapidCount && gDeallocCount == rapidCount,
                  "rapid wait+closeFile+release deallocates all %d handles without deadlock (got %d/%d)",
                  rapidCount, rapidDealloced, gDeallocCount);
            dispatch_release(gDeallocSem);
            gDeallocSem = NULL;
        }

        [fm removeItemAtPath:filePath error:NULL];
        [fm removeItemAtPath:dirPath error:NULL];
        [fm removeItemAtPath:missingPath error:NULL];
    }

    printf("%s (%d failures)\n", failures ? "FAILED" : "ALL PASSED", failures);
    return failures ? 1 : 0;
}
