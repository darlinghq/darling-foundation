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
#import <errno.h>
#import <pwd.h>
#import <unistd.h>

@implementation NSString (NSStringPathExtensions)

// Implemented in NSString.m.
@dynamic stringByResolvingSymlinksInPath;

+ (NSString *)pathWithComponents:(NSArray *)components
{
    return [NSPathStore2 pathWithComponents:components];
}

- (NSArray *)pathComponents
{
    NSMutableArray *comps = [[NSMutableArray alloc] init];
    NSRange r = NSMakeRange(0, [self length]);
    BOOL isDir = NO;

    if ([self hasPrefix:NSPathSep])
    {
        [comps addObject:NSPathSep];
        r.location += 1;
        r.length -= 1;
    }

    if (r.length > 0 && [self hasSuffix:NSPathSep])
    {
        r.length -= 1;
        isDir = YES;
    }

    NSArray *items = [[self substringWithRange:r] componentsSeparatedByString:NSPathSep];
    for (NSString *item in items)
    {
        if ([item length] > 0)
        {
            [comps addObject:item];
        }
    }

    if (isDir)
    {
        [comps addObject:NSPathSep];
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
    int index = [self length];

    // First delete any trailing slashes except in first character
    while (index > 1 && [self characterAtIndex:index - 1] == PATH_SEP)
    {
        index--;
    }

    // Now find any previous slash
    while (index > 0 && [self characterAtIndex:index - 1] != PATH_SEP)
    {
        index--;
    }

    // Delete any trailing slashes except in first character
    while (index > 1 && [self characterAtIndex:index - 1] == PATH_SEP)
    {
        index--;
    }

    if (index == 0)
    {
        return @"";
    }

    unichar *characters = malloc(index * sizeof(*characters));
    if (characters == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }
    [self getCharacters:characters range:NSMakeRange(0, index)];
    NSString *path = [NSPathStore2 pathStoreWithCharacters:characters length:index];
    free(characters);
    return path;
}

- (NSString *)stringByAppendingPathComponent:(NSString *)str
{
    NSString *first;
    NSString *second;
    NSString *result;
    NSUInteger length = [self length];

    // Remove trailing '/'s from self (except one in position zero)
    NSInteger index = length - 1;
    while (index >= 1 && [self characterAtIndex:index] == PATH_SEP) index--;
    first = [self substringToIndex:index + 1];

    // Remove leading '/'s from str
    NSInteger appendLength = [str length];
    index = 0;
    while (index < appendLength && [str characterAtIndex:index] == PATH_SEP) index++;
    if (index > 0 && length == 0)
    {
        // Keep a PATH_SEP when appending to empty string
        index--;
    }
    second = [str substringWithRange:NSMakeRange(index, appendLength - index)];

    // Generate first/second
    if ([first length] == 0)
    {
        result = second;  // No '/'
    }
    else if ([first length] == 1 && [first characterAtIndex:0] == PATH_SEP)
    {
        result = [NSString stringWithFormat:@"%c%@", PATH_SEP, second]; // Keep '/'
    }
    else
    {
        result = [NSString stringWithFormat:@"%@%c%@", first, PATH_SEP, second];
    }

    // Remove trailing '/'s from result
    length = [result length];
    index = length - 1;
    while (index >= 1 && [result characterAtIndex:index] == PATH_SEP) index--;
    result = [result substringToIndex:index + 1];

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

    unichar *characters = malloc(length * sizeof(*characters));
    if (characters == NULL)
    {
        return extension;
    }

    [self getCharacters:characters range:NSMakeRange(0, length)];

    NSUInteger idx = length;

    while (--idx > 0)
    {
        if (characters[idx] == PATH_SEP)
        {
            // We have hit the beginning of the last component without finding an extension.
            break;
        }

        if (characters[idx] == PATH_DOT)
        {
            extension = [NSString stringWithCharacters:characters + idx + 1 length:length - idx - 1];
            break;
        }
    }

    free(characters);
    return extension;
}

- (NSString *)stringByDeletingPathExtension
{
    NSUInteger length = [self length];
    if (length < 2)
    {
        return self;
    }

    unichar *buffer = malloc(length * sizeof(unichar));
    [self getCharacters:buffer range:NSMakeRange(0, length)];
    for (NSUInteger idx = length - 2; idx > 0; idx--)
    {
        if (buffer[idx] == PATH_DOT && buffer[idx-1] != PATH_SEP)
        {
            length = idx;
            break;
        }
        if (buffer[idx] == PATH_SEP)
        {
            break;
        }
    }
    NSString *str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:length];
    free(buffer);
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

    unichar *buffer = malloc((len1 + 1 + len2)  * sizeof(unichar));
    if (buffer == NULL)
    {
        // exception?
        return nil;
    }

    [self getCharacters:buffer range:NSMakeRange(0, len1)];
    buffer[len1] = (unichar)PATH_DOT;
    [ext getCharacters:buffer + 1 + len1 range:NSMakeRange(0, len2)];

    NSString *str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:len1 + 1 + len2];
    free(buffer);
    return str;
}

- (NSString *)stringByAbbreviatingWithTildeInPath
{
    NSString *homeDir = NSHomeDirectory();
    NSUInteger homeLen = [homeDir length];
    NSString *path = [self _stringByStandardizingPathUsingCache:NO];
    NSUInteger length = [path length];
    unichar *buffer = NULL;
    if ([path hasPrefix:homeDir])
    {
        buffer = malloc((1 + length - homeLen) * sizeof(unichar));
        if (buffer == NULL)
        {
            // throw?
            return nil;
        }
        buffer[0] = '~';
        [path getCharacters:buffer + 1 range:NSMakeRange(homeLen, length - homeLen)];
        length = 1 + length - homeLen;
    }
    else
    {
        buffer = malloc(length * sizeof(unichar));
        if (buffer == NULL)
        {
            // throw?
            return nil;
        }
        [path getCharacters:buffer range:NSMakeRange(0, length)];
    }

    NSString *str = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:length];
    free(buffer);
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
