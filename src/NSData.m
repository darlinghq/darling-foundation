//
//  NSData.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/FoundationErrors.h>
#include "CFOnce.h"
#import <Foundation/NSData.h>
#import <Foundation/NSData_Private.h>

#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSURLConnection.h>
#import <Foundation/NSURLRequest.h>
#import <Foundation/NSURLResponsePrivate.h>

#import <Foundation/NSSerialization.h>
#import <Foundation/NSPortCoder.h>
#import "CFInternal.h"
#import "NSCoderInternal.h"
#import "NSKeyedArchiver.h"
#import "NSObjectInternal.h"
#import "NSRangeCheck.h"
#import "_NSFileIO.h"
#import "NSDataInternal.h"
#import <objc/runtime.h>
#import <compression.h>
#import <limits.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>
#import <sys/mman.h>

#if __BLOCKS__
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorVM = ^(void *bytes, NSUInteger length) {
    // TODO
};
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorUnmap = ^(void *bytes, NSUInteger length) {
    munmap(bytes, length);
};
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorFree = ^(void *bytes, NSUInteger length) {
    free(bytes);
};
FOUNDATION_EXPORT const NSDataDeallocator NSDataDeallocatorNone = ^(void *bytes, NSUInteger length) {
    // do nothing
};
static const NSDataDeallocator NSDataDeallocatorZeroAndFree = ^(void *bytes, NSUInteger length) {
    memset_s(bytes, length, 0, length);
    free(bytes);
};
#else
// Without Blocks (Mac OS X 10.5) a deallocator is a function: the public NSDataDeallocator constants are post-10.5, but
// the same ways of releasing the bytes are used inside
typedef void (*NSDataDeallocator)(void *bytes, NSUInteger length);
static void NSDataDeallocatorVMFunction(void *bytes, NSUInteger length) { }
static void NSDataDeallocatorUnmapFunction(void *bytes, NSUInteger length) { munmap(bytes, length); }
static void NSDataDeallocatorFreeFunction(void *bytes, NSUInteger length) { free(bytes); }
static void NSDataDeallocatorNoneFunction(void *bytes, NSUInteger length) { }
static void NSDataDeallocatorZeroAndFreeFunction(void *bytes, NSUInteger length) { memset_s(bytes, length, 0, length); free(bytes); }
static const NSDataDeallocator NSDataDeallocatorVM = NSDataDeallocatorVMFunction;
static const NSDataDeallocator NSDataDeallocatorUnmap = NSDataDeallocatorUnmapFunction;
static const NSDataDeallocator NSDataDeallocatorFree = NSDataDeallocatorFreeFunction;
static const NSDataDeallocator NSDataDeallocatorNone = NSDataDeallocatorNoneFunction;
static const NSDataDeallocator NSDataDeallocatorZeroAndFree = NSDataDeallocatorZeroAndFreeFunction;
#endif /* __BLOCKS__ */

@interface NSData (NSData)
- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator;
@end

#define NSCONCRETEDATA_BUFFER_SIZE 12

CF_PRIVATE
@interface NSConcreteData : NSData
{
    // isa: 4 bytes
    unsigned int _isInline:1;
    unsigned int _retainCount:31;
    // 8 bytes
    NSUInteger  _length;
    NSUInteger _capacity;
    // 16 bytes
    void *_bytes;
    // 20 bytes
    union {
        unsigned char _space[NSCONCRETEDATA_BUFFER_SIZE];
        /* 12 makes a full allocation size of 32 bytes */
        NSDataDeallocator _deallocator;
    } _u;
}

@end


CF_PRIVATE
@interface NSConcreteMutableData : NSMutableData
{
    unsigned int _reserved:1;
    unsigned int _bytesNotYetInitialized:1;
    unsigned int _hasVM:1;
    unsigned int _retainCount:29;
    NSUInteger _length;
    NSUInteger _capacity;
    void *_bytes;
}
@end


CF_PRIVATE
@interface __NSZeroData : NSData
@end


CF_PRIVATE
@interface __NSPlaceholderData : NSData
@end


CF_PRIVATE
@interface NSSubrangeData : NSData
{
    unsigned int _reserved:3;
    unsigned int _retainCount:29;
    NSRange _range;
    NSData *_data;
}
- (id)initWithData:(NSData *)data range:(NSRange)range;
@end


@implementation __NSPlaceholderData

- (id)init
{
    return [self initWithBytes:NULL length:0 copy:YES deallocator:nil];
}

- (id)initWithData:(NSData *)data
{
    Class otherDataClass = [data class];

    if (otherDataClass == [NSConcreteData class] ||
        otherDataClass == [NSConcreteMutableData class] ||
        otherDataClass == [__NSZeroData class] ||
        otherDataClass == objc_getClass("__NSCFData"))
    {
        return [data copy];
    }
    else
    {
        return [super initWithData:data];
    }
}

- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator
{
    if (length == 0)
    {
        __NSZeroData *data = [__NSZeroData data];
        if (deallocator != nil)
        {
            deallocator(bytes, 0);
        }
        return (id)data;
    }

    return (id)[[NSConcreteData alloc] initWithBytes:bytes length:length copy:shouldCopy deallocator:deallocator];
}

SINGLETON_RR()

@end



@implementation NSConcreteData
- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator
{
    self = [super init];

    if (self == nil)
    {
        return nil;
    }

    _length = length;
    _capacity = _length;

    if (length == 0)
    {
        _isInline = NO;
        _bytes = NULL;
        if (deallocator != nil)
        {
            deallocator(bytes, 0);
        }
        _u._deallocator = nil;
    }
    else if (shouldCopy)
    {
        if (length <= NSCONCRETEDATA_BUFFER_SIZE)
        {
            _isInline = YES;
            _bytes = _u._space;
        }
        else
        {
            _isInline = NO;
            _bytes = malloc(length);
            if (_bytes == NULL)
            {
                [self release];
                [NSException raise:NSInvalidArgumentException format:@"Length too great for NSData"];
                return nil;
            }
            _u._deallocator = NSDataDeallocatorFree;
        }
        memcpy(_bytes, bytes, length);
    }
    else
    {
        _isInline = NO;
        _bytes = bytes;
        if (deallocator != nil)
        {
#if __BLOCKS__
            // Copied, not retained: the caller may pass a block that still lives on its stack, and retaining one
            // of those keeps nothing alive.
            _u._deallocator = [deallocator copy];
#else
            _u._deallocator = deallocator;
#endif
        }
        else
        {
            _u._deallocator = nil;
        }
    }

    return self;
}

- (id)init
{
    return [self initWithBytes:NULL length:0 copy:NO freeWhenDone:NO bytesAreVM:NO];
}

- (void)dealloc
{
    if (!_isInline && _u._deallocator != nil)
    {
        if (_bytes != NULL)
        {
            _u._deallocator(_bytes, _length);
        }
#if __BLOCKS__
        [_u._deallocator release];
#endif
    }
    _bytes = NULL;
    [super dealloc];
}

- (void)getBytes:(void *)buffer range:(NSRange)range
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return;
    }

    if (!NSRangeCheckException(range, _length))
    {
        return;
    }

    if (range.length == 0)
    {
        return;
    }
    if (_isInline)
    {
        memcpy(buffer, &_u._space[range.location], range.length);
    }
    else
    {
        memcpy(buffer, (char *)_bytes + range.location, range.length);
    }
}

- (void)getBytes:(void *)buffer length:(NSUInteger)length
{
    [self getBytes:buffer range:NSMakeRange(0, MIN(length, _length))];
}

- (void)getBytes:(void *)buffer
{
    [self getBytes:buffer range:NSMakeRange(0, [self length])];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (const void *)bytes
{
    if (_isInline)
    {
        return (const void *)&_u._space[0];
    }
    else
    {
        return _bytes;
    }
}

- (NSUInteger)length
{
    return _length;
}

@end


@implementation NSMutableData (NSMutableData)

+ (id)allocWithZone:(NSZone *)zone
{
    Class dataClassToAllocate = self;

    if (self == [NSMutableData self])
    {
        dataClassToAllocate = [NSConcreteMutableData self];
    }

    return NSAllocateObject(dataClassToAllocate, 0, zone);
}

+ (id)dataWithCapacity:(NSUInteger)aNumItems
{
    return [[[self alloc] initWithCapacity:aNumItems] autorelease];
}

+ (id)dataWithLength:(NSUInteger)length
{
    return [[[self alloc] initWithLength:length] autorelease];
}

- (id)initWithLength:(NSUInteger)length
{
    self = [self initWithCapacity:length];
    if (self != nil)
    {
        [self setLength:length];
    }
    return self;
}

- (id)initWithCapacity:(NSUInteger)capacity
{
    NSRequestConcreteImplementation();
    return nil;
}

static inline const void *_nsdataCopyIfOverlaps(const void *buffer, NSUInteger bufferLength, const void *base, NSUInteger baseLength, uint8_t *stackBuf, size_t stackSize, void **heapOut)
{
    *heapOut = NULL;
    if (buffer == NULL || base == NULL || bufferLength == 0 || baseLength == 0)
    {
        return buffer;
    }
    uintptr_t bufStart = (uintptr_t)buffer;
    uintptr_t dataStart = (uintptr_t)base;
    uintptr_t dataEnd = dataStart + baseLength;
    if (!(bufStart < dataEnd && (bufStart >= dataStart || bufferLength > dataStart - bufStart)))
    {
        return buffer;
    }
    void *copyBuf = bufferLength <= stackSize ? (void *)stackBuf : (*heapOut = malloc(bufferLength));
    if (copyBuf == NULL)
    {
        [NSException raise:NSMallocException format:@"Cannot copy overlapping buffer of length %lu", (unsigned long)bufferLength];
        return NULL;
    }
    memcpy(copyBuf, buffer, bufferLength);
    return copyBuf;
}

- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)buffer length:(NSUInteger)bufferLength
{
    NSUInteger oldLength = [self length];

    // The whole range has to lie inside the data, unlike the two-argument
    // -replaceBytesInRange:withBytes: and -resetBytesInRange:, which extend it.
    // Without this the tail length and the new length below wrap around.
    if (!NSRangeCheckException(range, oldLength))
    {
        return;
    }

    if ((oldLength - range.length) + bufferLength < bufferLength)
    {
        [NSException raise:NSRangeException format:@"range {%lu,%lu} and buffer length %lu causes overflow",
                     (unsigned long)range.location, (unsigned long)range.length, (unsigned long)bufferLength];
        return;
    }

    char *bytes = [self mutableBytes];
    NSUInteger newLength = oldLength - range.length + bufferLength;
    size_t tailLength = oldLength - NSMaxRange(range); // how much should be shifted

    uint8_t stackCopy[256];
    void *heapCopy = NULL;
    const void *source = _nsdataCopyIfOverlaps(buffer, bufferLength, bytes, oldLength, stackCopy, sizeof(stackCopy), &heapCopy);

    @try
    {
        if (newLength > oldLength)
        {
            [self setLength:newLength];
            bytes = [self mutableBytes];
            if (tailLength > 0)
            {
                memmove(bytes + range.location + bufferLength, bytes + NSMaxRange(range), tailLength);
            }
        }
        else if (newLength < oldLength)
        {
            if (tailLength > 0)
            {
                memmove(bytes + range.location + bufferLength, bytes + NSMaxRange(range), tailLength);
            }
            [self setLength:newLength];
            bytes = [self mutableBytes];
        }

        if (bufferLength > 0)
        {
            void *middleDest = bytes + range.location;
            if (source == NULL)
            {
                bzero(middleDest, bufferLength);
            }
            else
            {
                memmove(middleDest, source, bufferLength);
            }
        }
    }
    @finally
    {
        if (heapCopy != NULL)
        {
            free(heapCopy);
        }
    }
}

- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)buffer
{
    if (range.length == 0)
    {
        return;
    }

    NSUInteger oldLength = [self length];

    if (!NSRangeLengthCheckException(range, oldLength))
    {
        return;
    }

    if (NSMaxRange(range) > oldLength)
    {
        uint8_t stackCopy[256];
        void *heapCopy = NULL;
        const void *source = _nsdataCopyIfOverlaps(buffer, range.length, [self mutableBytes], oldLength, stackCopy, sizeof(stackCopy), &heapCopy);
        @try
        {
            [self setLength:NSMaxRange(range)];
            memmove((char *)[self mutableBytes] + range.location, source, range.length);
        }
        @finally
        {
            if (heapCopy != NULL)
            {
                free(heapCopy);
            }
        }
        return;
    }

    memmove((char *)[self mutableBytes] + range.location, buffer, range.length);
}

- (void)resetBytesInRange:(NSRange)range
{
    if (range.length == 0)
    {
        return;
    }

    NSUInteger oldLength = [self length];

    if (!NSRangeLengthCheckException(range, oldLength))
    {
        return;
    }

    if (NSMaxRange(range) > oldLength)
    {
        [self setLength:NSMaxRange(range)];
    }

    bzero((char *)[self mutableBytes] + range.location, range.length);
}

- (void)appendBytes:(const void *)buffer length:(NSUInteger)bufferLength
{
    if (bufferLength == 0)
    {
        return;
    }

    NSUInteger oldLength = [self length];
    NSUInteger newLength = bufferLength + oldLength;
    if (newLength < bufferLength)
    {
        [NSException raise:NSRangeException format:@"absurd data size overflow"];
        return;
    }

    uint8_t stackCopy[256];
    void *heapCopy = NULL;
    const void *source = _nsdataCopyIfOverlaps(buffer, bufferLength, [self mutableBytes], oldLength, stackCopy, sizeof(stackCopy), &heapCopy);
    @try
    {
        [self setLength:newLength];
        memmove((char *)[self mutableBytes] + oldLength, source, bufferLength);
    }
    @finally
    {
        if (heapCopy != NULL)
        {
            free(heapCopy);
        }
    }
}

- (void)appendData:(NSData *)otherData
{
    NSUInteger otherLength = [otherData length];
    if (otherLength == 0)
    {
        return;
    }

    NSUInteger oldLength = [self length];

    [self increaseLengthBy:otherLength];

    char *dst = (char *)[self mutableBytes];
    const void *src = (otherData == self) ? dst : [otherData bytes];
    memmove(dst + oldLength, src, otherLength);
}

OBJC_PROTOCOL_IMPL_PUSH
- (void *)mutableBytes
{
    NSRequestConcreteImplementation();
    return NULL;
}

- (void)setLength:(NSUInteger)length
{
    NSRequestConcreteImplementation();
}
OBJC_PROTOCOL_IMPL_POP

- (void)increaseLengthBy:(NSUInteger)extraLength
{
    NSUInteger newLength = extraLength + [self length];
    if (newLength < extraLength)
    {
        [NSException raise:NSRangeException format:@"Increasing length of data %p by %lu causes overflow", self, (unsigned long)extraLength];
        return;
    }

    [self setLength:newLength];
}

- (void)setData:(NSData *)data
{
    NSUInteger newLength = [data length];

    // Note that replaceBytesInRange:withBytes: will extend storage if
    // necessary. That means that either order of replacing the data
    // and setting the length will work. This order is preferred, as
    // setting the length first may cause the buffer to be zeroed,
    // only to be copied over.
    [self replaceBytesInRange:NSMakeRange(0, newLength) withBytes:[data bytes]];
    [self setLength:newLength];
}

- (Class)classForCoder
{
    return [NSMutableData self];
}

@end


@implementation NSData (NSData)

- (Class)classForCoder
{
    return [NSData self];
}

- (NSString *)description
{
    NSUInteger length = [self length];
    if (length == 0)
    {
        return @"<>";
    }
    if (length > (SIZE_MAX - 2) / 3)
    {
        return nil;
    }
    const uint8_t *bytes = (const uint8_t *)[self bytes];
    static const char hex[] = "0123456789abcdef";
    NSUInteger strIdx = 0;
    char *buffer = malloc(1 + 2 * length + ((length - 1) / 4) + 1);
    if (buffer == NULL)
    {
        return nil;
    }
    buffer[strIdx++] = '<';
    for (NSUInteger idx = 0; idx < length; idx++)
    {
        uint8_t b = bytes[idx];
        buffer[strIdx++] = hex[b >> 4];
        buffer[strIdx++] = hex[b & 0x0f];
        if (idx % 4 == 3 && idx < length - 1)
        {
            buffer[strIdx++] = ' ';
        }
    }
    buffer[strIdx++] = '>';
    return [[[NSString alloc] initWithBytesNoCopy:buffer length:strIdx encoding:NSASCIIStringEncoding freeWhenDone:YES] autorelease];
}

- (void)getBytes:(void *)buffer length:(NSUInteger)length
{
    NSUInteger n = MIN(length, [self length]);
    if (n == 0)
    {
        return;
    }
    memcpy(buffer, [self bytes], n);
}

- (void)getBytes:(void *)buffer range:(NSRange)range
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return;
    }

    if (!NSRangeCheckException(range, [self length]))
    {
        return;
    }
    memcpy(buffer, (char *)[self bytes] + range.location, range.length);
}

- (NSUInteger)hash
{
    NSUInteger length = [self length];
    const void* bytes = [self bytes];
    return CFHashBytes((uint8_t *)bytes, length < 0x50 ? length : 0x50);
}

- (BOOL)isEqual:(id)other
{
    if (![other isNSData__])
    {
        return NO;
    }
    return [self isEqualToData:other];
}

- (BOOL)isEqualToData:(NSData *)other
{
    if (other == self)
    {
        return YES;
    }
    if (other == nil)
    {
        return NO;
    }
    NSUInteger len1 = [self length];
    NSUInteger len2 = [other length];
    if (len1 != len2)
    {
        return NO;
    }
    if (len1 == 0)
    {
        return YES;
    }
    const void *buffer1 = [self bytes];
    const void *buffer2 = [other bytes];
    if (buffer1 == NULL || buffer2 == NULL)
    {
        return NO;
    }
    if (buffer1 == buffer2)
    {
        return YES;
    }
    return memcmp(buffer1, buffer2, len1) == 0;
}

- (NSData *)subdataWithRange:(NSRange)range
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return [NSData data];
    }

    if (!NSRangeCheckException(range, [self length]))
    {
        return nil;
    }

    if ([self isKindOfClass:[NSConcreteData class]])
    {
        return [[[NSSubrangeData alloc] initWithData:self range:range] autorelease];
    }
    else
    {
        return [[[NSData alloc] initWithBytes:(char *)self.bytes + range.location length:range.length] autorelease];
    }
}

- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically
{
    if (path == nil)
    {
        return NO;
    }
    return _NSWriteBytesToFile(self, path, atomically ? NSDataWritingAtomic : 0, NULL);
}

- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically
{
    if (url == nil)
    {
        return NO;
    }
    return _NSWriteBytesToFile(self, url, atomically ? NSDataWritingAtomic : 0, NULL);
}

- (BOOL)writeToFile:(NSString *)path options:(NSDataWritingOptions)writeOptionsMask error:(NSError **)errorPtr
{
    if (path == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"Cannot write to a nil path" userInfo:nil];
        return NO;
    }
    return _NSWriteBytesToFile(self, path, writeOptionsMask, errorPtr);
}

- (BOOL)writeToURL:(NSURL *)url options:(NSDataWritingOptions)writeOptionsMask error:(NSError **)errorPtr
{
    if (url == nil)
    {
        @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"Cannot write to a nil URL" userInfo:nil];
        return NO;
    }
    return _NSWriteBytesToFile(self, url, writeOptionsMask, errorPtr);
}

- (NSRange)rangeOfData:(NSData *)dataToFind options:(NSDataSearchOptions)mask range:(NSRange)searchRange
{
    NSUInteger length = [self length];
    if (!NSRangeCheckException(searchRange, length))
    {
        return NSMakeRange(NSNotFound, 0);
    }

    NSUInteger needleLength = [dataToFind length];
    if (needleLength == 0 || needleLength > searchRange.length)
    {
        return NSMakeRange(NSNotFound, 0);
    }

    const uint8_t *bytes = (const uint8_t *)[self bytes];
    const uint8_t *needle = (const uint8_t *)[dataToFind bytes];
    if (bytes == NULL || needle == NULL)
    {
        return NSMakeRange(NSNotFound, 0);
    }

    bytes += searchRange.location;
    NSUInteger maxOffset = searchRange.length - needleLength;
    if ((mask & NSDataSearchBackwards) != 0 && (mask & NSDataSearchAnchored) != 0)
    {
        if (memcmp(bytes + maxOffset, needle, needleLength) == 0)
        {
            return NSMakeRange(searchRange.location + maxOffset, needleLength);
        }
    }
    else if ((mask & NSDataSearchBackwards) != 0)
    {
        NSUInteger pos = maxOffset;
        for (;;)
        {
            if (bytes[pos] == needle[0] &&
                (needleLength == 1 || memcmp(bytes + pos + 1, needle + 1, needleLength - 1) == 0))
            {
                return NSMakeRange(searchRange.location + pos, needleLength);
            }
            if (pos == 0)
            {
                break;
            }
            pos--;
        }
    }
    else if ((mask & NSDataSearchAnchored) != 0)
    {
        if (memcmp(bytes, needle, needleLength) == 0)
        {
            return NSMakeRange(searchRange.location, needleLength);
        }
    }
    else
    {
        const uint8_t *end = bytes + maxOffset;
        const uint8_t *p = bytes;
        while (p <= end)
        {
            const uint8_t *hit = memchr(p, needle[0], (size_t)(end - p) + 1);
            if (hit == NULL)
            {
                break;
            }
            if (needleLength == 1 || memcmp(hit + 1, needle + 1, needleLength - 1) == 0)
            {
                return NSMakeRange(searchRange.location + (NSUInteger)(hit - bytes), needleLength);
            }
            p = hit + 1;
        }
    }
    return NSMakeRange(NSNotFound, 0);
}

+ (id)allocWithZone:(NSZone *)zone
{
    static __CFOnceToken once;
    static __NSPlaceholderData *placeholder;
    if (self == [NSData self])
    {
        CF_ONCE_BEGIN(once)
            placeholder = [__NSPlaceholderData allocWithZone:zone];
        CF_ONCE_END(once);
        return placeholder;
    }
    else
    {
        return NSAllocateObject(self, 0, zone);
    }
}

+ (id)data
{
    return [[[self alloc] initWithBytes:NULL length:0 copy:NO freeWhenDone:NO bytesAreVM:NO] autorelease];
}

+ (id)dataWithBytes:(const void *)bytes length:(NSUInteger)length
{
    return [[[self alloc] initWithBytes:(void *)bytes length:length copy:YES freeWhenDone:NO bytesAreVM:NO] autorelease];
}

+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length
{
    // The object owns the bytes and frees them, as -initWithBytesNoCopy:length: does.
    return [[[self alloc] initWithBytes:bytes length:length copy:NO freeWhenDone:YES bytesAreVM:NO] autorelease];
}

+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b
{
    return [[[self alloc] initWithBytes:bytes length:length copy:NO freeWhenDone:b bytesAreVM:NO] autorelease];
}

+ (id)dataWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr
{
    return [[[self alloc] initWithContentsOfFile:path options:readOptionsMask error:errorPtr] autorelease];
}

+ (id)dataWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr
{
    return [[[self alloc] initWithContentsOfURL:url options:readOptionsMask error:errorPtr] autorelease];
}

+ (id)dataWithContentsOfFile:(NSString *)path
{
    return [[[self alloc] initWithContentsOfFile:path] autorelease];
}

+ (id)dataWithContentsOfURL:(NSURL *)url
{
    return [[[self alloc] initWithContentsOfURL:url] autorelease];
}

+ (id)dataWithData:(NSData *)data
{
    if (data == nil)
    {
        return [self data];
    }

    if ([self class] == [NSData class])
    {
        return [[data copy] autorelease];
    }

    if ([self class] == [NSMutableData class])
    {
        return [[data mutableCopy] autorelease];
    }

    return [[[self alloc] initWithBytes:[data bytes] length:[data length]] autorelease];
}

+ (id)dataWithContentsOfMappedFile:(NSString *)path
{
    if (path == nil)
    {
        return nil;
    }
    return [[[self alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] options:NSDataReadingMappedAlways error:NULL] autorelease];
}

- (id)initWithBytes:(const void *)bytes length:(NSUInteger)length
{
    return [self initWithBytes:(void *)bytes length:length copy:YES freeWhenDone:NO bytesAreVM:NO];
}

- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length
{
    return [self initWithBytes:bytes length:length copy:NO freeWhenDone:YES bytesAreVM:NO];
}

- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)length freeWhenDone:(BOOL)b
{
    return [self initWithBytes:bytes length:length copy:NO freeWhenDone:b bytesAreVM:NO];
}

- (id)initWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr
{
    if (path != nil && [path length] == 0)
    {
        // An empty path is an invalid file name, not an exception.
        if (errorPtr != NULL)
        {
            *errorPtr = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadInvalidFileNameError
                                        userInfo:[NSDictionary dictionaryWithObjects:(id[]){ path } forKeys:(id[]){ NSFilePathErrorKey } count:1]];
        }
        [self release];
        return nil;
    }
    return [self initWithContentsOfURL:[NSURL fileURLWithPath:path] options:readOptionsMask error:errorPtr];
}

- (id)initWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)readOptionsMask error:(NSError **)errorPtr
{
    if (url == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"cannot create data from nil url"];
        return nil;
    }
    if ([url isFileURL])
    {
        NSString *path = [url path];
        if (path == nil)
        {
            [self release];
            return nil;
        }

        NSUInteger length = 0;
        BOOL vm = NO;
        void *buffer = _NSReadBytesFromFile(path, readOptionsMask, &length, &vm, errorPtr);
        if (buffer == nil)
        {
            [self release];
            return nil;
        }
        else
        {
            return [self initWithBytes:buffer length:length copy:NO freeWhenDone:YES bytesAreVM:vm];
        }
    }
    else
    {
        NSURLRequest *request = [[NSURLRequest alloc] initWithURL:url];
        NSURLResponse *response = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:errorPtr];
        [request release];
        // only an HTTP response has a status: that of a data: URL, for one, is a plain NSURLResponse
        NSInteger statusCode = 0;
        BOOL isError = NO;
        if ([response isKindOfClass:[NSHTTPURLResponse class]])
        {
            statusCode = [(NSHTTPURLResponse *)response statusCode];
            isError = [NSHTTPURLResponse isErrorStatusCode:statusCode];
        }
        // 404 and whatnot should return nil bytes, not the error page
        if (data && !isError)
        {
            return [self initWithData:data];
        }
        else
        {
            if (isError && errorPtr)
            {
                *errorPtr = [NSError errorWithDomain:NSCocoaErrorDomain code:-1 userInfo:[NSDictionary dictionaryWithObjects:(id[]){ [NSHTTPURLResponse localizedStringForStatusCode:statusCode], url } forKeys:(id[]){ NSLocalizedDescriptionKey, NSURLErrorKey } count:2]];
            }
            else if (errorPtr)
            {
                *errorPtr = [NSError errorWithDomain:NSCocoaErrorDomain code:-1 userInfo:[NSDictionary dictionaryWithObjects:(id[]){ @"connection either timed out or disconnected", url } forKeys:(id[]){ NSLocalizedDescriptionKey, NSURLErrorKey } count:2]];
            }
            [self release];
            return nil;
        }
    }
}

- (id)initWithContentsOfFile:(NSString *)path
{
    if (path == nil)
    {
        [self release];
        return nil;
    }
    return [self initWithContentsOfURL:[NSURL fileURLWithPath:path] options:0 error:NULL];
}

- (id)initWithContentsOfURL:(NSURL *)url
{
    if (url == nil)
    {
        [self release];
        return nil;
    }
    return [self initWithContentsOfURL:url options:0 error:NULL];
}

- (id)initWithData:(NSData *)data
{
    NSUInteger length = [data length];
    if (length == 0)
    {
        return [self initWithBytes:NULL length:0 copy:NO freeWhenDone:NO bytesAreVM:NO];
    }
    else
    {
        return [self initWithBytes:(void *)[data bytes] length:length copy:YES freeWhenDone:NO bytesAreVM:NO];
    }
}

- (void)getBytes:(void *)buffer
{
    NSUInteger n = [self length];
    if (n == 0)
    {
        return;
    }
    memcpy(buffer, [self bytes], n);
}

- (id)initWithContentsOfMappedFile:(NSString *)path
{
    if (path == nil)
    {
        [self release];
        return nil;
    }
    return [self initWithContentsOfURL:[NSURL fileURLWithPath:path] options:NSDataReadingMappedAlways error:NULL];
}

OBJC_PROTOCOL_IMPL_PUSH
- (NSUInteger)length
{
    NSRequestConcreteImplementation();
    return 0;
}

- (const void *)bytes
{
    NSRequestConcreteImplementation();
    return NULL;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[NSData alloc] initWithBytes:(void *)[self bytes] length:[self length] copy:YES freeWhenDone:NO bytesAreVM:NO];
}

- (id)mutableCopyWithZone:(NSZone *)zone
{
    return [[NSMutableData alloc] initWithData:self];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithCoder:(NSCoder *)coder
{
    NSUInteger length = 0;
    const void *bytes = NULL;

    if ([coder allowsKeyedCoding])
    {
        if ([coder isKindOfClass:[NSKeyedUnarchiver class]] || [coder containsValueForKey:@"NS.data"])
        {
            id data = [coder _decodePropertyListForKey:@"NS.data"];
            self = [self initWithData:data];
        }
        else
        {
            bytes = [coder decodeBytesForKey:@"NS.bytes" returnedLength:&length];
            self = [self initWithBytes:bytes length:length];
        }
    }
    else
    {
        self = [self initWithData:[coder decodeDataObject]];
    }

    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    if ([aCoder allowsKeyedCoding])
    {
        if ([aCoder isKindOfClass:[NSKeyedArchiver class]])
        {
            [aCoder _encodePropertyList:self forKey:@"NS.data"];
        }
        else
        {
            [aCoder encodeBytes:[self bytes] length:[self length] forKey:@"NS.bytes"];
        }
    }
    else
    {
        [aCoder encodeDataObject:self];
    }

}
OBJC_PROTOCOL_IMPL_POP

- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator
{
    NSRequestConcreteImplementation();
    [self release];
    return nil;
}

- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy freeWhenDone:(BOOL)shouldFree bytesAreVM:(BOOL)vm
{
    NSDataDeallocator deallocator = nil;
    if (shouldFree)
    {
        if (vm)
        {
            deallocator = NSDataDeallocatorUnmap;
        }
        else
        {
            deallocator = NSDataDeallocatorFree;
        }
    }
    return [self initWithBytes:bytes length:length copy:shouldCopy deallocator:deallocator];
}

- (CFTypeID)_cfTypeID
{
    return CFDataGetTypeID();
}

- (BOOL)isNSData__
{
    return YES;
}

#if __BLOCKS__
- (void)enumerateByteRangesUsingBlock:(void (^)(const void *bytes, NSRange byteRange, BOOL *stop))block
{
    BOOL stop = NO;

    block([self bytes], NSMakeRange(0, [self length]), &stop);
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (id)initWithBase64EncodedString:(NSString *)base64String options:(NSDataBase64DecodingOptions)options
{
    return [self initWithBase64EncodedData:[base64String dataUsingEncoding:NSASCIIStringEncoding] options:options];
}

#if __BLOCKS__
- (NSString *)base64EncodedStringWithOptions:(NSDataBase64EncodingOptions)options
{
    NSData *encoded = [self base64EncodedDataWithOptions:options];
    if (encoded == nil)
    {
        return nil;
    }
    return [[[NSString alloc] initWithData:encoded encoding:NSASCIIStringEncoding] autorelease];
}

#define xx 65 // xx is used to mark invalid Base64 characters
#define EQ 66 // 66 is the sentinel value for the padding '=' character
static const uint8_t base64DecodeLookup[256] =
{
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx,
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, 62, xx, xx, xx, 63, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, xx, xx, xx, EQ, xx, xx,
    xx,  0,  1,  2,  3,  4,  5,  6,  7,  8,  9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, xx, xx, xx, xx, xx,
    xx, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, xx, xx, xx, xx, xx,
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx,
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx,
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx,
    xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx, xx,
};

static inline size_t _nsdataBase64DecodeChunk(const uint8_t *accumulated, size_t naccum, uint8_t *outbuf)
{
    for (size_t idx = 0; idx + 1 < naccum; ++idx)
    {
        outbuf[idx] = (uint8_t)((accumulated[idx] << ((idx << 1) + 2)) | (accumulated[idx + 1] >> (4 - (idx << 1))));
    }
    return naccum ? naccum - 1 : 0;
}

#if __BLOCKS__
- (id)initWithBase64EncodedData:(NSData *)base64Data options:(NSDataBase64DecodingOptions)options
{
    if (base64Data == nil)
    {
        [self release];
        return nil;
    }
    NSUInteger inLen = [base64Data length];
    if (inLen == 0)
    {
        return [self initWithBytes:NULL length:0 copy:NO freeWhenDone:NO bytesAreVM:NO];
    }
    if (inLen > (SIZE_MAX - 3) / 3)
    {
        [self release];
        return nil;
    }
    NSUInteger outputLen = ((inLen + 3) >> 2) * 3;
    uint8_t *outbytes = calloc(1, outputLen);
    if (!outbytes)
    {
        [self release];
        return nil;
    }
    uint8_t _acc_bytes[4] = {0}, *acc_bytes = &_acc_bytes[0];
    __block NSUInteger outpos = 0, j = 0;

    [base64Data enumerateByteRangesUsingBlock:(void (^)(const void *, NSRange, BOOL *))^ (const uint8_t *bytes, NSRange byteRange, BOOL *stop)
    {
        for (size_t i = 0; i < byteRange.length; ++i)
        {
            uint8_t decode = base64DecodeLookup[bytes[i]];

            if (decode == xx && (options & NSDataBase64DecodingIgnoreUnknownCharacters) == 0)
            {
                *stop = YES, j = 1; // use as sentinel
                return;
            }
            else if (decode != EQ && decode != xx) // always ignore padding
            {
                acc_bytes[j++] = decode;
                if (j >= 4)
                {
                    outpos += _nsdataBase64DecodeChunk(acc_bytes, j, outbytes + outpos);
                    j = 0;
                }
            }
        }
    }];
    if (j != 1) // success
    {
        if (j > 0)
        {
            outpos += _nsdataBase64DecodeChunk(acc_bytes, j, outbytes + outpos);
        }
        NSAssert(outpos <= outputLen, @"Overran the output buffer!");
        self = [self initWithBytesNoCopy:outbytes length:outpos freeWhenDone:YES];
    }
    else // j == 1 means truncated data or unignored unknown character, both fatal
    {
        free(outbytes);
        [self release];
        self = nil;
    }
    return self;
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */
#undef xx
#undef EQ

static const uint8_t base64EncodeLookup[65] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static inline size_t _nsdataBase64EncodeChunk(size_t naccum, const uint8_t *accumulated, uint8_t *outbuf)
{
    outbuf[0] =              base64EncodeLookup[(accumulated[0] & 0xfc) >> 2];
    outbuf[1] =              base64EncodeLookup[((accumulated[0] & 0x03) << 4) | (naccum > 1 ? ((accumulated[1] & 0xf0) >> 4) : 0)];
    outbuf[2] = naccum > 1 ? base64EncodeLookup[((accumulated[1] & 0x0f) << 2) | (naccum > 2 ? ((accumulated[2] & 0xc0) >> 6) : 0)] : '=';
    outbuf[3] = naccum > 2 ? base64EncodeLookup[accumulated[2] & 0x3f] : '=';
    return 4;
}

#if __BLOCKS__
- (NSData *)base64EncodedDataWithOptions:(NSDataBase64EncodingOptions)options
{
    NSUInteger len = [self length];
    if (len < 1) return [NSData data];

    size_t lineLen = ((options & NSDataBase64Encoding64CharacterLineLength) ? 64 :
                     ((options & NSDataBase64Encoding76CharacterLineLength) ? 76 :
                     0));
    size_t newlineLen = ((options & NSDataBase64EncodingEndLineWithLineFeed) ? 1 : 0) +
                        ((options & NSDataBase64EncodingEndLineWithCarriageReturn) ? 1 : 0);

    if (lineLen != 0 && newlineLen == 0) // default to both if given line len and no newline setting
    {
        options |= NSDataBase64EncodingEndLineWithCarriageReturn | NSDataBase64EncodingEndLineWithLineFeed;
        newlineLen = 2;
    }

    if (len > (SIZE_MAX / 4) * 3)
    {
        return nil;
    }
    size_t rawChars = (((len / 3) + (len % 3 != 0 ? 1 : 0)) << 2);
    size_t numBreaks = (lineLen != 0 && rawChars > lineLen) ? ((rawChars - 1) / lineLen) : 0;
    if (numBreaks > 0 && numBreaks > (SIZE_MAX - rawChars) / newlineLen)
    {
        return nil;
    }
    NSUInteger outputLen = rawChars + numBreaks * newlineLen;
    NSMutableData *outputData = [[NSMutableData alloc] initWithLength:outputLen];
    if (outputData == nil)
    {
        return nil;
    }
    uint8_t *outBytes = [outputData mutableBytes];
    uint8_t _acc_bytes[3] = {0}, *acc_bytes = &_acc_bytes[0];
    __block size_t outpos = 0, outchars = 0, j = 0;

    [self enumerateByteRangesUsingBlock:(void (^)(const void *, NSRange, BOOL *))^ (const uint8_t *bytes, NSRange byteRange, BOOL *stop)
    {
        for (size_t pos = 0; pos < byteRange.length; ++pos)
        {
            acc_bytes[j++] = bytes[pos];
            if (j >= 3)
            {
                if (lineLen != 0 && outchars > 0 && (outchars % lineLen) == 0)
                {
                    if (options & NSDataBase64EncodingEndLineWithCarriageReturn) outBytes[outpos++] = '\r';
                    if (options & NSDataBase64EncodingEndLineWithLineFeed) outBytes[outpos++] = '\n';
                }
                outpos += _nsdataBase64EncodeChunk(3, acc_bytes, outBytes + outpos);
                outchars += 4;
                j = 0;
            }
        }
    }];
    if (j > 0)
    {
        if (lineLen != 0 && outchars > 0 && (outchars % lineLen) == 0)
        {
            if (options & NSDataBase64EncodingEndLineWithCarriageReturn) outBytes[outpos++] = '\r';
            if (options & NSDataBase64EncodingEndLineWithLineFeed) outBytes[outpos++] = '\n';
        }
        outpos += _nsdataBase64EncodeChunk(j, acc_bytes, outBytes + outpos);
    }
    NSAssert(outpos == outputData.length, @"STOP RIGHT HERE, YOU OVERRAN (or underran) THE BUFFER (expected %lu bytes got %zu)", (unsigned long)outputData.length, outpos);
    return [outputData autorelease];
}
#endif /* __BLOCKS__ */
#endif /* __BLOCKS__ */

// The result is owned by the caller ("new"), and its copy of the bytes is cleared before it is freed ("zeroing")
+ (id)_newZeroingDataWithBytes:(void const*)bytes length:(size_t)len {
    void *copy = malloc(len);
    if (copy == NULL)
    {
        return nil;
    }
    memcpy(copy, bytes, len);
    return [[NSData alloc] initWithBytes:copy length:len copy:NO deallocator:NSDataDeallocatorZeroAndFree];
}

#if __BLOCKS__
- (dispatch_data_t)_createDispatchData
{
    __block dispatch_data_t result = dispatch_data_empty;

    [self enumerateByteRangesUsingBlock: ^(const void *bytes, NSRange byteRange, BOOL *stop)
    {
        dispatch_data_t rangeData = dispatch_data_create(bytes + byteRange.location, byteRange.length, NULL, DISPATCH_DATA_DESTRUCTOR_DEFAULT);
        dispatch_data_t oldResult = result;
        result = dispatch_data_create_concat(result, rangeData);
        dispatch_release(oldResult);
        dispatch_release(rangeData);
    }];

    return result;
}
#endif /* __BLOCKS__ */

@end


@implementation NSSubrangeData

- (id)initWithData:(NSData *)data range:(NSRange)range
{
    self = [super init];
    if (self)
    {
        _range = range;
        _data = [data retain];
    }
    return self;
}

- (id)init
{
    self = [super init];
    if (self)
    {
        _range = NSMakeRange(0, 0);
        _data = nil;
    }
    return self;
}

- (void)dealloc
{
    [_data release];
    [super dealloc];
}

- (void)getBytes:(void *)buffer range:(NSRange)range
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return;
    }

    if (!NSRangeCheckException(range, _range.length))
    {
        return;
    }

    [_data getBytes:buffer range:NSMakeRange(_range.location + range.location, range.length)];
}

- (void)getBytes:(void *)buffer length:(NSUInteger)length
{
    [_data getBytes:buffer range:NSMakeRange(_range.location, MIN(_range.length, length))];
}

- (void)getBytes:(void *)buffer
{
    [self getBytes:buffer range:NSMakeRange(0, _range.length)];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[NSSubrangeData alloc] initWithData:_data range:_range];
}

- (const void *)bytes
{
    return (char *)[_data bytes] + _range.location;
}

- (NSUInteger)length
{
    return _range.length;
}

@end


// The longest data: half the address space. A 32-bit process could be handed more than that, but macOS
// 10.14 i386 refuses 2 GB: initializers return nil and growing raises NSMallocException.
#define NSDATA_MAX_LENGTH ((NSUInteger)-1 / 2)

static NSUInteger _nsdataNextCapacity(NSUInteger currentCap, NSUInteger required)
{
    const NSUInteger maxCap = NSDATA_MAX_LENGTH;
    if (required > maxCap)
    {
        return required;
    }
    NSUInteger cap = currentCap < 32 ? 32 : currentCap;
    while (cap < required)
    {
        if (cap > maxCap / 2)
        {
            return maxCap;
        }
        cap *= 2;
    }
    return cap;
}

@implementation NSConcreteMutableData

- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator
{
    self = [self initWithCapacity:length];
    if (self != nil)
    {
        _length = length;
        if (length > 0)
        {
            if (bytes != NULL)
            {
                memcpy(_bytes, bytes, length);
            }
            else
            {
                bzero(_bytes, length);
            }
        }
        _bytesNotYetInitialized = NO;

        if (deallocator != nil)
        {
            deallocator(bytes, length);
        }
    }
    return self;
}

- (id)initWithCapacity:(NSUInteger)capacity
{
    self = [super init];
    if (self)
    {
        if (capacity > NSDATA_MAX_LENGTH)
        {
            [self release];
            return nil;
        }
        _hasVM = NO;
        _capacity = capacity;
        _length = 0;
        _bytes = malloc(_capacity ? _capacity : 1);
        if (!_bytes)
        {
            [self release];
            return nil;
        }
        _bytesNotYetInitialized = YES;
    }
    return self;
}

- (id)initWithLength:(NSUInteger)length
{
    self = [super init];
    if (self)
    {
        if (length > NSDATA_MAX_LENGTH)
        {
            [self release];
            return nil;
        }
        _hasVM = NO;
        _capacity = length;
        _length = length;
        _bytes = calloc(1, _capacity ? _capacity : 1);
        if (!_bytes)
        {
            [self release];
            return nil;
        }
        _bytesNotYetInitialized = NO;
    }
    return self;
}

- (id)init
{
    return [self initWithCapacity:29];
}

- (void)dealloc
{
    free(_bytes);
    _bytes = NULL;
    [super dealloc];
}

- (void)resetBytesInRange:(NSRange)range
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return;
    }

    if (!NSRangeLengthCheckException(range, _length))
    {
        return;
    }

    NSUInteger rangeLimit = NSMaxRange(range);
    if (rangeLimit > _length)
    {
        [self setLength:rangeLimit];
    }

    bzero((char *)_bytes + range.location, range.length);
}

- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)buffer
{
    // QUIRK: a zero-length range is accepted wherever it starts, even past the
    // end of the data; nothing is copied. Not documented. Evidence: black-box
    // observation on macOS 10.14.4 and 26.7.3 (tier 2), probe
    // nsmutabledata-range.m. Test: nsdata_range_exceptions (the
    // "loc==len+1, length 0" cases).
    if (range.length == 0)
    {
        return;
    }

    if (!NSRangeLengthCheckException(range, _length))
    {
        return;
    }

    NSUInteger rangeLimit = NSMaxRange(range);
    if (rangeLimit > _length)
    {
        uint8_t stackCopy[256];
        void *heapCopy = NULL;
        const void *source = _nsdataCopyIfOverlaps(buffer, range.length, _bytes, _capacity, stackCopy, sizeof(stackCopy), &heapCopy);
        @try
        {
            [self setLength:rangeLimit];
            memmove((char *)_bytes + range.location, source, range.length);
        }
        @finally
        {
            if (heapCopy != NULL)
            {
                free(heapCopy);
            }
        }
        return;
    }

    memmove((char *)_bytes + range.location, buffer, range.length);
}

- (void)increaseLengthBy:(NSUInteger)length
{
    NSUInteger newLength = _length + length;
    if (newLength < length)
    {
        [NSException raise:NSRangeException format:@"Extending length of data %p by %lu overflows", self, (unsigned long)length];
        return;
    }

    [self setLength:newLength];
}

- (void)appendData:(NSData *)data
{
    if (data == nil)
    {
        return;
    }
    [self appendBytes:[data bytes] length:[data length]];
}

- (void)appendBytes:(const void *)buffer length:(NSUInteger)length
{
    if (length == 0)
    {
        return;
    }

    NSUInteger newLength = _length + length;
    if (newLength < length)
    {
        [NSException raise:NSRangeException format:@"Extending length of data %p by %lu overflows", self, (unsigned long)length];
        return;
    }
    if (newLength > NSDATA_MAX_LENGTH)
    {
        [NSException raise:NSMallocException format:@"Cannot append bytes: length exceeds limit"];
        return;
    }

    BOOL aliased = (_bytes != NULL && buffer != NULL &&
                    (uintptr_t)buffer >= (uintptr_t)_bytes &&
                    (uintptr_t)buffer < (uintptr_t)_bytes + _capacity);
    uintptr_t offset = aliased ? ((uintptr_t)buffer - (uintptr_t)_bytes) : 0;

    if (_capacity < newLength)
    {
        NSUInteger newCap = _nsdataNextCapacity(_capacity, newLength);
        void *ptr = realloc(_bytes, newCap);
        if (!ptr && newCap > newLength)
        {
            newCap = newLength;
            ptr = realloc(_bytes, newCap);
        }
        if (!ptr)
        {
            [NSException raise:NSMallocException format:@"Cannot appends bytes"];
            return;
        }
        _bytes = ptr;
        _capacity = newCap;
    }

    if (aliased)
    {
        buffer = (const char *)_bytes + offset;
        memmove((char *)_bytes + _length, buffer, length);
    }
    else
    {
        memcpy((char *)_bytes + _length, buffer, length);
    }

    _length = newLength;
    _bytesNotYetInitialized = NO;
}

- (void)setLength:(NSUInteger)length
{
    NSUInteger oldLength = _length;

    if (oldLength == length)
    {
        return;
    }
    if (length > NSDATA_MAX_LENGTH)
    {
        [NSException raise:NSMallocException format:@"Cannot set length: length exceeds limit"];
        return;
    }

    if (_capacity < length)
    {
        NSUInteger newCap = _nsdataNextCapacity(_capacity, length);
        void *ptr = realloc(_bytes, newCap);
        if (!ptr && newCap > length)
        {
            newCap = length;
            ptr = realloc(_bytes, newCap);
        }
        if (!ptr)
        {
            [NSException raise:NSMallocException format:@"Cannot set length"];
            return;
        }
        _bytes = ptr;
        _capacity = newCap;
    }

    if (length > oldLength)
    {
        bzero((char *)_bytes + oldLength, length - oldLength);
    }

    _length = length;
    _bytesNotYetInitialized = NO;
}

- (void)_freeBytes
{
    free(_bytes);
    _bytes = NULL;
}

- (void *)mutableBytes
{
    return _bytes;
}

- (const void *)bytes
{
    return _bytes;
}

- (NSUInteger)length
{
    return _length;
}

@end



static void NSPurgeableDataStorageConvert(NSPurgeableDataStorage *storage, NSUInteger length)
{
    NSUInteger capacity = (length + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1);
    if (capacity == 0)
    {
        return;
    }
    void *data = mmap(NULL, capacity, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
    if (data == MAP_FAILED)
    {
        [NSException raise:NSMallocException format:@"Cannot allocate purgeable data backing"];
        return;
    }
    if (storage->data != NULL && length > 0)
    {
        if ((storage->flags & NSPurgeableDataStorageMapped) != 0)
        {
            madvise(storage->data, length, MADV_WILLNEED);
        }
        memcpy(data, storage->data, length);
    }
    if (storage->data != NULL && (storage->flags & NSPurgeableDataStorageNeedsFree) != 0)
    {
        free(storage->data);
    }
    storage->capacity = capacity;
    storage->flags = NSPurgeableDataStorageMapped | NSPurgeableDataStorageAvailable;
    storage->data = data;
}

static void NSPurgeableDataStorageDiscard(NSPurgeableDataStorage *storage, NSUInteger length)
{
    if ((storage->flags & NSPurgeableDataStorageMapped) != 0)
    {
        if (storage->data != NULL && length > 0)
        {
            madvise(storage->data, length, MADV_DONTNEED);
        }
    }
    else
    {
        NSPurgeableDataStorageConvert(storage, length);
        if (storage->data != NULL && length > 0)
        {
            madvise(storage->data, length, MADV_DONTNEED);
        }
    }
    storage->flags &= ~NSPurgeableDataStorageAvailable;
}

@implementation NSPurgeableData

- (id)init
{
    return [self initWithCapacity:0];
}

- (id)initWithCapacity:(NSUInteger)capacity
{
    self = [super init];
    if (self)
    {
        if (capacity > NSDATA_MAX_LENGTH)
        {
            [self release];
            return nil;
        }

        _length = 0;
        _dataStorage = (NSPurgeableDataStorage *)malloc(sizeof(NSPurgeableDataStorage));
        if (_dataStorage == NULL)
        {
            [self release];
            return nil;
        }
        _dataStorage->flags = NSPurgeableDataStorageMapped | NSPurgeableDataStorageAvailable;
        _dataStorage->capacity = (capacity + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1); // Round up to the next page size
        if (_dataStorage->capacity == 0)
        {
            _dataStorage->data = NULL;
        }
        else
        {
            _dataStorage->data = mmap(NULL, _dataStorage->capacity, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
            if (_dataStorage->data == MAP_FAILED)
            {
                _dataStorage->data = NULL;
                [self release];
                return nil;
            }
            madvise(_dataStorage->data, _dataStorage->capacity, MADV_NORMAL);
        }
        _accessCount = 1;
    }
    return self;
}

- (id)initWithBytes:(void *)bytes length:(NSUInteger)length copy:(BOOL)shouldCopy deallocator:(NSDataDeallocator)deallocator
{
    self = [self initWithCapacity:length];
    if (self != nil)
    {
        _length = length;
        if (length > 0 && bytes != NULL && _dataStorage->data != NULL)
        {
            memmove(_dataStorage->data, bytes, length);
        }
        if (deallocator != nil)
        {
            deallocator(bytes, length);
        }
    }
    return self;
}

- (void)dealloc
{
    if (_dataStorage != NULL && _dataStorage->data != NULL)
    {
        if ((_dataStorage->flags & NSPurgeableDataStorageMapped) != 0)
        {
            munmap(_dataStorage->data, _dataStorage->capacity);
        }
        else if ((_dataStorage->flags & NSPurgeableDataStorageNeedsFree) != 0)
        {
            free(_dataStorage->data);
        }
    }
    if (_dataStorage != NULL)
    {
        free(_dataStorage);
    }
    [super dealloc];
}

- (BOOL)isContentDiscarded
{
    return (_dataStorage->flags & NSPurgeableDataStorageAvailable) == 0;
}

- (void)discardContentIfPossible
{
    @synchronized(self)
    {
        if (_accessCount == 0)
        {
            NSPurgeableDataStorageDiscard(_dataStorage, _length);
        }
    }
}

- (void)_destroyMemory
{

}

static inline BOOL NSPurgeableDataCheckAccessCount(NSPurgeableData *d)
{
    if (d->_accessCount == 0)
    {
        [NSException raise:NSGenericException format:@"Cannot access purged purgeable data"];
        return NO;
    }
    return YES;
}

- (void)endContentAccess
{
    @synchronized(self)
    {
        if (!NSPurgeableDataCheckAccessCount(self))
        {
            return;
        }
        _accessCount--;
        if (_accessCount == 0)
        {
            NSPurgeableDataStorageDiscard(_dataStorage, _length);
        }
    }
}

- (BOOL)beginContentAccess
{
    @synchronized(self)
    {
        if (_accessCount == 0 && _dataStorage->data != NULL && _length > 0)
        {
            madvise(_dataStorage->data, _length, MADV_WILLNEED);
        }
        _accessCount++;
    }
    return YES; // is it even possible for this to return no?
}

- (void)setLength:(NSUInteger)length
{
    if (!NSPurgeableDataCheckAccessCount(self))
    {
        return;
    }
    if (length > NSDATA_MAX_LENGTH)
    {
        [NSException raise:NSMallocException format:@"absurd length: %llu", (unsigned long long)length];
        return;
    }

    NSUInteger oldLength = _length;
    if (_dataStorage->capacity < length)
    {
        NSUInteger capacity = (length + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1);
        void *data = mmap(NULL, capacity, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
        if (data == MAP_FAILED)
        {
            [NSException raise:NSMallocException format:@"Cannot set purgeable data length"];
            return;
        }
        if (_dataStorage->data != NULL && oldLength > 0)
        {
            if ((_dataStorage->flags & NSPurgeableDataStorageMapped) != 0)
            {
                madvise(_dataStorage->data, oldLength, MADV_WILLNEED);
            }
            memcpy(data, _dataStorage->data, oldLength);
        }
        _length = length;
        if (_dataStorage->data != NULL)
        {
            if ((_dataStorage->flags & NSPurgeableDataStorageMapped) != 0)
            {
                munmap(_dataStorage->data, _dataStorage->capacity);
            }
            else if ((_dataStorage->flags & NSPurgeableDataStorageNeedsFree) != 0)
            {
                free(_dataStorage->data);
            }
        }
        _dataStorage->capacity = capacity;
        _dataStorage->flags = NSPurgeableDataStorageMapped | NSPurgeableDataStorageAvailable;
        _dataStorage->data = data;
    }
    else
    {
        if (length > oldLength && _dataStorage->data != NULL)
        {
            bzero((char *)_dataStorage->data + oldLength, length - oldLength);
        }
        _length = length;
    }
}

- (void *)mutableBytes
{
    if (!NSPurgeableDataCheckAccessCount(self))
    {
        return NULL;
    }

    if ((_dataStorage->flags & NSPurgeableDataStorageStored) != 0)
    {
        NSPurgeableDataStorageConvert(_dataStorage, _length);
    }
    return _dataStorage->data;
}

- (const void *)bytes
{
    if (!NSPurgeableDataCheckAccessCount(self))
    {
        return NULL;
    }

    return _dataStorage->data;
}

- (NSUInteger)length
{
    if (!NSPurgeableDataCheckAccessCount(self))
    {
        return NSNotFound;
    }

    return _length;
}

- (NSString *)description
{
    @synchronized(self)
    {
        if (_accessCount > 0)
        {
            return [super description];
        }
        else
        {
            return [NSString stringWithFormat:@"<%@: %p>", [self class], self];
        }
    }
}

@end


@implementation __NSZeroData

+ (id)data
{
    static __CFOnceToken once;
    static __NSZeroData *zeroData;
    CF_ONCE_BEGIN(once)
        zeroData = [[__NSZeroData alloc] init];
    CF_ONCE_END(once);
    return zeroData;
}

- (id)copyWithZone:(NSZone *)zone
{
    return self;
}

- (NSUInteger)length
{
    return 0;
}

- (const void *)bytes
{
    return NULL;
}

- (void) deserializeDataAt: (void*)data
	        ofObjCType: (const char*)type
		  atCursor: (unsigned int*)cursor
		   context: (id <NSObjCTypeSerializationCallBack>)callback
{
	NSLog(@"STUB NSData deserializeDataAt");
}

SINGLETON_RR()

@end


@implementation NSData (NSDataPortCoding)

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    return self;
}

@end

@implementation NSData (NSDataPrivateStuff)

+ (id) _newZeroingDataWithBytesNoCopy: (void *)bytes length: (NSUInteger)length deallocator: (NSDataDeallocator)deallocator {
    // based on the name and its usage in Security, this method is designed to clear the memory when freed
    // (in order to not leave secrets potentially lying around in memory)
    //
    // for now, just pass it on to `initWithBytes:length:copy:deallocator:`
    //
    // we'll implement more robust implementations with security in mind later on
    // for now, we just need it to work
    return [[NSData alloc] initWithBytes: bytes length: length copy: FALSE deallocator: deallocator];
}

@end
#if !defined(__ppc__) /* compression of data is Mac OS X 10.15 and later (libcompression) */

// The documentation says only that the error describes why the operation failed. NSCocoaErrorDomain with code 5377
// (NSCompressionFailedError in the Foundation headers is 5376, NSDecompressionFailedError 5377) is what macOS 26.7.3 gives
// for every kind of failed decompression (garbage, truncated and empty input; the user info is empty). Compression
// failures cannot be provoked on macOS: 5376 is the matching code of the header and the only guess left.
static const NSInteger NSDataCompressionFailedCode = 5376;
static const NSInteger NSDataDecompressionFailedCode = 5377;

// An algorithm value outside the four cases raises NSInvalidArgumentException in both methods (observed on macOS
// 26.7.3, probe data1.m of batch11b); the methods exist on macOS 10.15 and later only.
static compression_algorithm NSDataBackendAlgorithm(NSDataCompressionAlgorithm algorithm)
{
    switch (algorithm)
    {
        case NSDataCompressionAlgorithmLZFSE: return COMPRESSION_LZFSE;
        case NSDataCompressionAlgorithmLZ4:   return COMPRESSION_LZ4;
        case NSDataCompressionAlgorithmLZMA:  return COMPRESSION_LZMA;
        case NSDataCompressionAlgorithmZlib:  return COMPRESSION_ZLIB;
    }
    [NSException raise:NSInvalidArgumentException format:@"Unrecognized compression algorithm value: %ld", (long)algorithm];
    return COMPRESSION_ZLIB;
}

// The largest buffer, in bytes, the backend can take: libcompression's Zlib functions pass their lengths to zlib as 32-bit
// values, which wraps for larger buffers and yields truncated data that still looks successful.
static size_t NSDataBackendLimit(compression_algorithm backend)
{
    return backend == COMPRESSION_ZLIB ? UINT_MAX : SIZE_MAX;
}

// On success *output is a malloc'ed buffer of *outputLength bytes that the caller owns.
static BOOL NSDataEncode(const void *source, size_t sourceLength, compression_algorithm backend, uint8_t **output, size_t *outputLength)
{
    static const uint8_t none = 0;
    size_t limit = NSDataBackendLimit(backend);
    if (sourceLength > limit || sourceLength > SIZE_MAX / 2)
    {
        return NO;
    }
    // The codecs grow incompressible input by a few bytes per block; an eighth plus a constant is far more.
    size_t capacity = sourceLength + sourceLength / 8 + 1024;
    if (capacity > limit)
    {
        capacity = limit;
    }
    uint8_t *buffer = malloc(capacity);
    if (buffer == NULL)
    {
        return NO;
    }
    size_t written = compression_encode_buffer(buffer, capacity, source != NULL ? source : &none, sourceLength, NULL, backend);
    if (written == 0)
    {
        free(buffer);
        return NO;
    }
    *output = buffer;
    *outputLength = written;
    return YES;
}

// QUIRK: compressing no bytes with LZ4 gives an empty stored block and the end tag (12 bytes), not the end tag alone that
// compression_encode_buffer gives (observed on macOS 26.7.3, tier 2: probe data1.m of batch11b; both decode to nothing).
// Test: tests/nsdata-compression.m, "empty LZ4".
static const uint8_t NSDataEmptyLZ4Stream[12] = {'b', 'v', '4', '-', 0, 0, 0, 0, 'b', 'v', '4', '$'};

// The buffer decoder returns 0 both for a corrupt stream and for a valid stream that holds no bytes. The encoder's
// output for no bytes is a fixed stream per algorithm, so an input equal to it (or to the LZ4 form above) is the empty
// case.
static BOOL NSDataIsEncodedEmpty(const void *source, size_t sourceLength, compression_algorithm backend)
{
    if (backend == COMPRESSION_LZ4 && sourceLength == sizeof NSDataEmptyLZ4Stream && memcmp(NSDataEmptyLZ4Stream, source, sourceLength) == 0)
    {
        return YES;
    }
    uint8_t *empty = NULL;
    size_t emptyLength = 0;
    if (!NSDataEncode(NULL, 0, backend, &empty, &emptyLength))
    {
        return NO;
    }
    BOOL same = emptyLength == sourceLength && memcmp(empty, source, sourceLength) == 0;
    free(empty);
    return same;
}

// LZMA goes through the stream functions: the buffer decoder gives 0 both for a corrupt stream and for output that does
// not fit, so growing the buffer would never end for the former. On success as for NSDataDecode.
static BOOL NSDataDecodeLZMA(const void *source, size_t sourceLength, uint8_t **output, size_t *outputLength)
{
    compression_stream stream;
    if (compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_LZMA) != COMPRESSION_STATUS_OK)
    {
        return NO;
    }
    size_t capacity = sourceLength * 4 + 1024;
    size_t written = 0;
    uint8_t *buffer = malloc(capacity);
    stream.src_ptr = source;
    stream.src_size = sourceLength;
    compression_status status = COMPRESSION_STATUS_ERROR;
    while (buffer != NULL)
    {
        stream.dst_ptr = buffer + written;
        stream.dst_size = capacity - written;
        size_t left = stream.src_size;
        status = compression_stream_process(&stream, COMPRESSION_STREAM_FINALIZE);
        size_t added = capacity - written - stream.dst_size;
        written += added;
        if (status != COMPRESSION_STATUS_OK)
        {
            break;
        }
        if (stream.dst_size == 0)
        {
            uint8_t *grown = capacity <= SIZE_MAX / 2 ? realloc(buffer, capacity * 2) : NULL;
            if (grown == NULL)
            {
                status = COMPRESSION_STATUS_ERROR;
                break;
            }
            buffer = grown;
            capacity *= 2;
        }
        else if (added == 0 && stream.src_size == left)
        {
            status = COMPRESSION_STATUS_ERROR; // the stream is cut off
            break;
        }
    }
    compression_stream_destroy(&stream);
    if (status != COMPRESSION_STATUS_END)
    {
        free(buffer);
        return NO;
    }
    if (written == 0)
    {
        free(buffer);
        return YES;
    }
    *output = buffer;
    *outputLength = written;
    return YES;
}

// On success *output is NULL with *outputLength 0, or a malloc'ed buffer that the caller owns.
static BOOL NSDataDecode(const void *source, size_t sourceLength, compression_algorithm backend, uint8_t **output, size_t *outputLength)
{
    *output = NULL;
    *outputLength = 0;
    // No input is not a stream: decompression fails, whatever the algorithm (observed on macOS 26.7.3).
    if (sourceLength == 0)
    {
        return NO;
    }
    if (backend == COMPRESSION_LZMA)
    {
        return sourceLength <= SIZE_MAX / 8 && NSDataDecodeLZMA(source, sourceLength, output, outputLength);
    }
    size_t limit = NSDataBackendLimit(backend);
    if (sourceLength > limit || sourceLength > SIZE_MAX / 8)
    {
        return NO;
    }
    // A decoder says how much it wrote, not how much the stream holds. A result equal to the buffer size may be a cut-off
    // output, so retry with twice the room. The growth stops at the backend's limit or when malloc fails.
    size_t capacity = sourceLength * 4 + 1024;
    if (capacity > limit)
    {
        capacity = limit;
    }
    for (;;)
    {
        uint8_t *buffer = malloc(capacity);
        if (buffer == NULL)
        {
            return NO;
        }
        size_t written = compression_decode_buffer(buffer, capacity, source, sourceLength, NULL, backend);
        if (written == 0)
        {
            free(buffer);
            if (NSDataIsEncodedEmpty(source, sourceLength, backend))
            {
                return YES;
            }
            return NO;
        }
        if (written < capacity)
        {
            *output = buffer;
            *outputLength = written;
            return YES;
        }
        free(buffer);
        if (capacity >= limit)
        {
            return NO;
        }
        capacity = capacity > limit / 2 ? limit : capacity * 2;
    }
}

// Takes ownership of bytes. The result is an immutable NSData whatever the receiver is (observed on macOS 26.7.3: an
// NSMutableData receiver gives a plain NSData).
static id NSDataResult(NSData *receiver, uint8_t *bytes, size_t length)
{
    if (length == 0)
    {
        free(bytes);
        return [NSData data];
    }
    void *fitted = realloc(bytes, length);
    return [NSData dataWithBytesNoCopy:fitted != NULL ? fitted : bytes length:length freeWhenDone:YES];
}

static void NSDataReportFailure(NSError **error, NSInteger code)
{
    if (error != NULL)
    {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:nil];
    }
}

@implementation NSData (NSDataCompression)

- (instancetype)compressedDataUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    compression_algorithm backend = NSDataBackendAlgorithm(algorithm);
    uint8_t *output;
    size_t outputLength;
    if (backend == COMPRESSION_LZ4 && [self length] == 0)
    {
        output = malloc(sizeof NSDataEmptyLZ4Stream);
        if (output == NULL)
        {
            NSDataReportFailure(error, NSDataCompressionFailedCode);
            return nil;
        }
        memcpy(output, NSDataEmptyLZ4Stream, sizeof NSDataEmptyLZ4Stream);
        return NSDataResult(self, output, sizeof NSDataEmptyLZ4Stream);
    }
    if (!NSDataEncode([self bytes], [self length], backend, &output, &outputLength))
    {
        NSDataReportFailure(error, NSDataCompressionFailedCode);
        return nil;
    }
    return NSDataResult(self, output, outputLength);
}

- (instancetype)decompressedDataUsingAlgorithm:(NSDataCompressionAlgorithm)algorithm error:(NSError **)error
{
    compression_algorithm backend = NSDataBackendAlgorithm(algorithm);
    uint8_t *output;
    size_t outputLength;
    if (!NSDataDecode([self bytes], [self length], backend, &output, &outputLength))
    {
        NSDataReportFailure(error, NSDataDecompressionFailedCode);
        return nil;
    }
    return NSDataResult(self, output, outputLength);
}

@end
#endif /* !__ppc__ */
