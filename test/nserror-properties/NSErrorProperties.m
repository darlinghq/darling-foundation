// NSError's accessors are declared as properties, as documented
// (https://developer.apple.com/documentation/foundation/nserror).
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <string.h>

// @dynamic compiles only for a declared property, so this fails to build if
// one of these is declared as a method.
@interface PropertyProbeError : NSError
@end
@implementation PropertyProbeError
@dynamic domain, code, userInfo, localizedDescription, localizedFailureReason,
    localizedRecoverySuggestion, localizedRecoveryOptions, recoveryAttempter, helpAnchor;
@end

static int failures;
static void expect(BOOL ok, const char *label)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        // Readonly (R), plus C for copy. clang records no flag for a readonly
        // strong property, as recoveryAttempter is.
        const char *const expected[][2] = {
            { "domain", "R,C" }, { "code", "R" }, { "userInfo", "R,C" },
            { "localizedDescription", "R,C" }, { "localizedFailureReason", "R,C" },
            { "localizedRecoverySuggestion", "R,C" }, { "localizedRecoveryOptions", "R,C" },
            { "recoveryAttempter", "R" }, { "helpAnchor", "R,C" },
        };
        for (size_t i = 0; i < sizeof(expected) / sizeof(expected[0]); i++) {
            objc_property_t property = class_getProperty([NSError class], expected[i][0]);
            const char *attributes = property ? property_getAttributes(property) : "";
            const char *comma = strchr(attributes, ',');
            expect(comma && strcmp(comma + 1, expected[i][1]) == 0, expected[i][0]);
        }

        NSError *error = [NSError errorWithDomain:@"d" code:7 userInfo:@{NSHelpAnchorErrorKey: @"a"}];
        expect([error.domain isEqual:@"d"] && [error domain] == error.domain, "domain value");
        expect(error.code == 7 && [error code] == 7, "code value");
        expect([error.helpAnchor isEqual:@"a"] && error.localizedFailureReason == nil, "user info values");
    }
    return failures != 0;
}
