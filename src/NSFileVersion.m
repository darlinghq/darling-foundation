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

#import <Foundation/NSFileVersion.h>

#import <Foundation/NSArray.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSFileManager.h>
#import <Foundation/NSPathUtilities.h>
#import <Foundation/NSSortDescriptor.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSUUID.h>
#import <Foundation/NSValue.h>

#import "NSFileManagerInternal.h"

#include <CommonCrypto/CommonDigest.h>
#include <limits.h>
#include <stdlib.h>
#include <sys/stat.h>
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

@end
