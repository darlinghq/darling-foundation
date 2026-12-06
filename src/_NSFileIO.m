//
//  _NSFileIO.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "_NSFileIO.h"

#import <Foundation/FoundationErrors.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSError.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSMutableDictionary.h>
#import <fcntl.h>
#import <errno.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>
#import <stdio.h>
#import <sys/mman.h>
#import <sys/stat.h>
#import "NSErrorInternal.h"
#import "_NSFileErrors.h"

// The error of a failed read of path: an NSCocoaErrorDomain error with the path and the errno underneath, and no
// description of its own (the description comes from the code).
static NSError *NSFileReadError(int errorCode, NSString *path)
{
    return _NSFileErrorWithErrno(errorCode, path, YES, nil);
}

void *_NSReadBytesFromFile(NSString *path, NSDataReadingOptions readOptionsMask, NSUInteger *length, BOOL *vm, NSError **err)
{
    *length = 0;

    if ([path length] == 0)
    {
        if (err != NULL)
        {
            *err = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadInvalidFileNameError
                                   userInfo:[NSDictionary dictionaryWithObjects:(id[]){ path ?: @"" } forKeys:(id[]){ NSFilePathErrorKey } count:1]];
        }
        return NULL;
    }

    // Paths are used in the file system representation, which is how files are created; a file that
    // exists only under the spelling of the caller is found as a fallback (see NSFileManager.m).
    int fd = open([path fileSystemRepresentation], O_RDONLY);
    if (fd < 0 && errno == ENOENT && strcmp([path UTF8String], [path fileSystemRepresentation]) != 0)
    {
        fd = open([path UTF8String], O_RDONLY);
    }
    if (fd < 0)
    {
        if (err != NULL)
        {
            *err = NSFileReadError(errno, path);
        }
        return NULL;
    }
    struct stat statInfo;
    int result = fstat(fd, &statInfo);
    if (UNLIKELY(result != 0))
    {
        int errorCode = errno;
        close(fd);
        if (err != NULL)
        {
            *err = NSFileReadError(errorCode, path);
        }
        return NULL;
    }
    if (S_ISDIR(statInfo.st_mode))
    {
        close(fd);
        if (err != NULL)
        {
            // Reading a directory fails with the permission error, as on the original.
            *err = NSFileReadError(EACCES, path);
        }
        return NULL;
    }
    off_t len = statInfo.st_size;
    *length = len;

    if (readOptionsMask & NSDataReadingMappedIfSafe)
    {
        *vm = NO;
        void *bytes = mmap(0, len, PROT_READ, MAP_SHARED, fd, 0);
        if (bytes != MAP_FAILED)
        {
            *vm = YES;

            close(fd);
            return bytes;
        }
    }

    blksize_t preferred_block_size = statInfo.st_blksize;

    // Maybe a special file such as a file in the /proc or /sys virtual filesystems.
    // See http://unix.stackexchange.com/questions/80324/determining-if-a-file-system-object-is-a-procfs-sysfs-etc-virtual-file-which
    BOOL file_size_unknown = statInfo.st_size == 0;
    if (file_size_unknown)
    {
        // Keep reading file until EOF.
        len = preferred_block_size;
    }

    void *bytes = malloc(len);
    if (UNLIKELY(bytes == NULL))
    {
        if (err != NULL)
        {
            *err = [NSError _outOfMemoryError];
        }
        close(fd);
        return nil;
    }
    size_t offset = 0;

    while (offset < len)
    {
        size_t buffer_size = MIN(len - offset, preferred_block_size);
        ssize_t amt = read(fd, (char *)bytes + offset, buffer_size);
        if (amt < 0)
        {
            int errorCode = errno;
            free(bytes);
            bytes = NULL;
            if (err != NULL)
            {
                *err = NSFileReadError(errorCode, path);
            }
            break;
        }

        offset += amt;

        // if hit EOF, break regardless, otherwise we loop forever
        if (amt == 0)
        {
            len = offset;
            *length = len;
            bytes = reallocf(bytes, len);

            if (UNLIKELY(bytes == NULL))
            {
                if (err != NULL)
                {
                    *err = [NSError _outOfMemoryError];
                }
            }

            break;
        }

        if (file_size_unknown)
        {
            // Allocate more memory and continue reading
            len = offset + preferred_block_size;
            bytes = reallocf(bytes, len);

            if (UNLIKELY(bytes == NULL))
            {
                if (err != NULL)
                {
                    *err = [NSError _outOfMemoryError];
                }
                break;
            }
        }
    }

    close(fd);

    return bytes;
}

// rename() that fails with EEXIST instead of replacing the destination, as one step.
static int _NSRenameWithoutReplacing(const char *from, const char *to)
{
    if (renamex_np(from, to, RENAME_EXCL) != -1)
    {
        return 0;
    }
    if (errno != ENOTSUP && errno != ENOSYS)
    {
        return -1;
    }
    // No RENAME_EXCL here (a volume without it, or a libsystem_kernel without renamex_np); link() refuses an existing name just as atomically.
    if (link(from, to) == -1)
    {
        return -1;
    }
    unlink(from);
    return 0;
}

BOOL _NSWriteBytesToFile(NSData *data, id pathOrURL, NSDataWritingOptions options, NSError **errorPtr)
{
    if (![pathOrURL isNSString__])
    {
        if (![pathOrURL isFileURL])
        {
            if (errorPtr != NULL)
            {
                *errorPtr = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnsupportedSchemeError
                    userInfo:[NSDictionary dictionaryWithObjects:(id[]){ pathOrURL } forKeys:(id[]){ NSURLErrorKey } count:1]];
            }
            return NO;
        }
        pathOrURL = [pathOrURL path];
    }
    NSString *dest = pathOrURL;
    BOOL atomic = (options & NSDataWritingAtomic) != 0;
    int fd = -1;
    const char *path = NULL;
    BOOL withoutOverwriting = (options & NSDataWritingWithoutOverwriting) != 0;
    if (withoutOverwriting)
    {
        // Anything at the destination, a dangling link included, makes the write fail with EEXIST. (The
        // temporary file of an atomic write never exists, so the destination is what must not.)
        struct stat info;
        if (lstat([dest fileSystemRepresentation], &info) == 0)
        {
            if (errorPtr != NULL)
            {
                *errorPtr = _NSFileErrorWithErrno(EEXIST, dest, NO, nil);
            }
            return NO;
        }
    }
    if (atomic)
    {
        // The auxiliary file gets an unpredictable name next to the destination and is created exclusively,
        // so it can neither be an existing file or link (another process's auxiliary file included) nor be
        // guessed by a process that wants to plant one (the way mkstemp() creates its files). Its name has a
        // fixed length, not derived from the destination's, so every destination name up to NAME_MAX can be
        // written atomically.
        NSString *directory = [dest stringByDeletingLastPathComponent];
        for (int attempt = 0; attempt < 16; attempt++)
        {
            pathOrURL = [directory stringByAppendingPathComponent:[NSString stringWithFormat:@".dat%08x.tmp", arc4random()]];
            path = [pathOrURL fileSystemRepresentation];
            fd = open(path, O_WRONLY | O_CREAT | O_EXCL, 0644);
            if (fd != -1 || errno != EEXIST)
            {
                break;
            }
        }
    }
    else
    {
        path = [pathOrURL fileSystemRepresentation];
        // A file is created exclusively when it must not overwrite anything (also when the destination is
        // a dangling link).
        fd = open(path, O_WRONLY | O_CREAT | (withoutOverwriting ? O_EXCL : O_TRUNC), 0644);
    }
    if (fd == -1)
    {
        if (errorPtr != NULL)
        {
            int openErrno = errno;
            // QUIRK: creating the temporary file of an atomic write in a missing or unwritable
            // directory carries the user string variant "Folder" (a string, not an array, unlike
            // copy, move, link and remove). Not documented. Evidence: black-box observation on
            // macOS 10.14.4 and 26.7.3 (tier 2). Test: tests/nsfilemanager-cocoa-errors.m,
            // "atomic write into an unwritable folder carries the Folder variant".
            NSDictionary *extra = (atomic && (openErrno == ENOENT || openErrno == EACCES))
                ? [NSDictionary dictionaryWithObjects:(id[]){ @"Folder" } forKeys:(id[]){ @"NSUserStringVariant" } count:1] : nil;
            *errorPtr = _NSFileErrorWithErrno(openErrno, dest, NO, extra);
        }
        return NO;
    }
    uint8_t *buffer = (uint8_t *)[data bytes];
    NSUInteger remaining = [data length];
    while (remaining > 0)
    {
        ssize_t amt = write(fd, buffer, remaining);
        if (amt < 0)
        {
            if (errno == EINTR)
            {
                continue;
            }
            else
            {
                if (errorPtr != NULL)
                {
                    *errorPtr = _NSFileErrorWithErrno(errno, dest, NO, nil);
                }
            }
            close(fd);
            if (atomic)
            {
                unlink(path);
            }
            return NO;
        }
        else if (amt == 0)
        {
            break;
        }
        else
        {
            remaining -= amt;
            buffer += amt;
        }
    }
    close(fd);
    if (remaining == 0 && atomic)
    {
        const char *destPath = [dest fileSystemRepresentation];
        // The check at the top is only an early exit: another writer can create the destination before this
        // one is done, so the move itself must refuse to replace anything.
        int moved = withoutOverwriting ? _NSRenameWithoutReplacing(path, destPath) : rename(path, destPath);
        if (moved != -1)
        {
            return YES;
        }
        else
        {
            int renameErrno = errno;
            unlink(path);
            if (errorPtr != NULL)
            {
                *errorPtr = _NSFileErrorWithErrno(renameErrno, dest, NO, nil);
            }
            return NO;
        }
    }
    else
    {
        if (atomic)
        {
            unlink(path);
        }
        // the error was already set hopefully by the amout being negative.
        return remaining == 0;
    }
}
