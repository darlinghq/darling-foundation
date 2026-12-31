//
//  NSAggregateExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import <Foundation/NSDictionary.h>
#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSOrderedSet.h>

#import "NSObjectInternal.h"
#import "_NSPredicateUtilities.h"

@implementation NSAggregateExpression

static NSString * const NSCollectionKey = @"NSCollection";

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)dealloc
{
    [_collection release];
    [super dealloc];
}

- (id)initWithCollection:(id)collection
{
    if (![collection isNSArray__] &&
        ![collection isNSSet__] &&
        ![collection isNSOrderedSet__])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"Collection must be an array, set, or ordered set"];
        return nil;
    }

    self = [super initWithExpressionType:NSAggregateExpressionType];
    if (self != nil)
    {
        @try
        {
            _collection = [collection copy];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }
    }
    return self;
}

- (void)acceptVisitor:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    if ((flags & NSPredicateVisitorVisitExpressions) == 0)
    {
        return;
    }

    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicateExpression:self];
    }

    for (NSExpression *e in _collection)
    {
        [e acceptVisitor:visitor flags:flags];
    }

    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicateExpression:self];
    }
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }

    NSMutableArray *value = [[[NSMutableArray alloc] init] autorelease];

    for (NSExpression *e in _collection)
    {
        id v = [e expressionValueWithObject:object context:context];
        if (v == nil)
        {
            v = [NSNull null];
        }
        [value addObject:v];
    }

    return value;
}

- (NSUInteger)hash
{
    return [_collection hash];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSAggregateExpression self]])
    {
        return NO;
    }
    id otherCollection = [(NSAggregateExpression *)other collection];
    return (_collection == otherCollection) || [_collection isEqual:otherCollection];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithCollection:_collection];
}

- (id)initWithCoder:(NSCoder *)decoder
{
    if (![decoder allowsKeyedCoding])
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"Predicates and expressions can only be coded by keyed archivers"];
        return nil;
    }

    self = [super initWithCoder:decoder];
    if (self != nil)
    {
        if ([self expressionType] != NSAggregateExpressionType)
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad expression type for NSAggregateExpression"];
            return nil;
        }

        NSSet *predicateAllowedClasses = [[_NSPredicateUtilities _extendedExpressionClassesForSecureCoding]
            setByAddingObjectsFromArray:[NSArray arrayWithObjects:[NSSet self], [NSOrderedSet self], nil]];
        NSSet *allowedClasses = _NSPredicateAllowedClasses(decoder, predicateAllowedClasses);

        id collection = nil;
        @try
        {
            collection = [decoder decodeObjectOfClasses:allowedClasses forKey:NSCollectionKey];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }

        if (![collection isNSArray__] &&
            ![collection isNSSet__] &&
            ![collection isNSOrderedSet__])
        {
            Class badClass = [collection class];
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad aggregate collection class %@", badClass];
            return nil;
        }

        @try
        {
            _collection = [collection copy];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }

        for (id elem in _collection)
        {
            if (![elem isKindOfClass:[NSExpression self]])
            {
                Class badElemClass = [elem class];
                [self release];
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded expression class %@", badElemClass];
                return nil;
            }
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (!_NSPredicateKeyedArchiverCheck(coder))
    {
        return;
    }

    [super encodeWithCoder:coder];

    [coder encodeObject:_collection forKey:NSCollectionKey];
}

- (id)collection
{
    return _collection;
}

- (id)constantValue
{
    return _collection;
}

- (NSString *)predicateFormat
{
    if ([_collection isNSArray__] ||
        [_collection isNSDictionary__] ||
        [_collection isNSOrderedSet__] ||
        [_collection isNSSet__])
    {
        return [_NSPredicateUtilities _parserableCollectionDescription:_collection];
    }
    else
    {
        return [_collection description];
    }
}

- (void)allowEvaluation
{
    for (NSExpression *e in _collection)
    {
        [e allowEvaluation];
    }

    [super allowEvaluation];
}

- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateSubstitutionCheck(variables))
    {
        return nil;
    }

    NSMutableArray *newCollection = [NSMutableArray arrayWithCapacity:[_collection count]];

    for (NSExpression *e in _collection)
    {
        NSExpression *sub = [e _expressionWithSubstitutionVariables:variables];
        if (sub != nil)
        {
            [newCollection addObject:sub];
        }
    }

    return [[[[self class] alloc] initWithCollection:newCollection] autorelease];
}

@end
