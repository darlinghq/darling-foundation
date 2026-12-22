// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// -[NSFileManager getRelationship:ofDirectoryAtURL:toItemAtURL:error:] and
// getRelationship:ofDirectory:inDomain:toItemAtURL:error: go by the identity of the files, not the spelling of the
// paths. Works in a directory of its own under the temporary directory, and removes it.
//
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <sys/mount.h>
#include <unistd.h>

static int failures;
static NSString *base;

static void expect(BOOL ok, NSString *what)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
    if (!ok)
        failures++;
}

// Paths below `base`, not standardized: the file manager has to resolve them.
static NSURL *at(NSString *path)
{
    return [NSURL fileURLWithPath:[NSString stringWithFormat:@"%@/%@", base, path]];
}

static void expectRelationship(NSString *directory, NSString *item, NSURLRelationship want)
{
    NSURLRelationship got = (NSURLRelationship)-1;
    NSError *error = nil;
    BOOL ok = [[NSFileManager defaultManager] getRelationship:&got ofDirectoryAtURL:at(directory) toItemAtURL:at(item) error:&error];
    expect(ok && got == want, [NSString stringWithFormat:@"%@ to %@ is %ld (got %ld, %@)", item, directory, (long)want, (long)got, error]);
}

static void expectFailure(NSURL *directory, NSURL *item, NSInteger code, NSString *what)
{
    NSURLRelationship got;
    NSError *error = nil;
    BOOL ok = [[NSFileManager defaultManager] getRelationship:&got ofDirectoryAtURL:directory toItemAtURL:item error:&error];
    expect(!ok && [error.domain isEqual:NSCocoaErrorDomain] && error.code == code, [NSString stringWithFormat:@"%@ fails (%@)", what, error]);
}

int main(void)
{
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        base = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"relationship-%d", getpid()]];
        for (NSString *name in [NSArray arrayWithObjects:@"dir/sub", @"dir2", nil])
            [fm createDirectoryAtPath:[base stringByAppendingPathComponent:name] withIntermediateDirectories:YES attributes:nil error:NULL];
        [fm createFileAtPath:[base stringByAppendingPathComponent:@"dir/sub/file"] contents:nil attributes:nil];
        [fm createFileAtPath:[base stringByAppendingPathComponent:@"dir2/file"] contents:nil attributes:nil];
        [fm createSymbolicLinkAtPath:[base stringByAppendingPathComponent:@"alias"] withDestinationPath:@"dir" error:NULL];
        [fm createSymbolicLinkAtPath:[base stringByAppendingPathComponent:@"dir/out"] withDestinationPath:@"../dir2" error:NULL];

        expectRelationship(@"dir", @"dir/sub/file", NSURLRelationshipContains);
        expectRelationship(@"dir", @"dir/sub", NSURLRelationshipContains);
        expectRelationship(@"dir", @"dir", NSURLRelationshipSame);
        expectRelationship(@"dir", @"dir/sub/../", NSURLRelationshipSame);
        expectRelationship(@"alias", @"dir/sub/file", NSURLRelationshipContains);
        expectRelationship(@"dir", @"alias/sub/file", NSURLRelationshipContains);
        expectRelationship(@"alias", @"dir", NSURLRelationshipSame);
        expectRelationship(@"alias", @"alias", NSURLRelationshipSame);
        // a link out of the directory is in it, what it leads to is not
        expectRelationship(@"dir", @"dir/out", NSURLRelationshipContains);
        expectRelationship(@"dir", @"dir/out/file", NSURLRelationshipOther);
        expectRelationship(@"dir", @"dir/sub/../../dir2/file", NSURLRelationshipOther);
        expectRelationship(@"dir", @"dir2", NSURLRelationshipOther); // a name the directory's is a prefix of
        expectRelationship(@"dir/sub", @"dir", NSURLRelationshipOther);
        expectRelationship(@"dir2/file", @"dir/sub/file", NSURLRelationshipOther); // not a directory
        expectRelationship(@"dir2/file", @"dir2/file", NSURLRelationshipOther);
        link([[at(@"dir2/file") path] fileSystemRepresentation], [[at(@"hard") path] fileSystemRepresentation]);
        expectRelationship(@"dir2/file", @"hard", NSURLRelationshipOther);

        NSURL *web = [NSURL URLWithString:@"https://example.com/dir"];
        expectFailure(at(@"dir"), at(@"dir/missing"), NSFileReadNoSuchFileError, @"a missing item");
        expectFailure(at(@"missing"), at(@"dir"), NSFileReadNoSuchFileError, @"a missing directory");
        expectFailure(web, at(@"dir"), NSFileReadUnsupportedSchemeError, @"a directory URL that is not a file's");
        expectFailure(at(@"dir"), web, NSFileReadUnsupportedSchemeError, @"an item URL that is not a file's");

        // system directories
        NSURLRelationship got = (NSURLRelationship)-1;
        NSURL *library = [[fm URLsForDirectory:NSLibraryDirectory inDomains:NSLocalDomainMask] lastObject];
        BOOL ok = [fm getRelationship:&got ofDirectory:NSLibraryDirectory inDomain:NSLocalDomainMask toItemAtURL:library error:NULL];
        expect(ok && got == NSURLRelationshipSame, @"the local Library is itself");
        got = (NSURLRelationship)-1;
        ok = [fm getRelationship:&got ofDirectory:NSLibraryDirectory inDomain:0 toItemAtURL:library error:NULL];
        expect(ok && got == NSURLRelationshipSame, @"domain 0 finds the local Library");
        got = (NSURLRelationship)-1;
        ok = [fm getRelationship:&got ofDirectory:NSDocumentDirectory inDomain:NSUserDomainMask toItemAtURL:at(@"dir") error:NULL];
        expect(ok && got == NSURLRelationshipOther, @"a temporary directory is not in Documents");
        NSError *error = nil;
        ok = [fm getRelationship:&got ofDirectory:NSDocumentDirectory inDomain:NSUserDomainMask toItemAtURL:at(@"missing") error:&error];
        expect(!ok && error.code == NSFileReadNoSuchFileError, @"a missing item in a system directory query fails");

        // a file, and a link that leads nowhere; the trash directories this makes are removed again
        struct statfs volume;
        NSString *trashes = statfs([base fileSystemRepresentation], &volume) == 0
            ? [[NSString stringWithUTF8String:volume.f_mntonname] stringByAppendingPathComponent:@".Trashes"] : nil;
        BOOL hadTrashes = [fm fileExistsAtPath:trashes];
        BOOL hadTrash = [fm URLForDirectory:NSTrashDirectory inDomain:NSUserDomainMask appropriateForURL:at(@"dir2") create:NO error:NULL] != nil;
        [fm createSymbolicLinkAtPath:[base stringByAppendingPathComponent:@"dir2/dangling"] withDestinationPath:@"nowhere" error:NULL];
        NSString *trash = nil;
        for (NSString *name in [NSArray arrayWithObjects:@"dir2/file", @"dir2/dangling", nil]) {
            NSURL *trashed = nil;
            ok = [fm trashItemAtURL:at(name) resultingItemURL:&trashed error:&error];
            expect(ok, [NSString stringWithFormat:@"trashing %@ (%@)", name, error]);
            if (ok) {
                got = (NSURLRelationship)-1;
                ok = [fm getRelationship:&got ofDirectory:NSTrashDirectory inDomain:0 toItemAtURL:trashed error:&error];
                expect(ok && got == NSURLRelationshipContains, [NSString stringWithFormat:@"the trashed %@ is in the trash", name]);
                trash = [[trashed path] stringByDeletingLastPathComponent];
                unlink([[trashed path] fileSystemRepresentation]);
            }
        }
        if (!hadTrash && trash != nil)
            rmdir([trash fileSystemRepresentation]);
        if (!hadTrashes)
            rmdir([trashes fileSystemRepresentation]); // only removes an empty one

        [fm removeItemAtPath:base error:NULL];
    }
    if (failures)
        printf("FAILED %d\n", failures);
    else
        printf("ALL PASSED\n");
    return failures != 0;
}
