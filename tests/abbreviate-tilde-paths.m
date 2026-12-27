// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// Only the home directory and paths below it are abbreviated with "~", and long paths don't raise an exception.
// Expected values: macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;

static void expect(NSString *path, NSString *want)
{
    // also as the string class that path methods return
    NSString *short1 = [path stringByAbbreviatingWithTildeInPath];
    NSString *short2 = [[path stringByAppendingPathComponent: @""] stringByAbbreviatingWithTildeInPath];
    BOOL ok = [short1 isEqual: want] && [short2 isEqual: want];
    printf("%s %s: %s, path string %s, want %s\n", ok ? "PASS" : "FAIL", path.UTF8String, short1.UTF8String, short2.UTF8String, want.UTF8String);
    failures += !ok;
}

static void expectTrue(const char *what, BOOL ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    failures += !ok;
}

int main(void)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    @autoreleasepool {
        setenv("CFFIXED_USER_HOME", "/Users/ann", 1);
        expect(@"/Users/ann", @"~");
        expect(@"/Users/ann/", @"~");
        expect(@"/Users/ann//x/", @"~/x");
        expect(@"/Users/anna", @"/Users/anna");
        expect(@"/Users/anna/x", @"/Users/anna/x");
        expect(@"/Users/ann/./x/../y", @"~/./x/../y");
        expect(@"/Users/ann/..", @"~/..");
        expect(@"~/x", @"~/x");
        expect(@"x//y", @"x/y");
        expect(@"", @"");
        setenv("CFFIXED_USER_HOME", "/", 1);
        expect(@"/", @"/");
        expect(@"/x", @"/x");

        NSString *deep = [@"/x/" stringByPaddingToLength: 3000 withString: @"abcdefghi/" startingAtIndex: 0];
        @try {
            NSString *joined = [NSString pathWithComponents: deep.pathComponents];
            expectTrue("long path from components", joined.length >= 2999 && [deep hasPrefix: joined]);
            // macOS cuts these two to 1024 characters. Darling returns the whole path.
            expectTrue("long path standardized", [deep hasPrefix: deep.stringByStandardizingPath] && deep.stringByStandardizingPath.length >= 1024);
            expectTrue("long path abbreviated", [deep hasPrefix: deep.stringByAbbreviatingWithTildeInPath] && deep.stringByAbbreviatingWithTildeInPath.length >= 1024);
            setenv("CFFIXED_USER_HOME", "/Users/ann", 1);
            NSString *below = [@"/Users/ann" stringByAppendingString: deep].stringByAbbreviatingWithTildeInPath;
            expectTrue("long path below the home directory", [[@"~" stringByAppendingString: deep] hasPrefix: below] && below.length >= 1000);
        } @catch (NSException *exception) {
            printf("FAIL %s\n", exception.description.UTF8String);
            failures++;
        }
    }
    printf(failures ? "FAILED %d\n" : "ALL PASSED\n", failures);
    return failures != 0;
}
