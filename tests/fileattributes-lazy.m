// CFLAGS: -framework Foundation
/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Verifies lazy NSFileAttributes dictionary materialization and key lookups.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static int failures;

static void check_result(const char *label, BOOL ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"fileattrs-lazy-%d", getpid()]];
        NSError *err = nil;
        check_result("create temp dir", [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&err]);

        NSDictionary *attrs = [fm attributesOfItemAtPath:dir error:&err];
        check_result("attrs not nil", attrs != nil && err == nil);
        check_result("fileType getter", [[attrs fileType] isEqualToString:NSFileTypeDirectory]);
        check_result("fileModificationDate getter", [attrs fileModificationDate] != nil);
        check_result("objectForKey constant", [[attrs objectForKey:NSFileType] isEqualToString:NSFileTypeDirectory]);
        check_result("objectForKey matches fileModificationDate", [[attrs objectForKey:NSFileModificationDate] isEqual:[attrs fileModificationDate]]);
        check_result("objectForKey matches fileSize", [[attrs objectForKey:NSFileSize] unsignedLongLongValue] == [attrs fileSize]);
        check_result("objectForKey matches filePosixPermissions", [[attrs objectForKey:NSFilePosixPermissions] unsignedIntegerValue] == [attrs filePosixPermissions]);

        NSString *copiedKey = [NSString stringWithFormat:@"%s", "NSFileSize"];
        check_result("objectForKey copied string", [[attrs objectForKey:copiedKey] unsignedLongLongValue] == [attrs fileSize]);
        check_result("objectForKey unknown", [attrs objectForKey:@"NoSuchKey"] == nil);
        check_result("objectForKey nil", [attrs objectForKey:nil] == nil);

        NSMutableDictionary *plain = [NSMutableDictionary dictionary];
        for (id key in [attrs keyEnumerator]) {
            [plain setObject:[attrs objectForKey:key] forKey:key];
        }
        check_result("post-materialization objectForKey fileType", [[attrs objectForKey:NSFileType] isEqualToString:NSFileTypeDirectory]);
        check_result("post-materialization owner name matches", ([attrs objectForKey:NSFileOwnerAccountName] == nil && [attrs fileOwnerAccountName] == nil) || [[attrs objectForKey:NSFileOwnerAccountName] isEqualToString:[attrs fileOwnerAccountName]]);
        check_result("count matches enumerated keys", [attrs count] == [plain count] && [attrs count] >= 10);
        check_result("isEqual plain dictionary", [attrs isEqual:plain]);
        check_result("hash matches plain dictionary", [attrs hash] == [plain hash]);

        [fm removeItemAtPath:dir error:nil];
    }
    return failures ? 1 : 0;
}
