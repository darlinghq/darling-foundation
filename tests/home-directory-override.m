// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// The home directory is CFFIXED_USER_HOME, for every user name, and the user database's without it. HOME does not
// count, and a change while the program runs does. Expected values: macOS 26.7.3.
#import <Foundation/Foundation.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int failures;

static void expect(const char *what, NSString *got, NSString *want)
{
    BOOL ok = got == want || [got isEqual: want];
    printf("%s %s: %s, want %s\n", ok ? "PASS" : "FAIL", what, got.UTF8String ?: "nil", want.UTF8String ?: "nil");
    failures += !ok;
}

static void everywhere(const char *what, NSString *want)
{
    printf("%s\n", what);
    expect("NSHomeDirectory", NSHomeDirectory(), want);
    expect("no user name", NSHomeDirectoryForUser(nil), want);
    expect("own user name", NSHomeDirectoryForUser(NSUserName()), want);
    expect("tilde", [@"~/x" stringByExpandingTildeInPath], [want stringByAppendingPathComponent: @"x"]);
    expect("standardized tilde", [@"~/x" stringByStandardizingPath], [want stringByAppendingPathComponent: @"x"]);
    expect("Library", [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) firstObject], [want stringByAppendingPathComponent: @"Library"]);
    expect("file manager", [NSFileManager defaultManager].homeDirectoryForCurrentUser.path, want);
}

int main(void)
{
    @autoreleasepool {
        unsetenv("CFFIXED_USER_HOME");
        struct passwd *user = getpwuid(getuid()), *root;
        NSString *own = @(user->pw_dir);
        setenv("HOME", "/usr", 1);
        everywhere("only HOME set", own);
        expect("root", NSHomeDirectoryForUser(@"root"), (root = getpwnam("root")) ? @(root->pw_dir) : nil);
        expect("missing user", NSHomeDirectoryForUser(@"no-such-user"), nil);

        NSURL *trash = [NSURL fileURLWithPath: [own stringByAppendingPathComponent: @".Trash"] isDirectory: YES];
        expect("trash", [[NSFileManager defaultManager] URLsForDirectory: NSTrashDirectory inDomains: NSUserDomainMask].firstObject.absoluteString, trash.absoluteString);
        NSString *group = @"group.org.darlinghq.test", *container = [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier: group].path;
        expect("group container", container, [own stringByAppendingPathComponent: @"Library/Group Containers/group.org.darlinghq.test"]);
        setenv("CFFIXED_USER_HOME", "/tmp", 1);
        expect("group container with CFFIXED_USER_HOME", [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier: group].path, container);
        expect("trash with CFFIXED_USER_HOME", [[NSFileManager defaultManager] URLsForDirectory: NSTrashDirectory inDomains: NSUserDomainMask].firstObject.absoluteString, trash.absoluteString);
        everywhere("CFFIXED_USER_HOME=/tmp", @"/tmp");
        expect("root", NSHomeDirectoryForUser(@"root"), @"/tmp");
        expect("missing user", NSHomeDirectoryForUser(@"no-such-user"), @"/tmp");
        setenv("CFFIXED_USER_HOME", "/missing/home/", 1);
        everywhere("a folder that does not exist", @"/missing/home");
        chdir("/usr");
        setenv("CFFIXED_USER_HOME", "relative", 1);
        expect("relative", NSHomeDirectory(), @"/usr/relative");
        setenv("CFFIXED_USER_HOME", "", 1);
        expect("empty", NSHomeDirectory(), own);
        unsetenv("CFFIXED_USER_HOME");
        everywhere("removed again", own);
    }
    printf(failures ? "FAILED %d\n" : "ALL PASSED\n", failures);
    return failures != 0;
}
