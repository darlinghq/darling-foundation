// SPDX-License-Identifier: MIT
// Guest test: a dispatch_data_t can be used as an NSData (a copy, an equality test and a subdata range
// work on it), as on macOS 26.7.3 and 10.14.4 (x86_64). No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

int main(void)
{
#ifdef __i386__
    // 32-bit macOS (10.14.4) does not give dispatch data the NSData methods either; the class is 64-bit only.
    puts("SKIP: 64-bit only");
    return 0;
#endif
    @autoreleasepool {
        dispatch_data_t first = dispatch_data_create("abc", 3, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
        dispatch_data_t second = dispatch_data_create("def", 3, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
        NSData *joined = (NSData *)dispatch_data_create_concat(first, second);

        report("dispatch data is an NSData", [joined isKindOfClass:[NSData class]]);

        NSData *copy = [joined copy];
        report("a copy has the same bytes", [copy length] == 6 && memcmp([copy bytes], "abcdef", 6) == 0);
        report("it equals an NSData with the same bytes", [joined isEqual:[NSData dataWithBytes:"abcdef" length:6]]);

        NSData *middle = [joined subdataWithRange:NSMakeRange(2, 2)];
        report("a subrange spans both regions", [middle length] == 2 && memcmp([middle bytes], "cd", 2) == 0);

        [copy release];
        dispatch_release((dispatch_object_t)joined);
        dispatch_release(first);
        dispatch_release(second);
    }
    return failures ? 1 : 0;
}
