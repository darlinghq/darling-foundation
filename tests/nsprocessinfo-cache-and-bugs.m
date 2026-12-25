// Copyright (C) 2026 Darling Team
//
// Guest test: NSProcessInfo caching, processName lock/leak fixes,
// case-insensitive operatingSystem, and safe environment/arguments handling.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
    @autoreleasepool {
        NSProcessInfo *pi = [NSProcessInfo processInfo];
        NSArray *a1 = [pi arguments];
        NSArray *a2 = [pi arguments];
        report("arguments returns cached array", a1 == a2 && [a1 count] > 0);

        NSString *origName = [[pi processName] copy];
        report("processName non-empty", [origName length] > 0);
        NSMutableString *mn = [NSMutableString stringWithString:@"CustomProcName"];
        [pi setProcessName:mn];
        [mn setString:@"Mutated"];
        report("processName respects setProcessName copy",
               [[pi processName] isEqualToString:@"CustomProcName"]);
        [pi setProcessName:nil];
        report("setProcessName:nil restores default name",
               [[pi processName] isEqualToString:origName]);
        [origName release];

        NSString *h1 = [pi hostName];
        NSString *h2 = [pi hostName];
        report("hostName cached and non-empty", h1 == h2 && [h1 length] > 0);

        report("operatingSystem matches Darwin",
               [pi operatingSystem] == NSMACHOperatingSystem);
        report("processorCount >= 1", [pi processorCount] >= 1);
        report("activeProcessorCount >= 1", [pi activeProcessorCount] >= 1);
        report("systemUptime >= 0", [pi systemUptime] >= 0.0);
        report("globallyUniqueString non-empty", [[pi globallyUniqueString] length] > 0);
        report("environment returns dictionary", [[pi environment] isKindOfClass:[NSDictionary class]]);
    }
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures != 0;
}
