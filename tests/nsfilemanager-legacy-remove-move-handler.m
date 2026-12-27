// Copyright (C) 2026 Lubos Dolezel
//
// The legacy -[NSFileManager removeFileAtPath:handler:] and -movePath:toPath:handler: as observed on macOS 10.14.4
// (x86_64) and 26.7.3 (identical on both): the handler hears -fileManager:willProcessPath: for every item (a directory
// before its entries, while the item still exists) and -fileManager:shouldProceedAfterError: with a dictionary of
// @"Path" and @"Error" (and @"ToPath" for a move); a YES answer lets a removal go on and makes it return YES, a failed
// move returns the answer, a move onto an existing destination or into itself returns NO whatever is answered; a
// directory without access permission inside a removed tree does not stop it. See the QUIRK comments in
// src/NSFileManager.m.
// The error texts are our own.
// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>
#include <objc/message.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;
#define CHECK(cond, label) do { if (!(cond)) { printf("FAIL %s (line %d)\n", label, __LINE__); failures++; } } while (0)

static NSString *base;
#define P(x) [base stringByAppendingPathComponent:x]

@interface Handler : NSObject
{
@public
    NSMutableArray *processed;
    NSMutableArray *errors;
    BOOL proceed;
    BOOL hasWill, hasError;
    BOOL lastWillExisted;
}
@end

@implementation Handler
- (instancetype)init
{
    self = [super init];
    processed = [[NSMutableArray alloc] init];
    errors = [[NSMutableArray alloc] init];
    hasWill = hasError = YES;
    return self;
}
- (BOOL)respondsToSelector:(SEL)selector
{
    if (selector == @selector(fileManager:willProcessPath:)) return hasWill;
    if (selector == @selector(fileManager:shouldProceedAfterError:)) return hasError;
    return [super respondsToSelector:selector];
}
- (void)fileManager:(NSFileManager *)fm willProcessPath:(NSString *)path
{
    [processed addObject:path ?: (id)[NSNull null]];
    lastWillExisted = path != nil && [fm fileExistsAtPath:path];
}
- (BOOL)fileManager:(NSFileManager *)fm shouldProceedAfterError:(NSDictionary *)info
{
    [errors addObject:info];
    return proceed;
}
@end

static BOOL removeAt(NSString *path, id handler)
{
    return ((BOOL (*)(id, SEL, NSString *, id))objc_msgSend)([NSFileManager defaultManager], NSSelectorFromString(@"removeFileAtPath:handler:"), path, handler);
}

static BOOL moveTo(NSString *src, NSString *dest, id handler)
{
    return ((BOOL (*)(id, SEL, NSString *, NSString *, id))objc_msgSend)([NSFileManager defaultManager], NSSelectorFromString(@"movePath:toPath:handler:"), src, dest, handler);
}

static void put(NSString *path, NSString *text) { [text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL]; }
static void makeDir(NSString *path) { mkdir([path fileSystemRepresentation], 0755); }
static BOOL exists(NSString *path) { struct stat st; return lstat([path fileSystemRepresentation], &st) == 0; }

static NSDictionary *dict(NSString *error, NSString *path, NSString *toPath)
{
    if (toPath)
        return @{ @"Error": error, @"Path": path, @"ToPath": toPath };
    return @{ @"Error": error, @"Path": path };
}

static void testRemove(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    CHECK(([fm respondsToSelector:NSSelectorFromString(@"removeFileAtPath:handler:")]), "remove selector exists");

    // a file: announced while it exists, then gone
    put(P(@"f1"), @"x");
    Handler *h = [[Handler alloc] init];
    CHECK((removeAt(P(@"f1"), h)), "remove file returns YES");
    CHECK((!exists(P(@"f1"))), "file gone");
    CHECK(([h->processed isEqualToArray:@[P(@"f1")]]), "file announced once");
    CHECK((h->lastWillExisted), "file existed when announced");
    CHECK((h->errors.count == 0), "no error for a file");

    // a tree: every item announced, directories before their entries; without a handler too
    makeDir(P(@"d1")); makeDir(P(@"d1/sub")); put(P(@"d1/a"), @"a"); put(P(@"d1/sub/b"), @"b");
    h = [[Handler alloc] init];
    CHECK((removeAt(P(@"d1"), h)), "remove tree returns YES");
    CHECK((!exists(P(@"d1"))), "tree gone");
    CHECK(([h->processed count] == 4), "four items announced");
    CHECK(([h->processed.firstObject isEqualToString:P(@"d1")]), "root announced first");
    CHECK(([h->processed indexOfObject:P(@"d1/sub")] < [h->processed indexOfObject:P(@"d1/sub/b")]), "directory before its entry");
    CHECK(([[NSSet setWithArray:h->processed] isEqualToSet:[NSSet setWithObjects:P(@"d1"), P(@"d1/sub"), P(@"d1/sub/b"), P(@"d1/a"), nil]]), "all four announced");
    put(P(@"f2"), @"x");
    CHECK((removeAt(P(@"f2"), nil) && !exists(P(@"f2"))), "remove file without handler");

    // a trailing slash is not passed on
    makeDir(P(@"t1")); put(P(@"t1/f"), @"x");
    h = [[Handler alloc] init];
    CHECK((removeAt([P(@"t1") stringByAppendingString:@"/"], h) && !exists(P(@"t1"))), "trailing slash removes");
    CHECK(([h->processed.firstObject isEqualToString:P(@"t1")]), "announced without the slash");

    // a missing item
    h = [[Handler alloc] init];
    CHECK((!removeAt(P(@"nope"), h)), "missing returns NO");
    CHECK(([h->processed isEqualToArray:@[P(@"nope")]]), "missing announced");
    CHECK((!h->lastWillExisted), "missing did not exist");
    CHECK(([h->errors isEqualToArray:@[dict(@"The item cannot be removed", P(@"nope"), nil)]]), "missing error dictionary");
    h = [[Handler alloc] init]; h->proceed = YES;
    CHECK((removeAt(P(@"nope"), h)), "missing returns YES when the handler goes on");
    CHECK((!removeAt(P(@"nope"), nil)), "missing without handler is NO");
    h = [[Handler alloc] init]; h->hasError = NO;
    CHECK((!removeAt(P(@"nope"), h) && h->processed.count == 1), "missing without error callback is NO");
    h = [[Handler alloc] init]; h->hasWill = NO; put(P(@"f3"), @"x");
    CHECK((removeAt(P(@"f3"), h) && !exists(P(@"f3")) && h->processed.count == 0), "error callback alone is enough");

    // nil and empty paths: announced as they are, NO, no error callback
    h = [[Handler alloc] init];
    CHECK((!removeAt(nil, h)), "nil path is NO");
    CHECK((h->processed.count == 1 && h->processed[0] == (id)[NSNull null] && h->errors.count == 0), "nil path announced, no error");
    h = [[Handler alloc] init];
    CHECK((!removeAt(@"", h)), "empty path is NO");
    CHECK(([h->processed isEqualToArray:@[@""]] && h->errors.count == 0), "empty path announced, no error");
    CHECK((!removeAt(nil, nil)), "nil path without handler is NO");

    // a link goes, its target stays
    makeDir(P(@"tgt")); put(P(@"tgt/keep"), @"k"); symlink([P(@"tgt") fileSystemRepresentation], [P(@"lnk") fileSystemRepresentation]);
    h = [[Handler alloc] init];
    CHECK((removeAt(P(@"lnk"), h)), "remove link");
    CHECK((!exists(P(@"lnk")) && exists(P(@"tgt/keep"))), "link gone, target kept");
    CHECK((h->processed.count == 1), "link is one item");
    symlink("/nonexistent-target-for-vd-test", [P(@"dangling") fileSystemRepresentation]);
    CHECK((removeAt(P(@"dangling"), nil) && !exists(P(@"dangling"))), "dangling link removed");

    // directories without access permission inside the removed tree (or as the root) do not stop it
    makeDir(P(@"ro2")); makeDir(P(@"ro2/a")); put(P(@"ro2/a/f"), @"x"); put(P(@"ro2/g"), @"x");
    chmod([P(@"ro2/a") fileSystemRepresentation], 0555);
    h = [[Handler alloc] init];
    CHECK((removeAt(P(@"ro2"), h) && !exists(P(@"ro2"))), "read-only subdirectory does not stop the removal");
    CHECK((h->errors.count == 0), "no error for it");
    makeDir(P(@"ro6")); makeDir(P(@"ro6/a")); put(P(@"ro6/a/f"), @"x");
    chmod([P(@"ro6/a") fileSystemRepresentation], 0);
    CHECK((removeAt(P(@"ro6"), nil) && !exists(P(@"ro6"))), "inaccessible subdirectory does not stop the removal");
    makeDir(P(@"ro7")); put(P(@"ro7/f"), @"x"); chmod([P(@"ro7") fileSystemRepresentation], 0);
    CHECK((removeAt(P(@"ro7"), nil) && !exists(P(@"ro7"))), "inaccessible root directory is removed");

    // an item in a read-only directory cannot be removed; only meaningful for an ordinary user
    if (geteuid() != 0)
    {
        makeDir(P(@"ro")); put(P(@"ro/f"), @"x"); chmod([P(@"ro") fileSystemRepresentation], 0555);
        h = [[Handler alloc] init];
        CHECK((!removeAt(P(@"ro/f"), h) && exists(P(@"ro/f"))), "item in read-only directory fails");
        CHECK(([h->errors isEqualToArray:@[dict(@"The item cannot be removed", P(@"ro/f"), nil)]]), "its error dictionary");
        h = [[Handler alloc] init]; h->proceed = YES;
        CHECK((removeAt(P(@"ro/f"), h) && exists(P(@"ro/f"))), "a YES answer makes it return YES");
        chmod([P(@"ro") fileSystemRepresentation], 0755);
    }
}

static void testMove(void)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    CHECK(([fm respondsToSelector:NSSelectorFromString(@"movePath:toPath:handler:")]), "move selector exists");

    // a file: the destination is announced before it exists
    put(P(@"m1"), @"m");
    Handler *h = [[Handler alloc] init];
    CHECK((moveTo(P(@"m1"), P(@"m1b"), h)), "move file");
    CHECK((!exists(P(@"m1")) && exists(P(@"m1b"))), "file moved");
    CHECK(([h->processed isEqualToArray:@[P(@"m1b")]] && !h->lastWillExisted), "destination announced before it exists");
    CHECK((h->errors.count == 0), "no error");

    // a directory is moved as a whole
    makeDir(P(@"md")); makeDir(P(@"md/s")); put(P(@"md/s/f"), @"f");
    h = [[Handler alloc] init];
    CHECK((moveTo(P(@"md"), P(@"md2"), h) && exists(P(@"md2/s/f")) && !exists(P(@"md"))), "move directory");
    CHECK(([h->processed isEqualToArray:@[P(@"md2")]]), "one announcement");

    // a trailing slash on the destination is not passed on
    put(P(@"t2"), @"x");
    h = [[Handler alloc] init];
    CHECK((moveTo(P(@"t2"), [P(@"t3") stringByAppendingString:@"/"], h) && exists(P(@"t3"))), "trailing slash destination");
    CHECK(([h->processed isEqualToArray:@[P(@"t3")]]), "announced without the slash");

    // an existing destination: NO whatever the handler answers, nothing is touched
    put(P(@"m2"), @"m"); put(P(@"m2b"), @"other");
    h = [[Handler alloc] init];
    CHECK((!moveTo(P(@"m2"), P(@"m2b"), h)), "onto existing is NO");
    CHECK(([h->processed isEqualToArray:@[P(@"m2b")]] && h->lastWillExisted), "destination announced while it exists");
    CHECK(([h->errors isEqualToArray:@[dict(@"The destination is taken", P(@"m2b"), nil)]]), "The destination is taken dictionary");
    CHECK((exists(P(@"m2b"))), "destination kept");
    h = [[Handler alloc] init]; h->proceed = YES;
    CHECK((!moveTo(P(@"m2"), P(@"m2b"), h)), "onto existing is NO even when the handler goes on");
    CHECK((!moveTo(P(@"m2"), P(@"m2b"), nil)), "onto existing without handler");
    CHECK((exists(P(@"m2"))), "source kept");
    CHECK((!moveTo(P(@"m2"), P(@"m2"), nil)), "onto itself");
    makeDir(P(@"destdir"));
    CHECK((!moveTo(P(@"m2"), P(@"destdir"), nil) && exists(P(@"m2")) && !exists(P(@"destdir/m2"))), "a directory destination is not entered");
    makeDir(P(@"e1")); makeDir(P(@"e2"));
    CHECK((!moveTo(P(@"e1"), P(@"e2"), nil) && exists(P(@"e1"))), "onto an empty directory");

    // a move that cannot be made: the error, and the answer is returned
    h = [[Handler alloc] init];
    CHECK((!moveTo(P(@"nosrc"), P(@"x1"), h)), "missing source is NO");
    CHECK(([h->processed isEqualToArray:@[P(@"x1")]]), "its destination announced");
    CHECK(([h->errors isEqualToArray:@[dict(@"The item cannot be moved", P(@"nosrc"), P(@"x1"))]]), "The item cannot be moved dictionary");
    h = [[Handler alloc] init]; h->proceed = YES;
    CHECK((moveTo(P(@"nosrc"), P(@"x2"), h)), "missing source returns the YES answer");
    put(P(@"m3"), @"m");
    h = [[Handler alloc] init];
    CHECK((!moveTo(P(@"m3"), P(@"nodir/x"), h) && exists(P(@"m3"))), "destination parent missing");
    CHECK(([h->errors isEqualToArray:@[dict(@"The item cannot be moved", P(@"m3"), P(@"nodir/x"))]]), "its dictionary");
    h = [[Handler alloc] init]; h->proceed = YES;
    CHECK((moveTo(P(@"m3"), P(@"nodir/x"), h)), "destination parent missing, handler goes on");
    CHECK((!moveTo(P(@"nosrc"), P(@"x3"), nil)), "failure without handler");

    // a directory into itself: NO whatever is answered
    makeDir(P(@"mdd")); makeDir(P(@"mdd/s"));
    h = [[Handler alloc] init]; h->proceed = YES;
    CHECK((!moveTo(P(@"mdd"), P(@"mdd/s/t"), h) && exists(P(@"mdd/s"))), "directory into itself");
    CHECK(([h->errors isEqualToArray:@[dict(@"An item cannot be moved into itself", P(@"mdd"), P(@"mdd/s/t"))]]), "its dictionary");

    // handlers without one of the callbacks
    put(P(@"m5"), @"m");
    h = [[Handler alloc] init]; h->hasWill = NO;
    CHECK((moveTo(P(@"m5"), P(@"m5b"), h) && exists(P(@"m5b"))), "error callback alone is enough");
    put(P(@"m6"), @"m");
    h = [[Handler alloc] init]; h->hasError = NO;
    CHECK((moveTo(P(@"m6"), P(@"m6b"), h) && exists(P(@"m6b"))), "will callback alone is enough");
    CHECK((!moveTo(P(@"nosrc"), P(@"x4"), h)), "will callback alone: failure is NO");

    // a link is moved as a link
    makeDir(P(@"tgt")); symlink([P(@"tgt") fileSystemRepresentation], [P(@"lnk2") fileSystemRepresentation]);
    CHECK((moveTo(P(@"lnk2"), P(@"lnk3"), nil)), "move link");
    struct stat st;
    CHECK((lstat([P(@"lnk3") fileSystemRepresentation], &st) == 0 && S_ISLNK(st.st_mode)), "still a link");

    // nil arguments
    h = [[Handler alloc] init];
    CHECK((!moveTo(nil, P(@"y"), h)), "nil source is NO");
    CHECK(([h->processed isEqualToArray:@[P(@"y")]]), "nil source: destination announced");
    CHECK(([h->errors isEqualToArray:@[dict(@"The destination is taken", P(@"y"), nil)]]), "nil source: reported like an existing destination");
    CHECK((!moveTo(nil, P(@"y"), nil)), "nil source without handler");
    h = [[Handler alloc] init]; h->hasError = NO;
    CHECK((!moveTo(P(@"m1b"), nil, h) && h->processed.count == 1 && h->processed[0] == (id)[NSNull null]), "nil destination announced, NO");
    CHECK((!moveTo(P(@"m1b"), nil, nil)), "nil destination without handler");
    BOOL raised = NO;
    h = [[Handler alloc] init];
    @try { moveTo(P(@"m1b"), nil, h); } @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK((raised), "nil destination with an error callback raises NSInvalidArgumentException");
    CHECK((exists(P(@"m1b"))), "and moves nothing");

    // a read-only source directory: only for an ordinary user
    if (geteuid() != 0)
    {
        makeDir(P(@"ro3")); put(P(@"ro3/f"), @"x"); chmod([P(@"ro3") fileSystemRepresentation], 0555);
        h = [[Handler alloc] init];
        CHECK((!moveTo(P(@"ro3/f"), P(@"ro3f"), h) && exists(P(@"ro3/f"))), "move out of a read-only directory");
        CHECK(([h->errors isEqualToArray:@[dict(@"The item cannot be moved", P(@"ro3/f"), P(@"ro3f"))]]), "its dictionary");
        chmod([P(@"ro3") fileSystemRepresentation], 0755);
    }
}

int main(void)
{
    @autoreleasepool
    {
        char tmpl[] = "/tmp/vdlegacyfm.XXXXXX";
        if (mkdtemp(tmpl) == NULL)
        {
            printf("FAIL mkdtemp\n");
            return 1;
        }
        base = [[NSString stringWithUTF8String:tmpl] retain];
        testRemove();
        testMove();
        [[NSFileManager defaultManager] removeItemAtPath:base error:NULL];
        printf(failures ? "FAIL (%d)\n" : "PASS\n", failures);
    }
    return failures != 0;
}
