// CFPreferences finds registered defaults and command-line arguments for every application name.
// Also passes on macOS 26.7.3. Prints PASS, or the failures with a non-zero exit status.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;
#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static NSString *const other = @"org.darlinghq.test.other-app";

static id value(NSString *key, NSString *app) {
    return [(id) CFPreferencesCopyAppValue((CFStringRef) key, app ? (CFStringRef) app : kCFPreferencesCurrentApplication) autorelease];
}

static BOOL everywhere(NSString *key, id expected) {
    id mine = value(key, nil), theirs = value(key, other);
    return expected ? [mine isEqual: expected] && [theirs isEqual: expected] : !mine && !theirs;
}

int main(int argc, char **argv) {
    if (argc == 1) {
        execv(argv[0], (char *[]) { argv[0], "-VDArgument", "given", NULL });
        perror("execv");
        return 1;
    }
    @autoreleasepool {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSUserDefaults *suite = [[[NSUserDefaults alloc] initWithSuiteName: other] autorelease];
        CHECK(everywhere(@"VDArgument", @"given"));
        CHECK(everywhere(@"VDKey", nil));

        [defaults registerDefaults: @{ @"VDKey": @1, @"VDArgument": @"registered" }];
        CHECK(everywhere(@"VDKey", @1) && everywhere(@"VDArgument", @"given"));
        [suite registerDefaults: @{ @"VDSecond": @"two" }];
        CHECK(everywhere(@"VDKey", @1) && everywhere(@"VDSecond", @"two"));
        CHECK(CFPreferencesGetAppIntegerValue(CFSTR("VDKey"), kCFPreferencesCurrentApplication, NULL) == 1);

        [defaults setObject: @2 forKey: @"VDKey"];
        CHECK([value(@"VDKey", nil) isEqual: @2] && [value(@"VDKey", other) isEqual: @1]);
        CHECK([[suite objectForKey: @"VDKey"] isEqual: @1]);
        [defaults removeObjectForKey: @"VDKey"];
        CHECK(everywhere(@"VDKey", @1) && [[defaults objectForKey: @"VDKey"] isEqual: @1]);
        CHECK([defaults persistentDomainForName: other] == nil);

        [defaults setVolatileDomain: @{ @"VDSecond": @"replaced" } forName: NSRegistrationDomain];
        CHECK(everywhere(@"VDKey", nil) && everywhere(@"VDSecond", @"replaced"));
        [defaults setVolatileDomain: @{ @"VDSecond": @"argument" } forName: NSArgumentDomain];
        CHECK(everywhere(@"VDSecond", @"argument") && everywhere(@"VDArgument", nil));

        // Other volatile domains are only for those who ask for them by name.
        [defaults setVolatileDomain: @{ @"VDKey": @"mine" } forName: @"VDDomain"];
        CHECK(everywhere(@"VDKey", nil) && [defaults objectForKey: @"VDKey"] == nil);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
