/* Copyright (C) 2026 Lubos Dolezel */
#import <Foundation/NSArray.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSString.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static int check(NSArray *actual, NSArray *expected, const char *label)
{
    if ([actual isEqual:expected])
        return 0;
    fprintf(stderr, "FAIL %s\n", label);
    return 1;
}

int main(void)
{
    @autoreleasepool {
        struct passwd *account = getpwuid(getuid());
        if (!account || !account->pw_dir)
            return 2;
        NSString *home = [NSString stringWithUTF8String:account->pw_dir];
        NSString *library = [home stringByAppendingPathComponent:@"Library"];
        NSString *developer = [home stringByAppendingPathComponent:@"Developer"];
        NSSearchPathDomainMask accountDomain = 1U << 16;
        const char *override = "/var/tmp/darling-search-domain-test-home";
        setenv("HOME", override, 1);
        setenv("CFFIXED_USER_HOME", override, 1);
        NSString *overriddenLibrary = @"/var/tmp/darling-search-domain-test-home/Library";
        NSString *overriddenDeveloper = @"/var/tmp/darling-search-domain-test-home/Developer";

        int failures = check(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES),
                             @[overriddenLibrary], "ordinary user domain follows the home override");
        failures += check(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, accountDomain, YES),
                          @[library], "account domain follows the user database");
        failures += check(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, accountDomain | NSUserDomainMask, YES),
                          (@[overriddenLibrary, library]), "combined user domains retain distinct paths");
        failures += check(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, accountDomain | NSUserDomainMask, NO),
                          @[@"~/Library"], "combined unexpanded user domains deduplicate");
        failures += check(NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, accountDomain | NSLocalDomainMask, YES),
                          (@[library, @"/Library"]), "account domain precedes the local domain");
        failures += check(NSSearchPathForDirectoriesInDomains(NSAllLibrariesDirectory, accountDomain | NSUserDomainMask, YES),
                          (@[overriddenLibrary, developer, library, overriddenDeveloper]), "composite user domains preserve order");
        if (!failures)
            puts("PASS search-path-account-domain");
        return failures != 0;
    }
}
