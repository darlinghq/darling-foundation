// Copyright (C) 2026 Lubos Dolezel
//
// -[NSFileManager URLForDirectory:inDomain:appropriateForURL:create:error:] with NSItemReplacementDirectory gives a
// directory of its own, new on every call, for an item that is written before it replaces another: with create:YES
// the directory exists and a file can be written to it and moved to the item's place. Another domain than the user's
// has no such directory. Written from the documented contract; not run on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL (line %d): %s\n", __LINE__, #cond); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *work = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"item-replacement-%d", getpid()]];
        CHECK([fm createDirectoryAtPath:work withIntermediateDirectories:YES attributes:nil error:NULL]);
        NSURL *target = [NSURL fileURLWithPath:[work stringByAppendingPathComponent:@"item.txt"]];
        CHECK([@"old" writeToURL:target atomically:NO encoding:NSUTF8StringEncoding error:NULL]);

        NSError *error = nil;
        NSURL *first = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:YES error:&error];
        NSURL *second = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:YES error:&error];
        CHECK(first != nil && second != nil && error == nil);
        CHECK([first isFileURL] && [second isFileURL] && ![first isEqual:second]);
        BOOL isDirectory = NO;
        CHECK(first != nil && [fm fileExistsAtPath:[first path] isDirectory:&isDirectory] && isDirectory);
        CHECK(second != nil && [fm fileExistsAtPath:[second path] isDirectory:&isDirectory] && isDirectory);

        // The item is written there, then put in the place of the one it replaces.
        NSURL *written = [first URLByAppendingPathComponent:@"item.txt"];
        CHECK([@"new" writeToURL:written atomically:NO encoding:NSUTF8StringEncoding error:NULL]);
        NSURL *result = nil;
        CHECK([fm replaceItemAtURL:target withItemAtURL:written backupItemName:nil options:0 resultingItemURL:&result error:&error]);
        CHECK([[NSString stringWithContentsOfURL:target encoding:NSUTF8StringEncoding error:NULL] isEqualToString:@"new"]);

        // Without create: a URL, and nothing made.
        NSURL *planned = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:target create:NO error:&error];
        CHECK(planned != nil && ![fm fileExistsAtPath:[planned path]]);

        CHECK([fm URLForDirectory:NSItemReplacementDirectory inDomain:NSLocalDomainMask appropriateForURL:target create:YES error:NULL] == nil);

        [fm removeItemAtURL:first error:NULL];
        [fm removeItemAtURL:second error:NULL];
        [fm removeItemAtPath:work error:NULL];
    }
    if (failures) {
        printf("FAILED\n");
        return 1;
    }
    printf("OK\n");
    return 0;
}
