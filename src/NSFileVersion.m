// Copyright (C) 2026 Darling Team
//
// NSFileVersion on a per-user version store. Written from the public documentation.
//
// QUIRK: macOS keeps versions in a store of its own; this one is not shared with it. Layout, in
// <Application Support>/FileVersions:
//   <SHA-256 of the item's resolved path>/.lock
//   <SHA-256>/<version UUID>/info.plist
//   <SHA-256>/<version UUID>/contents/<name of the item>
// Versions follow the path, not the file: they do not follow a moved or renamed item, and a new
// file at the path of a deleted one inherits its versions. Copies of deleted documents stay on
// disk, and nothing reclaims discardable ones. Nothing here creates conflicts.
// A version is built under a hidden name, flushed to disk and renamed into place, so an
// interrupted call leaves no partial version.

#import <Foundation/NSFileVersion.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSSortDescriptor.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSUUID.h>
#import <Foundation/NSValue.h>

#import "NSFileManagerInternal.h"

#include <CommonCrypto/CommonDigest.h>
#include <copyfile.h>
#if __BLOCKS__
#include <dispatch/dispatch.h>
#endif /* __BLOCKS__ */
#include <errno.h>
#include <fcntl.h>
#include <fts.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

struct NSFileVersionPrivate {
    NSString *itemPath;
    NSString *identifier;
};

// GUESS: the persistent identifier of the current version, which has no stored copy.
static NSString *const CurrentIdentifier = @"current";
static NSString *const PathKey = @"Path";
static NSString *const SecondsKey = @"ModificationSeconds";
static NSString *const NanosecondsKey = @"ModificationNanoseconds";
static NSString *const AddedSecondsKey = @"AddedSeconds";
static NSString *const AddedMicrosecondsKey = @"AddedMicroseconds";
static NSString *const IdentifierKey = @"Identifier";
static NSString *const ComputerKey = @"Computer";
static NSString *const DiscardableKey = @"Discardable";

static BOOL Fail(NSError **error, NSString *domain, NSInteger code, NSString *path)
{
    if (error)
    {
        NSDictionary *info = path ? [NSDictionary dictionaryWithObject:path forKey:NSFilePathErrorKey] : nil;
        *error = [NSError errorWithDomain:domain code:code userInfo:info];
    }
    return NO;
}

static BOOL FailErrno(NSError **error, NSString *path)
{
    return Fail(error, NSPOSIXErrorDomain, errno, path);
}

// Not the default manager: an application's delegate must not skip parts of a copy or removal.
static NSFileManager *Files(void)
{
    return [[[NSFileManager alloc] init] autorelease];
}

static BOOL Exists(NSString *path)
{
    struct stat st;
    return path != nil && stat([path fileSystemRepresentation], &st) == 0;
}

// An item path from ResolvedPath is looked up by its own bytes, never by another spelling.
static BOOL ItemExists(NSString *path)
{
    struct stat st;
    return path != nil && stat([path UTF8String], &st) == 0;
}

// Whether `path` is `directory` or lies below it, by file identity and not by spelling.
static BOOL Contains(NSString *directory, NSString *path)
{
    struct stat outer, st;
    if (stat([directory UTF8String], &outer) != 0)
    {
        return NO;
    }
    for (;;)
    {
        if (stat([path UTF8String], &st) == 0 && st.st_dev == outer.st_dev && st.st_ino == outer.st_ino)
        {
            return YES;
        }
        NSString *parent = [path stringByDeletingLastPathComponent];
        if ([parent length] == 0 || [parent isEqualToString:path])
        {
            return NO;
        }
        path = parent;
    }
}

static NSString *StoreRoot(void)
{
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    return [paths count] ? [[paths objectAtIndex:0] stringByAppendingPathComponent:@"FileVersions"] : nil;
}

static NSString *ItemDirectory(NSString *itemPath)
{
    const char *bytes = [itemPath UTF8String];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes, (CC_LONG)strlen(bytes), digest);
    NSMutableString *name = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
    {
        [name appendFormat:@"%02x", digest[i]];
    }
    return [StoreRoot() stringByAppendingPathComponent:name];
}

static NSString *Decomposed(NSString *path)
{
    return [NSString stringWithUTF8String:[path fileSystemRepresentation]];
}

// The bytes under which the path exists, or NULL. The composed spelling finds a precomposed name on
// disk from a decomposed path.
static const char *ExistingSpelling(NSString *path)
{
    struct stat st;
    const char *found = _NSFileManagerExistingSpelling(path, &st, YES);
    return found ? found : _NSFileManagerExistingSpelling([path precomposedStringWithCanonicalMapping], &st, YES);
}

// The paths a missing item's versions may be filed under, the usual one first. A parent that is
// missing too may be spelled either way.
static NSArray *MissingSpellings(NSString *path)
{
    char resolved[PATH_MAX];
    NSString *parent = [path stringByDeletingLastPathComponent];
    parent = [parent length] ? parent : @".";
    const char *found = ExistingSpelling(parent);
    NSArray *bases = found && realpath(found, resolved)
        ? [NSArray arrayWithObject:[NSString stringWithUTF8String:resolved]]
        : [NSArray arrayWithObjects:Decomposed(parent), parent, [parent precomposedStringWithCanonicalMapping], nil];
    NSString *name = [path lastPathComponent];
    NSMutableArray *spellings = [NSMutableArray array];
    for (NSString *base in bases)
    {
        [spellings addObject:[base stringByAppendingPathComponent:Decomposed(name)]];
        [spellings addObject:[base stringByAppendingPathComponent:name]];
        [spellings addObject:[base stringByAppendingPathComponent:[name precomposedStringWithCanonicalMapping]]];
    }
    return spellings;
}

// The path with symbolic links resolved, spelled as the file system holds it. The last component
// need not exist.
static NSString *ResolvedPath(NSString *path)
{
    if ([path length] == 0)
    {
        return nil;
    }
    char resolved[PATH_MAX];
    const char *found = ExistingSpelling(path);
    if (found != NULL)
    {
        return realpath(found, resolved) ? [NSString stringWithUTF8String:resolved] : nil;
    }
    return [MissingSpellings(path) objectAtIndex:0];
}

static NSString *ResolvedURLPath(NSURL *url)
{
    return [url isFileURL] ? ResolvedPath([url path]) : nil;
}

// Opens a directory of the caller's own without following a link, or answers -1.
static int OpenOwnDirectory(NSString *path, NSError **error)
{
    int fd = open([path fileSystemRepresentation], O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    struct stat st;
    if (fd < 0 || fstat(fd, &st) != 0)
    {
        FailErrno(error, path);
    }
    else if (st.st_uid != geteuid())
    {
        Fail(error, NSCocoaErrorDomain, NSFileWriteNoPermissionError, path);
    }
    else
    {
        return fd;
    }
    if (fd >= 0)
    {
        close(fd);
    }
    return -1;
}

// A directory of the caller's own that nobody else can enter.
static BOOL MakePrivateDirectory(NSString *path, NSError **error)
{
    if (mkdir([path fileSystemRepresentation], 0700) != 0 && errno != EEXIST)
    {
        return FailErrno(error, path);
    }
    int fd = OpenOwnDirectory(path, error);
    if (fd < 0)
    {
        return NO;
    }
    BOOL private = fchmod(fd, 0700) == 0 || FailErrno(error, path);
    close(fd);
    return private;
}

// Changes a directory of the store without following a link. One that its owner cannot read cannot
// be opened, so it is then changed by name.
static BOOL ChangeMode(const char *path, mode_t mode)
{
    int fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
    {
        return fchmodat(AT_FDCWD, path, mode, AT_SYMLINK_NOFOLLOW) == 0;
    }
    BOOL changed = fchmod(fd, mode) == 0;
    close(fd);
    return changed;
}

// Only the owner of an item's store directory removes versions, as only the owner adds them.
static BOOL OwnsDirectory(NSString *path, NSError **error)
{
    int fd = OpenOwnDirectory(path, error);
    if (fd < 0)
    {
        return NO;
    }
    close(fd);
    return YES;
}

// Writers of one item's versions, in any process, take turns. close() releases the lock.
static int LockItem(NSString *itemDirectory, NSError **error)
{
    NSString *path = [itemDirectory stringByAppendingPathComponent:@".lock"];
    int fd = open([path fileSystemRepresentation], O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0)
    {
        FailErrno(error, path);
        return -1;
    }
    while (flock(fd, LOCK_EX) != 0)
    {
        if (errno != EINTR)
        {
            FailErrno(error, path);
            close(fd);
            return -1;
        }
    }
    return fd;
}

// Flushes one file or directory to disk, first giving it `mode` unless that is -1. `named` is the
// path an error reports.
static BOOL Sync(const char *path, int mode, NSString *named, NSError **error)
{
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
    {
        return FailErrno(error, named);
    }
    BOOL synced = ((mode < 0 || fchmod(fd, mode) == 0) && fsync(fd) == 0) || FailErrno(error, named);
    close(fd);
    return synced;
}

static BOOL SyncPath(NSString *path, NSError **error)
{
    return Sync([path fileSystemRepresentation], -1, path, error);
}

static FTS *OpenTree(const char *path)
{
    char *const roots[] = { (char *)path, NULL };
    return fts_open(roots, FTS_PHYSICAL | FTS_NOCHDIR, NULL);
}

// Flushes every file and directory of a tree, each directory after what it holds. A directory that
// its owner cannot read or search is opened up for that and then given its mode back.
static BOOL SyncTree(NSString *path, NSError **error)
{
    FTS *tree = OpenTree([path fileSystemRepresentation]);
    if (tree == NULL)
    {
        return FailErrno(error, path);
    }
    BOOL synced = YES;
    FTSENT *entry;
    errno = 0;
    while (synced && (entry = fts_read(tree)) != NULL)
    {
        BOOL closed = (entry->fts_info == FTS_D || entry->fts_info == FTS_DP)
            && (entry->fts_statp->st_mode & (S_IRUSR | S_IXUSR)) != (S_IRUSR | S_IXUSR);
        if (entry->fts_info == FTS_D && closed)
        {
            // A failure here shows when the directory is read.
            ChangeMode(entry->fts_accpath, (entry->fts_statp->st_mode & 07777) | S_IRWXU);
        }
        else if (entry->fts_info == FTS_F || entry->fts_info == FTS_DP)
        {
            synced = Sync(entry->fts_path, closed ? (entry->fts_statp->st_mode & 07777) : -1, path, error);
        }
        else if (entry->fts_info == FTS_DNR || entry->fts_info == FTS_ERR || entry->fts_info == FTS_NS)
        {
            errno = entry->fts_errno;
            synced = FailErrno(error, path);
        }
        if (synced)
        {
            errno = 0;
        }
    }
    if (synced && errno != 0)
    {
        synced = FailErrno(error, path);
    }
    fts_close(tree);
    return synced;
}

// Deletes a tree of the store. A copy keeps the source's permissions, so its directories are first
// made writable by the owner. Symbolic links are removed and never followed.
static BOOL RemoveTree(NSString *path, NSError **error)
{
    FTS *tree = OpenTree([path fileSystemRepresentation]);
    if (tree != NULL)
    {
        FTSENT *entry;
        while ((entry = fts_read(tree)) != NULL)
        {
            if (entry->fts_info == FTS_D)
            {
                // A failure here shows as a failure of the removal.
                ChangeMode(entry->fts_accpath, (entry->fts_statp->st_mode & 07777) | S_IRWXU);
            }
        }
        fts_close(tree);
    }
    return [Files() removeItemAtPath:path error:error];
}

// Copies `source`, spelled as found, unless its walk meets `staging`, this call's own directory in
// the store: the source then holds the store and the copy would descend into itself. Device and
// inode do not show that across overlayfs.
static BOOL CopySource(NSString *source, NSString *staging, NSString *destination, NSError **error)
{
    FTS *tree = OpenTree([source UTF8String]);
    if (tree == NULL)
    {
        return FailErrno(error, source);
    }
    const char *name = [staging UTF8String];
    BOOL holdsStore = NO;
    int failure = 0;
    FTSENT *entry;
    errno = 0;
    while (!holdsStore && failure == 0 && (entry = fts_read(tree)) != NULL)
    {
        holdsStore = strcmp(entry->fts_name, name) == 0;
        if (entry->fts_info == FTS_DNR || entry->fts_info == FTS_ERR || entry->fts_info == FTS_NS)
        {
            failure = entry->fts_errno;
        }
        errno = 0;
    }
    failure = failure || holdsStore ? failure : errno;
    fts_close(tree);
    if (holdsStore)
    {
        return Fail(error, NSCocoaErrorDomain, NSFileWriteNoPermissionError, source);
    }
    copyfile_flags_t flags = COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW_SRC | COPYFILE_EXCL;
    if (failure == 0 && copyfile([source UTF8String], [destination fileSystemRepresentation], NULL, flags) == 0)
    {
        return YES;
    }
    errno = failure ? failure : errno;
    return FailErrno(error, source);
}

// Replaces the version's info.plist. The new one is on disk before it takes the old one's place.
static BOOL WriteInfo(NSDictionary *info, NSString *directory, NSError **error)
{
    NSString *path = [directory stringByAppendingPathComponent:@"info.plist"];
    NSString *staged = [directory stringByAppendingPathComponent:@".info.plist"];
    if (![info writeToFile:staged atomically:NO])
    {
        return Fail(error, NSCocoaErrorDomain, NSFileWriteUnknownError, path);
    }
    if (!SyncPath(staged, error))
    {
        return NO;
    }
    if (rename([staged fileSystemRepresentation], [path fileSystemRepresentation]) != 0)
    {
        return FailErrno(error, path);
    }
    return SyncPath(directory, error);
}

static BOOL IsVersionName(NSString *name)
{
    NSUUID *uuid = [name isKindOfClass:[NSString class]] ? [[[NSUUID alloc] initWithUUIDString:name] autorelease] : nil;
    return uuid != nil && [[uuid UUIDString] isEqualToString:name];
}

static NSString *VersionDirectory(NSString *itemPath, NSString *identifier)
{
    return [ItemDirectory(itemPath) stringByAppendingPathComponent:identifier];
}

static NSString *ContentsPath(NSString *versionDirectory, NSString *itemPath)
{
    return [[versionDirectory stringByAppendingPathComponent:@"contents"]
        stringByAppendingPathComponent:[itemPath lastPathComponent]];
}

// The description of a complete stored version of the item, or nil.
static NSDictionary *VersionInfo(NSString *itemPath, NSString *identifier)
{
    if (!IsVersionName(identifier))
    {
        return nil;
    }
    NSString *directory = VersionDirectory(itemPath, identifier);
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[directory stringByAppendingPathComponent:@"info.plist"]];
    if (![[info objectForKey:PathKey] isEqual:itemPath] || !Exists(ContentsPath(directory, itemPath)))
    {
        return nil;
    }
    return info;
}

// A property list date keeps whole seconds, so the store holds the two numbers instead. The
// arithmetic is NSFileManager's for NSFileModificationDate, so the two dates compare equal.
static NSDate *Date(long long seconds, long long nanoseconds)
{
    const long long perSecond = 1000000000LL;
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(seconds * perSecond + nanoseconds) / (NSTimeInterval)perSecond];
}

// Takes a version out of the list in one step, then deletes it. The caller holds the item's lock.
static BOOL DiscardVersion(NSString *itemPath, NSString *identifier, NSError **error)
{
    NSString *directory = ItemDirectory(itemPath);
    NSString *doomed = [directory stringByAppendingPathComponent:[@".old-" stringByAppendingString:identifier]];
    if (rename([VersionDirectory(itemPath, identifier) fileSystemRepresentation], [doomed fileSystemRepresentation]) != 0)
    {
        return FailErrno(error, doomed);
    }
    // A version that might come back after a crash must not be partly deleted.
    return SyncPath(directory, error) && RemoveTree(doomed, error);
}

static NSString *ComputerName(void)
{
    char name[256];
    if (gethostname(name, sizeof(name)) != 0)
    {
        return nil;
    }
    name[sizeof(name) - 1] = '\0';
    return [NSString stringWithUTF8String:name];
}

// Removes the stored versions filed under `path`. One failure does not stop the other removals; the
// first error is reported.
static BOOL RemoveVersions(NSString *path, NSError **outError)
{
    NSString *directory = ItemDirectory(path);
    if (!Exists(directory))
    {
        return YES;
    }
    int lock = OwnsDirectory(directory, outError) ? LockItem(directory, outError) : -1;
    if (lock < 0)
    {
        return NO;
    }
    NSError *first = nil;
    NSArray *names = [Files() contentsOfDirectoryAtPath:directory error:&first];
    BOOL removed = names != nil;
    for (NSString *name in names)
    {
        NSError *failure = nil;
        BOOL gone = YES;
        if (VersionInfo(path, name) != nil)
        {
            gone = DiscardVersion(path, name, &failure);
        }
        // Under the lock, these are what an interrupted call left behind.
        else if ([name hasPrefix:@".new-"] || [name hasPrefix:@".old-"])
        {
            gone = RemoveTree([directory stringByAppendingPathComponent:name], &failure);
        }
        if (!gone && removed)
        {
            removed = NO;
            first = failure;
        }
    }
    close(lock);
    if (!removed && outError)
    {
        *outError = first;
    }
    return removed;
}

@implementation NSFileVersion

- (id)_initWithItemPath:(NSString *)itemPath identifier:(NSString *)identifier
{
    self = [super init];
    if (self)
    {
        _private = calloc(1, sizeof(*_private));
        if (_private == NULL)
        {
            [self release];
            return nil;
        }
        _private->itemPath = [itemPath copy];
        _private->identifier = [identifier copy];
    }
    return self;
}

+ (NSFileVersion *)_versionWithItemPath:(NSString *)itemPath identifier:(NSString *)identifier
{
    return [[[self alloc] _initWithItemPath:itemPath identifier:identifier] autorelease];
}

- (void)dealloc
{
    if (_private != NULL)
    {
        [_private->itemPath release];
        [_private->identifier release];
        free(_private);
    }
    [super dealloc];
}

- (BOOL)isEqual:(id)other
{
    if (![other isKindOfClass:[NSFileVersion class]])
    {
        return NO;
    }
    NSFileVersion *version = other;
    return [_private->itemPath isEqualToString:version->_private->itemPath]
        && [_private->identifier isEqualToString:version->_private->identifier];
}

- (NSUInteger)hash
{
    return [_private->itemPath hash] ^ [_private->identifier hash];
}

- (BOOL)_isCurrent
{
    return [_private->identifier isEqualToString:CurrentIdentifier];
}

- (NSDictionary *)_info
{
    return VersionInfo(_private->itemPath, _private->identifier);
}

- (NSString *)_contentsPath
{
    NSString *item = _private->itemPath;
    return [self _isCurrent] ? item : ContentsPath(VersionDirectory(item, _private->identifier), item);
}

- (NSURL *)URL
{
    NSString *path = [self _contentsPath];
    BOOL exists = [self _isCurrent] ? ItemExists(path) : Exists(path);
    return exists ? [NSURL fileURLWithPath:path] : nil;
}

- (NSString *)localizedName
{
    return [_private->itemPath lastPathComponent];
}

- (NSString *)localizedNameOfSavingComputer
{
    if ([self _isCurrent])
    {
        return ItemExists(_private->itemPath) ? ComputerName() : nil;
    }
    return [[self _info] objectForKey:ComputerKey];
}

- (NSDate *)modificationDate
{
    if (![self _isCurrent])
    {
        NSDictionary *info = [self _info];
        return info ? Date([[info objectForKey:SecondsKey] longLongValue], [[info objectForKey:NanosecondsKey] longLongValue]) : nil;
    }
    struct stat st;
    if (stat([_private->itemPath UTF8String], &st) != 0)
    {
        return nil;
    }
    return Date(st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec);
}

- (id<NSCoding>)persistentIdentifier
{
    return _private->identifier;
}

- (BOOL)hasLocalContents
{
    return [self URL] != nil;
}

// No thumbnails are made, and no file is shared with another user.
- (BOOL)hasThumbnail
{
    return NO;
}

- (NSPersonNameComponents *)originatorNameComponents
{
    return nil;
}

// Conflicts come from cloud synchronization, which does not exist here.
- (BOOL)isConflict
{
    return NO;
}

// GUESS: a version that is in no conflict counts as resolved.
- (BOOL)isResolved
{
    return YES;
}

// The documentation says setting NO raises; GUESS: the exception's name.
- (void)setResolved:(BOOL)resolved
{
    if (!resolved)
    {
        [NSException raise:NSInternalInconsistencyException format:@"a file version cannot be marked unresolved"];
    }
}

- (BOOL)isDiscardable
{
    return ![self _isCurrent] && [[[self _info] objectForKey:DiscardableKey] boolValue];
}

// The documentation says these two cases raise; GUESS: the exception's name. A version that has
// been removed stays not discardable.
- (void)setDiscardable:(BOOL)discardable
{
    if ((discardable && [self _isCurrent]) || (!discardable && [self isDiscardable]))
    {
        [NSException raise:NSInternalInconsistencyException format:@"discardable cannot be set to %d here", discardable];
    }
    if (!discardable)
    {
        return;
    }
    NSString *directory = VersionDirectory(_private->itemPath, _private->identifier);
    NSError *error = nil;
    int lock = LockItem(ItemDirectory(_private->itemPath), &error);
    NSMutableDictionary *info = [[[self _info] mutableCopy] autorelease];
    [info setObject:[NSNumber numberWithBool:YES] forKey:DiscardableKey];
    if (lock < 0 || info == nil || !WriteInfo(info, directory, &error))
    {
        NSLog(@"NSFileVersion: cannot mark %@ discardable %@", directory, error ?: (id)@"");
    }
    if (lock >= 0)
    {
        close(lock);
    }
}

+ (NSFileVersion *)currentVersionOfItemAtURL:(NSURL *)url
{
    NSString *path = ResolvedURLPath(url);
    return ItemExists(path) ? [self _versionWithItemPath:path identifier:CurrentIdentifier] : nil;
}

// GUESS: oldest first, by modification date, and in the order added where the dates are equal.
+ (NSArray *)otherVersionsOfItemAtURL:(NSURL *)url
{
    NSString *path = ResolvedURLPath(url);
    if (!ItemExists(path))
    {
        return nil;
    }
    NSMutableArray *entries = [NSMutableArray array];
    for (NSString *name in [Files() contentsOfDirectoryAtPath:ItemDirectory(path) error:NULL])
    {
        NSMutableDictionary *entry = [[VersionInfo(path, name) mutableCopy] autorelease];
        if (entry != nil)
        {
            [entry setObject:name forKey:IdentifierKey];
            [entries addObject:entry];
        }
    }
    NSMutableArray *order = [NSMutableArray array];
    for (NSString *key in [NSArray arrayWithObjects:SecondsKey, NanosecondsKey, AddedSecondsKey, AddedMicrosecondsKey, nil])
    {
        [order addObject:[[[NSSortDescriptor alloc] initWithKey:key ascending:YES] autorelease]];
    }
    [entries sortUsingDescriptors:order];
    NSMutableArray *versions = [NSMutableArray array];
    for (NSDictionary *entry in entries)
    {
        [versions addObject:[self _versionWithItemPath:path identifier:[entry objectForKey:IdentifierKey]]];
    }
    return versions;
}

+ (NSArray *)unresolvedConflictVersionsOfItemAtURL:(NSURL *)url
{
    return ItemExists(ResolvedURLPath(url)) ? [NSArray array] : nil;
}

+ (NSFileVersion *)versionOfItemAtURL:(NSURL *)url forPersistentIdentifier:(id)persistentIdentifier
{
    NSString *path = ResolvedURLPath(url);
    if (!ItemExists(path))
    {
        return nil;
    }
    if (![persistentIdentifier isEqual:CurrentIdentifier] && VersionInfo(path, persistentIdentifier) == nil)
    {
        return nil;
    }
    return [self _versionWithItemPath:path identifier:persistentIdentifier];
}

// Adding by moving is not implemented. GUESS: the item must exist, as the versions of a missing
// item cannot be listed. A directory that holds the store and anything that is not a file or a
// directory are refused.
+ (NSFileVersion *)addVersionOfItemAtURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL options:(NSFileVersionAddingOptions)options error:(NSError **)outError
{
    if (options & NSFileVersionAddingByMoving)
    {
        Fail(outError, NSCocoaErrorDomain, NSFeatureUnsupportedError, [contentsURL path]);
        return nil;
    }
    NSString *item = ResolvedURLPath(url);
    NSString *source = ResolvedURLPath(contentsURL);
    struct stat st;
    if (!ItemExists(item) || source == nil || stat([source UTF8String], &st) != 0)
    {
        Fail(outError, NSCocoaErrorDomain, NSFileNoSuchFileError, ItemExists(item) ? [contentsURL path] : [url path]);
        return nil;
    }
    NSString *root = StoreRoot();
    if (root == nil
        || ![Files() createDirectoryAtPath:[root stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:outError]
        || !MakePrivateDirectory(root, outError))
    {
        return nil;
    }
    root = ResolvedPath(root);
    // A directory that holds the store cannot be copied into it, and only files and directories can.
    if ((!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode)) || Contains(source, root))
    {
        Fail(outError, NSCocoaErrorDomain, NSFileWriteNoPermissionError, source);
        return nil;
    }

    NSString *directory = ItemDirectory(item);
    if (!MakePrivateDirectory(directory, outError)
        || !SyncPath(root, outError) || !SyncPath([root stringByDeletingLastPathComponent], outError))
    {
        return nil;
    }
    int lock = LockItem(directory, outError);
    if (lock < 0)
    {
        return nil;
    }
    NSString *identifier = [[NSUUID UUID] UUIDString];
    NSString *building = [directory stringByAppendingPathComponent:[@".new-" stringByAppendingString:identifier]];
    NSString *finished = [directory stringByAppendingPathComponent:identifier];
    struct timeval now;
    gettimeofday(&now, NULL);
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithObjectsAndKeys:item, PathKey,
        [NSNumber numberWithLongLong:st.st_mtimespec.tv_sec], SecondsKey,
        [NSNumber numberWithLongLong:st.st_mtimespec.tv_nsec], NanosecondsKey,
        [NSNumber numberWithLongLong:now.tv_sec], AddedSecondsKey,
        [NSNumber numberWithLongLong:now.tv_usec], AddedMicrosecondsKey, nil];
    NSString *computer = ComputerName();
    if (computer != nil)
    {
        [info setObject:computer forKey:ComputerKey];
    }
    BOOL stored = MakePrivateDirectory(building, outError)
        && MakePrivateDirectory([building stringByAppendingPathComponent:@"contents"], outError)
        && CopySource(source, [building lastPathComponent], ContentsPath(building, item), outError)
        && WriteInfo(info, building, outError)
        && SyncTree(building, outError)
        && SyncPath(directory, outError);
    if (stored && rename([building fileSystemRepresentation], [finished fileSystemRepresentation]) != 0)
    {
        stored = FailErrno(outError, finished);
    }
    if (!stored)
    {
        // Nothing to remove if the first step failed; the error to report is already set.
        RemoveTree(building, NULL);
    }
    else
    {
        // The version is listed from here on, so a failure can no longer be answered with nil.
        NSError *late = nil;
        if (!SyncPath(directory, &late))
        {
            NSLog(@"NSFileVersion: %@ is stored but may not survive a crash: %@", finished, late);
        }
    }
    close(lock);
    return stored ? [self _versionWithItemPath:item identifier:identifier] : nil;
}

// Not implemented: it would have to overwrite or move user files.
- (NSURL *)replaceItemAtURL:(NSURL *)url options:(NSFileVersionReplacingOptions)options error:(NSError **)error
{
    Fail(error, NSCocoaErrorDomain, NSFeatureUnsupportedError, [url path]);
    return nil;
}

// GUESS: although the documentation of the url parameter says a missing item is created, nothing
// is created here.
+ (BOOL)removeOtherVersionsOfItemAtURL:(NSURL *)url error:(NSError **)outError
{
    NSString *path = ResolvedURLPath(url);
    if (path == nil)
    {
        return Fail(outError, NSCocoaErrorDomain, NSFileWriteUnknownError, [url path]);
    }
    // A missing item may have versions filed under any of its spellings, and a directory without
    // versions under another.
    NSArray *paths = ItemExists(path) ? [NSArray arrayWithObject:path] : MissingSpellings([url path]);
    NSError *first = nil;
    BOOL removed = YES;
    for (NSString *spelling in paths)
    {
        NSError *failure = nil;
        if (!RemoveVersions(spelling, &failure) && removed)
        {
            removed = NO;
            first = failure;
        }
    }
    if (!removed && outError)
    {
        *outError = first;
    }
    return removed;
}

// The current version may not be removed. GUESS: that is reported as an error.
- (BOOL)removeAndReturnError:(NSError **)outError
{
    NSString *item = _private->itemPath;
    if ([self _isCurrent])
    {
        return Fail(outError, NSCocoaErrorDomain, NSFileWriteNoPermissionError, item);
    }
    if ([self _info] == nil)
    {
        return Fail(outError, NSCocoaErrorDomain, NSFileNoSuchFileError, item);
    }
    NSString *directory = ItemDirectory(item);
    int lock = OwnsDirectory(directory, outError) ? LockItem(directory, outError) : -1;
    if (lock < 0)
    {
        return NO;
    }
    BOOL removed = DiscardVersion(item, _private->identifier, outError);
    close(lock);
    return removed;
}

+ (NSURL *)temporaryDirectoryURLForNewVersionOfItemAtURL:(NSURL *)url
{
    return [Files() URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:url create:YES error:NULL];
}

#if __BLOCKS__
// Every version is local, so there are no nonlocal ones to report for an existing item.
+ (void)getNonlocalVersionsOfItemAtURL:(NSURL *)url completionHandler:(void (^)(NSArray *, NSError *))completionHandler
{
    if (completionHandler == nil)
    {
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *error = nil;
        NSArray *versions = [NSArray array];
        if (!ItemExists(ResolvedURLPath(url)))
        {
            Fail(&error, NSCocoaErrorDomain, NSFileNoSuchFileError, [url path]);
            versions = nil;
        }
        completionHandler(versions, error);
    });
}
#endif /* __BLOCKS__ */

@end
