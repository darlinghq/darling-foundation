//
//  NSPathUtilities.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSPathUtilities.h>
#include "CFOnce.h"
#import "NSPathStore.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import "NSFileManagerInternal.h"
#import <Foundation/NSData.h>
#import "NSObjectInternal.h"
#import <stdlib.h>
#include <stdint.h>
#import <errno.h>
#import <pwd.h>
#import <unistd.h>

static const NSUInteger kPathUtilStackChars = 256;

@implementation NSString (NSStringPathExtensions)

// Implemented in NSString.m.
@dynamic stringByResolvingSymlinksInPath;

+ (NSString *)pathWithComponents:(NSArray *)components
{
    return [NSPathStore2 pathWithComponents:components];
}

- (NSArray *)pathComponents
{
    NSUInteger length = [self length];
    if (length == 0)
    {
        return [NSArray array];
    }

    unichar stackBuf[kPathUtilStackChars];
    unichar *buf = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, length);
    if (buf == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSMutableArray *comps = [[NSMutableArray alloc] init];
    @try
    {
        [self getCharacters:buf range:NSMakeRange(0, length)];
        NSUInteger start = 0;
        NSUInteger end = length;
        BOOL isDir = NO;

        if (buf[0] == PATH_SEP)
        {
            [comps addObject:NSPathSep];
            start = 1;
        }
        if (end > start && buf[end - 1] == PATH_SEP)
        {
            end--;
            isDir = YES;
        }

        NSUInteger idx = start;
        while (idx < end)
        {
            while (idx < end && buf[idx] == PATH_SEP)
            {
                idx++;
            }
            NSUInteger runStart = idx;
            while (idx < end && buf[idx] != PATH_SEP)
            {
                idx++;
            }
            if (idx > runStart)
            {
                NSString *part = [[NSString alloc] initWithCharacters:buf + runStart length:idx - runStart];
                [comps addObject:part];
                [part release];
            }
        }

        if (isDir)
        {
            [comps addObject:NSPathSep];
        }
    }
    @catch (id e)
    {
        [comps release];
        @throw;
    }
    @finally
    {
        if (buf != stackBuf)
        {
            free(buf);
        }
    }

    return [comps autorelease];
}

- (BOOL)isAbsolutePath
{
    if ([self length] > 0)
    {
        unichar c = [self characterAtIndex:0];
        if (c == PATH_SEP || c == PATH_HOME)
        {
            return YES;
        }
    }

    return NO;
}

- (NSString *)lastPathComponent
{
    // Scanned from the end instead of splitting the whole path: the last component is asked for by
    // sorting and filtering code once per comparison, and the split array and strings add up.
    NSUInteger end = [self length];
    while (end > 1 && [self characterAtIndex:end - 1] == PATH_SEP)
    {
        end--;
    }

    if (end == 0)
    {
        return @"";
    }

    if (end == 1 && [self characterAtIndex:0] == PATH_SEP)
    {
        return NSPathSep;
    }

    NSUInteger start = end;
    while (start > 0 && [self characterAtIndex:start - 1] != PATH_SEP)
    {
        start--;
    }

    return [self substringWithRange:NSMakeRange(start, end - start)];
}

- (NSString *)stringByDeletingLastPathComponent
{
    NSUInteger length = [self length];
    if (length == 0)
    {
        return @"";
    }

    unichar stackBuf[kPathUtilStackChars];
    unichar *characters = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, length);
    if (characters == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSString *path = nil;
    @try
    {
        [self getCharacters:characters range:NSMakeRange(0, length)];
        NSUInteger index = length;

        // First delete any trailing slashes except in first character
        while (index > 1 && characters[index - 1] == PATH_SEP)
        {
            index--;
        }

        // Now find any previous slash
        while (index > 0 && characters[index - 1] != PATH_SEP)
        {
            index--;
        }

        // Delete any trailing slashes except in first character
        while (index > 1 && characters[index - 1] == PATH_SEP)
        {
            index--;
        }

        if (index == 0)
        {
            path = @"";
        }
        else
        {
            path = [NSPathStore2 pathStoreWithCharacters:characters length:index];
        }
    }
    @finally
    {
        if (characters != stackBuf)
        {
            free(characters);
        }
    }
    return path;
}

- (NSString *)stringByAppendingPathComponent:(NSString *)str
{
    NSUInteger len1 = [self length];
    NSUInteger len2 = [str length];
    if (len1 > SIZE_MAX - 1 || len1 + 1 > SIZE_MAX - len2)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSUInteger totalCap = len1 + 1 + len2;
    unichar stackBuf[kPathUtilStackChars];
    unichar *buf = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, totalCap);
    if (buf == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSString *result = nil;
    @try
    {
        if (len1 > 0)
        {
            [self getCharacters:buf range:NSMakeRange(0, len1)];
        }
        if (len2 > 0)
        {
            [str getCharacters:buf + len1 + 1 range:NSMakeRange(0, len2)];
        }

        NSUInteger firstEnd = len1;
        while (firstEnd > 1 && buf[firstEnd - 1] == PATH_SEP)
        {
            firstEnd--;
        }

        NSUInteger secStart = 0;
        while (secStart < len2 && buf[len1 + 1 + secStart] == PATH_SEP)
        {
            secStart++;
        }
        if (secStart > 0 && len1 == 0)
        {
            secStart--;
        }
        NSUInteger secLen = len2 - secStart;

        NSUInteger outLen = firstEnd;
        if (firstEnd > 0 && !(firstEnd == 1 && buf[0] == PATH_SEP))
        {
            buf[outLen++] = PATH_SEP;
        }
        if (secLen > 0)
        {
            memmove(buf + outLen, buf + len1 + 1 + secStart, secLen * sizeof(unichar));
            outLen += secLen;
        }

        while (outLen > 1 && buf[outLen - 1] == PATH_SEP)
        {
            outLen--;
        }

        if (outLen == 0)
        {
            result = @"";
        }
        else
        {
            result = [NSString stringWithCharacters:buf length:outLen];
        }
    }
    @finally
    {
        if (buf != stackBuf)
        {
            free(buf);
        }
    }
    return result;
}

- (NSString *)pathExtension
{
    NSUInteger length = [self length];
    NSString *extension = @"";

    if (length == 0)
    {
        return extension;
    }

    unichar stackBuf[kPathUtilStackChars];
    unichar *characters = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, length);
    if (characters == NULL)
    {
        return extension;
    }

    @try
    {
        [self getCharacters:characters range:NSMakeRange(0, length)];

        NSUInteger idx = length;
        while (--idx > 0)
        {
            if (characters[idx] == PATH_SEP)
            {
                break;
            }
            if (characters[idx] == PATH_DOT)
            {
                extension = [NSString stringWithCharacters:characters + idx + 1 length:length - idx - 1];
                break;
            }
        }
    }
    @finally
    {
        if (characters != stackBuf)
        {
            free(characters);
        }
    }
    return extension;
}

- (NSString *)stringByDeletingPathExtension
{
    NSUInteger length = [self length];
    if (length < 2)
    {
        return self;
    }

    unichar stackBuf[kPathUtilStackChars];
    unichar *buffer = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, length);
    if (buffer == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSString *str = nil;
    @try
    {
        [self getCharacters:buffer range:NSMakeRange(0, length)];
        for (NSUInteger idx = length - 2; idx > 0; idx--)
        {
            if (buffer[idx] == PATH_DOT && buffer[idx - 1] != PATH_SEP)
            {
                length = idx;
                break;
            }
            if (buffer[idx] == PATH_SEP)
            {
                break;
            }
        }
        str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:length];
    }
    @finally
    {
        if (buffer != stackBuf)
        {
            free(buffer);
        }
    }
    return str;
}

- (NSString *)stringByAppendingPathExtension:(NSString *)ext
{
    if (ext == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"cannot append nil path extension"];
        return nil;
    }

    NSUInteger len1 = [self length];
    NSUInteger len2 = [ext length];
    if (len1 > SIZE_MAX - 1 || len1 + 1 > SIZE_MAX - len2)
    {
        return nil;
    }

    NSUInteger totalLen = len1 + 1 + len2;
    unichar stackBuf[kPathUtilStackChars];
    unichar *buffer = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, totalLen);
    if (buffer == NULL)
    {
        return nil;
    }

    NSString *str = nil;
    @try
    {
        if (len1 > 0)
        {
            [self getCharacters:buffer range:NSMakeRange(0, len1)];
        }
        buffer[len1] = (unichar)PATH_DOT;
        if (len2 > 0)
        {
            [ext getCharacters:buffer + 1 + len1 range:NSMakeRange(0, len2)];
        }
        str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:totalLen];
    }
    @finally
    {
        if (buffer != stackBuf)
        {
            free(buffer);
        }
    }
    return str;
}

- (NSString *)stringByAbbreviatingWithTildeInPath
{
    NSString *homeDir = NSHomeDirectory();
    NSUInteger homeLen = [homeDir length];
    NSString *path = [self _stringByStandardizingPathUsingCache:NO];
    NSUInteger length = [path length];
    BOOL hasHome = [path hasPrefix:homeDir];
    NSUInteger outLen = hasHome ? (1 + length - homeLen) : length;
    unichar stackBuf[kPathUtilStackChars];
    unichar *buffer = _acquireUnicharBuf(stackBuf, kPathUtilStackChars, outLen);
    if (buffer == NULL)
    {
        return nil;
    }

    NSString *str = nil;
    @try
    {
        if (hasHome)
        {
            buffer[0] = '~';
            if (length > homeLen)
            {
                [path getCharacters:buffer + 1 range:NSMakeRange(homeLen, length - homeLen)];
            }
        }
        else if (length > 0)
        {
            [path getCharacters:buffer range:NSMakeRange(0, length)];
        }
        str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:outLen];
    }
    @finally
    {
        if (buffer != stackBuf)
        {
            free(buffer);
        }
    }
    return str;
}


- (id)stringByExpandingTildeInPath
{
    NSUInteger length = [self length];
    NSUInteger capacity = MAX([self length], BUG_COMPLIANT_PATH_MAX);
    unichar *buffer = alloca(capacity * sizeof(unichar));
    [self getCharacters:buffer range:NSMakeRange(0, length)];
    length = _NSExpandTildeInPath(buffer, length);
    return (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:length];
}

- (NSString *)_stringByStandardizingPathUsingCache:(BOOL)useCache
{
    return _NSStandardizePathUsingCache(self, useCache);
}

- (NSString *)stringByStandardizingPath
{
    return [self _stringByStandardizingPathUsingCache:YES];
}

- (NSArray *)stringsByAppendingPaths:(NSArray *)paths
{
    if (![paths isNSArray__])
    {
        [NSException raise:NSInvalidArgumentException format:@"paths must be an array"];
        return nil;
    }

    if ([self isEqual:@""])
    {
        return [[paths copy] autorelease];
    }

    NSUInteger count = [paths count];
    NSMutableArray *array = [NSMutableArray array];

    for (NSUInteger idx = 0; idx < count; idx++)
    {
        NSString *item = [paths objectAtIndex:idx];
        NSString *path = [self stringByAppendingPathComponent:item];
        [array addObject:path];
    }

    return array;
}

- (__strong const char *)fileSystemRepresentation NS_RETURNS_INNER_POINTER
{
    return [[NSFileManager defaultManager] fileSystemRepresentationWithPath:self];
}

- (BOOL)getFileSystemRepresentation:(char *)cname maxLength:(NSUInteger)max
{
    return [[NSFileManager defaultManager] getFileSystemRepresentation:cname maxLength:max withPath:self];
}

@end

@implementation NSArray (NSArrayPathExtensions)

- (NSArray *)pathsMatchingExtensions:(NSArray *)filterTypes
{
    NSUInteger count = [self count];
    NSMutableArray *array = [NSMutableArray array];
    for (NSUInteger idx = 0; idx < count; idx++)
    {
        NSString *item = [self objectAtIndex:idx];
        NSString *ext = [item pathExtension];
        if (![ext isEqual:@""] && [filterTypes containsObject:ext])
        {
            [array addObject:item];
        }
    }
    return array;
}

@end

extern CFStringRef CFGetUserName(void);

NSString *NSUserName(void)
{
    return (NSString *)CFGetUserName();
}

NSString *NSFullUserName(void)
{
    // not exactly correct, but probably good enough
    return (NSString *)CFGetUserName();
}

NSString *NSHomeDirectory(void)
{
    static __CFOnceToken once = 0L;
    static NSString *path = nil;
    CF_ONCE_BEGIN(once)
        // HOME when it is set; without it (an application LaunchServices launches can run without one), the user's
        // home directory from the user database, as on macOS
        const char* home = getenv("HOME");
        if (!home) {
            struct passwd* pw = getpwuid(getuid());
            home = (pw != NULL && pw->pw_dir != NULL) ? pw->pw_dir : "/";
        }
        path = [[NSString alloc] initWithUTF8String:home];
    CF_ONCE_END(once);
    return path;
}

NSString *NSHomeDirectoryForUser(NSString *userName)
{
    // GUESS: no name means the current user, as NSHomeDirectory() has it.
    if (userName == nil) {
        return NSHomeDirectory();
    }
    const char *name = [userName UTF8String];
    struct passwd entry, *account = NULL;
    char *buffer = NULL;
    size_t size = 1024;
    int err;
    do {
        char *bigger = realloc(buffer, size);
        if (bigger == NULL) {
            free(buffer);
            return nil;
        }
        buffer = bigger;
        err = getpwnam_r(name, &entry, buffer, size, &account);
        size *= 2;
    } while (err == ERANGE);
    // nil for an unknown user, and for one whose database entry has no home directory
    NSString *home = nil;
    if (err == 0 && account != NULL && account->pw_dir != NULL && account->pw_dir[0] != '\0') {
        home = [NSString stringWithUTF8String:account->pw_dir];
    }
    free(buffer);
    return home;
}

NSString *NSTemporaryDirectory(void)
{
    static __CFOnceToken once = 0L;
    static NSString *path = nil;
    CF_ONCE_BEGIN(once)
        const char *cpath = getenv("TEMPDIR");
        if (cpath == NULL) cpath = getenv("TMPDIR");
        if (cpath == NULL) cpath = getenv("TEMP");
        if (cpath == NULL) cpath = getenv("TMP");
        if (cpath == NULL) cpath = "/tmp";
        path = [[NSString alloc] initWithUTF8String: cpath];
        // Ensure it ends in a trailing slash
        if ([path characterAtIndex: [path length] - 1] != PATH_SEP) {
            path = [[NSString alloc] initWithFormat: @"%@%c", [path autorelease], PATH_SEP];
        }
    CF_ONCE_END(once);
    return path;
}

NSString *NSOpenStepRootDirectory(void)
{
    return @"/";
}

typedef unsigned int NSSearchPathEnumerationState;

// implemented in NSSystemDirectories.c from libSystem
extern NSSearchPathEnumerationState NSStartSearchPathEnumeration(NSSearchPathDirectory dir, NSSearchPathDomainMask domainMask);
extern NSSearchPathEnumerationState NSGetNextSearchPathEnumeration(NSSearchPathEnumerationState state, char *path);

static void insertAccountSearchPaths(NSMutableArray *paths, NSSearchPathDirectory directory,
                                     BOOL hasUserPaths, BOOL expandTilde)
{
    NSString *accountHome = nil;
    if (expandTilde) {
        struct passwd *account = getpwuid(getuid());
        if (account == NULL || account->pw_dir == NULL)
            return;
        accountHome = [NSString stringWithUTF8String:account->pw_dir];
        if (accountHome == nil)
            return;
    }

    NSUInteger index = hasUserPaths && [paths count] != 0 ? 1 : 0;
    NSSearchPathEnumerationState state = NSStartSearchPathEnumeration(directory, NSUserDomainMask);
    char path[PATH_MAX];
    while ((state = NSGetNextSearchPathEnumeration(state, path))) {
        NSString *entry = (expandTilde && path[0] == PATH_HOME)
            ? [accountHome stringByAppendingPathComponent:[NSString stringWithUTF8String:&path[1]]]
            : [NSString stringWithUTF8String:path];
        if (entry != nil && ![paths containsObject:entry])
            [paths insertObject:entry atIndex:index];
    }
}

NSArray *NSSearchPathForDirectoriesInDomains(NSSearchPathDirectory directory, NSSearchPathDomainMask domainMask, BOOL expandTilde)
{
    static __CFOnceToken once = 0L;
    static NSMutableDictionary *searchPaths = nil;
    CF_ONCE_BEGIN(once)
        searchPaths = [[NSMutableDictionary alloc] init];
    CF_ONCE_END(once);
    NSUInteger key = directory | (domainMask << 8) | (expandTilde ? (1 << 7) : 0);
    NSArray *paths = nil;
    @synchronized(searchPaths)
    {
        paths = [[searchPaths objectForKey:[NSNumber numberWithUnsignedInteger:key]] retain];
        if (paths == nil)
        {
            NSMutableArray *items = [[NSMutableArray alloc] init];
            NSSearchPathEnumerationState state = NSStartSearchPathEnumeration(directory, domainMask);
            uint8_t path[PATH_MAX];
            while ((state = NSGetNextSearchPathEnumeration(state, (char *)path)))
            {
                if (expandTilde && path[0] == PATH_HOME)
                {
                    [items addObject:[NSHomeDirectory() stringByAppendingPathComponent:[NSString stringWithUTF8String:(const char *)&path[1]]]];
                }
                else
                {
                    [items addObject:[NSString stringWithUTF8String:(const char *)path]];
                }
            }
            // QUIRK: Foundation treats bit 16 as a request for paths under the
            // account's home directory, even when the ordinary user domain uses
            // an overridden home. The low-level enumeration ignores this bit.
            // Observed through both APIs on Intel macOS 26.7.3 (25G342).
            // Regression: tests/search-path-account-domain.m.
            if (domainMask & (1U << 16))
                insertAccountSearchPaths(items, directory, (domainMask & NSUserDomainMask) != 0, expandTilde);

            paths = [items copy];
            [items release];
            [searchPaths setObject:paths forKeyedSubscript:[NSNumber numberWithUnsignedInteger:key]];
        }
    }
    return [paths autorelease]; // cached
}
