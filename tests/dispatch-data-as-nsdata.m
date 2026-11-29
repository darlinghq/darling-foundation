// SPDX-License-Identifier: MIT
// Guest test: a dispatch_data_t can be used as an NSData, as Apple documents and as Microsoft
// Word's WebSocket code does by copying one. No ARC.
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
