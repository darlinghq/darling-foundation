// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// -[NSFileManager homeDirectoryForUser:] and NSHomeDirectoryForUser() give the named user's home directory from the
// user database, and nil for a user the database does not have.
//
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <Foundation/Foundation.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        // a HOME of our own must not be taken for a user's home directory
        setenv("HOME", "/nonexistent-home", 1);

        struct passwd *pw = getpwnam("root");
        NSString *rootHome = pw != NULL ? [NSString stringWithUTF8String:pw->pw_dir] : nil;
        NSURL *url = [fm homeDirectoryForUser:@"root"];
        expect(rootHome != nil && [url isFileURL] && [[url path] isEqual:rootHome], "root's home directory URL");
        expect([NSHomeDirectoryForUser(@"root") isEqual:rootHome], "root's home directory path");

        pw = getpwuid(getuid());
        NSString *name = pw != NULL ? [NSString stringWithUTF8String:pw->pw_name] : nil;
        NSString *home = pw != NULL ? [NSString stringWithUTF8String:pw->pw_dir] : nil;
        expect(home != nil && [[[fm homeDirectoryForUser:name] path] isEqual:home], "the current user by name");

        expect([fm homeDirectoryForUser:@"no-such-user-here"] == nil, "no URL for an unknown user");
        expect(NSHomeDirectoryForUser(@"no-such-user-here") == nil, "no path for an unknown user");
        expect([fm homeDirectoryForUser:@""] == nil, "no URL for an empty name");
    }
    if (failures)
        printf("FAILED %d\n", failures);
    else
        printf("ALL PASSED\n");
    return failures != 0;
}
