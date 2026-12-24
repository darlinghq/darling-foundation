//
//  NSFileAttributes.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSFileAttributes.h"
#import <Foundation/NSDate.h>
#import <dispatch/dispatch.h> // for time macros
#import <errno.h>
#import <grp.h>
#import <stdlib.h>
#import <string.h>
#import <sys/types.h>
#import <pwd.h>
#import <MacTypes.h>

@implementation NSDictionary (NSFileAttributes)

- (NSNumber *)fileGroupOwnerAccountID
{
    return [self objectForKey:NSFileGroupOwnerAccountID];
}

- (NSNumber *)fileOwnerAccountID
{
    return [self objectForKey:NSFileOwnerAccountID];
}

- (NSDate *)fileCreationDate
{
    return [self objectForKey:NSFileCreationDate];
}

- (BOOL)fileIsAppendOnly
{
    return [[self objectForKey:NSFileAppendOnly] boolValue];
}

- (BOOL)fileIsImmutable
{
    return [[self objectForKey:NSFileImmutable] boolValue];
}

- (OSType)fileHFSTypeCode
{
    return [[self objectForKey:NSFileHFSTypeCode] unsignedLongValue];
}

- (OSType)fileHFSCreatorCode
{
    return [[self objectForKey:NSFileHFSCreatorCode] unsignedLongValue];
}

- (BOOL)fileExtensionHidden
{
    return [[self objectForKey:NSFileExtensionHidden] boolValue];
}

- (NSUInteger)fileSystemFileNumber
{
    return [[self objectForKey:NSFileSystemFileNumber] unsignedIntegerValue];
}

- (NSInteger)fileSystemNumber
{
    return [[self objectForKey:NSFileSystemNumber] integerValue];
}

- (unsigned int)fileGroupOwnerAccountNumber
{
    return 0; // never returns anything but zero
}

- (NSString *)fileGroupOwnerAccountName
{
    return [self objectForKey:NSFileGroupOwnerAccountName];
}

- (unsigned int)fileOwnerAccountNumber
{
    return 0; // never returns anything but zero
}

- (NSString *)fileOwnerAccountName
{
    return [self objectForKey:NSFileOwnerAccountName];
}

- (NSUInteger)filePosixPermissions
{
    return [[self objectForKey:NSFilePosixPermissions] unsignedIntegerValue];
}

- (NSString *)fileType
{
    return [self objectForKey:NSFileType];
}

- (NSDate *)fileModificationDate
{
    return [self objectForKey:NSFileModificationDate];
}

- (unsigned long long)fileSize
{
    // one would think this would call unsignedLongLongValue however that does not seem to be the case...
    return [[self objectForKey:NSFileSize] longLongValue];
}

@end
static NSString *fileTypeForMode(mode_t mode)
{
    switch (mode & S_IFMT)
    {
        case S_IFREG:
            return NSFileTypeRegular;
        case S_IFDIR:
            return NSFileTypeDirectory;
        case S_IFLNK:
            return NSFileTypeSymbolicLink;
        case S_IFSOCK:
            return NSFileTypeSocket;
        case S_IFBLK:
            return NSFileTypeBlockSpecial;
        case S_IFIFO:
            return NSFileTypeCharacterSpecial; // verify
        default:
            return NSFileTypeUnknown;
    }
}

static NSDate *creationDateForStat(const struct stat *info)
{
#ifdef ANDROID
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(info->st_ctime * NSEC_PER_SEC + info->st_ctime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(info->st_ctime * NSEC_PER_SEC + info->st_ctimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
}

static NSDate *modificationDateForStat(const struct stat *info)
{
#ifdef ANDROID
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(info->st_mtime * NSEC_PER_SEC + info->st_mtime_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#elif defined(__APPLE__)
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)(info->st_mtime * NSEC_PER_SEC + info->st_mtimespec.tv_nsec) / (NSTimeInterval)NSEC_PER_SEC];
#else
#error Implementation needed for file time specs
#endif
}

static NSString *lookupAccountName(unsigned int idVal, BOOL isGroup)
{
    char stackBuf[1024];
    char *buf = stackBuf;
    size_t bufSize = sizeof(stackBuf);
    const size_t maxBufSize = (size_t)1 << 20;
    const int maxEintrRetries = 4;
    int eintrRetries = 0;
    NSString *name = nil;

    for (;;)
    {
        int rc;
        const char *rawName = NULL;
        if (isGroup)
        {
            struct group grp;
            struct group *res = NULL;
            rc = getgrgid_r((gid_t)idVal, &grp, buf, bufSize, &res);
            if (rc == 0 && res != NULL)
            {
                rawName = res->gr_name;
            }
        }
        else
        {
            struct passwd pwd;
            struct passwd *res = NULL;
            rc = getpwuid_r((uid_t)idVal, &pwd, buf, bufSize, &res);
            if (rc == 0 && res != NULL)
            {
                rawName = res->pw_name;
            }
        }

        if (rc == 0)
        {
            if (rawName != NULL)
            {
                if (buf != stackBuf)
                {
                    @try
                    {
                        name = [NSString stringWithUTF8String:rawName];
                    }
                    @finally
                    {
                        free(buf);
                    }
                    return name;
                }
                name = [NSString stringWithUTF8String:rawName];
            }
            break;
        }
        if (rc == EINTR && eintrRetries < maxEintrRetries)
        {
            eintrRetries++;
            continue;
        }
        if (rc != ERANGE || bufSize >= maxBufSize)
        {
            break;
        }
        size_t nextSize = bufSize * 2;
        if (nextSize > maxBufSize)
        {
            nextSize = maxBufSize;
        }
        char *nextBuf = (char *)malloc(nextSize);
        if (nextBuf == NULL)
        {
            break;
        }
        if (buf != stackBuf)
        {
            free(buf);
        }
        buf = nextBuf;
        bufSize = nextSize;
    }

    if (buf != stackBuf)
    {
        free(buf);
    }
    return name;
}

static NSString *ownerNameForUid(uid_t uid)
{
    return lookupAccountName((unsigned int)uid, NO);
}

static NSString *groupNameForGid(gid_t gid)
{
    return lookupAccountName((unsigned int)gid, YES);
}

static id valueForStatKey(const struct stat *info, id key, BOOL byString, BOOL *matched)
{
    *matched = YES;
    if (byString ? [key isEqualToString:NSFileModificationDate] : (key == NSFileModificationDate)) return modificationDateForStat(info);
    if (byString ? [key isEqualToString:NSFileType] : (key == NSFileType)) return fileTypeForMode(info->st_mode);
    if (byString ? [key isEqualToString:NSFileSize] : (key == NSFileSize)) return [NSNumber numberWithLongLong:info->st_size];
    if (byString ? [key isEqualToString:NSFileCreationDate] : (key == NSFileCreationDate)) return creationDateForStat(info);
    if (byString ? [key isEqualToString:NSFileDeviceIdentifier] : (key == NSFileDeviceIdentifier)) return [NSNumber numberWithUnsignedLongLong:info->st_dev];
    if (byString ? [key isEqualToString:NSFileSystemNumber] : (key == NSFileSystemNumber)) return [NSNumber numberWithUnsignedLongLong:info->st_ino];
    if (byString ? [key isEqualToString:NSFileSystemFileNumber] : (key == NSFileSystemFileNumber)) return [NSNumber numberWithUnsignedLongLong:info->st_ino];
    if (byString ? [key isEqualToString:NSFileOwnerAccountID] : (key == NSFileOwnerAccountID)) return [NSNumber numberWithLong:info->st_uid];
    if (byString ? [key isEqualToString:NSFileOwnerAccountName] : (key == NSFileOwnerAccountName)) return ownerNameForUid(info->st_uid);
    if (byString ? [key isEqualToString:NSFileGroupOwnerAccountID] : (key == NSFileGroupOwnerAccountID)) return [NSNumber numberWithLong:info->st_gid];
    if (byString ? [key isEqualToString:NSFileGroupOwnerAccountName] : (key == NSFileGroupOwnerAccountName)) return groupNameForGid(info->st_gid);
    if (byString ? [key isEqualToString:NSFilePosixPermissions] : (key == NSFilePosixPermissions)) return [NSNumber numberWithInt:info->st_mode & ~(S_IFMT)];
    *matched = NO;
    return nil;
}

@implementation NSFileAttributes

+ (id)attributesWithStat:(struct stat *)info
{
    return [[[self alloc] initWithStat:info] autorelease];
}

- (id)initWithStat:(struct stat *)info
{
    self = [super init];
    if (self)
    {
        dict = nil;
        memcpy(&statInfo, info, sizeof(struct stat));
    }
    return self;
}

- (NSDictionary *)_ensureDict
{
    NSDictionary *existing = (NSDictionary *)__atomic_load_n((void **)&dict, __ATOMIC_ACQUIRE);
    if (existing != nil)
    {
        return existing;
    }

    id keys[12];
    id vals[12];
    NSUInteger n = 0;

    keys[n] = NSFileType;
    vals[n++] = fileTypeForMode(statInfo.st_mode);
    keys[n] = NSFileSize;
    vals[n++] = [NSNumber numberWithLongLong:statInfo.st_size];
    keys[n] = NSFileCreationDate;
    vals[n++] = creationDateForStat(&statInfo);
    keys[n] = NSFileModificationDate;
    vals[n++] = modificationDateForStat(&statInfo);
    keys[n] = NSFileDeviceIdentifier;
    vals[n++] = [NSNumber numberWithUnsignedLongLong:statInfo.st_dev];
    keys[n] = NSFileSystemNumber;
    vals[n++] = [NSNumber numberWithUnsignedLongLong:statInfo.st_ino];
    keys[n] = NSFileSystemFileNumber;
    vals[n++] = [NSNumber numberWithUnsignedLongLong:statInfo.st_ino];
    keys[n] = NSFileOwnerAccountID;
    vals[n++] = [NSNumber numberWithLong:statInfo.st_uid];
    NSString *ownerName = ownerNameForUid(statInfo.st_uid);
    if (ownerName != nil)
    {
        keys[n] = NSFileOwnerAccountName;
        vals[n++] = ownerName;
    }
    keys[n] = NSFileGroupOwnerAccountID;
    vals[n++] = [NSNumber numberWithLong:statInfo.st_gid];
    NSString *groupName = groupNameForGid(statInfo.st_gid);
    if (groupName != nil)
    {
        keys[n] = NSFileGroupOwnerAccountName;
        vals[n++] = groupName;
    }
    keys[n] = NSFilePosixPermissions;
    vals[n++] = [NSNumber numberWithInt:statInfo.st_mode & ~(S_IFMT)];

    NSDictionary *built = [[NSDictionary alloc] initWithObjects:vals forKeys:keys count:n];
    void *expected = NULL;
    if (!__atomic_compare_exchange_n((void **)&dict, &expected, (void *)built, false, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
    {
        [built release];
        return (NSDictionary *)expected;
    }
    return built;
}

- (BOOL)isDirectory
{
    return S_ISDIR(statInfo.st_mode);
}

- (unsigned long long)fileSize
{
    return statInfo.st_size;
}

- (NSDate *)fileModificationDate
{
    return modificationDateForStat(&statInfo);
}

- (NSString *)fileType
{
    return fileTypeForMode(statInfo.st_mode);
}

- (NSUInteger)filePosixPermissions
{
    return statInfo.st_mode & ~(S_IFMT);
}

- (NSString *)fileOwnerAccountName
{
    NSDictionary *existing = (NSDictionary *)__atomic_load_n((void **)&dict, __ATOMIC_ACQUIRE);
    if (existing != nil)
    {
        return [existing objectForKey:NSFileOwnerAccountName];
    }
    return ownerNameForUid(statInfo.st_uid);
}

- (NSString *)fileGroupOwnerAccountName
{
    NSDictionary *existing = (NSDictionary *)__atomic_load_n((void **)&dict, __ATOMIC_ACQUIRE);
    if (existing != nil)
    {
        return [existing objectForKey:NSFileGroupOwnerAccountName];
    }
    return groupNameForGid(statInfo.st_gid);
}

- (NSInteger)fileSystemNumber
{
    return statInfo.st_dev;
}

- (NSUInteger)fileSystemFileNumber
{
    return statInfo.st_ino;
}

- (BOOL)fileExtensionHidden
{
    return NO;
}

- (OSType)fileHFSCreatorCode
{
    return kUnknownType;
}

- (OSType)fileHFSTypeCode
{
    return kUnknownType;
}

// Lubos: struct stat's st_flags contains these two flags
- (BOOL)fileIsImmutable
{
    return NO; // where is this derived from?
}

- (BOOL)fileIsAppendOnly
{
    return NO; // where is this derived from?
}

- (NSDate *)fileCreationDate
{
    return creationDateForStat(&statInfo);
}

- (NSNumber *)fileOwnerAccountID
{
    return [NSNumber numberWithLong:statInfo.st_uid];
}

- (NSNumber *)fileGroupOwnerAccountID
{
    return [NSNumber numberWithLong:statInfo.st_gid];
}

- (id)keyEnumerator
{
    return [[self _ensureDict] keyEnumerator];
}

- (NSUInteger)count
{
    return [[self _ensureDict] count];
}

- (id)objectForKey:(id)key
{
    if (key == nil)
    {
        return nil;
    }

    NSDictionary *existing = (NSDictionary *)__atomic_load_n((void **)&dict, __ATOMIC_ACQUIRE);
    if (existing != nil)
    {
        return [existing objectForKey:key];
    }

    BOOL matched = NO;
    id val = valueForStatKey(&statInfo, key, NO, &matched);
    if (matched)
    {
        return val;
    }
    if ([key isKindOfClass:[NSString class]])
    {
        return valueForStatKey(&statInfo, key, YES, &matched);
    }

    return [[self _ensureDict] objectForKey:key];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if ([other isKindOfClass:[NSFileAttributes class]])
    {
        NSFileAttributes *otherAttrs = (NSFileAttributes *)other;

        return memcmp(&statInfo, &otherAttrs->statInfo, sizeof(struct stat)) == 0;
    }
    else
    {
        return [[self _ensureDict] isEqual:other];
    }
}

- (NSUInteger)hash
{
    return [[self _ensureDict] hash];
}

- (void)dealloc
{
    [dict release];
    [super dealloc];
}

@end
