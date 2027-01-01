//
//  NSCompoundPredicate.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSCompoundPredicate.h>

#import "NSCompoundPredicateOperator.h"
#import "NSNestedDictionary.h"
#import "NSPredicateInternal.h"
#import "_NSPredicateUtilities.h"

#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSOrderedSet.h>

static NSString * const NSSubpredicatesKey = @"NSSubpredicates";
static NSString * const NSCompoundPredicateTypeKey = @"NSCompoundPredicateType";

@implementation NSCompoundPredicate

+ (BOOL)supportsSecureCoding
{
    return YES;
}

+ (id)_operatorForType:(NSCompoundPredicateType)type
{
    switch ((NSUInteger)type)
    {
        case NSNotPredicateType:
        {
            return [NSCompoundPredicateOperator notPredicateOperator];
        }
        case NSAndPredicateType:
        {
            return [NSCompoundPredicateOperator andPredicateOperator];
        }
        case NSOrPredicateType:
        {
            return [NSCompoundPredicateOperator orPredicateOperator];
        }
        default:
        {
            [NSException raise:NSInternalInconsistencyException format:@"Bad compound predicate type"];
            return nil;
        }
    }
}

+ (NSCompoundPredicate *)andPredicateWithSubpredicates:(NSArray *)subpredicates
{
    return [[[self alloc] initWithType:NSAndPredicateType subpredicates:subpredicates] autorelease];
}

+ (NSCompoundPredicate *)orPredicateWithSubpredicates:(NSArray *)subpredicates
{
    return [[[self alloc] initWithType:NSOrPredicateType subpredicates:subpredicates] autorelease];
}

+ (NSCompoundPredicate *)notPredicateWithSubpredicate:(NSPredicate *)predicate
{
    NSArray *subpredicates = [NSArray arrayWithObject:predicate];
    return [[[self alloc] initWithType:NSNotPredicateType subpredicates:subpredicates] autorelease];
}

- (id)initWithType:(NSCompoundPredicateType)type subpredicates:(NSArray *)subpredicates
{
    switch ((NSUInteger)type)
    {
        case NSNotPredicateType:
            if ([subpredicates count] == 0)
            {
                [self release];
                [NSException raise:NSInvalidArgumentException format:@"Not compound predicate must have at least one subpredicate"];
                return nil;
            }
            break;
        case NSAndPredicateType:
        case NSOrPredicateType:
            break;
        default:
            [self release];
            [NSException raise:NSInternalInconsistencyException format:@"Bad compound predicate type"];
            return nil;
    }

    self = [super init];
    if (self != nil)
    {
        _type = type;
        _subpredicates = [subpredicates copy];
    }
    return self;
}

- (void)dealloc
{
    [_subpredicates release];
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSCompoundPredicateType type = [self compoundPredicateType];
    NSArray *subpredicates = [self subpredicates];

    return [[[self class] allocWithZone:zone] initWithType:type subpredicates:subpredicates];
}

- (id)initWithCoder:(NSCoder *)decoder
{
    if (![decoder allowsKeyedCoding])
    {
        [self release];
        _NSPredicateKeyedArchiverCheck(decoder);
        return nil;
    }

    self = [super initWithCoder:decoder];
    if (self != nil)
    {
        @try
        {
            NSSet *predicateAllowedClasses = [_NSPredicateUtilities _compoundPredicateClassesForSecureCoding];
            NSSet *allowedClasses = _NSPredicateAllowedClasses(decoder, predicateAllowedClasses);

            _type = [decoder decodeIntegerForKey:NSCompoundPredicateTypeKey];
            switch ((NSUInteger)_type)
            {
                case NSNotPredicateType:
                case NSAndPredicateType:
                case NSOrPredicateType:
                    break;
                default:
                    [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad compound predicate type %ld", (long)_type];
            }

            id decoded = [decoder decodeObjectOfClasses:allowedClasses forKey:NSSubpredicatesKey];
            NSArray *normalized = nil;
            if ([decoded isKindOfClass:[NSArray self]])
            {
                normalized = [[NSArray alloc] initWithArray:(NSArray *)decoded];
            }
            else if ([decoded isKindOfClass:[NSOrderedSet self]])
            {
                normalized = [[NSArray alloc] initWithArray:[(NSOrderedSet *)decoded array]];
            }
            else if ([decoded isKindOfClass:[NSSet self]])
            {
                normalized = [[(NSSet *)decoded allObjects] copy];
            }
            else
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad subpredicate collection class %@", decoded];
            }
            _subpredicates = normalized;

            if (_type == NSNotPredicateType && [_subpredicates count] == 0)
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Not compound predicate must have at least one subpredicate"];
            }

            for (id pred in _subpredicates)
            {
                if (![pred isKindOfClass:[NSPredicate self]])
                {
                    [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded predicate %@", pred];
                }
            }
        }
        @catch (id exc)
        {
            [self release];
            @throw;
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

    [coder encodeObject:[self subpredicates] forKey:NSSubpredicatesKey];
    [coder encodeInteger:[self compoundPredicateType] forKey:NSCompoundPredicateTypeKey];
}

- (id)predicateOperator
{
    return [self _predicateOperator];
}

- (NSCompoundPredicateOperator *)_predicateOperator
{
    return [[self class] _operatorForType:[self compoundPredicateType]];
}

- (id)predicateWithSubstitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateSubstitutionCheck(variables))
    {
        return nil;
    }

    NSMutableArray *newSubpredicates = [NSMutableArray array];

    for (NSPredicate *pred in [self subpredicates])
    {
        [newSubpredicates addObject:[pred predicateWithSubstitutionVariables:variables]];
    }

    return [[[[self class] alloc] initWithType:[self compoundPredicateType] subpredicates:newSubpredicates] autorelease];
}

- (void)acceptVisitor:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicate:self];
        [self _acceptSubpredicates:visitor flags:flags];
    }
    else
    {
        [self _acceptSubpredicates:visitor flags:flags];
        [visitor visitPredicate:self];
    }
}

- (void)_acceptSubpredicates:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    for (NSPredicate *pred in [self subpredicates])
    {
        [pred acceptVisitor:visitor flags:flags];
    }
}

- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateEvaluationCheck(self))
    {
        return NO;
    }

    NSCompoundPredicateOperator *op = [self _predicateOperator];
    if (op == nil)
    {
        return NO;
    }

    NSArray *subpredicates = [self subpredicates];
    if (subpredicates == nil)
    {
        return NO;
    }

    _NSNestedDictionary *ownedNested = nil;
    _NSNestedDictionary *nestedDict;
    if (variables == nil || [variables isKindOfClass:[_NSNestedDictionary class]])
    {
        nestedDict = (_NSNestedDictionary *)variables;
    }
    else
    {
        ownedNested = [[_NSNestedDictionary alloc] initWithBindings:variables];
        nestedDict = ownedNested;
    }

    BOOL evaluation = NO;
    @try
    {
        evaluation = [op evaluatePredicates:subpredicates withObject:object substitutionVariables:nestedDict];
    }
    @finally
    {
        [ownedNested release];
    }

    return evaluation;
}

- (NSUInteger)hash
{
    return [[self subpredicates] hash] ^ (NSUInteger)[self compoundPredicateType];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSCompoundPredicate self]])
    {
        return NO;
    }
    if ([self compoundPredicateType] != [other compoundPredicateType])
    {
        return NO;
    }
    if (![[self subpredicates] isEqual:[other subpredicates]])
    {
        return NO;
    }
    return YES;
}

- (NSString *)predicateFormat
{
    NSUInteger count = [[self subpredicates] count];
    NSCompoundPredicateType type = [self compoundPredicateType];

    if (count == 0)
    {
        switch (type)
        {
            case NSNotPredicateType:
                [NSException raise:NSInternalInconsistencyException format:@"Not predicate must have exactly one subpredicate"];
                return nil;
            case NSAndPredicateType:
                return [[NSTruePredicate defaultInstance] predicateFormat];
            case NSOrPredicateType:
                return [[NSFalsePredicate defaultInstance] predicateFormat];
        }
    }

    NSArray *subpredicates = [self subpredicates];

    if (count == 1)
    {
        NSPredicate *subpredicate = [subpredicates objectAtIndex:0];
        switch (type)
        {
            case NSNotPredicateType:
                return [NSString stringWithFormat:@"%@ %@", [[self _predicateOperator] description], [self _subpredicateDescription:subpredicate]];
            case NSAndPredicateType:
            case NSOrPredicateType:
                return [subpredicate predicateFormat];
        }
    }

    NSString *op = [NSString stringWithFormat:@" %@ ", [[self _predicateOperator] description]];

    NSMutableString *desc = [NSMutableString stringWithString:[self _subpredicateDescription:[subpredicates objectAtIndex:0]]];

    for (NSUInteger idx = 1; idx < count; idx++)
    {
        [desc appendString:op];
        [desc appendString:[self _subpredicateDescription:[subpredicates objectAtIndex:idx]]];
    }

    return desc;
}

- (NSString *)_subpredicateDescription:(NSPredicate *)subpredicate
{
    NSString *subpredicateDesc = [subpredicate description];

    if ([subpredicate isKindOfClass:[NSCompoundPredicate class]])
    {
        return [NSString stringWithFormat:@"(%@)", subpredicateDesc];
    }
    else
    {
        return subpredicateDesc;
    }
}

- (NSArray *)subpredicates
{
    return _subpredicates;
}

- (NSCompoundPredicateType)compoundPredicateType
{
    return _type;
}

- (void)allowEvaluation
{
    for (NSPredicate *pred in _subpredicates)
    {
        [pred allowEvaluation];
    }

    [super allowEvaluation];
}

@end
