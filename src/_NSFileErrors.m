//
//  _NSFileErrors.m
//  Foundation
//
//  Copyright (C) 2026 Lubos Dolezel
//

#import "_NSFileErrors.h"
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSURL.h>
#import <errno.h>
#import <limits.h>
#import <stdlib.h>
#import <sys/stat.h>

NSInteger _NSFileErrorCodeForErrno(int err, BOOL reading)
{
    switch (err)
    {
        case ENOENT:
            return reading ? NSFileReadNoSuchFileError : NSFileNoSuchFileError;
        case EEXIST:
            return NSFileWriteFileExistsError;
        case EACCES:
        case EPERM:
            return reading ? NSFileReadNoPermissionError : NSFileWriteNoPermissionError;
        case ENOSPC:
            return NSFileWriteOutOfSpaceError;
        case EROFS:
            return NSFileWriteVolumeReadOnlyError;
        case ENAMETOOLONG:
            return reading ? NSFileReadUnknownError : NSFileWriteInvalidFileNameError;
        default:
            return reading ? NSFileReadUnknownError : NSFileWriteUnknownError;
    }
}

static NSError *_NSFileErrorWithLocationAndCode(NSInteger err, id location, NSInteger code, NSDictionary *extraInfo)
{
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    if (extraInfo != nil)
    {
        [info addEntriesFromDictionary:extraInfo];
    }
    if (location != nil)
    {
        NSString *key = [location isKindOfClass:[NSURL class]] ? NSURLErrorKey : NSFilePathErrorKey;
        [info setObject:location forKey:key];
    }
    [info setObject:[NSError errorWithDomain:NSPOSIXErrorDomain code:err userInfo:nil] forKey:NSUnderlyingErrorKey];
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

NSError *_NSFileErrorWithErrno(int err, NSString *path, BOOL reading, NSDictionary *extraInfo)
{
    return _NSFileErrorWithLocationAndCode(err, path, _NSFileErrorCodeForErrno(err, reading), extraInfo);
}

static NSInteger _NSFileErrorCodeForPathVariant(NSInteger err, BOOL reading)
{
    if (reading)
    {
        switch (err)
        {
            case EFBIG:
                return NSFileReadTooLargeError;
            case ENAMETOOLONG:
                return NSFileReadInvalidFileNameError;
            case ENOENT:
            case EACCES:
            case EPERM:
                return _NSFileErrorCodeForErrno((int)err, YES);
            default:
                return NSFileReadUnknownError;
        }
    }

    if (err == EDQUOT)
    {
        return NSFileWriteOutOfSpaceError;
    }
    if (err < INT_MIN || err > INT_MAX)
    {
        return NSFileWriteUnknownError;
    }
    return _NSFileErrorCodeForErrno((int)err, NO);
}

NSError *_NSErrorWithFilePathErrnoAndVariant(NSInteger err, id location, BOOL reading, NSString *variant)
{
    NSDictionary *extra = variant ? [NSDictionary dictionaryWithObject: [NSArray arrayWithObject: variant] forKey: @"NSUserStringVariant"] : nil;
    return _NSFileErrorWithLocationAndCode(err, location, _NSFileErrorCodeForPathVariant(err, reading), extra);
}

NSError *_NSFileTransferErrorWithErrno(int err, NSString *source, NSString *destination, NSString *variant, BOOL reading)
{
    NSMutableDictionary *extra = [NSMutableDictionary dictionary];
    if (source != nil)
    {
        [extra setObject:source forKey:@"NSSourceFilePathErrorKey"];
    }
    if (destination != nil)
    {
        [extra setObject:destination forKey:@"NSDestinationFilePath"];
    }
    if (variant != nil)
    {
        [extra setObject:[NSArray arrayWithObject:variant] forKey:@"NSUserStringVariant"];
    }
    return _NSFileErrorWithErrno(err, source, reading, extra);
}

NSError *_NSFileRemoveErrorWithErrno(int err, NSString *path)
{
    return _NSFileErrorWithErrno(err, path, NO, [NSDictionary dictionaryWithObjects:(id[]){ [NSArray arrayWithObjects:(id[]){ @"Remove" } count:1] } forKeys:(id[]){ @"NSUserStringVariant" } count:1]);
}

NSError *_NSFileItemReadError(int err, NSString *path)
{
    return _NSFileErrorWithErrno(err, path, YES, nil);
}

// The path with symbolic links resolved, or path when it cannot be resolved.
static NSString *_NSFileResolvedPath(NSString *path)
{
    if ([path length] == 0)
    {
        return path;
    }
    char resolved[PATH_MAX];
    if (realpath([path fileSystemRepresentation], resolved) == NULL)
    {
        return path;
    }
    return [[NSFileManager defaultManager] stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
}

NSError *_NSFileDirectoryListingError(int err, NSString *path, NSURL *url)
{
    BOOL permission = err == EACCES || err == EPERM;
    NSDictionary *folder = [NSDictionary dictionaryWithObjects:(id[]){ [NSArray arrayWithObjects:(id[]){ @"Folder" } count:1] } forKeys:(id[]){ @"NSUserStringVariant" } count:1];
    if (permission)
    {
        // The path and the URL name the directory with its symbolic links resolved.
        NSString *resolved = _NSFileResolvedPath(path);
        NSMutableDictionary *extra = [NSMutableDictionary dictionary];
        NSURL *resolvedURL = [resolved length] > 0 ? [NSURL fileURLWithPath:resolved isDirectory:NO] : nil;
        if (resolvedURL != nil)
        {
            [extra setObject:resolvedURL forKey:NSURLErrorKey];
        }
        if (url == nil)
        {
            [extra addEntriesFromDictionary:folder];
        }
        return _NSFileErrorWithErrno(err, resolved, YES, extra);
    }
    if (url != nil)
    {
        return _NSFileErrorWithErrno(err, path, YES, [NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1]);
    }
    struct stat st;
    if (err == ENOTDIR && [path length] > 0 && lstat([path fileSystemRepresentation], &st) == 0 && !S_ISLNK(st.st_mode))
    {
        // The path itself names a file.
        NSMutableDictionary *extra = [NSMutableDictionary dictionaryWithDictionary:folder];
        NSURL *fileURL = [NSURL fileURLWithPath:path isDirectory:YES];
        if (fileURL != nil)
        {
            [extra setObject:fileURL forKey:NSURLErrorKey];
        }
        return _NSFileErrorWithErrno(err, path, YES, extra);
    }
    if (err == ENOENT || err == ENOTDIR)
    {
        // A missing directory, a path below a file and a link that does not lead to a directory: the
        // underlying error is an OSStatus (fnfErr), not an errno.
        NSMutableDictionary *info = [NSMutableDictionary dictionaryWithDictionary:folder];
        // GUESS: omit NSFilePathErrorKey when path is nil (matching _NSFileErrorWithLocationAndCode)
        // instead of throwing NSInvalidArgumentException from NSMutableDictionary.
        if (path != nil)
        {
            [info setObject:path forKey:NSFilePathErrorKey];
        }
        [info setObject:[NSError errorWithDomain:NSOSStatusErrorDomain code:-43 userInfo:nil] forKey:NSUnderlyingErrorKey];
        return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError userInfo:info];
    }
    return _NSFileErrorWithErrno(err, path, YES, folder);
}
