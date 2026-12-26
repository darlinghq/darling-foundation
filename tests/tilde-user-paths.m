// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// "~name" at the start of a path is that user's home directory, and stays as it is for an unknown user. A path that
// is long before or after the home directory is added does not write past a buffer. Expected values: macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;

static void expect(NSString *path, NSString *want)
{
    NSString *expanded = [path stringByExpandingTildeInPath], *standardized = [path stringByStandardizingPath];
    BOOL ok = [expanded isEqual: want] && [standardized isEqual: want];
    printf("%s %s: %s, standardized %s, want %s\n", ok ? "PASS" : "FAIL", path.UTF8String, expanded.UTF8String, standardized.UTF8String, want.UTF8String);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        unsetenv("CFFIXED_USER_HOME");
        NSString *own = @(getpwuid(getuid())->pw_dir), *root = @(getpwnam("root")->pw_dir);
        expect(@"~", own);
        expect(@"~/", own);
        expect(@"~//x", [own stringByAppendingPathComponent: @"x"]);
        expect([NSString stringWithFormat: @"~%@/x", NSUserName()], [own stringByAppendingPathComponent: @"x"]);
        expect(@"~root", root);
        expect(@"~root/x", [root stringByAppendingPathComponent: @"x"]);
        expect(@"~no-such-user/x", @"~no-such-user/x");
        expect(@"/a~/x", @"/a~/x");
        fflush(stdout);
        NSString *deep = [@"~/" stringByPaddingToLength: 900 withString: @"abcdefghi/" startingAtIndex: 0];
        expect([deep stringByAppendingString: @"x"], [own stringByAppendingString: [[deep substringFromIndex: 1] stringByAppendingString: @"x"]]);
        // macOS leaves the "~" when the result would be longer than 1024 characters, and cuts the path to that length.
        // Darling returns the whole path.
        NSString *expanded = [[deep stringByPaddingToLength: 3000 withString: @"abcdefghi/" startingAtIndex: 0] stringByExpandingTildeInPath];
        BOOL ok = [expanded hasPrefix: [own stringByAppendingString: @"/abcdefghi/"]] || (expanded.length == 1024 && [expanded hasPrefix: @"~/abcdefghi/"]);
        printf("%s long path\n", ok ? "PASS" : "FAIL");
        failures += !ok;
    }
    printf(failures ? "FAILED %d\n" : "ALL PASSED\n", failures);
    return failures != 0;
}
