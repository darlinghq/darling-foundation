// Copyright (C) 2026 Lubos Dolezel
//
// The localized description, failure reason and recovery suggestion of NSError for NSCocoaErrorDomain codes and
// a few codes of NSPOSIXErrorDomain, NSOSStatusErrorDomain, NSMachErrorDomain and NSURLErrorDomain, with and
// without NSFilePathErrorKey, NSURLErrorKey, NSStringEncodingErrorKey, NSUnderlyingErrorKey,
// NSLocalizedDescriptionKey and NSLocalizedFailureReasonErrorKey in the userInfo.
//
// The expected strings are black-box observations of macOS 10.14.4 (x86_64 and i386, identical) made with
// mac-probes/cocoa-error-descriptions/cocoa-errors.m (results.10.14.4-*.txt there); macOS 26.7.3 gives the same
// strings except for a recovery suggestion of code 4354 (spelled "iCloud settings"), and has one more code, 4102.
// Following the older system, Mojave's strings are the contract here. A variant that is not listed for a code gives
// what the code gives without userInfo (for the NSUserStringVariant ones: with the same path or none; uv-* are
// mac-probes/cocoa-error-descriptions/uv.*.txt). {VOLUME} stands for the name of the volume that holds /tmp, which the
// text of a few codes names. Runs in the guest without a window server.
#import <Foundation/Foundation.h>
#include <stdio.h>

typedef struct {
    NSString *domain;
    long code;
    NSString *variant;
    NSString *description, *reason, *suggestion; // nil: the property is nil
} Row;

static const Row rows[] = {
    {@"NSCocoaErrorDomain", 4, @"none", @"The file doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path", @"The file \u201cexample.txt\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"url", @"The file \u201cexample.txt\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path+url", @"The file \u201cexample.txt\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path-rel", @"The file \u201cexample.txt\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path-dir", @"The file \u201csome folder\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"url-dir", @"The file \u201csome folder\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"url-http", @"The file \u201cpage.html\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path+underlying", @"The file \u201cexample.txt\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"description-key", @"Given description", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"reason-key", @"The file doesn\u2019t exist.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 4, @"path-empty", @"The file \u201c\u201d doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 255, @"none", @"The file couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"description-key", @"Given description", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"reason-key", @"The file couldn\u2019t be locked.", @"Given reason.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 255, @"path-empty", @"The file \u201c\u201d couldn\u2019t be locked.", @"The file couldn\u2019t be locked.", @"The file might already be locked, or you may not have permission to lock it."},
    {@"NSCocoaErrorDomain", 256, @"none", @"The file couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 256, @"reason-key", @"The file couldn\u2019t be opened.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 256, @"path-empty", @"The file \u201c\u201d couldn\u2019t be opened.", NULL, NULL},
    {@"NSCocoaErrorDomain", 257, @"none", @"The file couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"description-key", @"Given description", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"reason-key", @"The file couldn\u2019t be opened because you don\u2019t have permission to view it.", @"Given reason.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 257, @"path-empty", @"The file \u201c\u201d couldn\u2019t be opened because you don\u2019t have permission to view it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 258, @"none", @"The file name is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path", @"The item couldn\u2019t be opened because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"url", @"The item couldn\u2019t be opened because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path+url", @"The item couldn\u2019t be opened because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path-rel", @"The item couldn\u2019t be opened because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path-dir", @"The item couldn\u2019t be opened because the file name \u201csome folder\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"url-dir", @"The item couldn\u2019t be opened because the file name \u201csome folder\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path-ext-hidden", @"The item couldn\u2019t be opened because the file name \u201carchive.tar.gz\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"url-http", @"The item couldn\u2019t be opened because the file name \u201cpage.html\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path+underlying", @"The item couldn\u2019t be opened because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"description-key", @"Given description", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 258, @"reason-key", @"The file name is invalid.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 258, @"path-empty", @"The item couldn\u2019t be opened because the file name \u201c\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 259, @"none", @"The file couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"description-key", @"Given description", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"reason-key", @"The file couldn\u2019t be opened because it isn\u2019t in the correct format.", @"Given reason.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 259, @"path-empty", @"The file \u201c\u201d couldn\u2019t be opened because it isn\u2019t in the correct format.", @"The file isn\u2019t in the correct format.", @"The file might be corrupted, truncated, or in an unexpected format."},
    {@"NSCocoaErrorDomain", 260, @"none", @"The file couldn\u2019t be opened because it doesn\u2019t exist.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"description-key", @"Given description", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"reason-key", @"The file couldn\u2019t be opened because it doesn\u2019t exist.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 260, @"path-empty", @"The file \u201c\u201d couldn\u2019t be opened because there is no such file.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Folder-arr", @"The folder doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Folder-arr-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Folder-str-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Remove-arr-path", @"\u201cexample.txt\u201d couldn\u2019t be removed.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Remove-str-path", @"\u201cexample.txt\u201d couldn\u2019t be removed.", @"The file doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 4, @"uv-Move-Folder-arr-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"uv-Folder-arr", @"The file couldn\u2019t be opened because it doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"uv-Folder-arr-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"uv-Folder-str-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
    {@"NSCocoaErrorDomain", 260, @"uv-Move-Folder-arr-path", @"The folder \u201cexample.txt\u201d doesn\u2019t exist.", @"The folder doesn\u2019t exist.", NULL},
};

static NSDictionary *userInfoFor(NSString *variant) {
    NSString *path = @"/tmp/some folder/example.txt";
    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *under = [NSError errorWithDomain:NSPOSIXErrorDomain code:2 userInfo:nil];
    if ([variant isEqual:@"none"]) return nil;
    if ([variant isEqual:@"path"]) return @{NSFilePathErrorKey: path};
    if ([variant isEqual:@"url"]) return @{NSURLErrorKey: url};
    if ([variant isEqual:@"path+url"]) return @{NSFilePathErrorKey: path, NSURLErrorKey: url};
    if ([variant isEqual:@"encoding"]) return @{NSStringEncodingErrorKey: @(NSUTF8StringEncoding)};
    if ([variant isEqual:@"underlying"]) return @{NSUnderlyingErrorKey: under};
    if ([variant isEqual:@"path+underlying"]) return @{NSFilePathErrorKey: path, NSUnderlyingErrorKey: under};
    if ([variant isEqual:@"description-key"]) return @{NSLocalizedDescriptionKey: @"Given description"};
    if ([variant isEqual:@"reason-key"]) return @{NSLocalizedFailureReasonErrorKey: @"Given reason."};
    if ([variant isEqual:@"url-http"]) return @{NSURLErrorKey: [NSURL URLWithString:@"http://example.com/dir/page.html"]};
    if ([variant isEqual:@"path-rel"]) return @{NSFilePathErrorKey: @"example.txt"};
    if ([variant isEqual:@"path-dir"]) return @{NSFilePathErrorKey: @"/tmp/some folder/"};
    if ([variant isEqual:@"path-empty"]) return @{NSFilePathErrorKey: @""};
    if ([variant isEqual:@"url-dir"]) return @{NSURLErrorKey: [NSURL fileURLWithPath:@"/tmp/some folder" isDirectory:YES]};
    if ([variant isEqual:@"path-ext-hidden"]) return @{NSFilePathErrorKey: @"/tmp/archive.tar.gz"};
    if ([variant isEqual:@"validation-key"]) return @{@"NSValidationKey": @"name", @"NSValidationValue": @"v"};
    // uv-<variant>-<arr|str>[-path]: NSUserStringVariant as an array or a string, with or without the path
    if ([variant hasPrefix:@"uv-"]) {
        BOOL withPath = [variant hasSuffix:@"-path"];
        NSString *rest = [variant substringFromIndex:3];
        id value;
        if ([rest hasPrefix:@"Move-Folder-arr"]) value = @[@"Move", @"Folder"];
        else if ([rest hasPrefix:@"empty-arr"]) value = @[];
        else {
            NSArray *parts = [rest componentsSeparatedByString:@"-"];
            value = [parts[1] isEqual:@"arr"] ? @[parts[0]] : parts[0];
        }
        NSMutableDictionary *ui = [NSMutableDictionary dictionaryWithObject:value forKey:@"NSUserStringVariant"];
        if (withPath) ui[NSFilePathErrorKey] = path;
        return ui;
    }
    return nil;
}

int main(void) {
    int failures = 0, checks = 0;
    @autoreleasepool {
        id volumeName = nil;
        [[NSURL fileURLWithPath:@"/tmp" isDirectory:YES] getResourceValue:&volumeName forKey:NSURLVolumeNameKey error:NULL];
        NSString *volume = [volumeName isKindOfClass:[NSString class]] ? volumeName : @"";
        NSArray *variants = @[@"none", @"path", @"url", @"path+url", @"path-rel", @"path-dir", @"url-dir", @"path-ext-hidden", @"url-http",
                              @"encoding", @"underlying", @"path+underlying", @"description-key", @"reason-key", @"path-empty", @"validation-key",
                              @"uv-Folder-arr", @"uv-Folder-arr-path", @"uv-Folder-str-path", @"uv-Copy-arr-path", @"uv-Move-arr-path", @"uv-Link-arr-path",
                              @"uv-Remove-arr", @"uv-Remove-arr-path", @"uv-Remove-str-path", @"uv-Other-arr-path", @"uv-Move-Folder-arr-path", @"uv-empty-arr-path"];
        NSMutableOrderedSet *keys = [NSMutableOrderedSet orderedSet];
        for (size_t i = 0; i < sizeof rows / sizeof rows[0]; i++)
            [keys addObject:[NSString stringWithFormat:@"%@ %ld", rows[i].domain, rows[i].code]];
        for (NSString *key in keys) {
            NSArray *parts = [key componentsSeparatedByString:@" "];
            NSString *domain = parts[0];
            long code = [parts[1] longLongValue];
            const Row *none = NULL;
            for (size_t i = 0; i < sizeof rows / sizeof rows[0]; i++)
                if ([rows[i].domain isEqual:domain] && rows[i].code == code && [rows[i].variant isEqual:@"none"]) none = &rows[i];
            for (NSString *variant in variants) {
                // a variant that is not listed gives what the code gives without it (for the NSUserStringVariant ones, with
                // the same path or none)
                const Row *expected = none;
                if ([variant hasPrefix:@"uv-"] && [variant hasSuffix:@"-path"])
                    for (size_t i = 0; i < sizeof rows / sizeof rows[0]; i++)
                        if ([rows[i].domain isEqual:domain] && rows[i].code == code && [rows[i].variant isEqual:@"path"]) expected = &rows[i];
                for (size_t i = 0; i < sizeof rows / sizeof rows[0]; i++)
                    if ([rows[i].domain isEqual:domain] && rows[i].code == code && [rows[i].variant isEqual:variant]) expected = &rows[i];
                NSError *e = [NSError errorWithDomain:domain code:code userInfo:userInfoFor(variant)];
                NSString *got[3] = { [e localizedDescription], [e localizedFailureReason], [e localizedRecoverySuggestion] };
                NSString *want[3] = { expected->description, expected->reason, expected->suggestion };
                const char *names[3] = { "description", "failure reason", "recovery suggestion" };
                for (int p = 0; p < 3; p++) {
                    NSString *w = want[p] ? [want[p] stringByReplacingOccurrencesOfString:@"{VOLUME}" withString:volume] : nil;
                    checks++;
                    if (!(w == nil ? got[p] == nil : [w isEqual:got[p]])) {
                        failures++;
                        if (failures <= 40)
                            printf("FAIL %s %ld %s %s: got \"%s\", expected \"%s\"\n", [domain UTF8String], code, [variant UTF8String], names[p],
                                   got[p] ? [got[p] UTF8String] : "(nil)", w ? [w UTF8String] : "(nil)");
                    }
                }
            }
        }
    }
    printf("%d checks, %d failures\n", checks, failures);
    printf(failures ? "FAIL\n" : "PASS\n");
    return failures != 0;
}
