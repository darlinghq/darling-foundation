//
//  NSIndexPath.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSIndexPath.h>
#import <Foundation/NSRange.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSData.h>
#import <Foundation/NSException.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

@implementation NSIndexPath
// Declared in the header; the accessors are the methods of this class.
@dynamic length;

static inline Class _nsIndexPathClass(void)
{
    static void *cls = NULL;
    void *c = __atomic_load_n(&cls, __ATOMIC_RELAXED);
    if (__builtin_expect(c == NULL, 0))
    {
        c = (void *)[NSIndexPath class];
        __atomic_store_n(&cls, c, __ATOMIC_RELAXED);
    }
    return (Class)c;
}

+ (id)indexPathWithIndex:(NSUInteger)index
{
    return [[[self alloc] initWithIndex:index] autorelease];
}

+ (id)indexPathWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length
{
    return [[[self alloc] initWithIndexes:indexes length:length] autorelease];
}

- (id)initWithIndex:(NSUInteger)index
{
    return [self initWithIndexes:&index length:1];
}

- (id)initWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length
{
    self = [super init];
    if (self)
    {
        if (length > 0)
        {
            if (indexes == NULL || length > SIZE_MAX / sizeof(NSUInteger))
            {
                [self release];
                return nil;
            }
            _indexes = malloc(sizeof(NSUInteger) * length);
            if (_indexes == NULL)
            {
                [self release];
                return nil;
            }
            memcpy(_indexes, indexes, sizeof(NSUInteger) * length);
        }
        _length = length;
    }
    return self;
}

- (id)_initWithIndexesNoCopy:(NSUInteger *)indexes length:(NSUInteger)length
{
    self = [super init];
    if (self == nil)
    {
        free(indexes);
        return nil;
    }
    _indexes = indexes;
    _length = length;
    return self;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

// The index list of a path with two or more elements is archived as one data
// blob holding each index as an unsigned base-128 varint (low group first).
static void appendVarint(NSMutableData *data, NSUInteger value)
{
    uint8_t buf[10];
    size_t n = 0;
    do
    {
        uint8_t byte = value & 0x7f;
        value >>= 7;
        if (value != 0)
        {
            byte |= 0x80;
        }
        buf[n++] = byte;
    } while (value != 0);
    [data appendBytes:buf length:n];
}

static BOOL readVarint(const uint8_t *bytes, NSUInteger length, NSUInteger *position, NSUInteger *value)
{
    NSUInteger result = 0;
    unsigned shift = 0;
    while (*position < length)
    {
        uint8_t byte = bytes[(*position)++];
        const unsigned bits = sizeof(NSUInteger) * 8;
        if (shift >= bits || (shift + 7 > bits && ((byte & 0x7f) >> (bits - shift)) != 0))
        {
            return NO;
        }
        result |= (NSUInteger)(byte & 0x7f) << shift;
        if ((byte & 0x80) == 0)
        {
            *value = result;
            return YES;
        }
        shift += 7;
    }
    return NO;
}

- (id)initWithCoder:(NSCoder *)aDecoder
{
    if (![aDecoder allowsKeyedCoding])
    {
        NSUInteger length = 0;
        [aDecoder decodeValueOfObjCType:@encode(NSUInteger) at:&length];
        if (length == 0)
        {
            return [self initWithIndexes:NULL length:0];
        }
        if (length > SIZE_MAX / sizeof(NSUInteger))
        {
            [self release];
            return nil;
        }
        NSUInteger *indexes = calloc(length, sizeof(NSUInteger));
        if (indexes == NULL)
        {
            [self release];
            return nil;
        }
        @try {
            for (NSUInteger i = 0; i < length; i++)
            {
                [aDecoder decodeValueOfObjCType:@encode(NSUInteger) at:&indexes[i]];
            }
        } @catch (id exc) {
            free(indexes);
            [self release];
            @throw;
        }
        if ([self class] == [NSIndexPath class])
        {
            return [self _initWithIndexesNoCopy:indexes length:length];
        }
        self = [self initWithIndexes:indexes length:length];
        free(indexes);
        return self;
    }

    int64_t length = [aDecoder decodeInt64ForKey:@"NSIndexPathLength"];
    if (length < 0)
    {
        [self release];
        return nil;
    }
    if (length == 0)
    {
        return [self initWithIndexes:NULL length:0];
    }
    if (length == 1)
    {
        return [self initWithIndex:(NSUInteger)[aDecoder decodeInt64ForKey:@"NSIndexPathValue"]];
    }

    NSData *data = [aDecoder decodeObjectOfClass:[NSData class] forKey:@"NSIndexPathData"];
    if (data == nil || ![data isKindOfClass:[NSData class]])
    {
        [self release];
        return nil;
    }
    const uint8_t *bytes = [data bytes];
    NSUInteger dataLength = [data length];
    // Every index takes at least one byte, which bounds the allocation.
    if ((uint64_t)length > dataLength || (uint64_t)length > SIZE_MAX / sizeof(NSUInteger) || (dataLength > 0 && bytes == NULL))
    {
        [self release];
        return nil;
    }
    NSUInteger *indexes = malloc(sizeof(NSUInteger) * (NSUInteger)length);
    if (indexes == NULL)
    {
        [self release];
        return nil;
    }
    NSUInteger position = 0;
    for (NSUInteger i = 0; i < (NSUInteger)length; i++)
    {
        if (!readVarint(bytes, dataLength, &position, &indexes[i]))
        {
            free(indexes);
            [self release];
            return nil;
        }
    }
    if (position != dataLength)
    {
        free(indexes);
        [self release];
        return nil;
    }
    self = [self _initWithIndexesNoCopy:indexes length:(NSUInteger)length];
    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    if (![aCoder allowsKeyedCoding])
    {
        [aCoder encodeValueOfObjCType:@encode(NSUInteger) at:&_length];
        for (NSUInteger i = 0; i < _length; i++)
        {
            [aCoder encodeValueOfObjCType:@encode(NSUInteger) at:&_indexes[i]];
        }
        return;
    }

    [aCoder encodeInt64:(int64_t)_length forKey:@"NSIndexPathLength"];
    if (_length == 1)
    {
        [aCoder encodeInt64:(int64_t)_indexes[0] forKey:@"NSIndexPathValue"];
    }
    else if (_length > 1)
    {
        NSUInteger cap = (_length <= SIZE_MAX / 2) ? (_length * 2) : _length;
        if (cap >= 0x80000000UL)
        {
            cap = 0x7fffffffUL;
        }
        NSMutableData *data = [NSMutableData dataWithCapacity:cap];
        if (data == nil)
        {
            data = [NSMutableData data];
        }
        if (data == nil)
        {
            [NSException raise:NSMallocException format:@"Unable to allocate buffer for NSIndexPath encoding"];
            return;
        }
        for (NSUInteger i = 0; i < _length; i++)
        {
            appendVarint(data, _indexes[i]);
        }
        [aCoder encodeObject:data forKey:@"NSIndexPathData"];
    }
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (void)dealloc
{
    if (_indexes != NULL) {
        free(_indexes);
    }
    [super dealloc];
}

- (NSUInteger)hash
{
    if (_hash == 0)
    {
        if (object_getClass(self) == _nsIndexPathClass())
        {
            NSUInteger h = _length;
            if (_length > 0)
            {
                h += _indexes[0];
                h += _indexes[_length - 1];
            }
            _hash = h;
        }
        else
        {
            NSUInteger length = [self length];
            NSUInteger h = length;
            if (length > 0)
            {
                h += [self indexAtPosition:0];
                h += [self indexAtPosition:length - 1];
            }
            _hash = h;
        }
    }

    return _hash;
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSIndexPath class]])
    {
        return NO;
    }
    NSIndexPath *otherPath = (NSIndexPath *)other;
    Class ipCls = _nsIndexPathClass();
    if (object_getClass(self) == ipCls && object_getClass(otherPath) == ipCls)
    {
        if (_length != otherPath->_length)
        {
            return NO;
        }
        return _length == 0 || memcmp(_indexes, otherPath->_indexes, sizeof(NSUInteger) * _length) == 0;
    }
    return [self compare:otherPath] == NSOrderedSame;
}

- (NSIndexPath *)indexPathByAddingIndex:(NSUInteger)index
{
    if (_length >= SIZE_MAX / sizeof(NSUInteger))
    {
        return nil;
    }
    NSUInteger *indexes = malloc(sizeof(NSUInteger) * (_length + 1));
    if (indexes == NULL)
    {
        return nil;
    }
    if (_length > 0)
    {
        memcpy(indexes, _indexes, sizeof(NSUInteger) * _length);
    }
    indexes[_length] = index;
    NSIndexPath *result = [[self class] alloc];
    if (result == nil)
    {
        free(indexes);
        return nil;
    }
    if ([self class] == [NSIndexPath class])
    {
        return [[result _initWithIndexesNoCopy:indexes length:_length + 1] autorelease];
    }
    result = [result initWithIndexes:indexes length:_length + 1];
    free(indexes);
    return [result autorelease];
}

- (NSIndexPath *)indexPathByRemovingLastIndex
{
    if (_length > 0)
    {
        return [[[[self class] alloc] initWithIndexes:_indexes length:_length - 1] autorelease];
    }
    else
    {
        return [[[[self class] alloc] initWithIndexes:NULL length:0] autorelease];
    }
}

- (NSUInteger)indexAtPosition:(NSUInteger)position
{
    if (position >= _length)
    {
        return NSNotFound;
    }
    return _indexes[position];
}

- (NSUInteger)length
{
    return _length;
}

- (void)getIndexes:(NSUInteger *)indexes
{
    if (_length > 0 && indexes != NULL)
    {
        memcpy(indexes, _indexes, sizeof(NSUInteger) * _length);
    }
}

- (NSComparisonResult)compare:(NSIndexPath *)otherObject
{
    if (otherObject == self)
    {
        return NSOrderedSame;
    }
    Class ipCls = _nsIndexPathClass();
    if (otherObject != nil && object_getClass(self) == ipCls && object_getClass(otherObject) == ipCls)
    {
        NSUInteger l1 = _length;
        NSUInteger l2 = otherObject->_length;
        NSUInteger minLen = MIN(l1, l2);
        for (NSUInteger pos = 0; pos < minLen; pos++)
        {
            NSUInteger i1 = _indexes[pos];
            NSUInteger i2 = otherObject->_indexes[pos];
            if (i1 < i2)
                return NSOrderedAscending;
            if (i1 > i2)
                return NSOrderedDescending;
        }
        if (l1 < l2)
            return NSOrderedAscending;
        if (l1 > l2)
            return NSOrderedDescending;
        return NSOrderedSame;
    }
    NSUInteger l1 = [self length];
    NSUInteger l2 = [otherObject length];
    for (NSUInteger pos = 0; pos < MIN(l1, l2); pos++)
    {
        NSUInteger i1 = [self indexAtPosition:pos];
        NSUInteger i2 = [otherObject indexAtPosition:pos];
        if (i1 < i2)
            return NSOrderedAscending;
        if (i1 > i2)
            return NSOrderedDescending;
    }
    if (l1 < l2)
        return NSOrderedAscending;
    if (l1 > l2)
        return NSOrderedDescending;
    return NSOrderedSame;
}

@end
