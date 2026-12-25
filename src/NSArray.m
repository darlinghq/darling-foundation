//
//  NSArray.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSArray.h>
#if defined(__ppc__) /* NSXPCCoder is post-10.5: nothing is such a coder there */
#define NSXPCCoderClass() Nil
#else
#define NSXPCCoderClass() [NSXPCCoder class]
#endif
#import <Foundation/NSNull.h>
#import <Foundation/NSString.h>
#import "NSCoderInternal.h"
#import <Foundation/NSException.h>
#import <Foundation/NSData.h>
#import "NSKeyValueCodingInternal.h"
#import "NSObjectInternal.h"
#import <stdlib.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSPortCoder.h>
#import "NSExternals.h"

CF_EXPORT CFTypeRef _CFPropertyListCreateFromXMLData(CFAllocatorRef allocator, CFDataRef xmlData, CFOptionFlags option, CFStringRef *errorString, Boolean allNewTypes, CFPropertyListFormat *format);

@implementation NSArray (NSArray)

+ (id)newWithContentsOf:(id)pathOrURL immutable:(BOOL)immutable
{
    NSData *xmlData = nil;
    if ([pathOrURL isNSString__])
    {
        xmlData = [[NSData alloc] initWithContentsOfFile:pathOrURL];
    }
    else // it doesnt seem to test if it is a url, just if it is a string
    {
        xmlData = [[NSData alloc] initWithContentsOfURL:pathOrURL];
    }
    CFPropertyListFormat format;
    CFStringRef errorString = NULL;
    id array = (id)_CFPropertyListCreateFromXMLData(kCFAllocatorDefault, (CFDataRef)xmlData, immutable ? kCFPropertyListImmutable : kCFPropertyListMutableContainers, &errorString, true, &format);
    if (errorString != NULL)
    {
        CFRelease(errorString);
    }
    [xmlData release];
    if (![array isNSArray__])
    {
        [array release];
        return nil;
    }
    return array;
}

OBJC_PROTOCOL_IMPL_PUSH
- (id)initWithCoder:(NSCoder *)coder
{
#warning TODO: Fix fault cases to replicate behavior
    NSUInteger count = 0;
    id *objects = NULL;
    if ([coder allowsKeyedCoding])
    {
        if ([coder isKindOfClass:NSXPCCoderClass()] || [coder isKindOfClass: [NSKeyedUnarchiver class]])
        {
            // note: self could be mutable
            return [self initWithArray:[coder _decodeArrayOfObjectsForKey:NS_objects]];
        }
        else
        {
            NSUInteger capacity = 32;
            objects = malloc(capacity * sizeof(id));
            if (objects == NULL)
            {
                [self release];
                [NSException raise:NSMallocException format:@"Could not allocate buffer"];
                return nil;
            }
            while (YES) {
                NSString *key = [NSString stringWithFormat:@"NS.object.%lu", (unsigned long) count];
                id object = [coder decodeObjectForKey:key];
                // NS.object.# being nil signifies the end of the list
                if (object == nil)
                {
                    break;
                }
                count++;
                if (count > capacity)
                {
                    capacity *= 2;
                    id *newObjects = realloc(objects, capacity * sizeof(id));
                    if (newObjects == NULL)
                    {
                        free(objects);
                        [self release];
                        [NSException raise:NSMallocException format:@"Could not allocate buffer"];
                        return nil;
                    }
                    objects = newObjects;
                }
                objects[count - 1] = object;
            }
        }
    }
    else
    {
        [coder decodeValueOfObjCType:@encode(int) at:&count];

        objects = malloc(count * sizeof(id));
        if (objects == NULL)
        {
            [self release];
            [NSException raise:NSMallocException format:@"Could not allocate buffer"];
            return nil;
        }
        for (NSUInteger idx = 0; idx < count; idx++)
        {
            id object = nil;
            [coder decodeValueOfObjCType:@encode(id) at:&object];
            if (object != nil)
            {
                objects[idx] = [object autorelease];
            }
            else
            {
                // fault?
            }
        }
    }
    NSArray *array = nil;
    if (objects != NULL)
    {
        array = [self initWithObjects:objects count:count];
        free(objects);
    }
    return array;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    NSUInteger count = [self count];
    if ([coder allowsKeyedCoding])
    {
        if ([coder class] == [NSKeyedArchiver class] || [coder isKindOfClass: NSXPCCoderClass()])
        {
            [coder _encodeArrayOfObjects:self forKey:NS_objects];
        }
        else
        {
            NSUInteger idx = 0;
            for (id object in self)
            {
                NSString *key = [NSString stringWithFormat:@"NS.object.%lu", (unsigned long) idx++];
                [coder encodeObject:object forKey:key];
            }
        }
    }
    else
    {
        [coder encodeValueOfObjCType:@encode(int) at:&count];
        NSEnumerator *enumerator = [self objectEnumerator];
        id object = [enumerator nextObject];
        while (object != nil)
        {
            [coder encodeBycopyObject:object];
            object = [enumerator nextObject];
        }
    }
}
OBJC_PROTOCOL_IMPL_POP

- (Class)classForCoder
{
    return [NSArray self];
}

@end


@implementation NSArray (NSKeyValueCoding)

- (id)_minForKeyPath:(id)keyPath
{
    return __NSMinOrMaxForKeyPath(keyPath, NSOrderedDescending, [self objectEnumerator]);
}

- (id)_maxForKeyPath:(id)keyPath
{
    return __NSMinOrMaxForKeyPath(keyPath, NSOrderedAscending, [self objectEnumerator]);
}

- (id)_avgForKeyPath:(id)keyPath
{
    NSUInteger count=0;
    NSNumber *val = __NSSumForKeyPath(keyPath, &count, [self objectEnumerator]);
    if (!count)
    {
        return nil;
    }
    return [NSNumber numberWithDouble:[val doubleValue]/count];
}

- (id)_sumForKeyPath:(id)keyPath
{
    return __NSSumForKeyPath(keyPath, nil, [self objectEnumerator]);
}

- (id)_countForKeyPath:(id)keyPath
{
    return [NSNumber numberWithUnsignedInteger:[self count]];
}

- (id)valueForKey:(id)key
{
    if ([key length] > 0 && [key characterAtIndex:0] == '@')
    {
        return [super valueForKey:[key substringFromIndex:1]];
    }

    NSMutableArray *resultArray = [NSMutableArray array];
    NSEnumerator *enumerator = [self objectEnumerator];
    id anObj = nil;
    while ((anObj = [enumerator nextObject]))
    {
        // A nil value is documented to appear as NSNull in the result.
        id value = [anObj valueForKey:key];
        [resultArray addObject:value ?: [NSNull null]];
    }
    return resultArray;
}

- (void)setValue:(id)value forKey:(id)key
{
    for (id member in self)
    {
        [member setValue:value forKey:key];
    }
}

- (id)_unionOfObjectsForKeyPath:(id)keyPath
{
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:[self count]];
    for (id object in self)
    {
        // A nil value is omitted, as on macOS.
        id value = [object valueForKeyPath:keyPath];
        if (value)
            [result addObject:value];
    }
    return [NSArray arrayWithArray:result];
}

- (id)_unionOfArraysForKeyPath:(id)keyPath
{
    NSMutableArray *result = [NSMutableArray array];
    for (id array in self)
    {
        if (![array isKindOfClass:[NSArray class]])
            [NSException raise:NSInvalidArgumentException format:@"argument is not an NSArray"];
        // Mapping the key path over an array stands in NSNull for a nil value, and
        // macOS keeps those placeholders in the union.
        [result addObjectsFromArray:[array valueForKeyPath:keyPath]];
    }
    return [NSArray arrayWithArray:result];
}

- (id)_distinctUnionOfObjectsForKeyPath:(id)keyPath
{
    NSMutableSet *resultSet=[NSMutableSet set];

    id anObj = nil;
    NSEnumerator *enumerator = [self objectEnumerator];
    while ((anObj = [enumerator nextObject]) != NULL)
    {
        id aValue = [anObj valueForKeyPath:keyPath];
        if (aValue)
            [resultSet addObject:aValue];
    }
    return [NSArray arrayWithArray:[resultSet allObjects]];
}

- (id)_distinctUnionOfSetsForKeyPath:(id)keyPath
{
    NSMutableSet *resultSet=[NSMutableSet set];
    NSEnumerator *enumerator = [self objectEnumerator];
    id anObj = nil;
    while ((anObj = [enumerator nextObject]) != NULL)
    {
        if (![anObj isKindOfClass:[NSSet class]])
        {
#warning TODO FIXME what should userInfo be?
            @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"argument is not an NSSet" userInfo:nil];
            return nil;
        }
        NSSet *aSet = [anObj _distinctUnionOfObjectsForKeyPath:keyPath];
        for (id aValue in aSet)
        {
            [resultSet addObject:aValue];
        }
    }
    return [NSArray arrayWithArray:[resultSet allObjects]];
}

- (id)_distinctUnionOfArraysForKeyPath:(id)keyPath
{
    NSMutableSet *resultSet = [NSMutableSet set];
    NSEnumerator *enumerator = [self objectEnumerator];
    id anObj = nil;
    while ((anObj = [enumerator nextObject]))
    {
        if (! ([anObj isKindOfClass:[NSArray class]] || [anObj isKindOfClass:[NSSet class]]) )
        {
#warning TODO FIXME what should userInfo be?
            @throw [NSException exceptionWithName:NSInvalidArgumentException reason:@"argument is not an NSArray or NSSet" userInfo:nil];
            return nil;
        }
        NSSet *aSet = [anObj _distinctUnionOfObjectsForKeyPath:keyPath];
        for (id aValue in aSet)
        {
            [resultSet addObject:aValue];
        }
    }
    return [NSArray arrayWithArray:[resultSet allObjects]];
}

- (id)valueForKeyPath:(id)aKeyPath
{
#warning KVO/KVC locking? ...
    if ([aKeyPath length] == 0 ||
        [aKeyPath characterAtIndex:0] != '@')
    {
        return [super valueForKeyPath:aKeyPath];
    }

    __NSKeyPathComponents components = __NSGetComponentsFromKeyPath(aKeyPath);
    NSString *key = components.key;
    NSString *remainderPath = components.remainderPath;

    // handle @operators

    __NSKVCOperatorType op = __NSKVCOperatorTypeFromKey(key);
    if ((op != NSCountKeyValueOperatorType) && !remainderPath)
    {
#warning TODO FIXME it seems that sometimes userInfo is != self ...
        @throw [NSException exceptionWithName:@"NSUnknownKeyException" reason:[NSString stringWithFormat:@"this class is not key value coding-compliant for the key '%@'", key] userInfo:nil];
        return nil;
    }

    switch (op)
    {
        case NSCountKeyValueOperatorType:
            return [self _countForKeyPath:key];
        case NSMinimumKeyValueOperatorType:
            return [self _minForKeyPath:remainderPath];
        case NSMaximumKeyValueOperatorType:
            return [self _maxForKeyPath:remainderPath];
        case NSAverageKeyValueOperatorType:
            return [self _avgForKeyPath:remainderPath];
        case NSSumKeyValueOperatorType:
            return [self _sumForKeyPath:remainderPath];
        case NSDistinctUnionOfObjectsKeyValueOperatorType:
            return [self _distinctUnionOfObjectsForKeyPath:remainderPath];
        case NSDistinctUnionOfArraysKeyValueOperatorType:
            return [self _distinctUnionOfArraysForKeyPath:remainderPath];
        case NSDistinctUnionOfSetsKeyValueOperatorType:
            return [self _distinctUnionOfSetsForKeyPath:remainderPath];
        case NSUnionOfObjectsKeyValueOperatorType:
            return [self _unionOfObjectsForKeyPath:remainderPath];
        case NSUnionOfArraysKeyValueOperatorType:
            return [self _unionOfArraysForKeyPath:remainderPath];
        default:
            @throw [NSException exceptionWithName:NSInvalidArgumentException reason:[NSString stringWithFormat:@"this class does not implement the '%@' operation", key] userInfo:nil];
            return nil;
    }
}

@end

@implementation NSMutableArray (NSMutableArray)

- (Class)classForCoder
{
    return [NSMutableArray self];
}

@end

@implementation NSArray (NSArrayPortCoding)

- (id) replacementObjectForPortCoder: (NSPortCoder *) portCoder {
    if ([portCoder isByref]) {
        return [super replacementObjectForPortCoder: portCoder];
    }
    return self;
}

@end
