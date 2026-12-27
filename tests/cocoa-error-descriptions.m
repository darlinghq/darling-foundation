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
    {@"NSCocoaErrorDomain", 261, @"none", @"The file couldn\u2019t be opened using the specified text encoding.", @"The specified text encoding isn\u2019t applicable.", @"The file may have been saved using a different text encoding, or it may not be a text file."},
    {@"NSCocoaErrorDomain", 261, @"encoding", @"The file couldn\u2019t be opened using text encoding Unicode (UTF-8).", @"Text encoding Unicode (UTF-8) isn\u2019t applicable.", @"The file may have been saved using a different text encoding, or it may not be a text file."},
    {@"NSCocoaErrorDomain", 261, @"description-key", @"Given description", @"The specified text encoding isn\u2019t applicable.", @"The file may have been saved using a different text encoding, or it may not be a text file."},
    {@"NSCocoaErrorDomain", 261, @"reason-key", @"The file couldn\u2019t be opened using the specified text encoding.", @"Given reason.", @"The file may have been saved using a different text encoding, or it may not be a text file."},
    {@"NSCocoaErrorDomain", 262, @"none", @"The file couldn\u2019t be opened because the specified URL type isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened because URL type http isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"description-key", @"Given description", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 262, @"reason-key", @"The file couldn\u2019t be opened because the specified URL type isn\u2019t supported.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 263, @"none", @"The item couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path", @"The item \u201cexample.txt\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"url", @"The item \u201cexample.txt\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path+url", @"The item \u201cexample.txt\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path-rel", @"The item \u201cexample.txt\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path-dir", @"The item \u201csome folder\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"url-dir", @"The item \u201csome folder\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path-ext-hidden", @"The item \u201carchive.tar.gz\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"url-http", @"The item \u201cpage.html\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path+underlying", @"The item \u201cexample.txt\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"description-key", @"Given description", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 263, @"reason-key", @"The item couldn\u2019t be opened because it is too large.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 263, @"path-empty", @"The item \u201c\u201d couldn\u2019t be opened because it is too large.", @"The item is too large.", NULL},
    {@"NSCocoaErrorDomain", 264, @"none", @"The file couldn\u2019t be opened because the text encoding of the contents couldn\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"description-key", @"Given description", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"reason-key", @"The file couldn\u2019t be opened because the text encoding of the contents couldn\u2019t be determined.", @"Given reason.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 264, @"path-empty", @"The file \u201c\u201d couldn\u2019t be opened because the text encoding of its contents can\u2019t be determined.", @"The text encoding of the contents couldn\u2019t be determined.", @"You may be able to open the file by specifying a text encoding."},
    {@"NSCocoaErrorDomain", 265, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 265.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 265, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 265, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 266, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 266.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 266, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 266, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 512, @"none", @"The file couldn\u2019t be saved.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be saved.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be saved in the folder \u201cdir\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"reason-key", @"The file couldn\u2019t be saved.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 512, @"path-empty", @"The file \u201c\u201d couldn\u2019t be saved.", NULL, NULL},
    {@"NSCocoaErrorDomain", 513, @"none", @"The file couldn\u2019t be saved because you don\u2019t have permission.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path", @"You don\u2019t have permission to save the file \u201cexample.txt\u201d in the folder \u201csome folder\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"url", @"You don\u2019t have permission to save the file \u201cexample.txt\u201d in the folder \u201csome folder\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path+url", @"You don\u2019t have permission to save the file \u201cexample.txt\u201d in the folder \u201csome folder\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path-rel", @"You don\u2019t have permission to save the file \u201cexample.txt\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path-dir", @"You don\u2019t have permission to save the file \u201csome folder\u201d in the folder \u201ctmp\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"url-dir", @"You don\u2019t have permission to save the file \u201csome folder\u201d in the folder \u201ctmp\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path-ext-hidden", @"You don\u2019t have permission to save the file \u201carchive.tar.gz\u201d in the folder \u201ctmp\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"url-http", @"You don\u2019t have permission to save the file \u201cpage.html\u201d in the folder \u201cdir\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path+underlying", @"You don\u2019t have permission to save the file \u201cexample.txt\u201d in the folder \u201csome folder\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"description-key", @"Given description", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"reason-key", @"The file couldn\u2019t be saved because you don\u2019t have permission.", @"Given reason.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"path-empty", @"You don\u2019t have permission to save the file \u201c\u201d.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 514, @"none", @"The item couldn\u2019t be saved because the file name is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path", @"The item couldn\u2019t be saved because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"url", @"The item couldn\u2019t be saved because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path+url", @"The item couldn\u2019t be saved because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path-rel", @"The item couldn\u2019t be saved because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path-dir", @"The item couldn\u2019t be saved because the file name \u201csome folder\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"url-dir", @"The item couldn\u2019t be saved because the file name \u201csome folder\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path-ext-hidden", @"The item couldn\u2019t be saved because the file name \u201carchive.tar.gz\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"url-http", @"The item couldn\u2019t be saved because the file name \u201cpage.html\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path+underlying", @"The item couldn\u2019t be saved because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"description-key", @"Given description", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"reason-key", @"The item couldn\u2019t be saved because the file name is invalid.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 514, @"path-empty", @"The item couldn\u2019t be saved because the file name \u201c\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 515, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 515.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 515, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 515, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 516, @"none", @"The file couldn\u2019t be saved because a file with the same name already exists.", @"A file with the same name already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d because a file with the same name already exists.", @"A file with the name \u201cexample.txt\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d because a file with the same name already exists.", @"A file with the name \u201cexample.txt\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d because a file with the same name already exists.", @"A file with the name \u201cexample.txt\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path-rel", @"The file \u201cexample.txt\u201d couldn\u2019t be saved because a file with the same name already exists.", @"A file with the name \u201cexample.txt\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path-dir", @"The file \u201csome folder\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d because a file with the same name already exists.", @"A file with the name \u201csome folder\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d because a file with the same name already exists.", @"A file with the name \u201csome folder\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path-ext-hidden", @"The file \u201carchive.tar.gz\u201d couldn\u2019t be saved in the folder \u201ctmp\u201d because a file with the same name already exists.", @"A file with the name \u201carchive.tar.gz\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be saved in the folder \u201cdir\u201d because a file with the same name already exists.", @"A file with the name \u201cpage.html\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path+underlying", @"The file \u201cexample.txt\u201d couldn\u2019t be saved in the folder \u201csome folder\u201d because a file with the same name already exists.", @"A file with the name \u201cexample.txt\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"description-key", @"Given description", @"A file with the same name already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"reason-key", @"The file couldn\u2019t be saved because a file with the same name already exists.", @"Given reason.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 516, @"path-empty", @"The file \u201c\u201d couldn\u2019t be saved because a file with the same name already exists.", @"A file with the name \u201c\u201d already exists.", @"To save the file, either provide a different name, or move aside or delete the existing file, and try again."},
    {@"NSCocoaErrorDomain", 517, @"none", @"The file couldn\u2019t be saved using the specified text encoding.", @"The specified text encoding isn\u2019t applicable.", @"If possible, select a different text encoding."},
    {@"NSCocoaErrorDomain", 517, @"encoding", @"The file couldn\u2019t be saved using text encoding Unicode (UTF-8).", @"Text encoding Unicode (UTF-8) isn\u2019t applicable.", @"If possible, select a different text encoding."},
    {@"NSCocoaErrorDomain", 517, @"description-key", @"Given description", @"The specified text encoding isn\u2019t applicable.", @"If possible, select a different text encoding."},
    {@"NSCocoaErrorDomain", 517, @"reason-key", @"The file couldn\u2019t be saved using the specified text encoding.", @"Given reason.", @"If possible, select a different text encoding."},
    {@"NSCocoaErrorDomain", 518, @"none", @"The file couldn\u2019t be saved because the specified URL type isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"path+url", @"The file \u201cexample.txt\u201d couldn\u2019t be saved because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"url-dir", @"The file \u201csome folder\u201d couldn\u2019t be saved because URL type file isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"url-http", @"The file \u201cpage.html\u201d couldn\u2019t be saved because URL type http isn\u2019t supported.", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"description-key", @"Given description", @"The specified URL type isn\u2019t supported.", NULL},
    {@"NSCocoaErrorDomain", 518, @"reason-key", @"The file couldn\u2019t be saved because the specified URL type isn\u2019t supported.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 519, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 519.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 519, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 519, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 520, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 520.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 520, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 520, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 522, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 522.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 522, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 522, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 640, @"none", @"The file couldn\u2019t be saved because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path", @"You can\u2019t save the file \u201cexample.txt\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"url", @"You can\u2019t save the file \u201cexample.txt\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path+url", @"You can\u2019t save the file \u201cexample.txt\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path-rel", @"You can\u2019t save the file \u201cexample.txt\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path-dir", @"You can\u2019t save the file \u201csome folder\u201d because the volume \u201c{VOLUME}\u201d is out of space.", @"The volume \u201c{VOLUME}\u201d is out of space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"url-dir", @"You can\u2019t save the file \u201csome folder\u201d because the volume \u201c{VOLUME}\u201d is out of space.", @"The volume \u201c{VOLUME}\u201d is out of space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path-ext-hidden", @"You can\u2019t save the file \u201carchive.tar.gz\u201d because the volume \u201c{VOLUME}\u201d is out of space.", @"The volume \u201c{VOLUME}\u201d is out of space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"url-http", @"You can\u2019t save the file \u201cpage.html\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path+underlying", @"You can\u2019t save the file \u201cexample.txt\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"description-key", @"Given description", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"reason-key", @"The file couldn\u2019t be saved because there isn\u2019t enough space.", @"Given reason.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 640, @"path-empty", @"You can\u2019t save the file \u201c\u201d because there isn\u2019t enough space.", @"There isn\u2019t enough space.", @"Remove some files from the volume, and then try again."},
    {@"NSCocoaErrorDomain", 642, @"none", @"The file couldn\u2019t be saved because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path", @"You can\u2019t save the file \u201cexample.txt\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"url", @"You can\u2019t save the file \u201cexample.txt\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path+url", @"You can\u2019t save the file \u201cexample.txt\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path-rel", @"You can\u2019t save the file \u201cexample.txt\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path-dir", @"You can\u2019t save the file \u201csome folder\u201d because the volume \u201c{VOLUME}\u201d is read only.", @"The volume \u201c{VOLUME}\u201d is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"url-dir", @"You can\u2019t save the file \u201csome folder\u201d because the volume \u201c{VOLUME}\u201d is read only.", @"The volume \u201c{VOLUME}\u201d is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path-ext-hidden", @"You can\u2019t save the file \u201carchive.tar.gz\u201d because the volume \u201c{VOLUME}\u201d is read only.", @"The volume \u201c{VOLUME}\u201d is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"url-http", @"You can\u2019t save the file \u201cpage.html\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path+underlying", @"You can\u2019t save the file \u201cexample.txt\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"description-key", @"Given description", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"reason-key", @"The file couldn\u2019t be saved because the volume is read only.", @"Given reason.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 642, @"path-empty", @"You can\u2019t save the file \u201c\u201d because the volume is read only.", @"The volume is read only.", @"Try saving the file to another volume."},
    {@"NSCocoaErrorDomain", 660, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 660.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 660, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 660, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 662, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 662.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 662, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 662, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 768, @"none", @"The disk could not be ejected because it is in use.", NULL, NULL},
    {@"NSCocoaErrorDomain", 768, @"path-dir", @"The disk \u201c{VOLUME}\u201d could not be ejected because it is in use.", NULL, NULL},
    {@"NSCocoaErrorDomain", 768, @"url-dir", @"The disk \u201c{VOLUME}\u201d could not be ejected because it is in use.", NULL, NULL},
    {@"NSCocoaErrorDomain", 768, @"path-ext-hidden", @"The disk \u201c{VOLUME}\u201d could not be ejected because it is in use.", NULL, NULL},
    {@"NSCocoaErrorDomain", 768, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 768, @"reason-key", @"The disk could not be ejected because it is in use.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 769, @"none", @"The disk could not be ejected.", NULL, NULL},
    {@"NSCocoaErrorDomain", 769, @"path-dir", @"The disk \u201c{VOLUME}\u201d could not be ejected.", NULL, NULL},
    {@"NSCocoaErrorDomain", 769, @"url-dir", @"The disk \u201c{VOLUME}\u201d could not be ejected.", NULL, NULL},
    {@"NSCocoaErrorDomain", 769, @"path-ext-hidden", @"The disk \u201c{VOLUME}\u201d could not be ejected.", NULL, NULL},
    {@"NSCocoaErrorDomain", 769, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 769, @"reason-key", @"The disk could not be ejected.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1024, @"none", @"The value is invalid.", @"The value is invalid.", @"Please provide a valid value."},
    {@"NSCocoaErrorDomain", 1024, @"description-key", @"Given description", @"The value is invalid.", @"Please provide a valid value."},
    {@"NSCocoaErrorDomain", 1024, @"reason-key", @"The value is invalid.", @"Given reason.", @"Please provide a valid value."},
    {@"NSCocoaErrorDomain", 1025, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 1025.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 1025, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1025, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1026, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 1026.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 1026, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1026, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1080, @"none", @"The operation couldn\u2019t be completed. (Cocoa error 1080.)", NULL, NULL},
    {@"NSCocoaErrorDomain", 1080, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1080, @"reason-key", @"The operation couldn\u2019t be completed. Given reason.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1550, @"none", @"%{PROPERTY}@ is not valid.", NULL, NULL},
    {@"NSCocoaErrorDomain", 1550, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1550, @"reason-key", @"%{PROPERTY}@ is not valid.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1551, @"none", @"One or more constraints were violated.", NULL, NULL},
    {@"NSCocoaErrorDomain", 1551, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1551, @"reason-key", @"One or more constraints were violated.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1560, @"none", @"Multiple validation errors occurred.", NULL, NULL},
    {@"NSCocoaErrorDomain", 1560, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1560, @"reason-key", @"Multiple validation errors occurred.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1570, @"none", @"%{PROPERTY}@ is a required value.", NULL, NULL},
    {@"NSCocoaErrorDomain", 1570, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1570, @"reason-key", @"%{PROPERTY}@ is a required value.", @"Given reason.", NULL},
    {@"NSCocoaErrorDomain", 1580, @"none", @"Too few items in %{PROPERTY}@.", NULL, NULL},
    {@"NSCocoaErrorDomain", 1580, @"description-key", @"Given description", NULL, NULL},
    {@"NSCocoaErrorDomain", 1580, @"reason-key", @"Too few items in %{PROPERTY}@.", @"Given reason.", NULL},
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
    {@"NSCocoaErrorDomain", 512, @"uv-Remove-arr-path", @"\u201cexample.txt\u201d couldn\u2019t be removed.", NULL, NULL},
    {@"NSCocoaErrorDomain", 512, @"uv-Remove-str-path", @"\u201cexample.txt\u201d couldn\u2019t be removed.", NULL, NULL},
    {@"NSCocoaErrorDomain", 513, @"uv-Remove-arr-path", @"\u201cexample.txt\u201d couldn\u2019t be removed because you don\u2019t have permission to access it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 513, @"uv-Remove-str-path", @"\u201cexample.txt\u201d couldn\u2019t be removed because you don\u2019t have permission to access it.", @"You don\u2019t have permission.", @"To view or change permissions, select the item in the Finder and choose File > Get Info."},
    {@"NSCocoaErrorDomain", 514, @"uv-Remove-arr-path", @"The item couldn\u2019t be removed because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
    {@"NSCocoaErrorDomain", 514, @"uv-Remove-str-path", @"The item couldn\u2019t be removed because the file name \u201cexample.txt\u201d is invalid.", @"The file name is invalid.", NULL},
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
