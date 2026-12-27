#import <Foundation/NSString.h>
#import <Foundation/NSCache.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSPathUtilities.h>
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#include <stdint.h>
#include <stdlib.h>

#define BUG_COMPLIANT_PATH_MAX 1024

#ifndef NSPathSep
#define NSPathSep @"/"
#endif

#ifndef NSPathDot
#define NSPathDot @"."
#endif

#ifndef NSPathDotDot
#define NSPathDotDot @".."
#endif

#ifndef NSPathHome
#define NSPathHome @"~"
#endif

#ifndef PATH_SEP
#define PATH_SEP '/'
#endif

#ifndef PATH_DOT
#define PATH_DOT '.'
#endif

#ifndef PATH_HOME
#define PATH_HOME '~'
#endif

@class NSMutableArray;

/*
 In addition to  storing the characters, length, and ref count,to quickly return path
 components, store the NSArray of path components to reference
 lastPathComponent, pathExtension quickly. Additionally, I am not quite certain
 why this manages a ref count unless it is assigning the characters pointer without
 malloc/memcpy.
*/
CF_PRIVATE
@interface NSPathStore2 : NSString {
    NSArray *_components;
    NSUInteger _lengthAndRefCount; // only using the length part, iOS seems to be using upper bits for this (>> 0x14)
    unichar _characters[0];
}

+ (id)pathWithComponents:(NSArray *)components;
+ (id)pathStoreWithCharacters:(const unichar *)chars length:(NSUInteger)len;
// These 2 methods were unimplemented and broke things,
// so let's just fall back to the their default NSString implementation
//- (id)stringByResolvingSymlinksInPath;
//- (id)_stringByResolvingSymlinksInPathUsingCache:(BOOL)shouldCache;
- (id)stringByStandardizingPath;
- (id)_stringByStandardizingPathUsingCache:(BOOL)shouldCache;
- (id)stringByExpandingTildeInPath;
- (id)stringByAbbreviatingWithTildeInPath;
- (id)stringByAppendingPathExtension:(NSString *)ext;
- (id)stringByDeletingPathExtension;
- (id)pathExtension;
- (id)stringByAppendingPathComponent:(NSString *)comp;
- (id)stringByDeletingLastPathComponent;
- (id)lastPathComponent;
- (BOOL)isAbsolutePath;
- (id)pathComponents;
- (BOOL)isEqualToString:(NSString *)string;
- (NSUInteger)hash;
- (id)copyWithZone:(NSZone *)zone;
- (void)getCharacters:(unichar *)chars range:(NSRange)r;
- (unichar)characterAtIndex:(NSUInteger)index;
- (NSUInteger)length;

@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"

// Text with these in the place of an extension could be shown as another one: a space, and the signs that change the direction.
static inline BOOL _isBarredInPathExtension(unichar character)
{
    return character == ' ' || character == 0x061c || character == 0x200e || character == 0x200f
        || (character >= 0x202a && character <= 0x202e) || (character >= 0x2066 && character <= 0x2069);
}

// Where the extension of a path is: after the last dot of its last component. There is none if it is empty or has a barred
// character, or if the name before the dot is empty, "." or "..". *end is the length of the path without slashes at the end.
static inline NSRange _pathExtensionRange(const unichar *characters, NSUInteger length, NSUInteger *end)
{
    const NSRange none = NSMakeRange(NSNotFound, 0);
    while (length > 1 && characters[length - 1] == PATH_SEP)
    {
        length--;
    }
    *end = length;

    NSUInteger start = length;
    while (start > 0 && characters[start - 1] != PATH_DOT)
    {
        start--;
        if (characters[start] == PATH_SEP || _isBarredInPathExtension(characters[start]))
        {
            return none;
        }
    }
    if (start == 0 || start == length)
    {
        return none;
    }

    NSUInteger dot = start - 1, name = dot;
    while (name > 0 && characters[name - 1] != PATH_SEP)
    {
        name--;
    }
    NSUInteger dots = 0;
    while (name + dots < dot && characters[name + dots] == PATH_DOT)
    {
        dots++;
    }
    if (name + dots == dot && dots <= 2)
    {
        return none;
    }
    return NSMakeRange(start, length - start);
}

static inline unichar *_acquireUnicharBuf(unichar *stackBuf, NSUInteger stackCap, NSUInteger len)
{
    if (len <= stackCap)
    {
        return stackBuf;
    }
    if (len > SIZE_MAX / sizeof(unichar))
    {
        return NULL;
    }
    return (unichar *)malloc(len * sizeof(unichar));
}

// The rest of the path from the given index, without repeated and trailing slashes. "first" replaces its first
// character unless it is 0.
static NSString *_NSPathStoreFromIndex(NSString *path, NSUInteger index, unichar first)
{
    NSUInteger length = [path length] - index;
    unichar stackBuf[256];
    unichar *buffer = _acquireUnicharBuf(stackBuf, sizeof(stackBuf) / sizeof(stackBuf[0]), length);
    if (buffer == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
    }
    [path getCharacters:buffer range:NSMakeRange(index, length)];
    if (first != 0)
    {
        buffer[0] = first;
    }
    NSString *store = (NSString *)[NSPathStore2 pathStoreWithCharacters:buffer length:length];
    if (buffer != stackBuf)
    {
        free(buffer);
    }
    return store;
}

// "~" stands for the home directory and "~name" for that user's. With an unknown name the path stays as it is.
static NSString *_NSExpandTildeInPath(NSString *path)
{
    if ([path hasPrefix:NSPathHome])
    {
        NSUInteger slash = [path rangeOfString:NSPathSep options:NSLiteralSearch].location;
        NSUInteger end = slash != NSNotFound ? slash : [path length];
        NSString *home = end == 1 ? NSHomeDirectory() : NSHomeDirectoryForUser([path substringWithRange:NSMakeRange(1, end - 1)]);
        if (home != nil)
        {
            path = [home stringByAppendingString:[path substringFromIndex:end]];
        }
    }
    return _NSPathStoreFromIndex(path, 0, 0);
}

// Only the home directory itself and paths below it get a "~".
static NSString *_NSAbbreviateWithTildeInPath(NSString *path)
{
    path = _NSPathStoreFromIndex(path, 0, 0);
    NSString *home = NSHomeDirectory();
    NSUInteger end = [home length];
    if (end > 1 && [path hasPrefix:home] && ([path length] == end || [path characterAtIndex:end] == PATH_SEP))
    {
        // in place of the last character of the home directory
        path = _NSPathStoreFromIndex(path, end - 1, PATH_HOME);
    }
    return path;
}

static NSString *_NSStandardizePathUsingCache(NSString *self, BOOL useCache)
{
    static NSCache *standardizedPathCache = nil;
    useCache = useCache && ![self hasPrefix:NSPathHome]; // the home directory can change
    NSUInteger length = [self length];
    NSString *result = nil;
    if (useCache)
    {
        static __CFOnceToken once = 0L;
        CF_ONCE_BEGIN(once)
            standardizedPathCache = [[NSCache alloc] init]; // used soley for it's auto evitction concepts
        CF_ONCE_END(once);
        result = [standardizedPathCache objectForKey:self];
        if (result != nil)
        {
            return result;
        }
    }
    NSString *str = _NSExpandTildeInPath(self);
    // as macOS: "." components go (a lone "." stays), and ".." takes the component before it in absolute paths only
    // ("/.." is "/"); a relative path keeps its ".." ("../a" names a file in the parent, not "a")
    NSArray *parts = [str pathComponents];
    NSUInteger count = [parts count];
    BOOL absolute = count > 0 && [[parts objectAtIndex:0] isEqualToString:@"/"];
    NSMutableArray *components = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger idx = 0; idx < count; idx++)
    {
        NSString *part = [parts objectAtIndex:idx];
        if ([part isEqualToString:NSPathDot] && count > 1)
        {
            continue;
        }
        if (absolute && [part isEqualToString:NSPathDotDot])
        {
            if ([components count] > 1)
            {
                [components removeLastObject];
            }
            continue;
        }
        [components addObject:part];
    }

    result = [NSPathStore2 pathWithComponents:components];
    [components release];
    if (useCache)
    {
        NSString *key = [self copy]; // NSCache does not copy keys
        [standardizedPathCache setObject:result forKey:key cost:length];
        [key release];
    }
    return result;
}

#pragma clang diagnostic pop
