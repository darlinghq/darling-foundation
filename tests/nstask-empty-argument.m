// CFLAGS: -framework Foundation
// Copyright (C) 2026 Lubos Dolezel
//
// An empty string given to NSTask as an argument reaches the program as an empty argument, between the others.
//
// Prints PASS or FAIL lines, then ALL PASSED or FAILED n.
#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void)
{
    int failures = 0;
    @autoreleasepool {
        NSPipe *output = [NSPipe pipe];
        NSTask *task = [[[NSTask alloc] init] autorelease];
        task.launchPath = @"/bin/sh";
        task.arguments = [NSArray arrayWithObjects:@"-c", @"printf '%s:' \"$#\" \"$@\"", @"sh", @"", @"a b", @"", nil];
        task.standardOutput = output;
        NSString *got = nil;
        @try {
            NSError *error = nil;
            if ([task launchAndReturnError:&error]) {
                NSData *data = [[output fileHandleForReading] readDataToEndOfFile];
                got = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
                [task waitUntilExit];
            }
        } @catch (NSException *exception) {
            got = [exception reason];
        }
        BOOL ok = [got isEqual:@"3::a b::"];
        printf("%s empty arguments (%s)\n", ok ? "PASS" : "FAIL", [got UTF8String] ?: "not launched");
        if (!ok)
            failures++;
    }
    if (failures)
        printf("FAILED %d\n", failures);
    else
        printf("ALL PASSED\n");
    return failures != 0;
}
