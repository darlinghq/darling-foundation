// Copyright (C) 2026 Darling Team
//
// Guest test: NSURL placeholder allocation, standardizedURL stack normalization,
// subclass path utilities, non-keyed relative coding, and NULL/nil guards.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface TestURLSubclass : NSURL
@end

@implementation TestURLSubclass
@end

int main(void)
{
    @autoreleasepool {
        NSURL *clean = [NSURL URLWithString:@"https://example.com/a/b"];
        report("standardizedURL clean fast path", [clean standardizedURL] == clean);
        report("standardizedURL /a/./../b -> /b",
               [[[[NSURL URLWithString:@"https://example.com/a/./../b"] standardizedURL] absoluteString]
                isEqualToString:@"https://example.com/b"]);
        report("standardizedURL /../a -> /a",
               [[[[NSURL URLWithString:@"https://example.com/../a"] standardizedURL] absoluteString]
                isEqualToString:@"https://example.com/a"]);
        report("standardizedURL relative ../a preserved",
               [[[[NSURL URLWithString:@"../a"] standardizedURL] relativeString]
                isEqualToString:@"../a"]);
        report("standardizedURL relative a/../../b -> ../b",
               [[[[NSURL URLWithString:@"a/../../b"] standardizedURL] relativeString]
                isEqualToString:@"../b"]);

        TestURLSubclass *sub = [[TestURLSubclass alloc] initWithString:@"https://example.com/dir/file.txt"];
        report("subclass URLByAppendingPathComponent:",
               [[[sub URLByAppendingPathComponent:@"c"] absoluteString] isEqualToString:@"https://example.com/dir/file.txt/c"]);
        report("subclass URLByDeletingLastPathComponent",
               [[[sub URLByDeletingLastPathComponent] absoluteString] isEqualToString:@"https://example.com/dir"]);
        report("subclass URLByAppendingPathExtension:",
               [[[sub URLByAppendingPathExtension:@"bak"] absoluteString] isEqualToString:@"https://example.com/dir/file.txt.bak"]);
        report("subclass URLByDeletingPathExtension",
               [[[sub URLByDeletingPathExtension] absoluteString] isEqualToString:@"https://example.com/dir/file"]);

        BOOL raised = NO;
        @try { (void)[sub URLByAppendingPathExtension:nil]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("URLByAppendingPathExtension:nil raises", raised);
        [sub release];

        raised = NO;
        @try { (void)[[NSURL alloc] initFileURLWithFileSystemRepresentation:NULL isDirectory:NO relativeToURL:nil]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("initFileURLWithFileSystemRepresentation:NULL raises", raised);

        raised = NO;
        @try { (void)[[NSURL alloc] initWithString:nil]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("initWithString:nil raises", raised);

        NSURL *noHost = [[NSURL alloc] initWithScheme:@"file" host:nil path:@"/tmp/x"];
        report("initWithScheme nil host works", [[noHost absoluteString] isEqualToString:@"file:///tmp/x"]);
        [noHost release];

        raised = NO;
        @try { (void)[[NSURL alloc] initWithScheme:@"https" host:@"example.com" path:@"rel"]; }
        @catch (NSException *e) { raised = [[e name] isEqualToString:NSInvalidArgumentException]; }
        report("initWithScheme relative path raises", raised);

        report("isEqual returns NO for non-URL object", ![clean isEqual:@"https://example.com/a/b"]);

        NSURL *base = [NSURL URLWithString:@"https://example.com/base/"];
        NSURL *rel = [NSURL URLWithString:@"sub/doc.txt" relativeToURL:base];
        NSData *arch = [NSKeyedArchiver archivedDataWithRootObject:rel];
        NSURL *unarch = [NSKeyedUnarchiver unarchiveObjectWithData:arch];
        report("keyed archive round-trip relative URL",
               [unarch isEqual:rel] && [[unarch baseURL] isEqual:base]);

        NSData *nonKeyed = [NSArchiver archivedDataWithRootObject:rel];
        NSURL *nonKeyedOut = [NSUnarchiver unarchiveObjectWithData:nonKeyed];
        report("non-keyed archive round-trip relative URL",
               [nonKeyedOut isEqual:rel] && [[nonKeyedOut baseURL] isEqual:base] &&
               [[nonKeyedOut relativeString] isEqualToString:@"sub/doc.txt"]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
