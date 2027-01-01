//
//  NSSortDescriptor.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSSortDescriptor.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSException.h>
#import <Foundation/NSIndexSet.h>
#import <Foundation/NSKeyValueCoding.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>

@interface NSSet (Internal)
- (void)getObjects:(id *)objects count:(NSUInteger)count;
@end

CF_EXPORT void CFMergeSortArray(void *list, CFIndex count, CFIndex elementSize, CFComparatorFunction comparator, void *context);

enum {
    NSSortDescriptorDescending = 0x0,
    NSSortDescriptorAscending = 0x1,
    NSSortDescriptorComparator = 0x2,
};

@implementation NSSortDescriptor

+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending
{
    return [[[self alloc] initWithKey:key ascending:ascending] autorelease];
}

+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector
{
    return [[[self alloc] initWithKey:key ascending:ascending selector:selector] autorelease];
}

#if __BLOCKS__
+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator
{
    return [[[self alloc] initWithKey:key ascending:ascending comparator:comparator] autorelease];
}
#endif /* __BLOCKS__ */

- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending
{
    return [self initWithKey:key ascending:ascending selector:NULL];
}

/*!
 Replicated behavior:
 @note  When key is nil, it will specify that it should compare the objects and not the keys
 @note  If selector is NULL, it will fall back to @selector(compare:)
 */
- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector
{
    // key = nil is "valid"...?
    self = [super init];
    if (self)
    {
        _key = [key copy];
        if (selector == NULL)
        {
            _selector = @selector(compare:);
        }
        else
        {
            _selector = selector;
        }
        _sortDescriptorFlags = ascending ? NSSortDescriptorAscending : NSSortDescriptorDescending;
    }
    return self;
}

/*!
 Replicated behavior:
 @note  When key is nil, it will specify that it should compare the objects and not the keys
 */
#if __BLOCKS__
- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator
{
    self = [super init];
    if (self)
    {
        if (comparator == nil)
        {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"comparator must not be nil"];
            return nil;
        }
        _key = [key copy];
        _selector = NULL;
        _selectorOrBlock = [comparator copy];
        _sortDescriptorFlags = (ascending ? NSSortDescriptorAscending : NSSortDescriptorDescending) | NSSortDescriptorComparator;
    }
    return self;
}
#endif /* __BLOCKS__ */

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithCoder:(NSCoder *)aDecoder
{
    if (![aDecoder allowsKeyedCoding])
    {
        // Sequence read by the older non-keyed archives (as found in old
        // nibs holding array controllers): the key, the ascending flag, then
        // the selector name. It does not depend on the class version.
        NSString *nonKeyedKey = [[aDecoder decodeObject] retain];
        char nonKeyedAscending = 0;
        [aDecoder decodeValuesOfObjCTypes:"c", &nonKeyedAscending];
        NSString *nonKeyedSelectorName = [aDecoder decodeObject];
        SEL nonKeyedSelector = [nonKeyedSelectorName isKindOfClass:[NSString class]] ? NSSelectorFromString(nonKeyedSelectorName) : NULL;
        self = [self initWithKey:nonKeyedKey ascending:nonKeyedAscending != 0 selector:nonKeyedSelector];
        [nonKeyedKey release];
        return self;
    }
    NSString *key = [aDecoder decodeObjectOfClass:[NSString class] forKey:@"NSKey"];
    NSString *selectorName = [aDecoder decodeObjectOfClass:[NSString class] forKey:@"NSSelector"];
    BOOL ascending = [aDecoder decodeBoolForKey:@"NSAscending"];
    // Archived property-list values (strings, numbers, data) are not checked against the classes
    // passed to -decodeObjectOfClass:forKey:, so their types are checked here.
    if ((key != nil && ![key isKindOfClass:[NSString class]]) ||
        (selectorName != nil && ![selectorName isKindOfClass:[NSString class]]))
    {
        [self release];
        return nil;
    }
    // No selector name decodes as NULL, which initWithKey:ascending:selector: turns into compare:.
    SEL selector = selectorName != nil ? NSSelectorFromString(selectorName) : NULL;
    return [self initWithKey:key ascending:ascending selector:selector];
}

- (void)dealloc
{
#if __BLOCKS__
    if ((_sortDescriptorFlags & NSSortDescriptorComparator)!= 0)
    {
        Block_release(_selectorOrBlock);
    }
#endif /* __BLOCKS__ */
    [_key release];
    [super dealloc];
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    if ((_sortDescriptorFlags & NSSortDescriptorComparator) != 0)
    {
        [NSException raise:NSInvalidArchiveOperationException format:@"NSSortDescriptor using Blocks cannot be encoded."];
    }
    if (![aCoder allowsKeyedCoding])
    {
        [NSException raise:NSInvalidArchiveOperationException format:@"NSSortDescriptor can only be encoded by a keyed archiver."];
    }
    [aCoder encodeObject:_key forKey:@"NSKey"];
    [aCoder encodeBool:(_sortDescriptorFlags & NSSortDescriptorAscending) != 0 forKey:@"NSAscending"];
    [aCoder encodeObject:NSStringFromSelector(_selector) forKey:@"NSSelector"];
    [aCoder encodeBool:NO forKey:@"NSReverseNullOrder"];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSSortDescriptor class]])
    {
        return NO;
    }
    NSSortDescriptor *otherDesc = (NSSortDescriptor *)other;
    if ((![self ascending]) != (![otherDesc ascending]))
    {
        return NO;
    }
    NSString *k1 = [self key];
    NSString *k2 = [otherDesc key];
    if (k1 != k2 && (k1 == nil || k2 == nil || ![k1 isEqualToString:k2]))
    {
        return NO;
    }
    SEL s1 = [self selector];
    SEL s2 = [otherDesc selector];
    if (s1 != NULL || s2 != NULL)
    {
        return s1 != NULL && s2 != NULL && sel_isEqual(s1, s2);
    }
#if __BLOCKS__
    return [self comparator] == [otherDesc comparator];
#else
    return YES;
#endif
}

- (NSUInteger)hash
{
    NSUInteger h = [[self key] hash] ^ ([self ascending] ? 1UL : 0UL);
    SEL sel = [self selector];
    if (sel != NULL)
    {
        h ^= [NSStringFromSelector(sel) hash];
    }
#if __BLOCKS__
    else
    {
        h ^= (NSUInteger)[self comparator];
    }
#endif
    return h;
}

- (NSString *)key
{
    return _key;
}

- (BOOL)ascending
{
    return (_sortDescriptorFlags & NSSortDescriptorAscending) != 0;
}

- (SEL)selector
{
    return _selector;
}

#if __BLOCKS__
- (NSComparator)comparator
{
    return _selectorOrBlock;
}
#endif /* __BLOCKS__ */

/*!
 Replicated behavior:
 @note  The comparator and selector are invoked wiht obj1, obj2 (in that order
        no matter the ascending/descending state of the sort descriptor.
 */
- (NSComparisonResult)compareObject:(id)obj1 toObject:(id)obj2
{
    SEL selector = [self selector];
    NSString *key = [self key];
    NSComparisonResult result = NSOrderedSame;
    id val1 = obj1;
    if (key != nil)
    {
        val1 = [obj1 valueForKeyPath:key];
    }

    id val2 = obj2;
    if (key != nil)
    {
        val2 = [obj2 valueForKeyPath:key];
    }

    // A comparator block gets NSNull as is; a selector NSNull cannot answer orders it like nil.
    id nullVal = [NSNull null];
    if (selector != NULL && (val1 == nullVal || val2 == nullVal) && ![nullVal respondsToSelector:selector])
    {
        if (val1 == nullVal)
        {
            val1 = nil;
        }
        if (val2 == nullVal)
        {
            val2 = nil;
        }
    }

    BOOL ascending = [self ascending];
    if (val1 == val2) // if it is the same pointer return early
    {
        return NSOrderedSame;
    }
    if (val2 == nil)
    {
        return ascending ? NSOrderedDescending : NSOrderedAscending;
    }
    if (val1 == nil)
    {
        return ascending ? NSOrderedAscending : NSOrderedDescending;
    }

#if __BLOCKS__
    if (selector == NULL)
    {
        NSComparator comp = [self comparator];
        result = comp(val1, val2);
    }
    else
#endif
    {
        Class cls = object_getClass(val1);
        NSComparisonResult (*imp)(id, SEL, id) = (NSComparisonResult (*)(id, SEL, id))class_getMethodImplementation(cls, selector);
        result = imp(val1, selector, val2);
    }
    if (result < 0)
    {
        return ascending ? NSOrderedAscending : NSOrderedDescending;
    }
    if (result > 0)
    {
        return ascending ? NSOrderedDescending : NSOrderedAscending;
    }
    return NSOrderedSame;
}

- (id)reversedSortDescriptor
{
    NSString *key = [self key];
    BOOL ascending = [self ascending];
    SEL selector = [self selector];
    if (selector != NULL)
    {
        return [[[[self class] alloc] initWithKey:key ascending:!ascending selector:selector] autorelease];
    }
#if __BLOCKS__
    return [[[[self class] alloc] initWithKey:key ascending:!ascending comparator:[self comparator]] autorelease];
#else
    return [[[[self class] alloc] initWithKey:key ascending:!ascending selector:NULL] autorelease];
#endif
}

@end

static NSComparisonResult NSSortDescriptorSortComparator(id *obj1, id *obj2, NSArray *descriptors)
{
    NSComparisonResult result = NSOrderedSame;
    for (NSSortDescriptor *desc in descriptors)
    {
        result = [desc compareObject:*obj1 toObject:*obj2];
        if (result != NSOrderedSame)
        {
            break;
        }
    }
    return result;
}

@implementation NSSet (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors
{
    NSUInteger count = [self count];
    if (count == 0)
    {
        return [NSArray array];
    }
    if ([sortDescriptors count] == 0)
    {
        return [self allObjects];
    }
    if (count > SIZE_MAX / sizeof(id))
    {
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return nil;
    }

    NSArray *descriptors = [sortDescriptors copy];
    id *objects = malloc(count * sizeof(id));
    if (objects == NULL)
    {
        [descriptors release];
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return nil;
    }

    NSArray *sorted = nil;
    @try
    {
        [self getObjects:objects count:count];
        CFMergeSortArray(objects, count, sizeof(id), (CFComparatorFunction)&NSSortDescriptorSortComparator, descriptors);
        sorted = [[NSArray alloc] initWithObjects:objects count:count];
    }
    @finally
    {
        free(objects);
        [descriptors release];
    }
    return [sorted autorelease];
}

@end

@implementation NSArray (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors
{
    NSUInteger count = [self count];
    if (count == 0)
    {
        return [NSArray array];
    }
    if (count == 1 || [sortDescriptors count] == 0)
    {
        return [[self copy] autorelease];
    }
    if (count > SIZE_MAX / sizeof(id))
    {
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return nil;
    }

    NSArray *descriptors = [sortDescriptors copy];
    id *objects = malloc(count * sizeof(id));
    if (objects == NULL)
    {
        [descriptors release];
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return nil;
    }

    NSArray *sorted = nil;
    @try
    {
        [self getObjects:objects range:NSMakeRange(0, count)];
        CFMergeSortArray(objects, count, sizeof(id), (CFComparatorFunction)&NSSortDescriptorSortComparator, descriptors);
        sorted = [[NSArray alloc] initWithObjects:objects count:count];
    }
    @finally
    {
        free(objects);
        [descriptors release];
    }
    return [sorted autorelease];
}

@end

@implementation NSMutableArray (NSSortDescriptorSorting)

- (void)sortUsingDescriptors:(NSArray *)sortDescriptors
{
    NSUInteger count = [self count];
    if (count <= 1 || [sortDescriptors count] == 0)
    {
        return;
    }
    if (count > SIZE_MAX / sizeof(id))
    {
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return;
    }

    NSArray *descriptors = [sortDescriptors copy];
    id *objects = malloc(count * sizeof(id));
    if (objects == NULL)
    {
        [descriptors release];
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return;
    }

    NSArray *sorted = nil;
    @try
    {
        [self getObjects:objects range:NSMakeRange(0, count)];
        CFMergeSortArray(objects, count, sizeof(id), (CFComparatorFunction)&NSSortDescriptorSortComparator, descriptors);
        sorted = [[NSArray alloc] initWithObjects:objects count:count];
    }
    @finally
    {
        free(objects);
        [descriptors release];
    }

    @try
    {
        [self setArray:sorted];
    }
    @finally
    {
        [sorted release];
    }
}

@end

@implementation NSOrderedSet (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors
{
    return [[self array] sortedArrayUsingDescriptors:sortDescriptors];
}

@end

@implementation NSMutableOrderedSet (NSSortDescriptorSorting)

- (void)sortUsingDescriptors:(NSArray *)sortDescriptors
{
    NSUInteger count = [self count];
    if (count <= 1 || [sortDescriptors count] == 0)
    {
        return;
    }
    if (count > SIZE_MAX / sizeof(id))
    {
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return;
    }

    NSArray *descriptors = [sortDescriptors copy];
    id *objects = malloc(count * sizeof(id));
    if (objects == NULL)
    {
        [descriptors release];
        [NSException raise:NSMallocException format:@"Unable to allocate buffer for sorting"];
        return;
    }

    NSArray *sorted = nil;
    @try
    {
        [self getObjects:objects range:NSMakeRange(0, count)];
        CFMergeSortArray(objects, count, sizeof(id), (CFComparatorFunction)&NSSortDescriptorSortComparator, descriptors);
        sorted = [[NSArray alloc] initWithObjects:objects count:count];
    }
    @finally
    {
        free(objects);
        [descriptors release];
    }

    @try
    {
        NSIndexSet *indexes = [[NSIndexSet alloc] initWithIndexesInRange:NSMakeRange(0, count)];
        @try
        {
            [self replaceObjectsAtIndexes:indexes withObjects:sorted];
        }
        @finally
        {
            [indexes release];
        }
    }
    @finally
    {
        [sorted release];
    }
}

@end
