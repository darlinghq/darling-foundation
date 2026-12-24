//
//  NSPathStore.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSPathStore.h"

#import "ForFoundationOnly.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSURL.h>
#import "NSStringInternal.h"
#include <stdint.h>
#import "NSObjectInternal.h"

static const NSUInteger kPathStackChars = 256;
static const NSUInteger kPathStackComponents = 64;

static NSUInteger _normalizePathChars(unichar *characters, NSUInteger length)
{
    if (length == 0)
    {
        return 0;
    }
    NSUInteger src = 0;
    NSUInteger dst = 0;
    BOOL lastCharWasSlash = NO;
    for (src = 0; src < length; ++src)
    {
        if (characters[src] == PATH_SEP)
        {
            if (src == 0)
            {
                characters[dst++] = PATH_SEP;
            }
            lastCharWasSlash = YES;
        }
        else
        {
            if (lastCharWasSlash && dst > 0 && characters[dst - 1] != PATH_SEP)
            {
                characters[dst++] = PATH_SEP;
            }
            characters[dst++] = characters[src];
            lastCharWasSlash = NO;
        }
    }
    return dst;
}

static id *_growPathComponentBuf(id *buf, id *stackBuf, NSUInteger count, NSUInteger *capIO)
{
    if (*capIO > SIZE_MAX / 2 / sizeof(id))
    {
        return NULL;
    }
    NSUInteger newCap = (*capIO) * 2;
    id *tmp = (buf == stackBuf)
        ? malloc(newCap * sizeof(id))
        : realloc(buf, newCap * sizeof(id));
    if (tmp == NULL)
    {
        return NULL;
    }
    if (buf == stackBuf)
    {
        memcpy(tmp, stackBuf, count * sizeof(id));
    }
    *capIO = newCap;
    return tmp;
}

@implementation NSPathStore2

+ (id)_allocPathStoreWithCharacters:(const unichar *)characters length:(NSUInteger)length
{
    if (length > (NSUIntegerMax >> 20))
    {
        return [NSString stringWithCharacters:characters length:length];
    }
    NSUInteger extraBytes = length * sizeof(unichar);
    NSPathStore2 *store = NSAllocateObject(self, extraBytes, NSDefaultMallocZone());
    store = [store init];
    store->_components = nil;
    store->_lengthAndRefCount = length << 20;
    if (length > 0)
    {
        memcpy(store->_characters, characters, extraBytes);
    }
    return [store autorelease];
}

+ (NSPathStore2 *)pathWithComponents:(NSArray *)components
{
    if (!components || ![components isNSArray__])
    {
         [NSException raise:NSInvalidArgumentException format:@"Argument is not an array"];
         return nil;
    }
    
    unichar characters[PATH_MAX];

    // Simply join strings with slashes. It easier to eliminate unwanted slashes like this.
    NSUInteger dst = 0;
    for (NSString *item in components)
    {
        NSUInteger itemLength = [item length];

        if (PATH_MAX - dst < itemLength + 1)
        {
            [NSException raise:NSInvalidArgumentException format:@"Path too long"];
            return nil;
        }

        [item getCharacters:&characters[dst] range:NSMakeRange(0, itemLength)];
        dst += itemLength;

        if (dst > 0)
        {
            characters[dst] = PATH_SEP;
            ++dst;
        }
    }

    // Multiple contiguous slashes are reduced to a single slash.
    // Trailing slashes are removed.
    // If the first component starts with a slash, this is preserved.
    NSUInteger length = _normalizePathChars(characters, dst);
    return [self _allocPathStoreWithCharacters:characters length:length];
}

+ (id)pathStoreWithCharacters:(const unichar *)characters length:(NSUInteger)length
{
    if (length == 0)
    {
        return [self _allocPathStoreWithCharacters:NULL length:0];
    }

    unichar stackBuf[kPathStackChars];
    unichar *buf = _acquireUnicharBuf(stackBuf, kPathStackChars, length);
    if (buf == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    id result = nil;
    @try
    {
        memcpy(buf, characters, length * sizeof(unichar));
        NSUInteger normLen = _normalizePathChars(buf, length);
        result = [self _allocPathStoreWithCharacters:buf length:normLen];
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

- (void)dealloc
{
    [_components release];

    [super dealloc];
}

- (id)stringByStandardizingPath
{
    return [self _stringByStandardizingPathUsingCache:NO];
}

#warning TODO: Optimize NSPathStore path calculation methods https://code.google.com/p/apportable/issues/detail?id=532

- (id)_stringByStandardizingPathUsingCache:(BOOL)usingCache
{
    return _NSStandardizePathUsingCache(self, usingCache);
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

- (id)stringByAbbreviatingWithTildeInPath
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

- (id)stringByAppendingPathExtension:(NSString *)ext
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
        [NSException raise:NSMallocException format:@"Path too long"];
        return nil;
    }

    NSUInteger totalLen = len1 + 1 + len2;
    unichar stackBuf[kPathStackChars];
    unichar *buffer = _acquireUnicharBuf(stackBuf, kPathStackChars, totalLen);
    if (buffer == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSString *str = nil;
    @try
    {
        if (len1 > 0)
        {
            memcpy(buffer, _characters, len1 * sizeof(unichar));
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

static int _pathExtensionIndex(NSPathStore2 *aPathStore)
{
    NSUInteger idx = [aPathStore length];
    if (idx == 0)
    {
        return idx;
    }

    unichar *_characters = aPathStore->_characters;

    while (--idx > 0)
    {
        if (_characters[idx] == PATH_SEP)
        {
            // We have hit the beginning of the last component without finding an extension.
            return 0;
        }

        if (_characters[idx] == PATH_DOT)
        {
            break;
        }
    }

    return idx;
}

- (id)pathExtension
{
    NSUInteger length = [self length];
    NSUInteger idx = _pathExtensionIndex(self);

    if (idx > 0)
    {
        return [NSString stringWithCharacters:_characters + idx + 1 length:length - idx - 1];
    }

    return @"";
}

- (NSString *)stringByDeletingPathExtension
{
    NSUInteger length = [self length];
    NSUInteger idx = _pathExtensionIndex(self);
    if (!idx)
    {
        idx = length;
    }
    return [NSPathStore2 pathStoreWithCharacters:_characters length:idx];
}

- (NSString *)stringByAppendingPathComponent:(NSString *)component
{
    if (component == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"attempt to append nil path component"];
        return nil;
    }
    NSUInteger compLen = [component length];
    if (compLen == 0)
    {
        return [[self retain] autorelease];
    }
    NSUInteger selfLen = [self length];
    if (selfLen > 0 && (selfLen > SIZE_MAX - 1 || selfLen + 1 > SIZE_MAX - compLen))
    {
        [NSException raise:NSMallocException format:@"Path too long"];
        return nil;
    }

    NSUInteger totalLen = (selfLen > 0) ? (selfLen + 1 + compLen) : compLen;
    unichar stackBuf[kPathStackChars];
    unichar *buf = _acquireUnicharBuf(stackBuf, kPathStackChars, totalLen);
    if (buf == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return nil;
    }

    NSString *result = nil;
    @try
    {
        NSUInteger pos = 0;
        if (selfLen > 0)
        {
            memcpy(buf, _characters, selfLen * sizeof(unichar));
            pos = selfLen;
            buf[pos++] = PATH_SEP;
        }
        [component getCharacters:buf + pos range:NSMakeRange(0, compLen)];
        NSUInteger normLen = _normalizePathChars(buf, totalLen);
        result = [NSPathStore2 _allocPathStoreWithCharacters:buf length:normLen];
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

- (NSString *)stringByDeletingLastPathComponent
{
    NSUInteger length = [self length];
    if (length == 0 || (length == 1 && _characters[0] == PATH_SEP))
    {
        return self;
    }

    NSUInteger idx = length;
    while (idx > 0 && _characters[idx - 1] != PATH_SEP)
    {
        idx--;
    }
    if (idx == 0)
    {
        return [NSPathStore2 _allocPathStoreWithCharacters:NULL length:0];
    }
    if (idx == 1)
    {
        return [NSPathStore2 _allocPathStoreWithCharacters:_characters length:1];
    }
    return [NSPathStore2 _allocPathStoreWithCharacters:_characters length:idx - 1];
}

- (NSString *)lastPathComponent
{
    NSUInteger length = [self length];
    if (length == 0)
    {
        return @"";
    }
    if (length == 1 && _characters[0] == PATH_SEP)
    {
        return NSPathSep;
    }

    NSUInteger start = length;
    while (start > 0 && _characters[start - 1] != PATH_SEP)
    {
        start--;
    }
    return [NSString stringWithCharacters:_characters + start length:length - start];
}

- (BOOL)isAbsolutePath
{
    if ([self length] > 0)
    {
        if (_characters[0] == PATH_SEP || _characters[0] == PATH_HOME)
        {
            return YES;
        }
    }

    return NO;
}

- (NSArray *)pathComponents
{
    NSArray *existing = (NSArray *)__atomic_load_n((void **)&_components, __ATOMIC_ACQUIRE);
    if (existing != nil)
    {
        return existing;
    }

    NSUInteger length = [self length];
    id stackItems[kPathStackComponents];
    id * volatile items = stackItems;
    NSUInteger cap = kPathStackComponents;
    volatile NSUInteger count = 0;
    NSArray *built = nil;

    @try
    {
        NSUInteger componentStart = 0;
        for (NSUInteger src = 0; src <= length; ++src)
        {
            BOOL atEnd = (src == length);
            if (!atEnd && _characters[src] != PATH_SEP)
            {
                continue;
            }
            if (atEnd && src <= componentStart)
            {
                break;
            }
            id comp = (!atEnd && src == 0)
                ? [NSPathSep retain]
                : [[NSString alloc] initWithCharacters:&_characters[componentStart] length:src - componentStart];
            if (comp == nil)
            {
                [NSException raise:NSMallocException format:@"Could not allocate path component"];
                return nil;
            }
            if (count == cap)
            {
                id *tmp = _growPathComponentBuf(items, stackItems, count, &cap);
                if (tmp == NULL)
                {
                    [comp release];
                    [NSException raise:NSMallocException format:@"Could not allocate path components"];
                    return nil;
                }
                items = tmp;
            }
            items[count++] = comp;
            componentStart = src + 1;
        }
        built = [[NSArray alloc] initWithObjects:items count:count];
    }
    @finally
    {
        for (NSUInteger i = 0; i < count; ++i)
        {
            [items[i] release];
        }
        if (items != stackItems)
        {
            free(items);
        }
    }

    void *expected = NULL;
    if (!__atomic_compare_exchange_n((void **)&_components, &expected, (void *)built, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
    {
        [built release];
        return (NSArray *)expected;
    }
    return built;
}

- (BOOL)isEqualToString:(NSString *)other
{
    if (self == other)
    {
        return YES;
    }
    if (other == nil)
    {
        return NO;
    }

    NSUInteger length = [self length];
    if (length != [other length])
    {
        return NO;
    }
    if (length == 0)
    {
        return YES;
    }
    if ([other isMemberOfClass:[NSPathStore2 class]])
    {
        return memcmp(_characters, ((NSPathStore2 *)other)->_characters, length * sizeof(unichar)) == 0;
    }

    unichar stackBuf[kPathStackChars];
    unichar *otherChars = _acquireUnicharBuf(stackBuf, kPathStackChars, length);
    if (otherChars == NULL)
    {
        [NSException raise:NSMallocException format:@"Could not allocate character buffer"];
        return NO;
    }
    NSUInteger byteLength = length * sizeof(unichar);

    BOOL result = NO;
    @try
    {
        [other getCharacters:otherChars range:NSMakeRange(0, length)];
        result = memcmp(self->_characters, otherChars, byteLength) == 0;
    }
    @finally
    {
        if (otherChars != stackBuf)
        {
            free(otherChars);
        }
    }
    return result;
}

- (NSUInteger)hash
{
    return CFStringHashCharacters(_characters, [self length]);
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (void)getCharacters:(unichar *)buffer range:(NSRange)range
{
    NSUInteger length = [self length];
    if (NSMaxRange(range) > length)
    {
        [NSException raise:NSRangeException format:@"Out of range"];
    }

    memmove(buffer, _characters + range.location, range.length * sizeof(unichar));
}

- (unichar)characterAtIndex:(NSUInteger)index
{
    if (index >= [self length])
    {
        [NSException raise:NSRangeException format:@"Index %lu out of range", (unsigned long)index];
    }

    return _characters[index];
}

- (NSUInteger)length
{
    return _lengthAndRefCount >> 20;
}

- (const unichar*)_fastCharacterContents
{
    return _characters;
}

@end
