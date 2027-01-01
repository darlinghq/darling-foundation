//
//  NSIndexSet.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <stdint.h>
#import <stdlib.h>
#include <pthread.h>
#import <Foundation/NSString.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSException.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSMutableData.h>
#import <CoreFoundation/CFArray.h>
#import "NSObjectInternal.h"
#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import "utlist.h"

typedef struct RangeList {
    NSRange range;
    struct RangeList *next;
    struct RangeList *prev;
} RangeList;

typedef struct NSIndexSetCache {
    NSUInteger count;
    NSUInteger rangeCount;
    NSRange ranges[];
} NSIndexSetCache;

static BOOL NSContainsRange(NSRange haystack, NSRange needle)
{
    return haystack.location <= needle.location && NSMaxRange(needle) <= NSMaxRange(haystack);
}

#define FLAGS(set) (set->_indexSetFlags)
#define INTERNAL(set) (set->_internal)
#define MULTIPLE_RANGES(set) INTERNAL(set)._multipleRanges

#define IS_EMPTY(set) (FLAGS(set)._isEmpty)
#define SET_EMPTY(set, val) (FLAGS(set)._isEmpty = val)

#define HAS_SINGLE_RANGE(set) (FLAGS(set)._hasSingleRange)
#define SET_HAS_SINGLE_RANGE(set, val) (FLAGS(set)._hasSingleRange = val)

#define CACHE_VALID(set) (FLAGS(set)._cacheValid)
#define SET_CACHE_VALID(set, val) (FLAGS(set)._cacheValid = val)

#define CACHE(set) (MULTIPLE_RANGES(set)._cache)
#define SET_CACHE(set, value) MULTIPLE_RANGES(set)._cache = value

#define MULTIPLE_RANGE_DATA(set) MULTIPLE_RANGES(set)._data
#define SET_MULTIPLE_RANGE_DATA(set, val) MULTIPLE_RANGES(set)._data = val

#define SINGLE_RANGE(set) (INTERNAL(set)._singleRange._range)

#define SET_SINGLE_RANGE(set, range) SINGLE_RANGE(set) = range

#define RESET_CACHE(set) \
SET_CACHE_VALID(set, NO); \
SET_CACHE(set, NULL)

#define CLEAR_CACHE(set) do { \
    if (!IS_EMPTY(set) && !HAS_SINGLE_RANGE(set)) { \
        NSIndexSetCache *_oldCache = CACHE(set); \
        if (_oldCache != NULL) { \
            CACHE(set) = NULL; \
            free(_oldCache); \
        } \
        SET_CACHE_VALID(set, NO); \
    } \
} while (0)

#define CLEAR_RANGES(set) do { \
    if (!IS_EMPTY(set)) { \
        if (HAS_SINGLE_RANGE(set)) { \
            SET_HAS_SINGLE_RANGE(set, NO); \
        } else { \
            CLEAR_CACHE(set); \
        } \
        MULTIPLE_RANGE_DATA(set) = NULL; \
        RESET_CACHE(set); \
        SET_EMPTY(set, YES); \
    } \
} while (0)


@interface _NSImmortalEmptyIndexSet : NSIndexSet
@end

@implementation _NSImmortalEmptyIndexSet

+ (id)allocWithZone:(NSZone *)zone
{
    return (id)[NSIndexSet allocWithZone:zone];
}

SINGLETON_RR()

- (BOOL)_tryRetain
{
    return YES;
}

- (BOOL)_isDeallocating
{
    return NO;
}

- (id)copyWithZone:(NSZone *)zone
{
    (void)zone;
    return self;
}

- (Class)classForCoder
{
    return [NSIndexSet class];
}

@end

static NSIndexSet *sEmptyIndexSet = nil;
static pthread_once_t sEmptyIndexSetOnce = PTHREAD_ONCE_INIT;

static void initEmptyIndexSet(void)
{
    _NSImmortalEmptyIndexSet *instance = NSAllocateObject([_NSImmortalEmptyIndexSet class], 0, NULL);
    sEmptyIndexSet = [instance initWithIndexesInRange:NSMakeRange(0, 0)];
}

static NSIndexSet *emptyIndexSetSingleton(void)
{
    pthread_once(&sEmptyIndexSetOnce, initEmptyIndexSet);
    return sEmptyIndexSet;
}

@implementation NSIndexSet
// Declared in the header; the accessors are the methods of this class.
@dynamic count, firstIndex, lastIndex;

static NSIndexSetCache *NSIndexSetGetCache(NSIndexSet *self)
{
    NSIndexSetCache *cache = __atomic_load_n(&CACHE(self), __ATOMIC_ACQUIRE);
    if (cache != NULL)
    {
        return cache;
    }

    NSUInteger rangeCount = 0;
    NSUInteger totalCount = 0;
    RangeList *entry = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), entry)
    {
        rangeCount++;
        totalCount += entry->range.length;
    }

    if (rangeCount == 0 || rangeCount > (SIZE_MAX - sizeof(NSIndexSetCache)) / sizeof(NSRange))
    {
        return NULL;
    }

    NSIndexSetCache *built = malloc(sizeof(NSIndexSetCache) + rangeCount * sizeof(NSRange));
    if (built == NULL)
    {
        return NULL;
    }

    built->count = totalCount;
    built->rangeCount = rangeCount;
    NSUInteger idx = 0;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), entry)
    {
        built->ranges[idx++] = entry->range;
    }

    NSIndexSetCache *expected = NULL;
    if (!__atomic_compare_exchange_n(&CACHE(self), &expected, built, false, __ATOMIC_RELEASE, __ATOMIC_ACQUIRE))
    {
        free(built);
        return expected;
    }
    return built;
}

static inline NSUInteger _nsIndexSetLowerBound(const NSRange *ranges, NSUInteger rangeCount, NSUInteger value)
{
    NSUInteger lo = 0;
    NSUInteger hi = rangeCount;
    while (lo < hi)
    {
        NSUInteger mid = lo + (hi - lo) / 2;
        NSRange r = ranges[mid];
        NSUInteger end = r.location + (r.length - 1);
        if (end < value)
        {
            lo = mid + 1;
        }
        else
        {
            hi = mid;
        }
    }
    return lo;
}

static inline void addIndexesInRange(NSIndexSet *self, NSRange range)
{
    NSUInteger start = range.location;
    NSUInteger end = start + range.length;
    
    if (range.length == 0)
    {
        return;
    }
    else if (IS_EMPTY(self))
    {
        SET_HAS_SINGLE_RANGE(self, YES);
        SET_EMPTY(self, NO);
        SET_SINGLE_RANGE(self, range);
        return;
    }
    else if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger rangeStart = SINGLE_RANGE(self).location;
        NSUInteger rangeEnd = rangeStart + SINGLE_RANGE(self).length;
        
        if (start <= rangeEnd && rangeStart <= end) // overlapping or adjoining
        {
            SET_SINGLE_RANGE(self, NSMakeRange(MIN(start, rangeStart), MAX(end, rangeEnd) - MIN(start, rangeStart)));
            return;
        }
        RangeList *oldRange = malloc(sizeof(RangeList));
        oldRange->range = SINGLE_RANGE(self);
        
        RangeList *newRange = malloc(sizeof(RangeList));
        newRange->range = range;
        
        SET_HAS_SINGLE_RANGE(self, NO);
        MULTIPLE_RANGE_DATA(self) = NULL;
        
        // set the cache to NULL so that it does not have junk data from the union
        RESET_CACHE(self);
        
        if (oldRange->range.location < newRange->range.location)
        {
            DL_APPEND(MULTIPLE_RANGE_DATA(self), oldRange);
            DL_APPEND(MULTIPLE_RANGE_DATA(self), newRange);
        }
        else
        {
            DL_APPEND(MULTIPLE_RANGE_DATA(self), newRange);
            DL_APPEND(MULTIPLE_RANGE_DATA(self), oldRange);
        }
    }
    else
    {
        // clear the cache
        CLEAR_CACHE(self);
        
        RangeList *newRange = malloc(sizeof(RangeList));
        newRange->range = range;
        
        RangeList *ptr = [self _pointerToRangeBeforeOrContainingIndex:range.location];
        if (ptr == NULL)
        {
            DL_PREPEND(MULTIPLE_RANGE_DATA(self), newRange);
        }
        else if (NSContainsRange(ptr->range, range))
        {
            free(newRange);
            return;
        }
        else
        {
            // DL_INSERT puts the new node in front of the given one; the new range follows ptr.
            RangeList *following = ptr->next;
            DL_INSERT(MULTIPLE_RANGE_DATA(self), following, newRange);
        }
        
        // The merge stops at the first gap, so a range before that the new one does not reach is not where it starts.
        BOOL reachesPrevious = ptr != NULL && NSMaxRange(ptr->range) >= range.location;
        [self _mergeOverlappingRangesStartingAtIndex:reachesPrevious ? ptr : newRange];
    }
}

- (BOOL)_isEmpty
{
    return IS_EMPTY(self);
}

- (BOOL)_hasSingleRange
{
    return HAS_SINGLE_RANGE(self);
}

- (NSRange)_singleRange
{
    return SINGLE_RANGE(self);
}

- (RangeList *)_multipleRangeData
{
    return MULTIPLE_RANGE_DATA(self);
}

+ (id)indexSet
{
    if (self == [NSIndexSet class])
    {
        return emptyIndexSetSingleton();
    }
    return [[[self alloc] init] autorelease];
}

+ (id)indexSetWithIndex:(NSUInteger)value
{
    return [[[self alloc] initWithIndexesInRange:NSMakeRange(value,1)] autorelease];
}

+ (id)indexSetWithIndexesInRange:(NSRange)range
{
    return [[[self alloc] initWithIndexesInRange:range] autorelease];
}

- (id)init
{
    return [self initWithIndexesInRange:NSMakeRange(0,0)];
}

- (id)_init
{
    self = [super init];
    if (self)
    {
        SET_EMPTY(self, YES);
        SET_HAS_SINGLE_RANGE(self, NO);
        MULTIPLE_RANGE_DATA(self) = NULL;
        RESET_CACHE(self);
    }
    return self;
}

- (id)initWithIndex:(NSUInteger)value
{
    return [self initWithIndexesInRange:NSMakeRange(value, 1)];
}

- (id)initWithIndexSet:(NSIndexSet *)indexSet
{
    self = [self _init];
    if (self)
    {
        [self _setContentToContentFromIndexSet:indexSet];
    }
    return self;
}

- (id)initWithIndexesInRange:(NSRange)range
{
    self = [self _init];
    if (self)
    {
        if (range.length > 0)
        {
            addIndexesInRange(self, range);
        }
    }
    return self;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

// Sets with two or more ranges archive them as one data blob: every range is a
// (location, length) pair of unsigned base-128 varints, lowest group first.
static void appendIndexSetVarint(NSMutableData *data, NSUInteger value)
{
    do
    {
        uint8_t byte = value & 0x7f;
        value >>= 7;
        if (value != 0)
        {
            byte |= 0x80;
        }
        [data appendBytes:&byte length:1];
    } while (value != 0);
}

static BOOL readIndexSetVarint(const uint8_t *bytes, NSUInteger length, NSUInteger *position, NSUInteger *value)
{
    NSUInteger result = 0;
    const unsigned bits = sizeof(NSUInteger) * 8;
    unsigned shift = 0;
    while (*position < length)
    {
        uint8_t byte = bytes[(*position)++];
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

- (void) encodeWithCoder: (NSCoder*)aCoder
{
    if ([aCoder allowsKeyedCoding])
    {
        NSUInteger count = [self rangeCount];
        [aCoder encodeInt64:count forKey:@"NSRangeCount"];
        if (count == 1)
        {
            [aCoder encodeInt64:SINGLE_RANGE(self).location forKey:@"NSLocation"];
            [aCoder encodeInt64:SINGLE_RANGE(self).length forKey:@"NSLength"];
        }
        else if (count > 1)
        {
            NSMutableData *data = [NSMutableData data];
            RangeList *ptr = NULL;
            DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
            {
                appendIndexSetVarint(data, ptr->range.location);
                appendIndexSetVarint(data, ptr->range.length);
            }
            [aCoder encodeObject:data forKey:@"NSRangeData"];
        }
    }
    else 
    {
        #warning TODO : implement support for non keyed archives
    }
}

- (id)initWithCoder:(NSCoder *)coder {
    if ([coder allowsKeyedCoding])
    {
        int64_t count = [coder decodeInt64ForKey:@"NSRangeCount"];
        if (count == 1)
        {
            int64_t location = [coder decodeInt64ForKey:@"NSLocation"];
            int64_t length = [coder decodeInt64ForKey:@"NSLength"];
            if (location < 0 || length < 0 || (uint64_t)location + (uint64_t)length < (uint64_t)location)
            {
                [self release];
                return nil;
            }
            return [self initWithIndexesInRange:NSMakeRange((NSUInteger)location, (NSUInteger)length)];
        }
        else if (count > 1)
        {
            NSData *data = [coder decodeObjectOfClass:[NSData class] forKey:@"NSRangeData"];
            const uint8_t *bytes = [data bytes];
            NSUInteger dataLength = [data length];
            // Each range takes at least two bytes.
            if (data == nil || (uint64_t)count > dataLength / 2)
            {
                [self release];
                return nil;
            }
            [self _init];
            if (self)
            {
                NSUInteger position = 0;
                for (int64_t i = 0; i < count; i++)
                {
                    NSUInteger location, length;
                    if (!readIndexSetVarint(bytes, dataLength, &position, &location) ||
                        !readIndexSetVarint(bytes, dataLength, &position, &length) ||
                        location + length < location)
                    {
                        [self release];
                        return nil;
                    }
                    addIndexesInRange(self, NSMakeRange(location, length));
                }
                if (position != dataLength)
                {
                    [self release];
                    return nil;
                }
            }
            return self;
        }
        else if (count == 0)
        {
            return [self init];
        }
        [self release];
        return nil;
    }
    else 
    {
        #warning TODO : implement support for non keyed archives
        return self;
    }
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSIndexSet class]])
    {
        return NO;
    }
    return [self isEqualToIndexSet:other];
}

- (BOOL)isEqualToIndexSet:(NSIndexSet *)indexSet
{
    if (self == indexSet)
    {
        return YES;
    }
    if (indexSet == nil)
    {
        return NO;
    }
    if (IS_EMPTY(self))
    {
        return [indexSet _isEmpty];
    }
    if ([indexSet _isEmpty])
    {
        return NO;
    }
    if (HAS_SINGLE_RANGE(self))
    {
        return [indexSet _hasSingleRange] && NSEqualRanges(SINGLE_RANGE(self), [indexSet _singleRange]);
    }
    if ([indexSet _hasSingleRange])
    {
        return NO;
    }

    RangeList *p1 = MULTIPLE_RANGE_DATA(self);
    RangeList *p2 = [indexSet _multipleRangeData];
    while (p1 != NULL && p2 != NULL)
    {
        if (!NSEqualRanges(p1->range, p2->range))
        {
            return NO;
        }
        p1 = p1->next;
        p2 = p2->next;
    }
    return p1 == NULL && p2 == NULL;
}

- (NSUInteger)count
{
    if (IS_EMPTY(self))
    {
        return 0;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        return SINGLE_RANGE(self).length;
    }

    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        return cache->count;
    }

    RangeList *ptr = NULL;
    NSUInteger count = 0;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        count += ptr->range.length;
    }
    return count;
}

- (NSUInteger)rangeCount
{
    if (IS_EMPTY(self))
    {
        return 0;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        return 1;
    }

    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        return cache->rangeCount;
    }

    NSUInteger sum = 0;
    RangeList *ptr = NULL;
    DL_COUNT(MULTIPLE_RANGE_DATA(self), ptr, sum);
    return sum;
}

// This method is not part of the public NSIndexSet interface, so it is deliberately absent from NSIndexSet.h.
// QUIRK: an index that is not smaller than -rangeCount raises NSInvalidArgumentException. Undocumented; evidence:
// black-box observation on macOS 27 (tier 2, probe vd-upstream/mac-probes/v215-rangeatindex.m): an empty set, a
// single-range set and a multi-range set (for NSNotFound) all raise that exception for such an index.
// Test: nsindexset-rangeatindex.m (test_quirk_range_at_index_out_of_bounds_raises)
- (NSRange) rangeAtIndex: (NSUInteger) idx
{
    if (IS_EMPTY(self))
    {
        [NSException raise:NSInvalidArgumentException format:@"range index %lu is out of bounds", (unsigned long) idx];
    }

    if (HAS_SINGLE_RANGE(self))
    {
        if (idx != 0)
        {
            [NSException raise:NSInvalidArgumentException format:@"range index %lu is out of bounds", (unsigned long) idx];
        }
        return SINGLE_RANGE(self);
    }

    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        if (idx >= cache->rangeCount)
        {
            [NSException raise:NSInvalidArgumentException format:@"range index %lu is out of bounds", (unsigned long) idx];
        }
        return cache->ranges[idx];
    }

    NSUInteger seen = 0;
    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        if (seen == idx)
        {
            return ptr->range;
        }
        seen++;
    }
    [NSException raise:NSInvalidArgumentException format:@"range index %lu is out of bounds", (unsigned long) idx];
    return NSMakeRange(NSNotFound, 0);
}

- (NSUInteger)firstIndex
{
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        return SINGLE_RANGE(self).location;
    }
    
    return MULTIPLE_RANGE_DATA(self)->range.location;
}

- (NSUInteger)lastIndex
{
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        return SINGLE_RANGE(self).location + SINGLE_RANGE(self).length - 1;
    }
    
    RangeList *last = DL_TAIL(MULTIPLE_RANGE_DATA(self));
    return last->range.location + last->range.length - 1;
}

- (NSUInteger)indexGreaterThanIndex:(NSUInteger)value
{
    if (IS_EMPTY(self) || value == NSUIntegerMax)
    {
        return NSNotFound;
    }
    return [self indexGreaterThanOrEqualToIndex:(value + 1)];
}

- (NSUInteger)indexGreaterThanOrEqualToIndex:(NSUInteger)value
{
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        if (value > end)
        {
            return NSNotFound;
        }
        return value < start ? start : value;
    }

    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger i = _nsIndexSetLowerBound(cache->ranges, cache->rangeCount, value);
        if (i == cache->rangeCount)
        {
            return NSNotFound;
        }
        return value < cache->ranges[i].location ? cache->ranges[i].location : value;
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        if (value <= end)
        {
            return value < start ? start : value;
        }
    }
    return NSNotFound;
}

- (NSUInteger)indexLessThanIndex:(NSUInteger)value
{
    if (IS_EMPTY(self) || value == 0)
    {
        return NSNotFound;
    }
    return [self indexLessThanOrEqualToIndex:(value - 1)];
}

- (NSUInteger)indexLessThanOrEqualToIndex:(NSUInteger)value
{
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        if (value < start)
        {
            return NSNotFound;
        }
        return value <= end ? value : end;
    }

    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger i = _nsIndexSetLowerBound(cache->ranges, cache->rangeCount, value);
        if (i < cache->rangeCount && value >= cache->ranges[i].location)
        {
            return value;
        }
        if (i == 0)
        {
            return NSNotFound;
        }
        NSRange prev = cache->ranges[i - 1];
        return prev.location + (prev.length - 1);
    }

    RangeList *ptr = MULTIPLE_RANGE_DATA(self);
    if (ptr == NULL || value < ptr->range.location)
    {
        return NSNotFound;
    }
    for (;; ptr = ptr->next)
    {
        NSUInteger end = ptr->range.location + (ptr->range.length - 1);
        if (value <= end)
        {
            return value;
        }
        if (ptr->next == NULL || value < ptr->next->range.location)
        {
            return end;
        }
    }
}

- (NSUInteger)getIndexes:(NSUInteger *)indexBuffer maxCount:(NSUInteger)bufferSize inIndexRange:(NSRangePointer)range
{
    if (IS_EMPTY(self) || bufferSize == 0 || (range != NULL && range->length == 0))
    {
        return 0;
    }
    
    NSUInteger count = 0;
    NSUInteger startRange = range ? range->location : 0;
    NSUInteger endRange = range ? ((range->length - 1 > NSUIntegerMax - startRange) ? NSUIntegerMax : startRange + (range->length - 1)) : NSUIntegerMax;
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        
        if (endRange < start || startRange > end)
        {
            return 0;
        }
        NSUInteger first = MAX(start, startRange);
        NSUInteger last = MIN(end, endRange);
        for (NSUInteger i = first; i <= last; i++)
        {
            indexBuffer[count++] = i;
            if (count == bufferSize || i == last)
            {
                break;
            }
        }
        return count;
    }
    
    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger n = cache->rangeCount;
        for (NSUInteger rIdx = _nsIndexSetLowerBound(cache->ranges, n, startRange); rIdx < n; rIdx++)
        {
            NSRange r = cache->ranges[rIdx];
            if (r.location > endRange)
            {
                break;
            }
            NSUInteger end = r.location + (r.length - 1);
            NSUInteger first = MAX(r.location, startRange);
            NSUInteger last = MIN(end, endRange);
            for (NSUInteger i = first; i <= last; i++)
            {
                indexBuffer[count++] = i;
                if (count == bufferSize)
                {
                    return count;
                }
                if (i == last)
                {
                    break;
                }
            }
        }
        return count;
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        
        if (endRange < start)
        {
            return count;
        }
        if (startRange > end)
        {
            continue;
        }
        NSUInteger first = MAX(start, startRange);
        NSUInteger last = MIN(end, endRange);
        for (NSUInteger i = first; i <= last; i++)
        {
            indexBuffer[count++] = i;
            if (count == bufferSize)
            {
                return count;
            }
            if (i == last)
            {
                break;
            }
        }
    }
    return count;
}

- (NSUInteger)countOfIndexesInRange:(NSRange)range
{
    if (IS_EMPTY(self) || range.length == 0)
    {
        return 0;
    }
    
    NSUInteger startRange = range.location;
    NSUInteger endRange = (range.length - 1 > NSUIntegerMax - startRange) ? NSUIntegerMax : startRange + (range.length - 1);
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        
        if (endRange < start || startRange > end)
        {
            return 0;
        }
        
        NSUInteger first = MAX(start, startRange);
        NSUInteger last = MIN(end, endRange);
        return last - first + 1;
    }
    
    NSUInteger count = 0;
    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger n = cache->rangeCount;
        for (NSUInteger rIdx = _nsIndexSetLowerBound(cache->ranges, n, startRange); rIdx < n; rIdx++)
        {
            NSRange r = cache->ranges[rIdx];
            if (r.location > endRange)
            {
                break;
            }
            NSUInteger end = r.location + (r.length - 1);
            NSUInteger first = MAX(r.location, startRange);
            NSUInteger last = MIN(end, endRange);
            count += last - first + 1;
        }
        return count;
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        
        if (endRange < start)
        {
            return count;
        }
        if (startRange > end)
        {
            continue;
        }
        NSUInteger first = MAX(start, startRange);
        NSUInteger last = MIN(end, endRange);
        count += last - first + 1;
    }
    
    return count;
}

- (BOOL)containsIndex:(NSUInteger)value
{
    if (IS_EMPTY(self))
    {
        return NO;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        return value >= start && value <= end;
    }
    
    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger i = _nsIndexSetLowerBound(cache->ranges, cache->rangeCount, value);
        return i < cache->rangeCount && value >= cache->ranges[i].location;
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        
        if (value < start)
        {
            return NO;
        }
        if (value <= end)
        {
            return YES;
        }
    }
    return NO;
}

- (BOOL)containsIndexesInRange:(NSRange)range
{
    if (IS_EMPTY(self) || range.length == 0 || range.length - 1 > NSUIntegerMax - range.location)
    {
        return NO;
    }
    
    NSUInteger startRange = range.location;
    NSUInteger endRange = startRange + (range.length - 1);
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        return startRange >= start && endRange <= end;
    }
    
    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger i = _nsIndexSetLowerBound(cache->ranges, cache->rangeCount, startRange);
        if (i >= cache->rangeCount)
        {
            return NO;
        }
        NSRange r = cache->ranges[i];
        return startRange >= r.location && endRange <= r.location + (r.length - 1);
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        
        if (start > endRange)
        {
            break;
        }
        if (startRange >= start && endRange <= end)
        {
            return YES;
        }
    }
    return NO;
}

- (BOOL)containsIndexes:(NSIndexSet *)indexSet
{
    if (indexSet == nil || self == indexSet || [indexSet _isEmpty])
    {
        return YES;
    }
    
    if (IS_EMPTY(self))
    {
        return NO;
    }
    
    if ([indexSet _hasSingleRange])
    {
        return [self containsIndexesInRange:[indexSet _singleRange]];
    }
    
    for (RangeList *ptr = [indexSet _multipleRangeData]; ptr != NULL; ptr = ptr->next)
    {
        if (![self containsIndexesInRange:ptr->range])
        {
            return NO;
        }
    }
    
    return YES;
}
- (BOOL)intersectsIndexesInRange:(NSRange)range
{
    if (IS_EMPTY(self) || range.length == 0)
    {
        return NO;
    }
    
    NSUInteger startRange = range.location;
    NSUInteger endRange = (range.length - 1 > NSUIntegerMax - startRange) ? NSUIntegerMax : startRange + (range.length - 1);
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger start = SINGLE_RANGE(self).location;
        NSUInteger end = start + (SINGLE_RANGE(self).length - 1);
        return (startRange <= end && endRange >= start);
    }
    
    NSIndexSetCache *cache = NSIndexSetGetCache(self);
    if (cache != NULL)
    {
        NSUInteger i = _nsIndexSetLowerBound(cache->ranges, cache->rangeCount, startRange);
        return i < cache->rangeCount && cache->ranges[i].location <= endRange;
    }

    RangeList *ptr = NULL;
    DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
    {
        NSUInteger start = ptr->range.location;
        NSUInteger end = start + (ptr->range.length - 1);
        
        if (start > endRange)
        {
            break;
        }
        if (startRange <= end && endRange >= start)
        {
            return YES;
        }
    }
    return NO;
}

- (id)description
{
    if (IS_EMPTY(self))
    {
        return @"Empty NSIndexSet";
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        if (SINGLE_RANGE(self).length == 1)
        {
            return  [NSString stringWithFormat:@"index %lu", (unsigned long)SINGLE_RANGE(self).location];
        }
        else
        {
            return  [NSString stringWithFormat:@"index range %lu through %lu", (unsigned long)SINGLE_RANGE(self).location, (unsigned long)(SINGLE_RANGE(self).location + SINGLE_RANGE(self).length - 1)];
        }
    }
    else
    {
        NSMutableString *description = [@"" mutableCopy];

        RangeList *ptr = NULL;
        DL_FOREACH(MULTIPLE_RANGE_DATA(self), ptr)
        {
            if (ptr->range.length == 1)
            {
                [description appendFormat:@"index %lu -- ", (unsigned long)ptr->range.location];
            }
            else
            {
                [description appendFormat:@"index range %lu through %lu -- ", (unsigned long)ptr->range.location, (unsigned long)(ptr->range.location + ptr->range.length - 1)];
            }
        }
        return [description autorelease];
    }
}

- (id)mutableCopyWithZone:(NSZone*)zone
{
    NSMutableIndexSet *copy = [NSMutableIndexSet allocWithZone:zone];
    return [copy initWithIndexSet:self];
}

- (id)copyWithZone:(NSZone*)zone
{
    if (IS_EMPTY(self))
    {
        return emptyIndexSetSingleton();
    }
    if ([self class] == [NSIndexSet class])
    {
        return [self retain];
    }
    NSIndexSet *copy = [NSIndexSet allocWithZone:zone];
    return [copy initWithIndexSet:self];
}

- (void)dealloc
{
    CLEAR_CACHE(self);
    
    if (!IS_EMPTY(self) && !HAS_SINGLE_RANGE(self))
    {
        RangeList *ptr = NULL;
        RangeList *tmp = NULL;
        
        DL_FOREACH_SAFE(MULTIPLE_RANGE_DATA(self), ptr, tmp)
        {
            free(ptr);
        }
        
        MULTIPLE_RANGE_DATA(self) = NULL;
    }
    
    [super dealloc];
}

#if __BLOCKS__
// A copy of the range list, so that a block that changes the set cannot free the
// nodes an enumeration still has to visit.
static NSRange *_nsIndexSetCopyRanges(NSIndexSet *self, NSRange *stackRanges, NSUInteger stackCount, NSUInteger *count)
{
    NSUInteger rangeCount = 0;
    for (RangeList *ptr = MULTIPLE_RANGE_DATA(self); ptr != NULL; ptr = ptr->next)
    {
        rangeCount++;
    }
    NSRange *ranges = rangeCount <= stackCount ? stackRanges : malloc(rangeCount * sizeof(NSRange));
    if (ranges == NULL)
    {
        [NSException raise:NSMallocException format:@"Unable to allocate range buffer"];
    }
    NSUInteger i = 0;
    for (RangeList *ptr = MULTIPLE_RANGE_DATA(self); ptr != NULL; ptr = ptr->next)
    {
        ranges[i++] = ptr->range;
    }
    *count = rangeCount;
    return ranges;
}

typedef void (^IndexCallback)(NSUInteger, BOOL *);

static inline NSUInteger _nsIndexSetClippedRange(NSRange r, const NSRange *filter, NSRange *outRange)
{
    if (filter == NULL)
    {
        *outRange = r;
        return 1;
    }
    if (filter->length == 0)
    {
        return 0;
    }
    NSUInteger rEnd = r.location + (r.length - 1);
    NSUInteger fEnd = (filter->length - 1 > NSUIntegerMax - filter->location) ? NSUIntegerMax : filter->location + (filter->length - 1);
    if (r.location > fEnd)
    {
        return 2; /* past filter end */
    }
    if (rEnd < filter->location)
    {
        return 0; /* before filter start */
    }
    NSUInteger lo = MAX(r.location, filter->location);
    NSUInteger hi = MIN(rEnd, fEnd);
    *outRange = NSMakeRange(lo, hi - lo + 1);
    return 1;
}

static void __NSEnumerateSingleIndexRange(NSRange range, NSEnumerationOptions options, IndexCallback block)
{
    if (options & NSEnumerationConcurrent)
    {
        __block BOOL stop = NO;
        dispatch_apply(range.length, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
            if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
            {
                BOOL localStop = NO;
                NSUInteger idx = (options & NSEnumerationReverse) ? (range.location + range.length - 1 - iter) : (range.location + iter);
                block(idx, &localStop);
                if (localStop)
                {
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
            }
        });
    }
    else if (options & NSEnumerationReverse)
    {
        BOOL stop = NO;
        for (NSUInteger remaining = range.length; remaining > 0 && !stop; remaining--)
        {
            block(range.location + remaining - 1, &stop);
        }
    }
    else
    {
        BOOL stop = NO;
        for (NSUInteger i = 0; i < range.length && !stop; i++)
        {
            block(range.location + i, &stop);
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
static void __NSEnumerateMultipleIndexRangesWithNonZeroOptions(NSIndexSet *self, NSRange *range, NSEnumerationOptions options, IndexCallback block)
{
    if (!(options & NSEnumerationConcurrent))
    {
        BOOL stop = NO;
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = rangeCount; r > 0 && !stop; r--)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r - 1], range, &iRange);
                if (cmp == 2) continue;
                if (cmp == 0) break;
                for (NSUInteger rem = iRange.length; rem > 0 && !stop; rem--)
                {
                    block(iRange.location + rem - 1, &stop);
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
        return;
    }

    NSUInteger count = range ? [self countOfIndexesInRange:*range] : [self count];
    if (count == 0)
    {
        return;
    }
    NSUInteger stackIdxs[256];
    NSUInteger *indexes = (count <= 256) ? stackIdxs : (count <= SIZE_MAX / sizeof(NSUInteger) ? malloc(count * sizeof(NSUInteger)) : NULL);
    if (indexes == NULL)
    {
        [NSException raise:NSMallocException format:@"Unable to allocate index buffer"];
        return;
    }
    @try
    {
        NSUInteger actualCount = [self getIndexes:indexes maxCount:count inIndexRange:range];
        __block BOOL stop = NO;
        dispatch_apply(actualCount, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
            if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
            {
                BOOL localStop = NO;
                NSUInteger idx = (options & NSEnumerationReverse) ? indexes[actualCount - 1 - iter] : indexes[iter];
                block(idx, &localStop);
                if (localStop)
                {
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
            }
        });
    }
    @finally
    {
        if (indexes != stackIdxs)
        {
            free(indexes);
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateIndexesUsingBlock:(void (^)(NSUInteger idx, BOOL *stop))block
{
    [self enumerateIndexesWithOptions:0 usingBlock:block];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateIndexesInRange:(NSRange)range options:(NSEnumerationOptions)options usingBlock:(void (^)(NSUInteger idx, BOOL *stop))block
{
    if (block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return;
    }
    
    if (IS_EMPTY(self))
    {
        return;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSRange intersectRange;
        if (_nsIndexSetClippedRange(SINGLE_RANGE(self), &range, &intersectRange) != 1)
        {
            return;
        }
        __NSEnumerateSingleIndexRange(intersectRange, options, block);
    }
    else if (options != 0)
    {
        __NSEnumerateMultipleIndexRangesWithNonZeroOptions(self, &range, options, block);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r], &range, &iRange);
                if (cmp == 0)
                {
                    continue;
                }
                if (cmp == 2)
                {
                    break;
                }
                
                for (NSUInteger i = 0; i < iRange.length; i++)
                {
                    block(iRange.location + i, &stop);
                    
                    if (stop)
                    {
                        return;
                    }
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateIndexesWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(NSUInteger idx, BOOL *stop))block
{
    if (block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return;
    }
    
    if (IS_EMPTY(self))
    {
        return;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        __NSEnumerateSingleIndexRange(SINGLE_RANGE(self), options, block);
    }
    else if (options != 0)
    {
        __NSEnumerateMultipleIndexRangesWithNonZeroOptions(self, nil, options, block);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                for (NSUInteger i = ranges[r].location; i < ranges[r].location + ranges[r].length; i++)
                {
                    block(i, &stop);
                    
                    if (stop)
                    {
                        return;
                    }
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
typedef void (^RangeCallback)(NSRange, BOOL *);

static void __NSEnumerateMultipleRangesWithNonZeroOptions(NSIndexSet *self, NSRange *range, NSEnumerationOptions options, RangeCallback block)
{
    if (!(options & NSEnumerationConcurrent))
    {
        BOOL stop = NO;
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = rangeCount; r > 0 && !stop; r--)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r - 1], range, &iRange);
                if (cmp == 2) continue;
                if (cmp == 0) break;
                block(iRange, &stop);
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
        return;
    }

    if (range != NULL && range->length == 0)
    {
        return;
    }

    NSUInteger count = [self rangeCount];
    if (count == 0)
    {
        return;
    }

    NSRange stackRanges[64];
    NSRange *ranges = (count <= 64) ? stackRanges : (count <= SIZE_MAX / sizeof(NSRange) ? malloc(count * sizeof(NSRange)) : NULL);
    if (ranges == NULL)
    {
        [NSException raise:NSMallocException format:@"Unable to allocate range buffer"];
        return;
    }

    @try
    {
        NSUInteger actualCount = 0;
        for (RangeList *ptr = MULTIPLE_RANGE_DATA(self); ptr != NULL; ptr = ptr->next)
        {
            NSRange iRange;
            NSUInteger cmp = _nsIndexSetClippedRange(ptr->range, range, &iRange);
            if (cmp == 0) continue;
            if (cmp == 2) break;
            ranges[actualCount++] = iRange;
        }
        if (actualCount > 0)
        {
            __block BOOL stop = NO;
            dispatch_apply(actualCount, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
                if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
                {
                    BOOL localStop = NO;
                    NSUInteger rIdx = (options & NSEnumerationReverse) ? (actualCount - 1 - iter) : iter;
                    block(ranges[rIdx], &localStop);
                    if (localStop)
                    {
                        __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                    }
                }
            });
        }
    }
    @finally
    {
        if (ranges != stackRanges)
        {
            free(ranges);
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateRangesUsingBlock:(void (^)(NSRange range, BOOL *stop))block
{
    [self enumerateRangesWithOptions:0 usingBlock:block];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateRangesInRange:(NSRange)range options:(NSEnumerationOptions)options usingBlock:(void (^)(NSRange range, BOOL *stop))block
{
    if (block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return;
    }
    
    if (IS_EMPTY(self))
    {
        return;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        BOOL stop = NO;
        NSRange intersectRange;
        if (_nsIndexSetClippedRange(SINGLE_RANGE(self), &range, &intersectRange) != 1)
        {
            return;
        }
        block(intersectRange, &stop);
    }
    else if (options != 0)
    {
        __NSEnumerateMultipleRangesWithNonZeroOptions(self, &range, options, block);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r], &range, &iRange);
                if (cmp == 0)
                {
                    continue;
                }
                if (cmp == 2)
                {
                    break;
                }
                block(iRange, &stop);
                if (stop)
                {
                    return;
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (void)enumerateRangesWithOptions:(NSEnumerationOptions)options usingBlock:(void (^)(NSRange range, BOOL *stop))block
{
    if (block == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return;
    }
    
    if (IS_EMPTY(self))
    {
        return;
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        BOOL stop = NO;
        block(SINGLE_RANGE(self), &stop);
    }
    else if (options != 0)
    {
        __NSEnumerateMultipleRangesWithNonZeroOptions(self, nil, options, block);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                block(ranges[r], &stop);
                if (stop)
                {
                    return;
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
typedef BOOL (^IndexTest)(NSUInteger, BOOL *);

static NSUInteger __NSEnumerateIndexSingleIndexRange(NSRange range, NSEnumerationOptions options, IndexTest block)
{
    if (options & NSEnumerationConcurrent)
    {
        __block BOOL stop = NO;
        __block NSUInteger found = NSNotFound;
        dispatch_apply(range.length, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
            if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
            {
                BOOL localStop = NO;
                NSUInteger idx = (options & NSEnumerationReverse) ? (range.location + range.length - 1 - iter) : (range.location + iter);
                if (block(idx, &localStop))
                {
                    NSUInteger expected = NSNotFound;
                    __atomic_compare_exchange_n(&found, &expected, idx, false, __ATOMIC_RELEASE, __ATOMIC_RELAXED);
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
                else if (localStop)
                {
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
            }
        });
        return __atomic_load_n(&found, __ATOMIC_ACQUIRE);
    }
    else if (options & NSEnumerationReverse)
    {
        BOOL stop = NO;
        for (NSUInteger remaining = range.length; remaining > 0; remaining--)
        {
            NSUInteger i = range.location + remaining - 1;
            if (block(i, &stop))
            {
                return i;
            }
            if (stop)
            {
                break;
            }
        }
        return NSNotFound;
    }
    else
    {
        BOOL stop = NO;
        for (NSUInteger i = 0; i < range.length; i++)
        {
            NSUInteger idx = range.location + i;
            if (block(idx, &stop))
            {
                return idx;
            }
            if (stop)
            {
                break;
            }
        }
        return NSNotFound;
    }
}

static NSUInteger __NSEnumerateIndexMultipleIndexRangesWithNonZeroOptions(NSIndexSet *self, NSRange *range, NSEnumerationOptions options, IndexTest block)
{
    if (!(options & NSEnumerationConcurrent))
    {
        BOOL stop = NO;
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = rangeCount; r > 0 && !stop; r--)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r - 1], range, &iRange);
                if (cmp == 2) continue;
                if (cmp == 0) break;
                for (NSUInteger rem = iRange.length; rem > 0; rem--)
                {
                    NSUInteger idx = iRange.location + rem - 1;
                    if (block(idx, &stop))
                    {
                        return idx;
                    }
                    if (stop)
                    {
                        break;
                    }
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
        return NSNotFound;
    }

    NSUInteger count = range ? [self countOfIndexesInRange:*range] : [self count];
    if (count == 0)
    {
        return NSNotFound;
    }
    NSUInteger stackIdxs[256];
    NSUInteger *indexes = (count <= 256) ? stackIdxs : (count <= SIZE_MAX / sizeof(NSUInteger) ? malloc(count * sizeof(NSUInteger)) : NULL);
    if (indexes == NULL)
    {
        [NSException raise:NSMallocException format:@"Unable to allocate index buffer"];
        return NSNotFound;
    }
    __block NSUInteger found = NSNotFound;
    @try
    {
        NSUInteger actualCount = [self getIndexes:indexes maxCount:count inIndexRange:range];
        __block BOOL stop = NO;
        dispatch_apply(actualCount, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
            if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
            {
                BOOL localStop = NO;
                NSUInteger idx = (options & NSEnumerationReverse) ? indexes[actualCount - 1 - iter] : indexes[iter];
                if (block(idx, &localStop))
                {
                    NSUInteger expected = NSNotFound;
                    __atomic_compare_exchange_n(&found, &expected, idx, false, __ATOMIC_RELEASE, __ATOMIC_RELAXED);
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
                else if (localStop)
                {
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
            }
        });
    }
    @finally
    {
        if (indexes != stackIdxs)
        {
            free(indexes);
        }
    }
    return __atomic_load_n(&found, __ATOMIC_ACQUIRE);
}
#endif /* __BLOCKS__ */


#if __BLOCKS__
- (NSUInteger)indexPassingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    return [self indexWithOptions:0 passingTest:predicate];
}
#endif /* __BLOCKS__ */


#if __BLOCKS__
- (NSUInteger)indexInRange:(NSRange)range options:(NSEnumerationOptions)options passingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    if (predicate == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return NSNotFound;
    }
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    if (HAS_SINGLE_RANGE(self))
    {
        NSRange intersectRange;
        if (_nsIndexSetClippedRange(SINGLE_RANGE(self), &range, &intersectRange) != 1)
        {
            return NSNotFound;
        }
        return __NSEnumerateIndexSingleIndexRange(intersectRange, options, predicate);
    }
    else if (options != 0)
    {
        return __NSEnumerateIndexMultipleIndexRangesWithNonZeroOptions(self, &range, options, predicate);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r], &range, &iRange);
                if (cmp == 0)
                {
                    continue;
                }
                if (cmp == 2)
                {
                    break;
                }
                for (NSUInteger i = 0; i < iRange.length; i++)
                {
                    NSUInteger idx = iRange.location + i;
                    if (predicate(idx, &stop))
                    {
                        return idx;
                    }
                    if (stop)
                    {
                        return NSNotFound;
                    }
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
        return NSNotFound;
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (NSUInteger)indexWithOptions:(NSEnumerationOptions)options passingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    if (predicate == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return NSNotFound;
    }
    if (IS_EMPTY(self))
    {
        return NSNotFound;
    }
    if (HAS_SINGLE_RANGE(self))
    {
        return __NSEnumerateIndexSingleIndexRange(SINGLE_RANGE(self), options, predicate);
    }
    else if (options != 0)
    {
        return __NSEnumerateIndexMultipleIndexRangesWithNonZeroOptions(self, nil, options, predicate);
    }
    else // multiple ranges, zero options
    {
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange *ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
        @try
        {
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                for (NSUInteger i = 0; i < ranges[r].length; i++)
                {
                    NSUInteger idx = ranges[r].location + i;
                    if (predicate(idx, &stop))
                    {
                        return idx;
                    }
                    if (stop)
                    {
                        return NSNotFound;
                    }
                }
            }
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
        }
        return NSNotFound;
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
static NSIndexSet *__NSEnumerateIndexesSingleIndexRange(NSRange range, NSEnumerationOptions options, IndexTest block)
{
    __block NSMutableIndexSet *indexSet = [[NSIndexSet indexSet] mutableCopy];
    volatile BOOL finished = NO;
    @try
    {
        if (options & NSEnumerationConcurrent)
        {
            __block BOOL stop = NO;
            dispatch_apply(range.length, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
                if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
                {
                    BOOL localStop = NO;
                    NSUInteger idx = (options & NSEnumerationReverse) ? (range.location + range.length - 1 - iter) : (range.location + iter);
                    if (block(idx, &localStop))
                    {
                        @synchronized (indexSet)
                        {
                            [indexSet addIndex:idx];
                        }
                    }
                    if (localStop)
                    {
                        __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                    }
                }
            });
        }
        else if (options & NSEnumerationReverse)
        {
            BOOL stop = NO;
            for (NSUInteger remaining = range.length; remaining > 0; remaining--)
            {
                NSUInteger i = range.location + remaining - 1;
                if (block(i, &stop))
                {
                    [indexSet addIndex:i];
                }
                if (stop)
                {
                    break;
                }
            }
        }
        else
        {
            BOOL stop = NO;
            for (NSUInteger i = 0; i < range.length; i++)
            {
                NSUInteger idx = range.location + i;
                if (block(idx, &stop))
                {
                    [indexSet addIndex:idx];
                }
                if (stop)
                {
                    break;
                }
            }
        }
        finished = YES;
    }
    @finally
    {
        if (!finished)
        {
            [indexSet release];
        }
    }
    return [indexSet autorelease];
}

static NSIndexSet *__NSEnumerateIndexesMultipleIndexRangesWithNonZeroOptions(NSIndexSet *self, NSRange *range, NSEnumerationOptions options, IndexTest block)
{
    if (!(options & NSEnumerationConcurrent))
    {
        NSMutableIndexSet *indexSet = [[NSIndexSet indexSet] mutableCopy];
        volatile BOOL finished = NO;
        BOOL stop = NO;
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange * volatile ranges = NULL;
        @try
        {
            ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
            for (NSUInteger r = rangeCount; r > 0 && !stop; r--)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r - 1], range, &iRange);
                if (cmp == 2) continue;
                if (cmp == 0) break;
                for (NSUInteger rem = iRange.length; rem > 0; rem--)
                {
                    NSUInteger idx = iRange.location + rem - 1;
                    if (block(idx, &stop))
                    {
                        [indexSet addIndex:idx];
                    }
                    if (stop)
                    {
                        break;
                    }
                }
            }
            finished = YES;
        }
        @finally
        {
            if (ranges != NULL && ranges != stackRanges)
            {
                free(ranges);
            }
            if (!finished)
            {
                [indexSet release];
            }
        }
        return [indexSet autorelease];
    }

    NSUInteger count = range ? [self countOfIndexesInRange:*range] : [self count];
    if (count == 0)
    {
        return [NSIndexSet indexSet];
    }
    NSUInteger stackIdxs[256];
    NSUInteger *indexes = (count <= 256) ? stackIdxs : (count <= SIZE_MAX / sizeof(NSUInteger) ? malloc(count * sizeof(NSUInteger)) : NULL);
    if (indexes == NULL)
    {
        [NSException raise:NSMallocException format:@"Unable to allocate index buffer"];
        return nil;
    }
    __block NSMutableIndexSet *indexSet = [[NSIndexSet indexSet] mutableCopy];
    volatile BOOL finished = NO;
    @try
    {
        NSUInteger actualCount = [self getIndexes:indexes maxCount:count inIndexRange:range];
        __block BOOL stop = NO;
        dispatch_apply(actualCount, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t iter){
            if (!__atomic_load_n(&stop, __ATOMIC_RELAXED))
            {
                BOOL localStop = NO;
                NSUInteger idx = (options & NSEnumerationReverse) ? indexes[actualCount - 1 - iter] : indexes[iter];
                if (block(idx, &localStop))
                {
                    @synchronized (indexSet)
                    {
                        [indexSet addIndex:idx];
                    }
                }
                if (localStop)
                {
                    __atomic_store_n(&stop, YES, __ATOMIC_RELAXED);
                }
            }
        });
        finished = YES;
    }
    @finally
    {
        if (indexes != stackIdxs)
        {
            free(indexes);
        }
        if (!finished)
        {
            [indexSet release];
        }
    }
    return [indexSet autorelease];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (NSIndexSet *)indexesPassingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    return [self indexesWithOptions:0 passingTest:predicate];
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (NSIndexSet *)indexesInRange:(NSRange)range options:(NSEnumerationOptions)options passingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    if (predicate == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return nil;
    }
    
    if (IS_EMPTY(self))
    {
        return [NSIndexSet indexSet];
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSRange intersectRange;
        if (_nsIndexSetClippedRange(SINGLE_RANGE(self), &range, &intersectRange) != 1)
        {
            return [NSIndexSet indexSet];
        }
        return __NSEnumerateIndexesSingleIndexRange(intersectRange, options, predicate);
    }
    else if (options != 0)
    {
        return __NSEnumerateIndexesMultipleIndexRangesWithNonZeroOptions(self, &range, options, predicate);
    }
    else // multiple ranges, zero options
    {
        NSMutableIndexSet *indexSet = [[NSIndexSet indexSet] mutableCopy];
        volatile BOOL finished = NO;
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange * volatile ranges = stackRanges;
        @try
        {
            ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
            for (NSUInteger r = 0; r < rangeCount; r++)
            {
                NSRange iRange;
                NSUInteger cmp = _nsIndexSetClippedRange(ranges[r], &range, &iRange);
                if (cmp == 0)
                {
                    continue;
                }
                if (cmp == 2)
                {
                    break;
                }
                for (NSUInteger i = 0; i < iRange.length; i++)
                {
                    NSUInteger idx = iRange.location + i;
                    if (predicate(idx, &stop))
                    {
                        [indexSet addIndex:idx];
                    }
                    if (stop)
                    {
                        break;
                    }
                }
                if (stop)
                {
                    break;
                }
            }
            finished = YES;
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
            if (!finished)
            {
                [indexSet release];
            }
        }
        return [indexSet autorelease];
    }
}
#endif /* __BLOCKS__ */

#if __BLOCKS__
- (NSIndexSet *)indexesWithOptions:(NSEnumerationOptions)options passingTest:(BOOL (^)(NSUInteger idx, BOOL *stop))predicate
{
    if (predicate == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"block is nil"];
        return nil;
    }
    if (IS_EMPTY(self))
    {
        return [NSIndexSet indexSet];
    }
    
    if (HAS_SINGLE_RANGE(self))
    {
        return __NSEnumerateIndexesSingleIndexRange(SINGLE_RANGE(self), options, predicate);
    }
    else if (options != 0)
    {
        return __NSEnumerateIndexesMultipleIndexRangesWithNonZeroOptions(self, nil, options, predicate);
    }
    else // multiple ranges, zero options
    {
        NSMutableIndexSet *indexSet = [[NSIndexSet indexSet] mutableCopy];
        volatile BOOL finished = NO;
        BOOL stop = NO;
        // a copy: the block may change the set
        NSRange stackRanges[64];
        NSUInteger rangeCount = 0;
        NSRange * volatile ranges = stackRanges;
        @try
        {
            ranges = _nsIndexSetCopyRanges(self, stackRanges, 64, &rangeCount);
            for (NSUInteger r = 0; r < rangeCount && !stop; r++)
            {
                for (NSUInteger i = 0; i < ranges[r].length; i++)
                {
                    NSUInteger idx = ranges[r].location + i;
                    if (predicate(idx, &stop))
                    {
                        [indexSet addIndex:idx];
                    }
                    if (stop)
                    {
                        break;
                    }
                }
            }
            finished = YES;
        }
        @finally
        {
            if (ranges != stackRanges)
            {
                free(ranges);
            }
            if (!finished)
            {
                [indexSet release];
            }
        }
        return [indexSet autorelease];
    }
}
#endif /* __BLOCKS__ */

- (RangeList *)_pointerToRangeBeforeOrContainingIndex:(NSUInteger)index
{
    RangeList *ptr = MULTIPLE_RANGE_DATA(self);
    if (ptr == NULL)
    {
        return NULL;
    }
    
    if (ptr->range.location > index)
    {
        return NULL; // insert at beginning
    }
    while (ptr->next && ptr->next->range.location <= index)
    {
        ptr = ptr->next;
    }
    return ptr;
}

// Ranges must stay disjoint and non-adjacent, with one range kept inline:
// -isEqualToIndexSet: compares the range structure.
- (void)_normalizeRanges
{
    if (HAS_SINGLE_RANGE(self) || MULTIPLE_RANGE_DATA(self) == NULL)
    {
        return;
    }
    CLEAR_CACHE(self);
    RangeList *ptr = MULTIPLE_RANGE_DATA(self);
    while (ptr->next != NULL)
    {
        RangeList *next = ptr->next;
        if (NSMaxRange(ptr->range) < next->range.location)
        {
            ptr = next;
            continue;
        }
        NSUInteger start = MIN(ptr->range.location, next->range.location);
        NSUInteger end = MAX(NSMaxRange(ptr->range), NSMaxRange(next->range));
        ptr->range = NSMakeRange(start, end - start);
        DL_DELETE(MULTIPLE_RANGE_DATA(self), next);
        free(next);
    }
    ptr = MULTIPLE_RANGE_DATA(self);
    if (ptr->next == NULL)
    {
        NSRange only = ptr->range;
        SET_HAS_SINGLE_RANGE(self, YES);
        SET_EMPTY(self, NO);
        SET_SINGLE_RANGE(self, only);
        free(ptr);
    }
}

- (void)_mergeOverlappingRangesStartingAtIndex:(RangeList *)ptr
{
    if (ptr == NULL)
    {
        return;
    }
    NSUInteger start = ptr->range.location;
    while (YES)
    {
        RangeList *next = ptr->next;
        if (next)
        {
            NSUInteger endAnd1 = start + ptr->range.length;
            NSUInteger nextStart = next->range.location;
            if (endAnd1 >= nextStart)
            {
                NSUInteger nextEndAnd1 = nextStart + next->range.length;
                DL_DELETE(MULTIPLE_RANGE_DATA(self), next);
                ptr->range.length = MAX(endAnd1, nextEndAnd1) - start;
                free(next);
                continue;
            }
        }
        break;
    }
    if (MULTIPLE_RANGE_DATA(self)->next == NULL)
    {
        CLEAR_CACHE(self);
        SET_HAS_SINGLE_RANGE(self, YES);
        SET_EMPTY(self, NO);
        SET_SINGLE_RANGE(self, ptr->range);
        free(ptr);
    }
}

- (void)_setContentToContentFromIndexSet:(NSIndexSet *)other
{
    if ([other _isEmpty])
    {
        return;
    }
    
    SET_EMPTY(self, NO);
    
    if ([other _hasSingleRange])
    {
        SET_HAS_SINGLE_RANGE(self, YES);
        SET_SINGLE_RANGE(self, [other _singleRange]);
        return;
    }

    for (RangeList *ptr = [other _multipleRangeData]; ptr != NULL; ptr = ptr->next)
    {
        RangeList *to = (RangeList *)malloc(sizeof(RangeList));
        to->range = ptr->range;
        DL_APPEND(MULTIPLE_RANGE_DATA(self), to);
    }
}

@end

@implementation NSMutableIndexSet

- (void)addIndexes:(NSIndexSet *)indexSet
{
    if (indexSet == nil || indexSet == self || [indexSet _isEmpty])
    {
        return;
    }
    if ([indexSet _hasSingleRange])
    {
        [self addIndexesInRange:[indexSet _singleRange]];
    }
    else
    {
        for (RangeList *ptr = [indexSet _multipleRangeData]; ptr != NULL; ptr = ptr->next)
        {
            [self addIndexesInRange:ptr->range];
        }
    }
}

- (void)removeIndexes:(NSIndexSet *)indexSet
{
    if (indexSet == nil || [indexSet _isEmpty])
    {
        return;
    }
    if (indexSet == self)
    {
        [self removeAllIndexes];
        return;
    }
    if ([indexSet _hasSingleRange])
    {
        [self removeIndexesInRange:[indexSet _singleRange]];
    }
    else
    {
        for (RangeList *ptr = [indexSet _multipleRangeData]; ptr != NULL; ptr = ptr->next)
        {
            [self removeIndexesInRange:ptr->range];
        }
    }
}

- (void)removeAllIndexes
{
    if (!IS_EMPTY(self) && !HAS_SINGLE_RANGE(self))
    {
        RangeList *ptr = NULL;
        RangeList *tmp = NULL;
        
        DL_FOREACH_SAFE(MULTIPLE_RANGE_DATA(self), ptr, tmp)
        {
            free(ptr);
        }
    }

    CLEAR_RANGES(self);
}

- (void)addIndex:(NSUInteger)value
{
    [self addIndexesInRange:NSMakeRange(value, 1)];
}

- (void)removeIndex:(NSUInteger)value
{
    [self removeIndexesInRange:NSMakeRange(value, 1)];
}

- (void)addIndexesInRange:(NSRange)range
{
    addIndexesInRange(self, range);
}

- (void)removeIndexesInRange:(NSRange)range
{
    if (range.length == 0 || [self _isEmpty])
    {
        return;
    }
    
    NSUInteger start = range.location;
    NSUInteger end = (range.length - 1 > NSUIntegerMax - start) ? NSUIntegerMax : start + (range.length - 1);
    
    if (HAS_SINGLE_RANGE(self))
    {
        NSUInteger rangeStart = SINGLE_RANGE(self).location;
        NSUInteger rangeEnd = rangeStart + (SINGLE_RANGE(self).length - 1);
        if (end < rangeStart || start > rangeEnd)
        {
            return;
        }
        
        if (start <= rangeStart && (end >= rangeEnd))  // remove everything
        {
            CLEAR_RANGES(self);
            return;
        }
        else if (start <= rangeStart)
        {
            SET_SINGLE_RANGE(self, NSMakeRange(end + 1, rangeEnd - end));
            return;
        }
        else if (end >= rangeEnd)
        {
            SET_SINGLE_RANGE(self, NSMakeRange(SINGLE_RANGE(self).location, start - rangeStart));
            return;
        }
        else // Need to split
        {
            SET_HAS_SINGLE_RANGE(self, NO);
            SET_EMPTY(self, NO);
            // set the cache to NULL so that it does not have junk data from the union
            RESET_CACHE(self);
            
            RangeList *first = (RangeList *)malloc(sizeof(RangeList));
            first->range.location = rangeStart;
            first->range.length = start - rangeStart;
            
            RangeList *second = (RangeList *)malloc(sizeof(RangeList));
            second->range.location = end + 1;
            second->range.length = rangeEnd - end;
            
            MULTIPLE_RANGE_DATA(self) = NULL;
            DL_APPEND(MULTIPLE_RANGE_DATA(self), first);
            DL_APPEND(MULTIPLE_RANGE_DATA(self), second);
            return;
        }
    }
    else
    {
        CLEAR_CACHE(self);
        
        RangeList *tmp;
        RangeList *ptr = [self _pointerToRangeBeforeOrContainingIndex:start];
        if (ptr == NULL)
        {
            ptr = MULTIPLE_RANGE_DATA(self); // start at beginning
        }
        
        DL_FOREACH_SAFE(ptr, ptr, tmp)
        {
            NSUInteger rangeStart = ptr->range.location;
            NSUInteger rangeEnd = rangeStart + ptr->range.length - 1;
            if (start > rangeEnd)
            {
                continue;
            }
            else if (start <= rangeStart && (end >= rangeEnd)) // remove whole range
            {
                DL_DELETE(MULTIPLE_RANGE_DATA(self), ptr);
                free(ptr);
                continue;
            }
            else if (rangeStart > end) // passed relevant ranges
            {
                break;
            }
            else if (start <= rangeStart)
            {
                ptr->range.location = end + 1;
                ptr->range.length = rangeEnd - end;
                break;  // Cannot be any more relevant ranges
            }
            else if (end >= rangeEnd)
            {
                ptr->range.length = start - rangeStart;
                continue;
            }
            else // Need to split
            {
                ptr->range.length = start - rangeStart;
                
                RangeList *second = (RangeList *)malloc(sizeof(RangeList));
                second->range.location = end + 1;
                second->range.length = rangeEnd - end;
                
                // DL_INSERT puts the new node in front of the given one; the higher piece follows ptr.
                RangeList *following = ptr->next;
                DL_INSERT(MULTIPLE_RANGE_DATA(self), following, second);
                break;
            }
        }
        
        if (MULTIPLE_RANGE_DATA(self) == NULL)
        {
            CLEAR_RANGES(self);
            return;
        }

        [self _mergeOverlappingRangesStartingAtIndex:(ptr != NULL && ptr != MULTIPLE_RANGE_DATA(self)) ? ptr->prev : MULTIPLE_RANGE_DATA(self)];
    }
}

- (void)shiftIndexesStartingAtIndex:(NSUInteger)index by:(NSInteger)delta
{
    if (IS_EMPTY(self) || delta == 0)
    {
        return;
    }

    if (delta > 0)
    {
        NSUInteger udelta = (NSUInteger)delta;
        NSUInteger last = [self lastIndex];
        if (last < index)
        {
            return;
        }
        if (last >= NSNotFound || udelta > (NSNotFound - 1) - last)
        {
            [NSException raise:NSRangeException format:@"shift would push range past NSNotFound - 1"];
            return;
        }

        if (HAS_SINGLE_RANGE(self))
        {
            NSRange cur = SINGLE_RANGE(self);
            if (index <= cur.location)
            {
                SET_SINGLE_RANGE(self, NSMakeRange(cur.location + udelta, cur.length));
                return;
            }
            RangeList *firstRange = (RangeList *)malloc(sizeof(RangeList));
            RangeList *secondRange = (RangeList *)malloc(sizeof(RangeList));
            if (firstRange == NULL || secondRange == NULL)
            {
                free(firstRange);
                free(secondRange);
                [NSException raise:NSMallocException format:@"Unable to allocate range node"];
                return;
            }
            SET_HAS_SINGLE_RANGE(self, NO);
            MULTIPLE_RANGE_DATA(self) = NULL;
            RESET_CACHE(self);
            firstRange->range = NSMakeRange(cur.location, index - cur.location);
            secondRange->range = NSMakeRange(index + udelta, (cur.location + cur.length) - index);
            DL_APPEND(MULTIPLE_RANGE_DATA(self), firstRange);
            DL_APPEND(MULTIPLE_RANGE_DATA(self), secondRange);
            return;
        }

        CLEAR_CACHE(self);
        RangeList *ptr = [self _pointerToRangeBeforeOrContainingIndex:index];
        if (ptr == NULL)
        {
            ptr = MULTIPLE_RANGE_DATA(self);
        }
        if (ptr != NULL && index > ptr->range.location && index - ptr->range.location < ptr->range.length)
        {
            RangeList *second = (RangeList *)malloc(sizeof(RangeList));
            if (second == NULL)
            {
                [NSException raise:NSMallocException format:@"Unable to allocate range node"];
                return;
            }
            second->range = NSMakeRange(index, (ptr->range.location + ptr->range.length) - index);
            ptr->range.length = index - ptr->range.location;
            RangeList *following = ptr->next;
            DL_INSERT(MULTIPLE_RANGE_DATA(self), following, second);
            ptr = second;
        }
        for (; ptr != NULL; ptr = ptr->next)
        {
            if (ptr->range.location >= index)
            {
                ptr->range.location += udelta;
            }
        }
        return;
    }

    // Delete overwritten gap [max(0, index - |delta|), max(index, |delta|)) then shift surviving >= delEnd left.
    NSUInteger negDelta = (NSUInteger)(-(delta + 1)) + (NSUInteger)1;
    NSUInteger delStart = (index > negDelta) ? (index - negDelta) : 0;
    NSUInteger delEnd = (negDelta > index) ? negDelta : index;
    if (delEnd > delStart)
    {
        [self removeIndexesInRange:NSMakeRange(delStart, delEnd - delStart)];
    }
    if (IS_EMPTY(self))
    {
        return;
    }
    if (HAS_SINGLE_RANGE(self))
    {
        NSRange cur = SINGLE_RANGE(self);
        if (cur.location >= delEnd)
        {
            SET_SINGLE_RANGE(self, NSMakeRange(cur.location - negDelta, cur.length));
        }
        return;
    }

    CLEAR_CACHE(self);
    for (RangeList *ptr = MULTIPLE_RANGE_DATA(self); ptr != NULL; ptr = ptr->next)
    {
        if (ptr->range.location >= delEnd)
        {
            ptr->range.location -= negDelta;
        }
    }
    [self _normalizeRanges];
}

@end
