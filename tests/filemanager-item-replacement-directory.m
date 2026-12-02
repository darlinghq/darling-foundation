// Copyright (C) 2026 Lubos Dolezel
//
// filemanager-item-replacement-directory <dir on the temporary directory's volume> [<dir on another volume>]:
// -[NSFileManager URLForDirectory:inDomain:appropriateForURL:create:error:] with NSItemReplacementDirectory gives a
// directory of its own on every call, for an item that is written before it replaces another. The expectations are
// what macOS 10.14.4 does (black-box observation, run from a binary built with -mmacosx-version-min=10.14): a
// directory named "(A Document Being Saved By <process>)", then with " 2", " 3" and so on, mode 0755, in the
// temporary directory's TemporaryItems, or on another volume in <mount point>/.TemporaryItems/folders.<uid>/
// TemporaryItems when the item is there and the mount point allows it. The directory is made even with
// create:NO and is not removed by replacing an item. macOS 26.7.3 differs in the names (NSIRD_<process>_<6
// characters>), mode 0700 and in the error for a domain other than the user's (NSFileReadUnknownError).
// Prints "FAIL: ..." for each check that does not hold and exits 1 if any did.
#import <Foundation/Foundation.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, NSString *what)
{
    if (!ok)
    {
        printf("FAIL: %s\n", [what UTF8String]);
        failures++;
    }
}

static BOOL isDirectory(NSString *path)
{
    struct stat st;
    return stat([path fileSystemRepresentation], &st) == 0 && S_ISDIR(st.st_mode);
}

static int modeOf(NSString *path)
{
    struct stat st;
    return stat([path fileSystemRepresentation], &st) == 0 ? (st.st_mode & 07777) : -1;
}

static BOOL sameVolume(NSString *a, NSString *b)
{
    struct statfs x, y;
    return statfs([a fileSystemRepresentation], &x) == 0 && statfs([b fileSystemRepresentation], &y) == 0
        && memcmp(&x.f_fsid, &y.f_fsid, sizeof(fsid_t)) == 0;
}

static BOOL isReplacementName(NSString *name)
{
    NSString *prefix = [NSString stringWithFormat:@"(A Document Being Saved By %@", [[NSProcessInfo processInfo] processName]];
    if (![name hasPrefix:prefix] || ![name hasSuffix:@")"])
        return NO;
    NSString *rest = [name substringWithRange:NSMakeRange([prefix length], [name length] - [prefix length] - 1)];
    if ([rest length] == 0)
        return YES;
    NSScanner *scanner = [NSScanner scannerWithString:rest];
    int number = 0;
    return [rest hasPrefix:@" "] && [scanner scanInt:&number] && [scanner isAtEnd] && number >= 2;
}

// An item replaced through a replacement directory: written there, then put in the place of the old one.
static void checkReplace(NSFileManager *fm, NSURL *directory, NSURL *target, NSString *label)
{
    NSURL *written = [directory URLByAppendingPathComponent:@"item.txt"];
    expect([@"new" writeToURL:written atomically:NO encoding:NSUTF8StringEncoding error:NULL], [label stringByAppendingString:@": write the new item"]);
    NSURL *result = nil;
    NSError *error = nil;
    BOOL ok = [fm replaceItemAtURL:target withItemAtURL:written backupItemName:nil options:0 resultingItemURL:&result error:&error];
    expect(ok && [[NSString stringWithContentsOfURL:target encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"new"],
           [NSString stringWithFormat:@"%@: replacing the item (%@)", label, error]);
    expect(isDirectory([directory path]), [label stringByAppendingString:@": replacing does not remove the replacement directory"]);
}

int main(int argc, char **argv)
{
    if (argc < 2)
    {
        fprintf(stderr, "usage: filemanager-item-replacement-directory <dir> [<dir on another volume>]\n");
        return 2;
    }
    @autoreleasepool
    {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *work = [NSString stringWithUTF8String:argv[1]];
        NSString *temporaryItems = [NSTemporaryDirectory() stringByAppendingPathComponent:@"TemporaryItems"];
        NSURL *target = [NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"item.txt"]];
        expect([@"old" writeToURL:target atomically:NO encoding:NSUTF8StringEncoding error:NULL], @"write the old item");
        expect(sameVolume(work, NSTemporaryDirectory()), @"the first directory is on the temporary directory's volume");

        // Every call gives a directory of its own, made, in TemporaryItems of the temporary directory.
        NSError *error = nil;
        NSURL *first = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:YES error:&error];
        NSURL *second = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:YES error:&error];
        expect(first != nil && second != nil && error == nil, [NSString stringWithFormat:@"two calls give URLs (%@)", error]);
        expect([first isFileURL] && [[first absoluteString] hasSuffix:@"/"] && ![first isEqual:second], @"file URLs of directories, each its own");
        for (NSURL *url in @[ first ?: [NSNull null], second ?: [NSNull null] ])
        {
            if (![url isKindOfClass:[NSURL class]])
                continue;
            NSString *path = [url path];
            expect([[path stringByDeletingLastPathComponent] isEqualToString:temporaryItems], [NSString stringWithFormat:@"%@ is in %@", path, temporaryItems]);
            expect(isReplacementName([path lastPathComponent]), [NSString stringWithFormat:@"the name of %@", path]);
            expect(isDirectory(path) && modeOf(path) == 0755, [NSString stringWithFormat:@"%@ is a directory with mode 0755 (%o)", path, modeOf(path)]);
        }
        checkReplace(fm, first, target, @"temporary volume");

        // The directory is made without create: too, and with every call a new one.
        NSURL *planned = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:NO error:&error];
        expect(planned != nil && isDirectory([planned path]) && ![planned isEqual:first] && ![planned isEqual:second], @"create:NO still makes the directory");

        // The item need not exist, and need not be a file URL; the parent directory must exist.
        NSURL *notYet = [NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"not-yet.txt"]];
        NSURL *forNew = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:notYet create:YES error:&error];
        expect(forNew != nil && isDirectory([forNew path]), @"an item that does not exist yet");
        NSURL *forWeb = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:[NSURL URLWithString:@"http://example.com/x"] create:YES error:&error];
        expect(forWeb != nil && [[[forWeb path] stringByDeletingLastPathComponent] isEqualToString:temporaryItems], @"a URL that is not a file URL");
        error = nil;
        NSURL *orphan = [NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"no-such-directory/item.txt"]];
        NSURL *none = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:orphan create:YES error:&error];
        expect(none == nil && [error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileNoSuchFileError,
               [NSString stringWithFormat:@"an item in a directory that does not exist gives NSFileNoSuchFileError (%@, %@)", none, error]);

        // No directory for any domain mask but exactly the user's, or without an item, and no error either.
        NSError *marker = [NSError errorWithDomain:@"marker" code:1 userInfo:nil];
        error = marker;
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSLocalDomainMask appropriateForURL:target create:YES error:&error] == nil && error == marker, @"local domain");
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSAllDomainsMask appropriateForURL:target create:YES error:&error] == nil && error == marker, @"all domains");
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask | NSLocalDomainMask appropriateForURL:target create:YES error:&error] == nil && error == marker, @"user and local domains");
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:0 appropriateForURL:target create:YES error:&error] == nil && error == marker, @"no domain");
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:&error] == nil && error == marker, @"no item");
        expect([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSLocalDomainMask appropriateForURL:target create:YES error:NULL] == nil, @"no error argument");

        // An item on another volume: the directory is on that volume, under the mount point, if that can be written.
        if (argc > 2)
        {
            NSString *otherDir = [NSString stringWithUTF8String:argv[2]];
            struct statfs volume;
            expect(!sameVolume(otherDir, NSTemporaryDirectory()) && statfs([otherDir fileSystemRepresentation], &volume) == 0, @"the second directory is on another volume");
            NSString *mountPoint = [NSString stringWithUTF8String:volume.f_mntonname];
            printf("mount point: %s\n", volume.f_mntonname);
            NSURL *other = [NSURL fileURLWithPath:[otherDir stringByAppendingPathComponent:@"other.txt"]];
            expect([@"old" writeToURL:other atomically:NO encoding:NSUTF8StringEncoding error:NULL], @"write the old item on the other volume");
            NSURL *there = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:other create:YES error:&error];
            expect(there != nil && isDirectory([there path]), [NSString stringWithFormat:@"a directory for the item on the other volume (%@)", error]);
            if (there != nil)
            {
                NSString *expected = [NSString stringWithFormat:@"%@/.TemporaryItems/folders.%u/TemporaryItems", mountPoint, getuid()];
                NSString *parent = [[there path] stringByDeletingLastPathComponent];
                if (access([mountPoint fileSystemRepresentation], W_OK) == 0 || isDirectory(expected))
                {
                    expect([parent isEqualToString:expected], [NSString stringWithFormat:@"%@ is under %@", [there path], expected]);
                    expect(sameVolume([there path], otherDir), @"the directory is on the item's volume");
                    expect(modeOf([mountPoint stringByAppendingPathComponent:@".TemporaryItems"]) == 01333
                           && modeOf([mountPoint stringByAppendingPathComponent:[NSString stringWithFormat:@".TemporaryItems/folders.%u", getuid()]]) == 0700
                           && modeOf(expected) == 0700, @"the modes of .TemporaryItems, folders.<uid> and TemporaryItems");
                }
                else
                {
                    // The mount point cannot be written: the directory is in the temporary directory's TemporaryItems, as for
                    // an item on a read-only volume.
                    expect([parent isEqualToString:temporaryItems], [NSString stringWithFormat:@"%@ is in %@ (the mount point is not writable)", [there path], temporaryItems]);
                }
                checkReplace(fm, there, other, @"other volume");
            }
        }
        [fm removeItemAtURL:first error:NULL];
        [fm removeItemAtURL:second error:NULL];
        [fm removeItemAtURL:planned error:NULL];
        [fm removeItemAtURL:forNew error:NULL];
        [fm removeItemAtURL:forWeb error:NULL];
        [fm removeItemAtURL:target error:NULL];
    }
    if (failures)
    {
        printf("FAILED (%d)\n", failures);
        return 1;
    }
    printf("OK\n");
    return 0;
}
