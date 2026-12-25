// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: NSJSONSerialization accepts one comma before a closing bracket and no other stray one
// (values from macOS 26.7.3).
#import <Foundation/Foundation.h>

static int failures;

static void expect(const char *text, id expected, NSJSONReadingOptions options)
{
    NSData *data = [NSData dataWithBytes: text length: strlen(text)];
    NSError *error = nil;
    id found = [NSJSONSerialization JSONObjectWithData: data options: options error: &error];
    BOOL ok = expected != nil ? [found isEqual: expected] : found == nil && [error code] == NSPropertyListReadCorruptError;

    if (!ok) {
        printf("FAIL: %s, options %lu\n", text, (unsigned long) options);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool {
        NSJSONReadingOptions options[] = { 0, NSJSONReadingMutableContainers, NSJSONReadingAllowFragments };

        for (int i = 0; i < 3; i++) {
            expect("[1,]", @[ @1 ], options[i]);
            expect("[1 , \n]", @[ @1 ], options[i]);
            expect("{\"a\":1,}", @{ @"a": @1 }, options[i]);
            expect("{\"a\":[1,],}", @{ @"a": @[ @1 ] }, options[i]);
            expect("[{\"a\":1,},]", @[ @{ @"a": @1 } ], options[i]);
            for (const char *const *bad = (const char *const[]) { "[,]", "[,1]", "[1,,2]", "[1,,]", "{,}", "{\"a\":1,,}",
                                                                  "{\"a\":1,,\"b\":2}", "[1,", "{\"a\":1,", "[1,}",
                                                                  "{\"a\":1,]", "[1,]x", "[1],", NULL }; *bad != NULL; bad++)
                expect(*bad, nil, options[i]);
        }
    }
    puts(failures ? "FAIL" : "PASS");
    return failures != 0;
}
