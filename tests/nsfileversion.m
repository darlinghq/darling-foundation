// NSFileVersion without a version store: an existing file has its current version only; calls that need stored
// versions report errors. Exits non-zero on failure.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures = 0;

static void expect(BOOL condition, const char *what)
{
    if (!condition)
    {
        printf("FAIL %s\n", what);
        failures++;
    }
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *error = nil;

    expect([NSFileVersion currentVersionOfItemAtURL:url] == nil, "no version of a missing file");
    expect(![NSFileVersion removeOtherVersionsOfItemAtURL:url error:&error] && error != nil, "remove others, missing file");

    expect([@"text" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL], "write fixture");
    NSFileVersion *version = [NSFileVersion currentVersionOfItemAtURL:url];
    expect(version != nil, "current version");
    expect([[version URL] isEqual:url], "URL");
    expect([version modificationDate] != nil, "modification date");
    expect(![version isConflict], "not a conflict");
    expect([NSFileVersion versionOfItemAtURL:url forPersistentIdentifier:[version persistentIdentifier]] != nil,
           "find by persistent identifier");
    expect([[NSFileVersion otherVersionsOfItemAtURL:url] count] == 0, "no other versions");
    expect([[NSFileVersion unresolvedConflictVersionsOfItemAtURL:url] count] == 0, "no conflicts");

    error = nil;
    expect([NSFileVersion addVersionOfItemAtURL:url withContentsOfURL:url options:0 error:&error] == nil && error != nil,
           "adding a version fails");
    error = nil;
    expect([version replaceItemAtURL:url options:0 error:&error] == nil && error != nil, "replacing fails");
    error = nil;
    expect(![version removeAndReturnError:&error] && error != nil, "the current version cannot be removed");

    [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
    printf("%s\n", failures ? "FAILED" : "PASSED");
    [pool drain];
    return failures != 0;
}
