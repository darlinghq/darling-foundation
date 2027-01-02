//
//  NSFileManager.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSLegacyIvarAccess.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#ifndef NSEC_PER_SEC
#define NSEC_PER_SEC 1000000000ull
#endif
#endif
#import <dirent.h>
#import <errno.h>
#include <pwd.h>
#import <math.h>
#import <unistd.h>
#import <stdio.h>
#import <stdlib.h>
#import <sys/param.h>
#import <sys/mount.h>
#import <sys/stat.h>
#import <sys/stdio.h> // renamex_np
#import <sys/xattr.h>
#import <fcntl.h>
#import <copyfile.h>
#import <CoreFoundation/CFURL.h>
#import <MacTypes.h> // for kUnknownType

#import <Foundation/NSURL.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSError.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSException.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/FoundationErrors.h>

#import "NSDirectoryEnumerator.h"
#import "NSFileAttributes.h"
#import "NSFileManagerInternal.h"
#import "NSPathStore.h"
#import "NSFilesystemItemRemoveOperation.h"
#import "_NSFileErrors.h"

CF_EXPORT CFStringEncoding CFStringFileSystemEncoding(void);

NSString *const NSUbiquityIdentityDidChangeNotification = @"NSUbiquityIdentityDidChangeNotification";
NSString *const NSFileType = @"NSFileType";
NSString *const NSFileTypeDirectory = @"NSFileTypeDirectory";
NSString *const NSFileTypeRegular = @"NSFileTypeRegular";
NSString *const NSFileTypeSymbolicLink = @"NSFileTypeSymbolicLink";
NSString *const NSFileTypeSocket = @"NSFileTypeSocket";
NSString *const NSFileTypeCharacterSpecial = @"NSFileTypeCharacterSpecial";
NSString *const NSFileTypeBlockSpecial = @"NSFileTypeBlockSpecial";
NSString *const NSFileTypeUnknown = @"NSFileTypeUnknown";
NSString *const NSFileSize = @"NSFileSize";
NSString *const NSFileModificationDate = @"NSFileModificationDate";
NSString *const NSFileReferenceCount = @"NSFileReferenceCount";
NSString *const NSFileDeviceIdentifier = @"NSFileDeviceIdentifier";
NSString *const NSFileOwnerAccountName = @"NSFileOwnerAccountName";
NSString *const NSFileGroupOwnerAccountName = @"NSFileGroupOwnerAccountName";
NSString *const NSFilePosixPermissions = @"NSFilePosixPermissions";
NSString *const NSFileSystemNumber = @"NSFileSystemNumber";
NSString *const NSFileSystemFileNumber = @"NSFileSystemFileNumber";
NSString *const NSFileExtensionHidden = @"NSFileExtensionHidden";
NSString *const NSFileHFSCreatorCode = @"NSFileHFSCreatorCode";
NSString *const NSFileHFSTypeCode = @"NSFileHFSTypeCode";
NSString *const NSFileImmutable = @"NSFileImmutable";
NSString *const NSFileAppendOnly = @"NSFileAppendOnly";
NSString *const NSFileCreationDate = @"NSFileCreationDate";
NSString *const NSFileOwnerAccountID = @"NSFileOwnerAccountID";
NSString *const NSFileGroupOwnerAccountID = @"NSFileGroupOwnerAccountID";
NSString *const NSFileBusy = @"NSFileBusy";
NSString *const NSFileProtectionKey = @"NSFileProtectionKey";
NSString *const NSFileOriginalItemLocationKey = @"NSFileOriginalItemLocationKey";
NSString *const NSFileProtectionNone = @"NSFileProtectionNone";
NSString *const NSFileProtectionComplete = @"NSFileProtectionComplete";
NSString *const NSFileProtectionCompleteUnlessOpen = @"NSFileProtectionCompleteUnlessOpen";
NSString *const NSFileProtectionCompleteUntilFirstUserAuthentication = @"NSFileProtectionCompleteUntilFirstUserAuthentication";
NSString *const NSFileSystemSize = @"NSFileSystemSize";
NSString *const NSFileSystemFreeSize = @"NSFileSystemFreeSize";
NSString *const NSFileSystemNodes = @"NSFileSystemNodes";
NSString *const NSFileSystemFreeNodes = @"NSFileSystemFreeNodes";

// Internal enum values
enum {
    NSDirectoryEnumerationRecursive    = 1UL << 7,
    NSDirectoryEnumerationGenerateURLs = 1UL << 8
};

@interface NSFileManager ()
- (NSArray *)directoryContentsAtPath:(NSString *)path matchingExtension:(NSString *)extension options:(NSDirectoryEnumerationOptions)options keepExtension:(BOOL)keepExtension error:(NSError **)error;
@end

// QUIRK: macOS file systems treat the precomposed and the decomposed spelling of a name as the same
// file, so a path finds an existing file whichever spelling it uses; names are created in the
// decomposed spelling of -fileSystemRepresentation. Linux file systems compare the bytes, so the
// lookups here try the file system representation and then the path as given, which finds files that
// exist only in the spelling of the caller. Evidence: black-box observation of NSFileManager on
// macOS 26.7.3 (tier 2, MAC-EVIDENCE "Unicode normalization of paths").
// Test: tests/filemanager-unicode-normalization.m
static int _NSFileManagerStat(NSString *path, struct stat *s, BOOL followLinks)
{
    const char *representation = [path fileSystemRepresentation];
    int err = followLinks ? stat(representation, s) : lstat(representation, s);

    if (err == -1 && errno == ENOENT)
    {
        const char *literal = [path UTF8String];

        if (literal != NULL && strcmp(literal, representation) != 0)
        {
            err = followLinks ? stat(literal, s) : lstat(literal, s);
        }
    }
    return err;
}

// Writes a new file's data to disk, so that a crash after it has taken the old file's place cannot leave it empty.
// Only the file itself is synced, not the items inside a directory.
static int _NSSyncFile(const char *path)
{
    int fd = open(path, O_RDONLY);
    if (fd < 0)
    {
        fd = open(path, O_WRONLY);
    }
    if (fd < 0)
    {
        return -1;
    }
    int result = fsync(fd);
    int savedErrno = errno;
    close(fd);
    errno = savedErrno;
    return result;
}

// Gives the new item the metadata of the one it replaces. The public page of
// replaceItemAtURL:withItemAtURL:backupItemName:options:resultingItemURL:error: names creation date, permissions,
// Finder label and Spotlight comments; the last two are extended attributes. Measured on macOS (hosted run
// 53085100681): permissions and an attribute only the original has are kept, an attribute both have keeps the new
// item's value, the modification date is the new item's and the creation date the original's. Darling cannot set a
// creation date (setattrlist accepts it and drops it) and stores no ACLs. Owner and group are kept where allowed.
// GUESS: only permissions that would stay wider than the original's are an error.
static int _NSKeepMetadata(const char *original, const struct stat *old, const char *replacement, const struct stat *new)
{
    // A read-only item would refuse the attributes.
    if (!(new->st_mode & S_IWUSR))
    {
        chmod(replacement, (new->st_mode & 07777) | S_IWUSR);
    }
    ssize_t length = listxattr(original, NULL, 0, XATTR_NOFOLLOW);
    char *names = length > 0 ? malloc((size_t)length) : NULL;
    length = names != NULL ? listxattr(original, names, (size_t)length, XATTR_NOFOLLOW) : 0;
    int lost = 0; // the errno of an attribute that could not be carried over
    for (char *name = names; name < names + length; name += strlen(name) + 1)
    {
        // These describe the old content, not the item: the new content would be read wrongly with them.
        if (strcmp(name, "com.apple.ResourceFork") == 0 || strcmp(name, "com.apple.TextEncoding") == 0 ||
            strcmp(name, "com.apple.decmpfs") == 0)
        {
            continue;
        }
        ssize_t size = getxattr(original, name, NULL, 0, 0, XATTR_NOFOLLOW);
        void *value = size >= 0 ? malloc((size_t)size + 1) : NULL;
        if (value != NULL && getxattr(original, name, value, (size_t)size, 0, XATTR_NOFOLLOW) == size)
        {
            // An attribute the new item has keeps its value, and one that may not be set, or that the file system
            // cannot hold at all, is left out. Any other failure, such as a full disk, must not end in a replacement
            // that has silently lost it.
            if (setxattr(replacement, name, value, (size_t)size, 0, XATTR_NOFOLLOW | XATTR_CREATE) != 0 &&
                errno != EEXIST && errno != EPERM && errno != ENOTSUP)
            {
                lost = errno;
            }
        }
        free(value);
    }
    free(names);
    if (lost != 0)
    {
        errno = lost;
        return -1;
    }

    if (lchown(replacement, old->st_uid, old->st_gid) != 0)
    {
        lchown(replacement, (uid_t)-1, old->st_gid);
    }
    struct stat now;
    if (lstat(replacement, &now) != 0)
    {
        return -1;
    }
    mode_t mode = old->st_mode & 07777;
    // A set-ID bit must not pass to another owner or group, and another group gets no more than everyone does.
    if (now.st_uid != old->st_uid)
    {
        mode &= ~S_ISUID;
    }
    if (now.st_gid != old->st_gid)
    {
        mode = (mode & ~(S_ISGID | 070)) | ((mode & 07) << 3);
    }
    // GUESS: between a file and a directory the read and write bits carry over; a directory can be searched by
    // whoever can read it.
    if (S_ISDIR(old->st_mode) != S_ISDIR(new->st_mode))
    {
        mode = S_ISDIR(new->st_mode) ? mode | ((mode & 0444) >> 2) : mode & 0666;
    }
    // Some mounts refuse every chmod(): that only matters if the item would stay more open than the original.
    mode_t current = now.st_mode & 07777;
    if (current == mode || chmod(replacement, mode) == 0)
    {
        return 0;
    }
    return (current & ~mode) != 0 ? -1 : 0;
}

// A backup that is kept replaces whatever has its name, so the name must not reach anything the call needs.
// macOS does delete the data for such a name (measured); refusing is deliberately safer.
// Returns 0, or the errno to fail with.
static int _NSCheckBackupName(NSString *name, NSString *original, NSString *replacement)
{
    // These name the original's directory, its parent, or something outside it.
    if ([name length] == 0 || [name isEqualToString:@"."] || [name isEqualToString:@".."] ||
        [name rangeOfString:@"/"].location != NSNotFound)
    {
        return EINVAL;
    }
    // The file system path ends at a NUL, so "..\0" would be "..".
    unichar nul = 0;
    if ([name rangeOfString:[NSString stringWithCharacters:&nul length:1] options:NSLiteralSearch].location != NSNotFound)
    {
        return EINVAL;
    }
    NSString *backup = [[original stringByDeletingLastPathComponent] stringByAppendingPathComponent:name];
    struct stat taken, st;
    if (lstat([backup fileSystemRepresentation], &taken) != 0)
    {
        // Any other failure, such as a name that is too long, would only show when the backup gets the name.
        return errno == ENOENT ? 0 : errno;
    }
    // Removing what has the name must not remove the original, the new item, or a directory that holds the new
    // item, on the path as given or on its real one (a symbolic link may lead there).
    char resolved[PATH_MAX];
    NSString *real = realpath([[replacement stringByDeletingLastPathComponent] fileSystemRepresentation], resolved) != NULL
        ? [NSString stringWithUTF8String:resolved] : nil;
    if (real == nil)
    {
        return EINVAL;
    }
    NSMutableArray *needed = [NSMutableArray arrayWithObject:original];
    NSString *paths[] = { replacement, real };
    for (int i = 0; i < 2; i++)
    {
        for (NSString *path = paths[i]; [path length] > 1; path = [path stringByDeletingLastPathComponent])
        {
            [needed addObject:path];
        }
    }
    for (NSString *item in needed)
    {
        // The same file under a really different name, with other links, is an ordinary stale backup (a hard link).
        // Darling finds a name whatever its ASCII case or normalization, so those spellings are the same name; a
        // file system may also have other spellings (short names), which only show as a single link.
        if (lstat([item fileSystemRepresentation], &st) == 0 && st.st_dev == taken.st_dev && st.st_ino == taken.st_ino &&
            (S_ISDIR(taken.st_mode) || taken.st_nlink == 1 ||
             [[[item lastPathComponent] decomposedStringWithCanonicalMapping]
                 caseInsensitiveCompare:[name decomposedStringWithCanonicalMapping]] == NSOrderedSame))
        {
            return EINVAL;
        }
    }
    return 0;
}

// Gives the replaced item, now at `from`, the backup name `to`. What has that name goes only now, when the
// replacement has worked.
static void _NSMoveToBackupName(NSFileManager *manager, NSString *from, NSString *to)
{
    if (rename([from fileSystemRepresentation], [to fileSystemRepresentation]) == 0)
    {
        // rename() does nothing between two names of one file: the temporary name has to go then.
        unlink([from fileSystemRepresentation]);
    }
    else if (renamex_np([from fileSystemRepresentation], [to fileSystemRepresentation], RENAME_SWAP) == 0)
    {
        // A directory, or another kind of item, had the name.
        if (![manager removeItemAtPath:from error:NULL])
        {
            NSLog(@"replaceItemAtURL: could not remove the old backup, now at %@", from);
        }
    }
    else
    {
        NSLog(@"replaceItemAtURL: the replaced item is kept at %@, it could not be named %@", from, to);
    }
}

@implementation NSFileManager
// Declared in the header; the accessors are the methods of this class.
@dynamic currentDirectoryPath, ubiquityIdentityToken;

static void initializeDirectories(NSMutableSet *paths, NSSearchPathDirectory directory)
{
    [paths addObjectsFromArray:NSSearchPathForDirectoriesInDomains(directory, NSAllDomainsMask, YES)];
}

- (id)init
{
    self = [super init];
    if (self)
    {
        static pthread_mutex_t lock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER;
        static BOOL initialized = NO;
        pthread_mutex_lock(&lock);
        if (!initialized)
        {
            initialized = YES;
            NSMutableSet *paths = [[NSMutableSet alloc] init];
            initializeDirectories(paths, NSApplicationDirectory);
            initializeDirectories(paths, NSDemoApplicationDirectory);
            initializeDirectories(paths, NSDeveloperApplicationDirectory);
            initializeDirectories(paths, NSAdminApplicationDirectory);
            initializeDirectories(paths, NSLibraryDirectory);
            initializeDirectories(paths, NSDeveloperDirectory);
            initializeDirectories(paths, NSUserDirectory);
            initializeDirectories(paths, NSDocumentationDirectory);
            initializeDirectories(paths, NSDocumentDirectory);
            initializeDirectories(paths, NSCoreServiceDirectory);
            initializeDirectories(paths, NSAutosavedInformationDirectory);
            initializeDirectories(paths, NSDesktopDirectory);
            initializeDirectories(paths, NSCachesDirectory);
            initializeDirectories(paths, NSApplicationSupportDirectory);
            initializeDirectories(paths, NSDownloadsDirectory);
            initializeDirectories(paths, NSInputMethodsDirectory);
            initializeDirectories(paths, NSMoviesDirectory);
            initializeDirectories(paths, NSMusicDirectory);
            initializeDirectories(paths, NSPicturesDirectory);
            initializeDirectories(paths, NSPrinterDescriptionDirectory);
            initializeDirectories(paths, NSSharedPublicDirectory);
            initializeDirectories(paths, NSPreferencePanesDirectory);
            initializeDirectories(paths, NSApplicationScriptsDirectory);
            initializeDirectories(paths, NSItemReplacementDirectory);
            for (NSString *path in paths)
            {
                BOOL isDir = NO;
                BOOL exists = [self fileExistsAtPath:path isDirectory:&isDir];
                if (!exists)
                {
                    [self createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:NULL];
                }
            }
            [paths release];
        }
        pthread_mutex_unlock(&lock);
    }
    return self;
}

+ (NSFileManager *)defaultManager
{
    static NSFileManager *defaultManager = nil;
    static pthread_mutex_t lock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER;
    pthread_mutex_lock(&lock);
    if (defaultManager == nil)
    {
        defaultManager = [[NSFileManager alloc] init];
        
    }
    pthread_mutex_unlock(&lock);
    return (NSFileManager *)defaultManager;
}

- (void)setDelegate:(id)delegate
{
    if (NS_EXTRA(NSFileManager, self)->_delegate != delegate)
    {
        NS_EXTRA(NSFileManager, self)->_delegate = delegate;
        NS_EXTRA(NSFileManager, self)->_flags.shouldCopyItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldCopyItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldCopyItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldCopyItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorCopyingItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:copyingItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorCopyingItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:copyingItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldMoveItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldMoveItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldMoveItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldMoveItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorMovingItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:movingItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorMovingItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:movingItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldLinkItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldLinkItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldLinkItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldLinkItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorLinkingItemAtPathToPath = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:linkingItemAtPath:toPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorLinkingItemAtURLToURL = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:linkingItemAtURL:toURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldRemoveItemAtPath = [delegate respondsToSelector:@selector(fileManager:shouldRemoveItemAtPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldRemoveItemAtURL = [delegate respondsToSelector:@selector(fileManager:shouldRemoveItemAtURL:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorRemovingItemAtPath = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:removingItemAtPath:)];
        NS_EXTRA(NSFileManager, self)->_flags.shouldProceedAfterErrorRemovingItemAtURL = [delegate respondsToSelector:@selector(fileManager:shouldProceedAfterError:removingItemAtURL:)];
    }
}

- (id)delegate
{
    return NS_EXTRA(NSFileManager, self)->_delegate;
}

- (BOOL)fileExistsAtPath:(NSString *)path
{
    return [self fileExistsAtPath:path isDirectory:NULL];
}

- (BOOL)fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)isDirectory
{
    // An empty path names no file: macOS answers NO, it does not raise as forming its file system
    // representation would (tests/file-url-empty-path.m).
    if (path == nil || [path length] == 0)
    {
        return NO;
    }
    BOOL exists = NO;
    BOOL isDir = NO;
    struct stat s;
    int err = _NSFileManagerStat(path, &s, YES);
    if (err == 0)
    {
        exists = YES;
        if (S_ISDIR(s.st_mode))
        {
            isDir = YES;
        }
    }
    if (isDirectory)
    {
        *isDirectory = isDir;
    }
    return exists;
}

static inline BOOL _NSFileAccessibleForMode(NSString *path, int mode)
{
    char buffer[BUG_COMPLIANT_PATH_MAX];
    if ([path getFileSystemRepresentation:buffer maxLength:BUG_COMPLIANT_PATH_MAX])
    {
        return access(buffer, mode) == 0;
    }
    else
    {
        return NO;
    }
}

- (BOOL)isReadableFileAtPath:(NSString *)path
{
    return _NSFileAccessibleForMode(path, R_OK);
}

- (BOOL)isWritableFileAtPath:(NSString *)path
{
    return _NSFileAccessibleForMode(path, W_OK);
}

- (BOOL)isExecutableFileAtPath:(NSString *)path
{
    return _NSFileAccessibleForMode(path, X_OK);
}

- (BOOL)isDeletableFileAtPath:(NSString *)path
{
    NSString *parent = [path stringByDeletingLastPathComponent];
    if (parent == nil)
    {
        parent = [self currentDirectoryPath];
    }

    return [self isWritableFileAtPath:parent];
}

- (NSString *)displayNameAtPath:(NSString *)path
{
    return [[[path lastPathComponent] componentsSeparatedByString:@":"] componentsJoinedByString:NSPathSep];
}

- (NSArray *)componentsToDisplayForPath:(NSString *)path
{
    return [path pathComponents];
}

- (NSArray *)directoryContentsAtPath:(NSString *)path matchingExtension:(NSString *)extension options:(NSDirectoryEnumerationOptions)options keepExtension:(BOOL)keepExtension error:(NSError **)error
{
    NSMutableArray *files = [NSMutableArray array];
    NSError* localError = nil;
    [self _directoryContentsAtPath:path
                relativePrefix:@""
                matchingExtension:extension
                options:options
                keepExtension:keepExtension
                error:&localError
                toResult:files];
    if (localError != nil)
    {
        if (error)
        {
            *error = localError;
        }
        return nil;
    }
    // The entries are paths or names; they are sorted as strings and, if URLs were asked for, turned
    // into URLs afterwards, so that no URL has to be asked for its path on every comparison.
    NSArray *sorted = [files sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    if (options & NSDirectoryEnumerationGenerateURLs)
    {
        NSMutableArray *urls = [NSMutableArray arrayWithCapacity:[sorted count]];
        for (NSString *entryPath in sorted)
        {
            [urls addObject:[NSURL fileURLWithPath:entryPath]];
        }
        return urls;
    }
    return sorted;
}

// relativePrefix is the path of path below the directory the caller asked about ("" at the top): a
// nested entry is reported as relativePrefix/name, as subpathsOfDirectoryAtPath: documents.
- (void)_directoryContentsAtPath:(NSString *)path relativePrefix:(NSString *)relativePrefix matchingExtension:(NSString *)extension options:(NSDirectoryEnumerationOptions)options keepExtension:(BOOL)keepExtension error:(NSError **)error toResult:(NSMutableArray *)files
{
    DIR *dirp = NULL;
    if ([path length] > 0)
    {
        dirp = opendir([path fileSystemRepresentation]);
    }
    else
    {
        errno = ENOENT; // the empty path names nothing, and has no file system representation
    }
    if (!dirp) {
        if (error)
        {
            // A recursive listing (subpathsOfDirectoryAtPath:) reports like an attribute query; the
            // URL and path forms of the shallow listing differ from each other.
            int err = errno;
            struct stat st;
            if (options & NSDirectoryEnumerationRecursive)
            {
                // An existing item that is not a directory (a file, a link to one, a dangling link)
                // has no sub-paths, which is not an error.
                if ((err == ENOTDIR || err == ENOENT) && [path length] > 0 && lstat([path fileSystemRepresentation], &st) == 0)
                {
                    return;
                }
                *error = _NSFileItemReadError(err, path);
            }
            else
            {
                // GUESS: when path is nil or empty, fall back to a nil errorURL rather than passing an invalid path to +[NSURL fileURLWithPath:isDirectory:].
                NSURL *errorURL = ((options & NSDirectoryEnumerationGenerateURLs) && [path length] > 0)
                        ? [NSURL fileURLWithPath:path isDirectory:NO]
                        : nil;
                *error = _NSFileDirectoryListingError(err, path, errorURL);
            }
        }
        return;
    }

    struct dirent buffer;
    struct dirent *dp;

    while ((0 == readdir_r(dirp, &buffer, &dp)) && dp) {
        unsigned namelen = strlen(dp->d_name);
        if ((namelen == 1 && dp->d_name[0] == PATH_DOT) || (namelen == 2 && dp->d_name[0] == PATH_DOT && dp->d_name[1] == PATH_DOT))
        {
            continue;
        }

        if (dp->d_name[0] == PATH_DOT && ((options & NSDirectoryEnumerationSkipsHiddenFiles) != 0))
        {
            continue;
        }

        NSString *item = [NSString stringWithUTF8String:dp->d_name];
        if (!(extension != nil && ![[item pathExtension] isEqualToString:extension]))
        {
            if ((options & NSDirectoryEnumerationGenerateURLs) != 0)
            {
                [files addObject:[path stringByAppendingPathComponent:item]];
            }
            else
            {
                NSString *name = keepExtension ? item : [item stringByDeletingPathExtension];
                [files addObject:[relativePrefix length] ? [relativePrefix stringByAppendingPathComponent:name] : name];
            }
        }

        // Recursive path listings (subpathsOfDirectoryAtPath:) descend into packages too, as on macOS.
        if (dp->d_type == DT_DIR && (options & NSDirectoryEnumerationRecursive) != 0)
        {
            [self _directoryContentsAtPath:[path stringByAppendingPathComponent:item]
                                            relativePrefix:[relativePrefix length] ? [relativePrefix stringByAppendingPathComponent:item] : item
                                            matchingExtension:extension
                                                      options:options
                                                keepExtension:keepExtension
                                                        error:error
                                                        toResult:files];
        }
    }
    closedir(dirp);
}


- (NSArray *)mountedVolumeURLsIncludingResourceValuesForKeys:(NSArray *)propertyKeys options:(NSVolumeEnumerationOptions)options
{
    // NSVolumeEnumerationProduceFileReferenceURLs is accepted; path URLs are returned either way.
    int count = getfsstat(NULL, 0, MNT_NOWAIT);
    if (count < 0)
    {
        return nil;
    }
    struct statfs *entries = malloc(sizeof(struct statfs) * (count + 1));
    if (entries == NULL)
    {
        return nil;
    }
    count = getfsstat(entries, (int)(sizeof(struct statfs) * (count + 1)), MNT_NOWAIT);
    if (count < 0)
    {
        free(entries);
        return nil;
    }

    NSMutableArray *volumes = [NSMutableArray arrayWithCapacity:count];
    for (int i = 0; i < count; i++)
    {
        if ((options & NSVolumeEnumerationSkipHiddenVolumes) && (entries[i].f_flags & MNT_DONTBROWSE))
        {
            continue;
        }
        NSString *path = [self stringWithFileSystemRepresentation:entries[i].f_mntonname length:strlen(entries[i].f_mntonname)];
        NSURL *url = [NSURL fileURLWithPath:path isDirectory:YES];
        if (propertyKeys.count > 0)
        {
            [url resourceValuesForKeys:propertyKeys error:NULL];
        }
        [volumes addObject:url];
    }
    free(entries);
    return volumes;
}

- (NSArray *)contentsOfDirectoryAtURL:(NSURL *)directoryUrl includingPropertiesForKeys:(NSArray *)keys options:(NSDirectoryEnumerationOptions)mask error:(NSError **)error
{
    NSArray *urls = [self directoryContentsAtPath:[directoryUrl path]
                                matchingExtension:nil 
                                          options:mask | NSDirectoryEnumerationGenerateURLs 
                                    keepExtension:YES 
                                            error:error];
    // The contents of a directory given by a file reference URL are file reference URLs too.
    if ([directoryUrl isFileReferenceURL] && urls != nil)
    {
        NSMutableArray *references = [NSMutableArray arrayWithCapacity:[urls count]];
        for (NSURL *url in urls)
        {
            [references addObject:[url fileReferenceURL] ?: url];
        }
        urls = references;
    }
    // TODO: refactor this... it is rather ineffecient
    // Nothing needs to be read from the entries when no properties were asked for.
    for (NSURL *url in ([keys count] > 0 ? urls : nil))
    {
        struct stat s;
        int err = _NSFileManagerStat([url path], &s, YES);
        if (err != 0)
        {
            if (error)
            {
                *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSString stringWithUTF8String:strerror(errno)] } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
            }
            return urls;
        }
        for (NSString *key in keys)
        {
            CFTypeRef value = NULL;
            if ([key isEqualToString:NSURLNameKey])
            {
                value = [[url lastPathComponent] retain];
            }
            else if ([key isEqualToString:NSURLLocalizedNameKey])
            {
                value = [[[url lastPathComponent] stringByDeletingPathExtension] retain];
            }
            else if ([key isEqualToString:NSURLIsRegularFileKey])
            {
                value = [(S_ISREG(s.st_mode) ? [NSNumber numberWithBool:YES] : [NSNumber numberWithBool:NO]) retain];
            }
            else if ([key isEqualToString:NSURLIsDirectoryKey])
            {
                value = [(S_ISDIR(s.st_mode) ? [NSNumber numberWithBool:YES] : [NSNumber numberWithBool:NO]) retain];
            }
            else if ([key isEqualToString:NSURLIsSymbolicLinkKey])
            {
                value = [(S_ISLNK(s.st_mode) ? [NSNumber numberWithBool:YES] : [NSNumber numberWithBool:NO]) retain];
            }
            else if ([key isEqualToString:NSURLIsVolumeKey])
            {
                value = [[NSNumber numberWithBool:NO] retain]; // is this even possible?
            }
            else if ([key isEqualToString:NSURLIsUserImmutableKey])
            {

            }
            // NSURLIsHiddenKey and NSURLHasHiddenExtensionKey are left to CoreFoundation, which reads them when
            // asked: they depend on more than the stat (the Finder flags), and storing a value here would go through
            // their setters and write it to the item.
            else if ([key isEqualToString:NSURLCreationDateKey])
            {
#ifdef ANDROID
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_ctime * NSEC_PER_SEC + s.st_ctime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_ctime * NSEC_PER_SEC + s.st_ctimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
            }
            else if ([key isEqualToString:NSURLContentAccessDateKey])
            {
#ifdef ANDROID
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_atime * NSEC_PER_SEC + s.st_atime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_atime * NSEC_PER_SEC + s.st_atimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
            }
            else if ([key isEqualToString:NSURLContentModificationDateKey])
            {
#ifdef ANDROID
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_mtime * NSEC_PER_SEC + s.st_mtime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_mtime * NSEC_PER_SEC + s.st_mtimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
            }
            else if ([key isEqualToString:NSURLAttributeModificationDateKey])
            {
#ifdef ANDROID
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_mtime * NSEC_PER_SEC + s.st_mtime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
                value = [[NSDate alloc] initWithTimeIntervalSince1970:(NSTimeInterval)(s.st_mtime * NSEC_PER_SEC + s.st_mtimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
            }
            else if ([key isEqualToString:NSURLParentDirectoryURLKey])
            {
                value = [[url URLByDeletingLastPathComponent] retain];
            }
            else if ([key isEqualToString:NSURLFileSizeKey])
            {
                value = [[NSNumber numberWithLongLong:s.st_size] retain];
            }
            else if ([key isEqualToString:NSURLFileAllocatedSizeKey])
            {
                value = [[NSNumber numberWithUnsignedLongLong:s.st_blksize * s.st_blocks] retain];
            }

            if (value)
            {
                CFErrorRef cfError = NULL;
                BOOL set = CFURLSetResourcePropertyForKey((CFURLRef)url, (CFStringRef)key, value, &cfError);

                CFRelease(value);

                if (!set)
                {
                    if (error)
                    {
                        *error = [(NSError*)cfError autorelease];
                    }
                    else if (cfError)
                    {
                        CFRelease(cfError);
                    }
                    return urls; // early escape out of both iterators
                }
            }
        }
    }
    return urls;
}

- (NSURL *)homeDirectoryForCurrentUser
{
    return [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
}

- (NSURL *)homeDirectoryForUser:(NSString *)userName
{
    NSString *home = NSHomeDirectoryForUser(userName);
    return home != nil ? [NSURL fileURLWithPath:home isDirectory:YES] : nil;
}

static NSError *_NSCocoaErrorForErrno(int err, NSString *path, BOOL reading);
static NSString *_NSTrashPathForItem(NSString *item, BOOL create, int *outErrno);

static BOOL _NSSameFile(const struct stat *a, const struct stat *b)
{
    return a->st_dev == b->st_dev && a->st_ino == b->st_ino;
}

// How the item stands to the directory, by the identity of the files and not the spelling of the paths. Returns 0 and
// sets *relationship, or returns an errno and sets *failed to the path it concerns.
static int _NSFileRelationship(const char *directory, const char *item, NSURLRelationship *relationship, const char **failed)
{
    struct stat directoryInfo, directoryLink, itemInfo, info;
    *failed = directory;
    if (stat(directory, &directoryInfo) != 0 || lstat(directory, &directoryLink) != 0)
    {
        return errno;
    }
    *failed = item;
    if (lstat(item, &itemInfo) != 0)
    {
        return errno;
    }
    // what is no directory neither contains anything nor is "Same", not even as itself
    if (!S_ISDIR(directoryInfo.st_mode))
    {
        *relationship = NSURLRelationshipOther;
        return 0;
    }
    // GUESS: a symbolic link given as the item is the link itself, as its resource identifier is; one given as the
    // directory stands for the directory it names.
    if (_NSSameFile(&itemInfo, &directoryInfo) || _NSSameFile(&itemInfo, &directoryLink))
    {
        *relationship = NSURLRelationshipSame;
        return 0;
    }

    // The directories above the item, from its canonical path: a link's own are those of the directory holding it.
    char path[PATH_MAX];
    BOOL isLink = S_ISLNK(itemInfo.st_mode);
    if (isLink)
    {
        char parent[PATH_MAX];
        strlcpy(parent, item, sizeof(parent)); // lstat() has taken it, so it fits
        char *slash = strrchr(parent, '/');
        if (slash != NULL)
        {
            slash[slash == parent] = '\0';
        }
        if (realpath(slash != NULL ? parent : ".", path) == NULL)
        {
            return errno;
        }
    }
    else if (realpath(item, path) == NULL)
    {
        return errno;
    }
    if (isLink)
    {
        strlcat(path, "/", sizeof(path)); // so that the first step up gives the directory holding the link
    }
    // GUESS: a directory contains what is mounted below it. swift-foundation (FileManager+Directories.swift,
    // getRelationship) differs: it gives Other when the directory and the item are on different volumes.
    do
    {
        char *slash = strrchr(path, '/');
        slash[slash == path] = '\0';
        if (stat(path, &info) != 0)
        {
            return errno;
        }
        if (_NSSameFile(&info, &directoryInfo))
        {
            *relationship = NSURLRelationshipContains;
            return 0;
        }
    } while (strcmp(path, "/") != 0);
    *relationship = NSURLRelationshipOther;
    return 0;
}

- (BOOL)getRelationship:(NSURLRelationship *)outRelationship ofDirectoryAtURL:(NSURL *)directoryURL toItemAtURL:(NSURL *)otherURL error:(NSError **)error
{
    if (![directoryURL isFileURL] || ![otherURL isFileURL])
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnsupportedSchemeError userInfo:nil];
        }
        return NO;
    }
    const char *failed;
    int err = _NSFileRelationship([[directoryURL path] fileSystemRepresentation], [[otherURL path] fileSystemRepresentation], outRelationship, &failed);
    if (err != 0 && error)
    {
        *error = _NSCocoaErrorForErrno(err, [self stringWithFileSystemRepresentation:failed length:strlen(failed)], YES);
    }
    return err == 0;
}

- (BOOL)getRelationship:(NSURLRelationship *)outRelationship ofDirectory:(NSSearchPathDirectory)directory inDomain:(NSSearchPathDomainMask)domainMask toItemAtURL:(NSURL *)url error:(NSError **)error
{
    if (![url isFileURL])
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnsupportedSchemeError userInfo:nil];
        }
        return NO;
    }
    // The item has to exist, whether or not any of the directories does.
    const char *item = [[url path] fileSystemRepresentation];
    struct stat st;
    if (lstat(item, &st) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, [url path], YES);
        }
        return NO;
    }
    // GUESS: 0 asks for every domain, and the item's relationship is to the first of their directories that is it or
    // holds it.
    if (domainMask == 0)
    {
        domainMask = NSAllDomainsMask;
    }
    NSArray *directories;
    if (directory == NSTrashDirectory)
    {
        // The trash of the volume the item's parent is on, as trashItemAtURL: takes it, so that a link is in the trash
        // whatever it points to. URLsForDirectory: does not give the trashes of other volumes.
        NSString *trash = nil;
        if (domainMask & NSUserDomainMask)
        {
            int err;
            trash = _NSTrashPathForItem([[url path] stringByDeletingLastPathComponent], NO, &err);
            // a volume that has no trash yet has nothing in it
            if (trash == nil && err != ENOENT && err != ENOTDIR)
            {
                if (error)
                {
                    *error = _NSCocoaErrorForErrno(err, [url path], YES);
                }
                return NO;
            }
        }
        directories = trash != nil ? [NSArray arrayWithObjects:(id[]){ [NSURL fileURLWithPath:trash isDirectory:YES] } count:1] : [NSArray array];
    }
    else
    {
        directories = [self URLsForDirectory:directory inDomains:domainMask];
    }

    NSURLRelationship relationship = NSURLRelationshipOther;
    for (NSURL *candidate in directories)
    {
        const char *failed;
        int err = _NSFileRelationship([[candidate path] fileSystemRepresentation], item, &relationship, &failed);
        // GUESS: a directory that does not exist holds nothing. Both Swift versions differ and throw:
        // swift-corelibs-foundation (FileManager.swift) cannot canonicalize its path, swift-foundation
        // (FileManager+Directories.swift) cannot read its resource values.
        if (err != 0 && err != ENOENT && err != ENOTDIR)
        {
            if (error)
            {
                *error = _NSCocoaErrorForErrno(err, [self stringWithFileSystemRepresentation:failed length:strlen(failed)], YES);
            }
            return NO;
        }
        if (relationship != NSURLRelationshipOther)
        {
            break;
        }
    }
    *outRelationship = relationship;
    return YES;
}

- (NSURL *)temporaryDirectory
{
    return [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
}

// The home directory in the user database. The Trash and the group containers stay there on macOS when
// CFFIXED_USER_HOME is set.
static NSString *_NSAccountHomeDirectory(void)
{
    struct passwd *account = getpwuid(getuid());
    return account != NULL && account->pw_dir != NULL ? [NSString stringWithUTF8String:account->pw_dir] : NSHomeDirectory();
}

// The trash of the volume an item is on, with a POSIX error number when it can't be had: ~/.Trash on the home volume
// (and for no item), <mount point>/.Trashes/<uid> on any other. With `create`, missing directories are made: ~/.Trash
// and the uid directory with mode 0700, .Trashes with 01333 (anyone may add their own directory, nobody may list
// others').
static NSString *_NSTrashPathForItem(NSString *item, BOOL create, int *outErrno)
{
    NSString *home = _NSAccountHomeDirectory();
    struct statfs itemVolume, homeVolume;
    struct stat st;

    *outErrno = 0;
    if (item != nil && statfs([item fileSystemRepresentation], &itemVolume) != 0)
    {
        *outErrno = errno;
        return nil;
    }
    if (item == nil || (statfs([home fileSystemRepresentation], &homeVolume) == 0
        && memcmp(&itemVolume.f_fsid, &homeVolume.f_fsid, sizeof(fsid_t)) == 0))
    {
        NSString *trash = [home stringByAppendingPathComponent:@".Trash"];
        if (create && mkdir([trash fileSystemRepresentation], 0700) != 0 && errno != EEXIST)
        {
            *outErrno = errno;
            return nil;
        }
        if (stat([trash fileSystemRepresentation], &st) != 0)
        {
            *outErrno = errno;
            return nil;
        }
        return trash;
    }

    NSString *mountPoint = [[NSFileManager defaultManager] stringWithFileSystemRepresentation:itemVolume.f_mntonname
                                                                                      length:strlen(itemVolume.f_mntonname)];
    NSString *trashes = [mountPoint stringByAppendingPathComponent:@".Trashes"];
    NSString *trash = [trashes stringByAppendingPathComponent:[NSString stringWithFormat:@"%u", getuid()]];
    if (create)
    {
        if (mkdir([trashes fileSystemRepresentation], 01333) == 0)
        {
            chmod([trashes fileSystemRepresentation], 01333); // mkdir's mode is reduced by the umask
        }
        else if (errno != EEXIST)
        {
            *outErrno = errno;
            return nil;
        }
        if (mkdir([trash fileSystemRepresentation], 0700) != 0 && errno != EEXIST)
        {
            *outErrno = errno;
            return nil;
        }
    }
    if (stat([trash fileSystemRepresentation], &st) != 0)
    {
        *outErrno = errno;
        return nil;
    }
    return trash;
}

// What the trash calls give when an item's volume has no trash to be had: NSFeatureUnsupportedError, with the POSIX
// error underneath.
static NSError *_NSTrashUnavailableError(int err, NSURL *item)
{
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    [info setObject:[NSError errorWithDomain:NSPOSIXErrorDomain code:err userInfo:nil] forKeyedSubscript:NSUnderlyingErrorKey];
    if (item != nil)
    {
        [info setObject:item forKeyedSubscript:NSURLErrorKey];
    }
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:info];
}

- (NSArray *)URLsForDirectory:(NSSearchPathDirectory)directory inDomains:(NSSearchPathDomainMask)domainMask {
    if (directory == NSTrashDirectory)
    {
        if (!(domainMask & NSUserDomainMask))
        {
            return [NSArray array];
        }
        return [NSArray arrayWithObjects:(id[]){ [NSURL fileURLWithPath:[_NSAccountHomeDirectory() stringByAppendingPathComponent:@".Trash"] isDirectory:YES] } count:1];
    }
    NSArray *pathsForDirectory = NSSearchPathForDirectoriesInDomains(directory, domainMask, YES);
    NSMutableArray *urls = [NSMutableArray arrayWithCapacity:[pathsForDirectory count]];

    // These are directory URLs, whether or not the directory exists yet.
    for (NSString *s in pathsForDirectory) {
        [urls addObject:[NSURL fileURLWithPath:s isDirectory:YES]];
    }

    return [[urls copy] autorelease];
}

// The directory for the temporary items of the user on a volume other than the one of the temporary directory:
// <mount point>/.TemporaryItems/folders.<uid>/TemporaryItems, made with the modes macOS gives them (.TemporaryItems
// like .Trashes, anyone may add their own directory, nobody may list others'). nil if the volume does not allow it.
static NSString *_NSTemporaryItemsDirectoryOnVolume(const char *mountPoint)
{
    char path[PATH_MAX];
    snprintf(path, sizeof(path), "%s/.TemporaryItems", mountPoint);
    if (mkdir(path, 01333) == 0)
    {
        chmod(path, 01333); // mkdir's mode is reduced by the umask
    }
    else if (errno != EEXIST)
    {
        return nil;
    }
    snprintf(path, sizeof(path), "%s/.TemporaryItems/folders.%u", mountPoint, getuid());
    if (mkdir(path, 0700) != 0 && errno != EEXIST)
    {
        return nil;
    }
    snprintf(path, sizeof(path), "%s/.TemporaryItems/folders.%u/TemporaryItems", mountPoint, getuid());
    if (mkdir(path, 0700) != 0 && errno != EEXIST)
    {
        return nil;
    }
    return [[NSFileManager defaultManager] stringWithFileSystemRepresentation:path length:strlen(path)];
}

// NSItemReplacementDirectory: a directory of its own, in which an item is written before it replaces another. It is
// in the temporary directory's TemporaryItems, or on the volume of the item if that is another one and has room for
// it (so that putting the item in its place is a rename), and is named "(A Document Being Saved By <process>)", then
// with " 2", " 3" and so on after the process name, the first of them that is not taken. Nothing removes it.
//
// QUIRK: the directory is made whatever `create` says (the name is only free once it is made). Not documented.
// Evidence: black-box observation of -URLForDirectory:inDomain:appropriateForURL:create:error: on macOS 10.14.4 and
// 26.7.3 (tier 2). Where the two differ this follows 10.14.4: the names (26.7.3 has NSIRD_<process>_<6 random
// characters> and mode 0700 for the directory), and no error for a domain mask other than exactly the user's (also
// the user's with another domain), a nil or empty item (26.7.3 gives NSFileReadUnknownError). The item itself need not exist, nor be a file URL, but its parent
// directory must (NSFileNoSuchFileError otherwise).
// Test: filemanager-item-replacement-directory.
static NSURL *_NSItemReplacementDirectoryForItem(NSURL *item, NSError **error)
{
    if (![item isKindOfClass:[NSURL class]])
    {
        return nil;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *temporary = NSTemporaryDirectory();
    NSString *base = nil;

    if ([item isFileURL])
    {
        NSString *path = [item path];
        if ([path length] == 0)
        {
            return nil;
        }
        NSString *parent = [path stringByDeletingLastPathComponent];
        struct statfs itemVolume, temporaryVolume;
        if (statfs([([parent length] ? parent : @".") fileSystemRepresentation], &itemVolume) != 0)
        {
            if (error)
            {
                *error = _NSCocoaErrorForErrno(errno, path, NO);
            }
            return nil;
        }
        if (statfs([temporary fileSystemRepresentation], &temporaryVolume) != 0
            || memcmp(&itemVolume.f_fsid, &temporaryVolume.f_fsid, sizeof(fsid_t)) != 0)
        {
            base = _NSTemporaryItemsDirectoryOnVolume(itemVolume.f_mntonname);
        }
    }
    if (base == nil)
    {
        base = [temporary stringByAppendingPathComponent:@"TemporaryItems"];
        if (![fm createDirectoryAtPath:base withIntermediateDirectories:YES
                            attributes:[NSDictionary dictionaryWithObjects:(id[]){ [NSNumber numberWithInt:0700] } forKeys:(id[]){ NSFilePosixPermissions } count:1] error:error])
        {
            return nil;
        }
    }

    NSString *process = [[NSProcessInfo processInfo] processName];
    for (unsigned number = 1;; number++)
    {
        NSString *name = number == 1 ? [NSString stringWithFormat:@"(A Document Being Saved By %@)", process]
                                     : [NSString stringWithFormat:@"(A Document Being Saved By %@ %u)", process, number];
        NSString *path = [base stringByAppendingPathComponent:name];
        if (mkdir([path fileSystemRepresentation], 0755) == 0)
        {
            chmod([path fileSystemRepresentation], 0755); // mkdir's mode is reduced by the umask
            return [NSURL fileURLWithPath:path isDirectory:YES];
        }
        if (errno != EEXIST)
        {
            if (error)
            {
                *error = _NSCocoaErrorForErrno(errno, path, NO);
            }
            return nil;
        }
    }
}

- (NSURL *)URLForDirectory:(NSSearchPathDirectory)directory inDomain:(NSSearchPathDomainMask)domain appropriateForURL:(NSURL *)url create:(BOOL)shouldCreate error:(NSError **)error
{
    if (directory == NSTrashDirectory)
    {
        int err;
        NSString *trash = (domain & NSUserDomainMask) ? _NSTrashPathForItem(url.isFileURL ? url.path : nil, shouldCreate, &err) : nil;
        if (trash == nil)
        {
            if (error)
            {
                *error = _NSTrashUnavailableError((domain & NSUserDomainMask) ? err : EINVAL, url);
            }
            return nil;
        }
        return [NSURL fileURLWithPath:trash isDirectory:YES];
    }

    if (directory == NSItemReplacementDirectory)
    {
        return domain == NSUserDomainMask ? _NSItemReplacementDirectoryForItem(url, error) : nil;
    }

    // how is appropriateForURL come into play? it does not seem to be used...
    NSArray *paths = NSSearchPathForDirectoriesInDomains(directory, domain, YES);
    if ([paths count] == 0)
    {
        return nil;
    }

    NSString *path = [paths objectAtIndex:0];
    NSURL *dirUrl = [NSURL fileURLWithPath:path];
    if (shouldCreate && ![self fileExistsAtPath:path] &&
        ![self createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:error])
    {
        return nil;
    }

    return dirUrl;
}

// The directory apps in an app group share, where macOS keeps it:
// ~/Library/Group Containers/<identifier>. An application that holds no group entitlement still
// gets the URL on macOS, and the directory is not created by this call (macOS 10.14 and 26).
// An empty identifier names the Group Containers directory itself, as it does on macOS 10.14.
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier
{
    if (groupIdentifier == nil)
    {
        return nil;
    }
    NSString *path = [[_NSAccountHomeDirectory() stringByAppendingPathComponent:@"Library/Group Containers"] stringByAppendingPathComponent:groupIdentifier];
    return [NSURL fileURLWithPath:path isDirectory:YES];
}

- (BOOL)createDirectoryAtURL:(NSURL *)url withIntermediateDirectories:(BOOL)createIntermediates attributes:(NSDictionary *)attributes error:(NSError **)error
{
    mode_t mode = 0777;
    if ([attributes objectForKey:NSFilePosixPermissions])
    {
        mode = [[attributes objectForKey:NSFilePosixPermissions] intValue];
    }

    // NSFileOwnerAccountName
    // NSFileGroupOwnerAccountName
    // are possible, but not reasonable atm

    NSString *fullPath = [url path];
    if (!createIntermediates)
    {
        if (mkdir([fullPath fileSystemRepresentation], mode) == -1)
        {
            if (error)
            {
                *error = _NSFileErrorWithErrno(errno, fullPath, NO, nil);
            }
            return NO;
        }
        return YES;
    }

    NSArray *comps = [fullPath pathComponents];
    NSString *current = nil;
    for (NSUInteger i = 0; i < [comps count]; i++)
    {
        BOOL last = (i + 1 == [comps count]);
        BOOL isDir = NO;
        current = (current == nil) ? [comps objectAtIndex:i] : [current stringByAppendingPathComponent:[comps objectAtIndex:i]];
        // A component that exists must be a directory: a file there is EEXIST for the directory asked
        // for and ENOTDIR for one below it. Failing to create a missing one is reported for the whole path.
        if ([self fileExistsAtPath:current isDirectory:&isDir])
        {
            if (!isDir)
            {
                if (error)
                {
                    *error = _NSFileErrorWithErrno(last ? EEXIST : ENOTDIR, current, NO, nil);
                }
                return NO;
            }
            continue;
        }
        if (mkdir([current fileSystemRepresentation], mode) == -1)
        {
            int err = errno;
            if (err == EEXIST && [self fileExistsAtPath:current isDirectory:&isDir] && isDir)
            {
                continue; // created by somebody else in the meantime
            }
            if (error)
            {
                *error = _NSFileErrorWithErrno(err, err == EEXIST ? current : fullPath, NO, nil);
            }
            return NO;
        }
    }
    return YES;
}

- (BOOL)createDirectoryAtPath:(NSString *)path withIntermediateDirectories:(BOOL)createIntermediates attributes:(NSDictionary *)attributes error:(NSError **)error
{
    // QUIRK: a nil path fails with NSFileNoSuchFileError (NSCocoaErrorDomain) and raises nothing, with and
    // without intermediate directories. Not documented. Evidence: black-box observation on macOS 26.7.3.
    // Test: foundation_nil_directory_path (darling, tests/src/foundation_nil_directory_path.m)
    if (path == nil)
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError userInfo:nil];
        }
        return NO;
    }
    return [self createDirectoryAtURL:[NSURL fileURLWithPath:path] withIntermediateDirectories:createIntermediates attributes:attributes error:error];
}

- (BOOL)createDirectoryAtPath:(NSString *)path attributes:(NSDictionary *)attributes
{
    return [self createDirectoryAtPath:path withIntermediateDirectories:NO attributes:attributes error:nil];
}

- (NSDictionary *)attributesOfItemAtPath:(NSString *)path error:(NSError **)error
{
    if (path == nil || [path length] == 0) {
        // No path to stat: a read error that names the (empty) path, without an errno.
        if (error) {
            *error = [NSError errorWithDomain: NSCocoaErrorDomain
                                         code: NSFileReadUnknownError
                                     userInfo: path != nil ? [NSDictionary dictionaryWithObjects:(id[]){ path } forKeys:(id[]){ NSFilePathErrorKey } count:1] : nil];
        }
        return nil;
    }
    struct stat s;
    int err = _NSFileManagerStat(path, &s, NO);
    if (err == -1)
    {
        if (error)
        {
            *error = _NSFileItemReadError(errno, path);
        }
        return nil;
    }
    return [NSFileAttributes attributesWithStat:&s];
}

- (BOOL)createFileAtPath:(NSString *)path contents:(NSData *)data attributes:(NSDictionary *)attr
{
    if (data == nil) {
        data = [NSData data];
    }
    
    if (![data writeToFile:path atomically:YES])
    {
        return NO;
    }
    
    if (attr)
    {
        [self setAttributes:attr ofItemAtPath:path error:nil];
    }

    return YES;
}

- (BOOL)removeItemAtPath:(NSString *)path error:(NSError **)error
{
    if (path == NULL) {
        return NO;
    }

    NSFilesystemItemRemoveOperation *op = [NSFilesystemItemRemoveOperation filesystemItemRemoveOperationWithPath:path];
    [op setDelegate:self];
    [op start];
    if (error != NULL)
    {
        *error = [op error];
    }
    return [op error] == nil;
}

- (BOOL)removeItemAtURL:(NSURL *)URL error:(NSError **)error
{
    return [self removeItemAtPath:URL.path error:error];
}


#warning TODO implement remove with NSFilesystemItemRemoveOperation
    // NSFilesystemItemRemoveOperation *op = [NSFilesystemItemRemoveOperation filesystemItemRemoveOperationWithPath:path];
    // [op setDelegate:self];
    // [op start];
    // *error = [op error];

static NSError *_NSErrorWithFilePathAndErrno(id path, int code)
{
    NSString *pathKey = [path isKindOfClass:[NSURL class]] ? NSURLErrorKey : NSFilePathErrorKey;
    NSError *underlyingError = [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:nil];
    NSDictionary *userInfo = path ? [NSDictionary dictionaryWithObjects:(id[]){ path, underlyingError } forKeys:(id[]){ pathKey, NSUnderlyingErrorKey } count:2] : [NSDictionary dictionaryWithObjects:(id[]){ underlyingError } forKeys:(id[]){ NSUnderlyingErrorKey } count:1];
    
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:userInfo];
}

- (BOOL)setAttributes:(NSDictionary *)attributes ofItemAtPath:(NSString *)path error:(NSError **)error
{
    char buffer[BUG_COMPLIANT_PATH_MAX];
    
    if ([self getFileSystemRepresentation:buffer maxLength:BUG_COMPLIANT_PATH_MAX withPath:path])
    {
        NSNumber *posixPermissions = [attributes objectForKey:NSFilePosixPermissions];
        if (posixPermissions)
        {
            mode_t permissions = [posixPermissions shortValue];
            if (chmod(buffer, permissions) != 0)
            {
                if (error) {
                    *error = _NSErrorWithFilePathAndErrno(path, errno);
                }
                return NO;
            }
        }
        
        NSDate *creationDate = [attributes objectForKey:NSFileCreationDate];
        if (creationDate)
        {
            // Creation time is not stored by most Linux file systems.
            DEBUG_LOG("Setting file creation date is not supported (path: %s)", buffer);
        }
        
        NSDate *modificationDate = [attributes objectForKey:NSFileModificationDate];
        if (modificationDate)
        {
            NSTimeInterval modification = [modificationDate timeIntervalSince1970];
        
            struct timeval times[2];
            double wholeSeconds, fractionalSeconds = modf(modification, &wholeSeconds);
            times[0].tv_sec = wholeSeconds;
            times[0].tv_usec = lround(1000000.0 * fractionalSeconds);
            times[1] = times[0];

            if (utimes(buffer, times) != 0)
            {
                if (error) {
                    *error = _NSErrorWithFilePathAndErrno(path, errno);
                }
                return NO;
            }
        }
        
        return YES;
    }
    else
    {
        if (error) {
            *error = _NSErrorWithFilePathAndErrno(path, ENOENT);
        }
        return NO;
    }
}

- (NSDictionary *)fileAttributesAtPath:(NSString *)path traverseLink:(BOOL)yorn
{
    struct stat s;
    int err = 0;
    if (yorn)
    {
        err = _NSFileManagerStat(path, &s, YES);
    }
    else
    {
        err = _NSFileManagerStat(path, &s, NO);
    }
    if (err == -1)
    {
        return nil;
    }
    else
    {
        return [NSFileAttributes attributesWithStat:&s];
    }
}

- (NSDictionary *)attributesOfFileSystemForPath:(NSString *)path error:(NSError **)error
{
    char pathbuf[BUG_COMPLIANT_PATH_MAX];
    if (![path getFileSystemRepresentation:pathbuf maxLength:BUG_COMPLIANT_PATH_MAX])
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:-1 userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"file not found" } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
        }
        return nil;
    }
    
    struct statfs statbuf;
    if (statfs(pathbuf, &statbuf) != 0)
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSString stringWithUTF8String:strerror(errno)] } forKeys:(id[]){ NSLocalizedDescriptionKey } count:1]];
        }
        return nil;
    }
    
    #define FILESYSTEM_NUM_ATTRIBUTES 5
    
    NSString *keys[FILESYSTEM_NUM_ATTRIBUTES] = {
        NSFileSystemNumber,
        NSFileSystemSize,
        NSFileSystemFreeSize,
        NSFileSystemNodes,
        NSFileSystemFreeNodes
    };
    
    unsigned long long blocksize = statbuf.f_bsize;
    long fsnumber;
    memcpy(&fsnumber, &statbuf.f_fsid, sizeof(fsnumber));
    
    NSNumber *objects[FILESYSTEM_NUM_ATTRIBUTES] = {
        [NSNumber numberWithUnsignedLong:fsnumber],
        [NSNumber numberWithUnsignedLongLong:blocksize * (unsigned long long)statbuf.f_blocks],
        [NSNumber numberWithUnsignedLongLong:blocksize * (unsigned long long)statbuf.f_bavail],
        [NSNumber numberWithLong:statbuf.f_files],
        [NSNumber numberWithLong:statbuf.f_ffree],
    };
    
    if (error)
    {
        *error = nil;
    }
    
    return [NSDictionary dictionaryWithObjects:objects forKeys:keys count:FILESYSTEM_NUM_ATTRIBUTES];
    #undef FILESYSTEM_NUM_ATTRIBUTES
}

- (NSString *)currentDirectoryPath
{
    char buffer[BUG_COMPLIANT_PATH_MAX];
    if (getcwd(buffer, BUG_COMPLIANT_PATH_MAX) != NULL)
    {
        return [self stringWithFileSystemRepresentation:buffer length:strlen(buffer)];
    }
    else
    {
        return nil;
    }
}

- (BOOL)changeCurrentDirectoryPath:(NSString*)path
{
    char buffer[BUG_COMPLIANT_PATH_MAX];
    if ([self getFileSystemRepresentation:buffer maxLength:BUG_COMPLIANT_PATH_MAX withPath:path])
    {
        return chdir(buffer) == 0;
    }
    else
    {
        return NO;
    }
}

- (BOOL)changeFileAttributes:(NSDictionary *)attributes atPath:(NSString *)path
{
    return [self setAttributes:attributes ofItemAtPath:path error:nil];
}

// Deprecated since macOS 10.5 but still part of the interface: the shallow contents of the
// directory, or nil when it cannot be read.
- (NSArray *)directoryContentsAtPath:(NSString *)path
{
    return [self contentsOfDirectoryAtPath:path error:NULL];
}

- (NSArray *)contentsOfDirectoryAtPath:(NSString *)path error:(NSError **)error
{
    return [self directoryContentsAtPath:path matchingExtension:nil options:0 keepExtension:YES error:error];
}

- (NSArray *)subpathsOfDirectoryAtPath:(NSString *)path error:(NSError **)error
{
    return [self directoryContentsAtPath:path matchingExtension:nil options:NSDirectoryEnumerationRecursive keepExtension:YES error:error];
}

- (BOOL)createSymbolicLinkAtPath:(NSString *)path withDestinationPath:(NSString *)destPath error:(NSError **)error
{
    if (error)
    {
        *error = nil;
    }
    BOOL shouldLink = YES;
    if (NS_EXTRA(NSFileManager, self)->_flags.shouldLinkItemAtPathToPath)
    {
        shouldLink = [NS_EXTRA(NSFileManager, self)->_delegate fileManager:self shouldLinkItemAtPath:path toPath:destPath];
    }
    if (!shouldLink)
    {
        return NO;
    }
    int err = symlink([destPath UTF8String], [path fileSystemRepresentation]);
    if (err == -1)
    {
        if (error)
        {
            *error = _NSFileErrorWithErrno(errno, path, NO, nil);
        }
        return NO;
    }
    return YES;
}

- (NSString *)destinationOfSymbolicLinkAtPath:(NSString *)path error:(NSError **)error
{
    char destination[PATH_MAX];
    ssize_t length = readlink([path fileSystemRepresentation], destination, sizeof(destination));
    if (length < 0 || (size_t)length == sizeof(destination))
    {
        int savedError = length < 0 ? errno : ENAMETOOLONG;
        if (error)
        {
            *error = _NSFileItemReadError(savedError, path);
        }
        return nil;
    }
    return [self stringWithFileSystemRepresentation:destination length:(NSUInteger)length];
}

- (NSString *)pathContentOfSymbolicLinkAtPath:(NSString *)path
{
    return [self destinationOfSymbolicLinkAtPath:path error:NULL];
}


- (BOOL)copyItemAtPath:(NSString *)srcPath toPath:(NSString *)dstPath error:(NSError **)error
{
    if (error != NULL)
    {
        *error = nil;
    }
    // A missing source is a read error that names only the source; the destination's parent is not
    // created, so a missing one fails the copy with its errno.
    struct stat st;
    if (_NSFileManagerStat(srcPath, &st, NO) != 0)
    {
        int err = errno;
        if (error)
        {
            *error = err == ENOENT ? _NSFileErrorWithErrno(err, srcPath, YES, nil)
                                   : _NSFileTransferErrorWithErrno(err, srcPath, dstPath, @"Copy", NO);
        }
        return NO;
    }
    if (_NSFileManagerStat(dstPath, &st, NO) == 0)
    {
        if (error)
        {
            *error = _NSFileTransferErrorWithErrno(EEXIST, srcPath, dstPath, @"Copy", NO);
        }
        return NO;
    }
    copyfile_flags_t flags = COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW_SRC | COPYFILE_EXCL;
    int err = copyfile([srcPath fileSystemRepresentation], [dstPath fileSystemRepresentation], NULL, flags);

    if (err != 0)
    {
        if (error)
        {
            *error = _NSFileTransferErrorWithErrno(errno, srcPath, dstPath, @"Copy", NO);
        }
        return NO;
    }
    return YES;
}

- (BOOL)copyItemAtURL:(NSURL *)srcURL toURL:(NSURL *)dstURL error:(NSError **)error
{
    return [self copyItemAtPath:srcURL.path toPath:dstURL.path error:error];
}

// QUIRK: the legacy -copyPath:toPath:handler: reports to its handler per item, instead of once
// per call. Documented only loosely (the pages say willProcessPath: is sent "when it begins a copy" and that the
// error dictionary has a path and an error text). Evidence: black-box observation on macOS 10.14.4 (x86_64 and i386)
// and 26.7.3 (tier 2), identical on all three:
//  - -fileManager:willProcessPath: is sent for every item with its destination path (a directory first, then its
//    entries in directory order), before that destination exists; it is not sent for a missing source or a
//    destination whose parent is not a directory.
//  - -fileManager:shouldProceedAfterError: gets a dictionary with exactly @"Path" and @"Error". The path is the
//    source for a missing source, the destination for an existing destination or a destination that cannot be
//    created, and the parent for a parent that is not a directory. The text differs for a
//    file and a directory that cannot be created. All error texts here and below are our own.
//  - The destination's parent must exist (nothing is created for it). A destination that exists is an error.
//  - A YES from the callback continues with the next item (the failed directory's contents are skipped) and the call
//    returns YES; NO stops the copy and returns NO. Without a handler or the callback every error returns NO.
//  - A nil source or destination is an error without a path: with a handler that has the error callback it raises
//    NSInvalidArgumentException (the error dictionary cannot hold a nil path), otherwise the call returns NO.
// Test: tests/nsfilemanager-copypath-handler.m
static BOOL __NSLegacyCopyFailed(NSFileManager *fm, id handler, NSString *path, NSString *text)
{
    if (![handler respondsToSelector:@selector(fileManager:shouldProceedAfterError:)])
    {
        return NO;
    }
    return [handler fileManager:fm shouldProceedAfterError:[NSDictionary dictionaryWithObjects:(id[]){ path, text } forKeys:(id[]){ @"Path", @"Error" } count:2]];
}

// Returns whether the copy should go on (YES also when the handler approved an error).
static BOOL __NSLegacyCopyItem(NSFileManager *fm, NSString *src, NSString *dest, id handler, BOOL isRoot)
{
    struct stat sourceStat;
    if (lstat([src fileSystemRepresentation], &sourceStat) != 0)
    {
        return __NSLegacyCopyFailed(fm, handler, src, @"The item cannot be opened");
    }
    BOOL isDirectory = S_ISDIR(sourceStat.st_mode);

    if (isRoot)
    {
        NSString *parent = [dest stringByDeletingLastPathComponent];
        struct stat parentStat;
        if (stat([(parent.length > 0 ? parent : @".") fileSystemRepresentation], &parentStat) != 0 || !S_ISDIR(parentStat.st_mode))
        {
            return __NSLegacyCopyFailed(fm, handler, parent, @"The item cannot be opened");
        }
    }

    if ([handler respondsToSelector:@selector(fileManager:willProcessPath:)])
    {
        [handler fileManager:fm willProcessPath:dest];
    }

    struct stat destStat;
    NSString *failure = isDirectory ? @"The folder cannot be made" : @"The file cannot be made";
    if (lstat([dest fileSystemRepresentation], &destStat) == 0)
    {
        return __NSLegacyCopyFailed(fm, handler, dest, failure);
    }

    if (!isDirectory)
    {
        if (![fm copyItemAtPath:src toPath:dest error:NULL])
        {
            return __NSLegacyCopyFailed(fm, handler, dest, failure);
        }
        return YES;
    }

    if (![fm createDirectoryAtPath:dest withIntermediateDirectories:NO attributes:nil error:NULL])
    {
        return __NSLegacyCopyFailed(fm, handler, dest, failure);
    }
    NSArray *entries = [fm contentsOfDirectoryAtPath:src error:NULL];
    for (NSString *entry in entries)
    {
        if (!__NSLegacyCopyItem(fm, [src stringByAppendingPathComponent:entry], [dest stringByAppendingPathComponent:entry], handler, NO))
        {
            return NO;
        }
    }
    chmod([dest fileSystemRepresentation], sourceStat.st_mode & 07777);
    return YES;
}

- (BOOL)copyPath:(NSString *)src toPath:(NSString *)dest handler:(id)handler
{
    if (src == nil || dest == nil)
    {
        if ([handler respondsToSelector:@selector(fileManager:shouldProceedAfterError:)])
        {
            [NSException raise:NSInvalidArgumentException format:@"copyPath:toPath:handler: needs both paths"];
        }
        return NO;
    }
    return __NSLegacyCopyItem(self, src, dest, handler, YES);
}

// Paths reach the handler without trailing slashes.
static NSString *__NSLegacyWithoutTrailingSlashes(NSString *path)
{
    while (path.length > 1 && [path hasSuffix:@"/"])
    {
        path = [path substringToIndex:path.length - 1];
    }
    return path;
}

static void __NSLegacyWillProcess(NSFileManager *fm, id handler, NSString *path)
{
    if ([handler respondsToSelector:@selector(fileManager:willProcessPath:)])
    {
        [handler fileManager:fm willProcessPath:path];
    }
}

// QUIRK: the legacy -removeFileAtPath:handler: reports to its handler per item. Documented only loosely (the pages
// say the handler hears willProcessPath: before an item is removed and shouldProceedAfterError: on failure). Evidence:
// black-box observation on macOS 10.14.4 and 26.7.3 (tier 2), identical on both (10.14.4 i386 not observed):
//  - -fileManager:willProcessPath: is sent for every item, a directory before its entries, while the item still
//    exists; a nil or empty path is announced as it is and is a plain failure (NO) without an error callback.
//  - A missing item, or one that cannot be removed, sends -fileManager:shouldProceedAfterError: a dictionary of exactly
//    @"Path" (the item) and @"Error"; the call goes on, and returns YES, when it answers YES, and stops with NO when
//    it answers NO or when there is no handler. Without a handler a missing item is NO.
//  - A symbolic link is removed itself, never its target. Directories are emptied after making them accessible: a
//    directory inside the tree, or the root of it, without write or read permission does not stop the removal. The
//    directory that holds the root is never touched, so an item in a read-only directory is an error.
// Test: tests/nsfilemanager-legacy-remove-move-handler.m
static BOOL __NSLegacyRemoveItem(NSFileManager *fm, NSString *path, id handler)
{
    __NSLegacyWillProcess(fm, handler, path);

    struct stat itemStat;
    if (lstat([path fileSystemRepresentation], &itemStat) != 0)
    {
        return __NSLegacyCopyFailed(fm, handler, path, @"The item cannot be removed");
    }
    if (S_ISDIR(itemStat.st_mode))
    {
        if ((itemStat.st_mode & 0700) != 0700)
        {
            chmod([path fileSystemRepresentation], (itemStat.st_mode & 07777) | 0700);
        }
        for (NSString *entry in [fm contentsOfDirectoryAtPath:path error:NULL])
        {
            if (!__NSLegacyRemoveItem(fm, [path stringByAppendingPathComponent:entry], handler))
            {
                return NO;
            }
        }
        if (rmdir([path fileSystemRepresentation]) != 0)
        {
            return __NSLegacyCopyFailed(fm, handler, path, @"The item cannot be removed");
        }
        return YES;
    }
    if (unlink([path fileSystemRepresentation]) != 0)
    {
        return __NSLegacyCopyFailed(fm, handler, path, @"The item cannot be removed");
    }
    return YES;
}

- (BOOL)removeFileAtPath:(NSString *)path handler:(id)handler
{
    if (path.length == 0)
    {
        __NSLegacyWillProcess(self, handler, path);
        return NO;
    }
    return __NSLegacyRemoveItem(self, __NSLegacyWithoutTrailingSlashes(path), handler);
}

// QUIRK: the legacy -movePath:toPath:handler: reports to its handler as follows. Documented only
// loosely. Evidence: black-box observation on macOS 10.14.4 and 26.7.3 (tier 2), identical on both (10.14.4 i386 not
// observed):
//  - -fileManager:willProcessPath: is sent once, with the destination, before the move and whether or not it can
//    succeed (a directory is moved as a whole, not item by item).
//  - A destination that exists (a file or a directory, also the source itself) is an error whose dictionary has
//    @"Path" (the destination) and @"Error". A destination inside the source is one with @"Path"
//    (the source), @"ToPath" and @"Error". A move that fails
//    (missing source, missing parent of the destination, no permission) has the same three keys.
//    The first two return NO whatever the handler answers; the failed move returns what
//    the handler answers, and NO without a handler or an error callback.
//  - A nil source is reported like an existing destination; a nil destination is announced as nil and then, when the
//    handler has the error callback, raises NSInvalidArgumentException (the error dictionary cannot hold it), otherwise
//    is NO.
// Test: tests/nsfilemanager-legacy-remove-move-handler.m
- (BOOL)movePath:(NSString *)src toPath:(NSString *)dest handler:(id)handler
{
    if (dest == nil)
    {
        __NSLegacyWillProcess(self, handler, nil);
        if ([handler respondsToSelector:@selector(fileManager:shouldProceedAfterError:)])
        {
            [NSException raise:NSInvalidArgumentException format:@"movePath:toPath:handler: needs a destination"];
        }
        return NO;
    }
    dest = __NSLegacyWithoutTrailingSlashes(dest);
    __NSLegacyWillProcess(self, handler, dest);
    if (src == nil)
    {
        __NSLegacyCopyFailed(self, handler, dest, @"The destination is taken");
        return NO;
    }

    struct stat destStat;
    if (lstat([dest fileSystemRepresentation], &destStat) == 0)
    {
        __NSLegacyCopyFailed(self, handler, dest, @"The destination is taken");
        return NO;
    }

    NSString *error = nil;
    if ([dest hasPrefix:[__NSLegacyWithoutTrailingSlashes(src) stringByAppendingString:@"/"]])
    {
        error = @"An item cannot be moved into itself";
    }
    else if ([self moveItemAtPath:src toPath:dest error:NULL])
    {
        return YES;
    }
    BOOL answer = NO;
    if ([handler respondsToSelector:@selector(fileManager:shouldProceedAfterError:)])
    {
        NSDictionary *info = [NSDictionary dictionaryWithObjects:(id[]){ src, dest, error ?: @"The item cannot be moved" }
                                                         forKeys:(id[]){ @"Path", @"ToPath", @"Error" }
                                                           count:3];
        answer = [handler fileManager:self shouldProceedAfterError:info];
    }
    return error == nil && answer;
}

- (NSData *)contentsAtPath:(NSString *)path
{
    return [[[NSData alloc] initWithContentsOfFile:path] autorelease];
}

- (BOOL)moveItemAtPath:(NSString *)srcPath toPath:(NSString *)dstPath error:(NSError **)error
{
    if (error != NULL) {
        *error = nil;
    }

    BOOL exists = [self fileExistsAtPath:dstPath];
    if (exists)
    {
        if (error != NULL)
        {
            *error = _NSFileTransferErrorWithErrno(EEXIST, srcPath, dstPath, @"Move", NO);
        }
        return NO;
    }

    if (rename([srcPath fileSystemRepresentation], [dstPath fileSystemRepresentation]) != -1) {
        return YES;
    }

    if (errno == EXDEV) {
        // The destination is on another volume: a move is a copy followed by the removal of the source.
        NSError *copyError = nil;
        if (![self copyItemAtPath:srcPath toPath:dstPath error:&copyError]) {
            [self removeItemAtPath:dstPath error:NULL];
            if (error != NULL) {
                *error = copyError;
            }
            return NO;
        }
        return [self removeItemAtPath:srcPath error:error];
    }

    if (error != NULL) {
        *error = _NSFileTransferErrorWithErrno(errno, srcPath, dstPath, @"Move", NO);
    }
    return NO;
}

- (BOOL)moveItemAtURL:(NSURL *)srcURL toURL:(NSURL *)dstURL error:(NSError **)error
{
    return [self moveItemAtPath:srcURL.path toPath:dstURL.path error:error];
}

- (NSDirectoryEnumerator *)enumeratorAtPath:(NSString *)path
{
    return [[NSAllDescendantPathsEnumerator newWithPath:path prepend:nil attributes:nil cross:YES depth:1] autorelease];
}

#if __BLOCKS__
- (NSDirectoryEnumerator *)enumeratorAtURL:(NSURL *)url includingPropertiesForKeys:(NSArray *)keys options:(NSDirectoryEnumerationOptions)mask errorHandler:(BOOL (^)(NSURL *url, NSError *error))handler
{
    if (url == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"URL is nil"];
        return nil;
    }
    return [[[NSURLDirectoryEnumerator alloc] initWithURL:url includingPropertiesForKeys:keys options:mask errorHandler:handler] autorelease];
}
#endif /* __BLOCKS__ */

- (NSArray *)subpathsAtPath:(NSString *)path
{
    if (![self fileExistsAtPath:path])
    {
        return nil;
    }
    return [[self enumeratorAtPath:path] allObjects];
}

- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)maxLength withPath:(NSString *)path
{
    if ([path isEqual:@""])
    {
        // it is a known iOS bug (by unit test) to not zero out the buffer (or atleast zero index 0)
        return NO;
    }

    return CFStringGetFileSystemRepresentation((CFStringRef)path, buffer, maxLength);
}

static inline NSStringEncoding defaultEncoding()
{
    static NSStringEncoding encoding = 0;
    if (encoding == 0)
    {
        encoding = CFStringConvertEncodingToNSStringEncoding(CFStringFileSystemEncoding());
    }
    return encoding;
}

- (__strong const char *)fileSystemRepresentationWithPath:(NSString *)path
{
    CFIndex maxLen = CFStringGetMaximumSizeOfFileSystemRepresentation((CFStringRef)path);
    char *buffer = malloc(maxLen);
    if (buffer == NULL)
    {
        [NSException raise:NSMallocException format:@"unable to allocate to create representation"];
        return NULL;
    }

    if ([self getFileSystemRepresentation:buffer maxLength:maxLen withPath:path])
    {
        return [[NSData dataWithBytesNoCopy:buffer length:maxLen] bytes];
    }
    else
    {
        free(buffer);
        [NSException raise:NSInvalidArgumentException format:@"unable to convert path %@", path];
        return nil;
    }

}

- (NSString *)stringWithFileSystemRepresentation:(const char *)str length:(NSUInteger)len
{
    return [[[NSString alloc] initWithBytes:str length:len encoding:defaultEncoding()] autorelease];
}

#pragma mark - Hard links, content comparison and item replacement

// Cocoa-domain error for a failed file operation. Read failures of a missing item are reported
// as NSFileReadNoSuchFileError, write-side ones as NSFileNoSuchFileError, like the path-based
// calls of the same family.
static NSError *_NSCocoaErrorForErrno(int err, NSString *path, BOOL reading)
{
    return _NSFileErrorWithErrno(err, path, reading, nil);
}

- (BOOL)_linkItemAtFileSystemPath:(const char *)src toFileSystemPath:(const char *)dst failedPath:(NSString **)failed
{
    struct stat st;
    if (lstat(src, &st) != 0)
    {
        *failed = [self stringWithFileSystemRepresentation:src length:strlen(src)];
        return NO;
    }
    if (S_ISDIR(st.st_mode))
    {
        // A directory is recreated and its entries are linked one by one.
        if (mkdir(dst, st.st_mode & 07777) != 0)
        {
            *failed = [self stringWithFileSystemRepresentation:dst length:strlen(dst)];
            return NO;
        }
        DIR *dir = opendir(src);
        if (dir == NULL)
        {
            *failed = [self stringWithFileSystemRepresentation:src length:strlen(src)];
            return NO;
        }
        BOOL ok = YES;
        int savedErrno = 0;
        struct dirent *entry;
        while (ok && (entry = readdir(dir)) != NULL)
        {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            {
                continue;
            }
            char childSrc[BUG_COMPLIANT_PATH_MAX], childDst[BUG_COMPLIANT_PATH_MAX];
            if (snprintf(childSrc, sizeof(childSrc), "%s/%s", src, entry->d_name) >= (int)sizeof(childSrc) ||
                snprintf(childDst, sizeof(childDst), "%s/%s", dst, entry->d_name) >= (int)sizeof(childDst))
            {
                errno = ENAMETOOLONG;
                ok = NO;
                *failed = [self stringWithFileSystemRepresentation:src length:strlen(src)];
                break;
            }
            ok = [self _linkItemAtFileSystemPath:childSrc toFileSystemPath:childDst failedPath:failed];
        }
        if (!ok)
        {
            savedErrno = errno;
        }
        closedir(dir);
        if (!ok)
        {
            errno = savedErrno;
        }
        return ok;
    }
    if (link(src, dst) != 0)
    {
        *failed = [self stringWithFileSystemRepresentation:dst length:strlen(dst)];
        return NO;
    }
    return YES;
}

- (BOOL)linkItemAtPath:(NSString *)srcPath toPath:(NSString *)dstPath error:(NSError **)error
{
    if (error)
    {
        *error = nil;
    }
    if (NS_EXTRA(NSFileManager, self)->_flags.shouldLinkItemAtPathToPath && ![NS_EXTRA(NSFileManager, self)->_delegate fileManager:self shouldLinkItemAtPath:srcPath toPath:dstPath])
    {
        return NO;
    }
    char src[BUG_COMPLIANT_PATH_MAX], dst[BUG_COMPLIANT_PATH_MAX];
    if (![self getFileSystemRepresentation:src maxLength:sizeof(src) withPath:srcPath] ||
        ![self getFileSystemRepresentation:dst maxLength:sizeof(dst) withPath:dstPath])
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(ENOENT, srcPath, YES);
        }
        return NO;
    }
    struct stat st;
    if (lstat(src, &st) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, srcPath, YES);
        }
        return NO;
    }
    NSString *failedPath = nil;
    if (![self _linkItemAtFileSystemPath:src toFileSystemPath:dst failedPath:&failedPath])
    {
        if (error)
        {
            *error = _NSFileTransferErrorWithErrno(errno, srcPath, dstPath, @"Link", NO);
        }
        return NO;
    }
    return YES;
}

- (BOOL)linkPath:(NSString *)source toPath:(NSString *)destination handler:(id)handler
{
    if ([source length] == 0 || [destination length] == 0)
        return NO;

    // The existing recursive link operation reports a single failure.
    __NSLegacyWillProcess(self, handler, destination);
    NSError *error = nil;
    if ([self linkItemAtPath:source toPath:destination error:&error])
        return YES;
    NSString *path = [[error userInfo] objectForKey:NSFilePathErrorKey];
    return __NSLegacyCopyFailed(self, handler, path != nil ? path : destination,
                               error != nil ? [error localizedDescription] : @"The link could not be created");
}

- (BOOL)linkItemAtURL:(NSURL *)srcURL toURL:(NSURL *)dstURL error:(NSError **)error
{
    return [self linkItemAtPath:srcURL.path toPath:dstURL.path error:error];
}

- (BOOL)createSymbolicLinkAtPath:(NSString *)path pathContent:(NSString *)otherpath
{
    return [self createSymbolicLinkAtPath:path withDestinationPath:otherpath error:NULL];
}

- (BOOL)createSymbolicLinkAtURL:(NSURL *)url withDestinationURL:(NSURL *)destURL error:(NSError **)error
{
    return [self createSymbolicLinkAtPath:url.path withDestinationPath:destURL.path error:error];
}

- (NSDictionary *)fileSystemAttributesAtPath:(NSString *)path
{
    return [self attributesOfFileSystemForPath:path error:NULL];
}

static BOOL _NSFileContentsEqual(const char *a, const char *b);

static BOOL _NSRegularFilesEqual(const char *a, const char *b)
{
    int fa = open(a, O_RDONLY);
    int fb = open(b, O_RDONLY);
    BOOL equal = fa >= 0 && fb >= 0;
    while (equal)
    {
        char bufA[16384], bufB[16384];
        ssize_t na = read(fa, bufA, sizeof(bufA));
        if (na < 0)
        {
            equal = NO;
            break;
        }
        // Fill bufB with exactly as many bytes as bufA got, so short reads cannot cause a false mismatch.
        ssize_t got = 0;
        while (got < na)
        {
            ssize_t n = read(fb, bufB + got, (size_t)(na - got));
            if (n <= 0)
            {
                break;
            }
            got += n;
        }
        if (got != na || memcmp(bufA, bufB, (size_t)na) != 0)
        {
            equal = NO;
        }
        else if (na == 0)
        {
            break;
        }
    }
    if (fa >= 0)
    {
        close(fa);
    }
    if (fb >= 0)
    {
        close(fb);
    }
    return equal;
}

static int _NSNameCompare(const void *x, const void *y)
{
    return strcmp(*(char *const *)x, *(char *const *)y);
}

static BOOL _NSDirectoriesEqual(const char *a, const char *b)
{
    char **namesA[2] = {NULL, NULL};
    size_t count[2] = {0, 0}, capacity[2] = {0, 0};
    const char *roots[2] = {a, b};
    BOOL ok = YES;
    for (int i = 0; i < 2 && ok; i++)
    {
        DIR *dir = opendir(roots[i]);
        if (dir == NULL)
        {
            ok = NO;
            break;
        }
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL)
        {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            {
                continue;
            }
            if (count[i] == capacity[i])
            {
                size_t newCapacity = capacity[i] ? capacity[i] * 2 : 32;
                char **grown = realloc(namesA[i], newCapacity * sizeof(char *));
                if (grown == NULL)
                {
                    ok = NO;
                    break;
                }
                namesA[i] = grown;
                capacity[i] = newCapacity;
            }
            char *copy = strdup(entry->d_name);
            if (copy == NULL)
            {
                ok = NO;
                break;
            }
            namesA[i][count[i]++] = copy;
        }
        closedir(dir);
    }
    if (ok && count[0] != count[1])
    {
        ok = NO;
    }
    if (ok)
    {
        qsort(namesA[0], count[0], sizeof(char *), _NSNameCompare);
        qsort(namesA[1], count[1], sizeof(char *), _NSNameCompare);
        for (size_t i = 0; ok && i < count[0]; i++)
        {
            char pa[BUG_COMPLIANT_PATH_MAX], pb[BUG_COMPLIANT_PATH_MAX];
            if (strcmp(namesA[0][i], namesA[1][i]) != 0 ||
                snprintf(pa, sizeof(pa), "%s/%s", a, namesA[0][i]) >= (int)sizeof(pa) ||
                snprintf(pb, sizeof(pb), "%s/%s", b, namesA[1][i]) >= (int)sizeof(pb))
            {
                ok = NO;
                break;
            }
            ok = _NSFileContentsEqual(pa, pb);
        }
    }
    for (int i = 0; i < 2; i++)
    {
        for (size_t j = 0; j < count[i]; j++)
        {
            free(namesA[i][j]);
        }
        free(namesA[i]);
    }
    return ok;
}

// Items are equal when they are the same file, or of the same kind with equal contents. Symbolic
// links are compared by their destination text, not by what they point at.
static BOOL _NSFileContentsEqual(const char *a, const char *b)
{
    struct stat sa, sb;
    if (lstat(a, &sa) != 0 || lstat(b, &sb) != 0)
    {
        return NO;
    }
    if (sa.st_dev == sb.st_dev && sa.st_ino == sb.st_ino)
    {
        return YES;
    }
    if ((sa.st_mode & S_IFMT) != (sb.st_mode & S_IFMT))
    {
        return NO;
    }
    if (S_ISLNK(sa.st_mode))
    {
        char la[PATH_MAX], lb[PATH_MAX];
        ssize_t na = readlink(a, la, sizeof(la));
        ssize_t nb = readlink(b, lb, sizeof(lb));
        return na >= 0 && na == nb && memcmp(la, lb, (size_t)na) == 0;
    }
    if (S_ISREG(sa.st_mode))
    {
        return sa.st_size == sb.st_size && _NSRegularFilesEqual(a, b);
    }
    if (S_ISDIR(sa.st_mode))
    {
        return _NSDirectoriesEqual(a, b);
    }
    return NO;
}

- (BOOL)contentsEqualAtPath:(NSString *)path1 andPath:(NSString *)path2
{
    char a[BUG_COMPLIANT_PATH_MAX], b[BUG_COMPLIANT_PATH_MAX];
    if (![self getFileSystemRepresentation:a maxLength:sizeof(a) withPath:path1] ||
        ![self getFileSystemRepresentation:b maxLength:sizeof(b) withPath:path2])
    {
        return NO;
    }
    return _NSFileContentsEqual(a, b);
}

- (BOOL)replaceItemAtURL:(NSURL *)originalItemURL withItemAtURL:(NSURL *)newItemURL backupItemName:(NSString *)backupItemName options:(NSFileManagerItemReplacementOptions)options resultingItemURL:(NSURL **)resultingURL error:(NSError **)error
{
    if (error)
    {
        *error = nil;
    }
    if (resultingURL)
    {
        *resultingURL = nil;
    }
    NSString *original = originalItemURL.path;
    NSString *replacement = newItemURL.path;
    struct stat st, newStat;
    BOOL originalExists = YES;
    if (lstat([original fileSystemRepresentation], &st) != 0)
    {
        // Without an original there is nothing to replace: the new item is moved into place.
        if (errno != ENOENT)
        {
            if (error)
            {
                *error = _NSCocoaErrorForErrno(errno, original, NO);
            }
            return NO;
        }
        originalExists = NO;
    }
    if (lstat([replacement fileSystemRepresentation], &newStat) != 0)
    {
        // A missing new item is reported as a generic write error rather than as "no such file".
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:[NSDictionary dictionaryWithObjects:(id[]){ replacement } forKeys:(id[]){ NSFilePathErrorKey } count:1]];
        }
        return NO;
    }
    if (S_ISREG(newStat.st_mode) && _NSSyncFile([replacement fileSystemRepresentation]) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, replacement, NO);
        }
        return NO;
    }

    // A backup that would not be kept is not made: the name is then neither used nor touched, so that no name can
    // make the call remove anything. On macOS too an empty name or the original's own works without the option.
    NSString *backup = nil, *old = nil; // the backup's path, and where the original goes until it gets that name
    if (originalExists && backupItemName != nil && (options & NSFileManagerItemReplacementWithoutDeletingBackupItem))
    {
        int refused = _NSCheckBackupName(backupItemName, original, replacement);
        if (refused != 0)
        {
            if (error)
            {
                *error = _NSCocoaErrorForErrno(refused, original, NO);
            }
            return NO;
        }
        NSString *directory = [original stringByDeletingLastPathComponent];
        backup = [directory stringByAppendingPathComponent:backupItemName];
        old = [directory stringByAppendingPathComponent:
               [NSString stringWithFormat:@".replaceItem.%@", [[NSProcessInfo processInfo] globallyUniqueString]]];
    }

    // A symbolic link on either side keeps its own metadata: the link itself is replaced, never what it points at.
    // macOS instead refuses a link as the original (measured); replacing it loses nothing.
    if (originalExists && !(options & NSFileManagerItemReplacementUsingNewMetadataOnly) &&
        !S_ISLNK(st.st_mode) && !S_ISLNK(newStat.st_mode) &&
        _NSKeepMetadata([original fileSystemRepresentation], &st, [replacement fileSystemRepresentation], &newStat) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, replacement, NO);
        }
        return NO;
    }

    // rename() cannot put an item over a directory that has contents, or change the kind of an item.
    BOOL swap = originalExists && (S_ISDIR(st.st_mode) || S_ISDIR(newStat.st_mode));
    // The backup of a file is a second name for it, made first. Where the host refuses a hard link (FAT, another
    // user's file), the two names are swapped instead.
    if (!swap && backup != nil &&
        linkat(AT_FDCWD, [original fileSystemRepresentation], AT_FDCWD, [old fileSystemRepresentation], 0) != 0)
    {
        swap = YES;
    }

    if (!swap)
    {
        // One step: the original's path is never empty.
        if (rename([replacement fileSystemRepresentation], [original fileSystemRepresentation]) != 0)
        {
            int savedErrno = errno;
            if (old != nil)
            {
                unlink([old fileSystemRepresentation]);
            }
            if (error)
            {
                *error = _NSCocoaErrorForErrno(savedErrno, original, NO);
            }
            return NO;
        }
    }
    else
    {
        // The two names are swapped, then the old item leaves the new item's path. Where the file system has no
        // exchange (NFS, FUSE), libsystem does three renames and the original's path is briefly empty; there the
        // AppleDouble files of a file system without extended attributes are not swapped. Linux overlayfs
        // exchanges, except a directory of the lower layer (EXDEV, as for a plain rename).
        // Swapping a directory with itself would end in removing it.
        if ((st.st_dev == newStat.st_dev && st.st_ino == newStat.st_ino) ||
            renamex_np([replacement fileSystemRepresentation], [original fileSystemRepresentation], RENAME_SWAP) != 0)
        {
            if (error)
            {
                int code = st.st_dev == newStat.st_dev && st.st_ino == newStat.st_ino ? EINVAL : errno;
                *error = _NSCocoaErrorForErrno(code, original, NO);
            }
            return NO;
        }
        if (backup == nil)
        {
            if (![self removeItemAtPath:replacement error:NULL])
            {
                NSLog(@"replaceItemAtURL: could not remove the replaced item, now at %@", replacement);
            }
        }
        else if (rename([replacement fileSystemRepresentation], [old fileSystemRepresentation]) != 0)
        {
            NSError *failure = _NSCocoaErrorForErrno(errno, backup, NO);
            if (renamex_np([replacement fileSystemRepresentation], [original fileSystemRepresentation], RENAME_SWAP) != 0)
            {
                // The original's content stays at the new item's path: say so, the caller must not delete it.
                failure = [NSError errorWithDomain:[failure domain] code:[failure code] userInfo:[NSDictionary dictionaryWithObjects:(id[]){ newItemURL } forKeys:(id[]){ NSFileOriginalItemLocationKey } count:1]];
            }
            if (error)
            {
                *error = failure;
            }
            return NO;
        }
    }
    if (backup != nil)
    {
        _NSMoveToBackupName(self, old, backup);
    }
    if (resultingURL)
    {
        *resultingURL = originalItemURL;
    }
    return YES;
}

- (BOOL)trashItemAtURL:(NSURL *)url resultingItemURL:(NSURL **)outResultingURL error:(NSError **)error
{
    if (error)
    {
        *error = nil;
    }
    if (outResultingURL)
    {
        *outResultingURL = nil;
    }
    if (!url.isFileURL)
    {
        if (error)
        {
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnsupportedSchemeError
                                     userInfo:url ? [NSDictionary dictionaryWithObjects:(id[]){ url } forKeys:(id[]){ NSURLErrorKey } count:1] : nil];
        }
        return NO;
    }
    NSString *path = url.path;
    struct stat st;
    if (lstat([path fileSystemRepresentation], &st) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, path, NO);
        }
        return NO;
    }
    // The volume is the one the item's parent is on: a symbolic link is trashed itself, not what it points to.
    int trashErrno;
    NSString *trash = _NSTrashPathForItem([path stringByDeletingLastPathComponent], YES, &trashErrno);
    if (trash == nil)
    {
        if (error)
        {
            *error = _NSTrashUnavailableError(trashErrno, url);
        }
        return NO;
    }
    NSString *name = [path lastPathComponent];
    NSString *base = [name stringByDeletingPathExtension];
    NSString *extension = [name pathExtension];
    NSString *target = [trash stringByAppendingPathComponent:name];
    // An existing trashed item of the same name is kept; the new one gets a counter in its name.
    for (int n = 2; lstat([target fileSystemRepresentation], &st) == 0; n++)
    {
        NSString *candidate = extension.length ? [NSString stringWithFormat:@"%@ %d.%@", base, n, extension]
                                               : [NSString stringWithFormat:@"%@ %d", base, n];
        target = [trash stringByAppendingPathComponent:candidate];
    }
    if (rename([path fileSystemRepresentation], [target fileSystemRepresentation]) != 0)
    {
        if (error)
        {
            *error = _NSCocoaErrorForErrno(errno, path, NO);
        }
        return NO;
    }
    if (outResultingURL)
    {
        *outResultingURL = [NSURL fileURLWithPath:target];
    }
    return YES;
}

#pragma mark - iCloud (no ubiquity containers exist)

- (id <NSObject, NSCopying, NSCoding>)ubiquityIdentityToken
{
    return nil;
}

- (NSURL *)URLForUbiquityContainerIdentifier:(NSString *)containerIdentifier
{
    return nil;
}

- (BOOL)isUbiquitousItemAtURL:(NSURL *)url
{
    return NO;
}

- (BOOL)setUbiquitous:(BOOL)flag itemAtURL:(NSURL *)url destinationURL:(NSURL *)destinationURL error:(NSError **)error
{
    if (error)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
    }
    return NO;
}

- (BOOL)startDownloadingUbiquitousItemAtURL:(NSURL *)url error:(NSError **)error
{
    if (error)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
    }
    return NO;
}

- (BOOL)evictUbiquitousItemAtURL:(NSURL *)url error:(NSError **)error
{
    if (error)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteUnknownError userInfo:nil];
    }
    return NO;
}

- (NSURL *)URLForPublishingUbiquitousItemAtURL:(NSURL *)url expirationDate:(NSDate **)outDate error:(NSError **)error
{
    if (outDate)
    {
        *outDate = nil;
    }
    if (error)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
    }
    return nil;
}

@end
