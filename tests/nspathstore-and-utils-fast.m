// CFLAGS: -framework Foundation
/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Verifies NSPathStore2 lazy _components and NSPathUtilities fast paths.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void check_result(const char *label, BOOL ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        NSString *p = [@"/a/b/c/d" stringByDeletingLastPathComponent];
        check_result("delete last component", [p isEqualToString:@"/a/b/c"]);
        check_result("isEqualToString:nil is NO", ![p isEqualToString:nil]);
        NSString *emptyPS = [@"single" stringByDeletingLastPathComponent];
        check_result("empty NSPathStore2 isEqualToString:nil is NO", ![emptyPS isEqualToString:nil]);
        check_result("tilde user preserved", [[@"~alice/file.txt" stringByDeletingLastPathComponent] isEqualToString:@"~alice"]);
        check_result("lastPathComponent", [[p lastPathComponent] isEqualToString:@"c"]);
        check_result("append component", [[p stringByAppendingPathComponent:@"x//y/"] isEqualToString:@"/a/b/c/x/y"]);
        check_result("append extension", [[p stringByAppendingPathExtension:@"txt"] isEqualToString:@"/a/b/c.txt"]);
        check_result("pathComponents", [[p pathComponents] isEqualToArray:
            [NSArray arrayWithObjects:@"/", @"a", @"b", @"c", nil]]);

        check_result("empty append", [[@"" stringByAppendingPathComponent:@"/a/"] isEqualToString:@"/a"]);
        check_result("root append", [[@"/" stringByAppendingPathComponent:@"/a/"] isEqualToString:@"/a"]);
        check_result("slashes delete", [[@"///" stringByDeletingLastPathComponent] isEqualToString:@"/"]);
        check_result("empty pathComponents", [[@"" pathComponents] count] == 0);
        check_result("trailing slash pathComponents", [[@"/a/b/" pathComponents] isEqualToArray:
            [NSArray arrayWithObjects:@"/", @"a", @"b", @"/", nil]]);

        NSMutableString *longPath = [NSMutableString stringWithString:@"/"];
        for (int i = 0; i < 40; i++) [longPath appendString:@"segment1/"];
        [longPath appendString:@"file.ext"];
        check_result(">300 pathExtension", [[longPath pathExtension] isEqualToString:@"ext"]);
        check_result(">300 appendComponent", [[longPath stringByAppendingPathComponent:@"more"] hasSuffix:@"/file.ext/more"]);
        check_result(">300 deleteExtension", [[longPath stringByDeletingPathExtension] hasSuffix:@"/file"]);
        NSString *longPS = [[longPath stringByAppendingPathComponent:@"x"] stringByDeletingLastPathComponent];
        check_result(">300 NSPathStore2 equality", [longPS isEqualToString:longPath] && ![longPS isEqualToString:nil]);
        check_result(">300 NSPathStore2 appendExtension", [[longPS stringByAppendingPathExtension:@"bak"] hasSuffix:@"/file.ext.bak"]);
    }
    return failures ? 1 : 0;
}
