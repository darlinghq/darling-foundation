// CFLAGS: -framework Foundation
// Copyright (C) 2026 Darling Developers
// The volatile domains of NSUserDefaults belong to the process. The test also passes on macOS 26.7.3.
#import <Foundation/Foundation.h>

static int failures;
#define CHECK(condition) do { if (!(condition)) { printf("FAIL line %d: %s\n", __LINE__, #condition); failures++; } } while (0)

static BOOL raises(void (^block)(void)) {
    @try {
        block();
    } @catch (NSException *exception) {
        return [[exception name] isEqualToString: NSInvalidArgumentException];
    }
    return NO;
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *standard = [NSUserDefaults standardUserDefaults];
        NSUserDefaults *suite = [[[NSUserDefaults alloc] initWithSuiteName: @"org.darlinghq.test.volatile"] autorelease];
        __block int notes = 0;
        [[NSNotificationCenter defaultCenter] addObserverForName: NSUserDefaultsDidChangeNotification object: suite queue: nil
                                                      usingBlock: ^(NSNotification *note) { notes++; }];

        // registering adds, for every instance
        [standard registerDefaults: @{ @"a": @1, @"b": @"x" }];
        [suite registerDefaults: @{ @"b": @"y", @"c": @3 }];
        CHECK(notes == 1);
        for (NSUserDefaults *defaults in @[ standard, suite, [[NSUserDefaults new] autorelease] ]) {
            CHECK([defaults integerForKey: @"a"] == 1 && [defaults integerForKey: @"c"] == 3);
            CHECK([[defaults stringForKey: @"b"] isEqual: @"y"]);
        }
        [NSUserDefaults resetStandardUserDefaults];
        standard = [NSUserDefaults standardUserDefaults];
        CHECK([standard integerForKey: @"a"] == 1);

        // setting replaces
        [suite setVolatileDomain: @{ @"a": @5 } forName: NSRegistrationDomain];
        CHECK(notes == 2);
        CHECK([standard integerForKey: @"a"] == 5 && ![standard objectForKey: @"b"] && ![standard objectForKey: @"c"]);
        CHECK([[standard volatileDomainForName: NSRegistrationDomain] isEqual: @{ @"a": @5 }]);
        [standard removeVolatileDomainForName: NSRegistrationDomain];
        CHECK([suite integerForKey: @"a"] == 5);

        // a domain of its own is not searched
        [standard setVolatileDomain: @{ @"k": @1 } forName: @"custom"];
        CHECK([[suite volatileDomainForName: @"custom"] isEqual: @{ @"k": @1 }] && ![suite objectForKey: @"k"]);
        CHECK([[suite volatileDomainNames] containsObject: @"custom"]);
        [suite removeVolatileDomainForName: @"custom"];
        CHECK([[standard volatileDomainForName: @"custom"] isEqual: @{}]);
        CHECK(![[standard volatileDomainNames] containsObject: @"custom"]);

        // arguments win
        [suite setVolatileDomain: @{ @"a": @"argument" } forName: NSArgumentDomain];
        CHECK([[standard objectForKey: @"a"] isEqual: @"argument"]);
        [standard removeVolatileDomainForName: NSArgumentDomain];
        CHECK([[standard objectForKey: @"a"] isEqual: @"argument"]);

        CHECK(raises(^{ [standard registerDefaults: @{ @"n": [NSNull null] }]; }));
        CHECK(raises(^{ [standard setVolatileDomain: @{ @"n": [[NSObject new] autorelease] } forName: @"custom"]; }));
        CHECK(![standard objectForKey: @"n"]);
        id none = nil;
        [standard registerDefaults: none];
        CHECK([[standard volatileDomainForName: NSRegistrationDomain] isEqual: @{ @"a": @5 }]);

        puts(failures ? "FAILED" : "PASS");
    }
    return failures != 0;
}
