//
//  NSVariableExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import "_NSPredicateUtilities.h"
#import <Foundation/NSDictionary.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSString.h>

static NSString * const NSVariableKey = @"NSVariable";

@implementation NSVariableExpression
+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)dealloc
{
    [_variable release];
    [super dealloc];
}

- (id)initWithObject:(id)object
{
    self = [super initWithExpressionType:NSVariableExpressionType];
    if (self != nil)
    {
        @try
        {
            _variable = [(NSString *)object copy];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithObject:_variable];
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
        if ([self expressionType] != NSVariableExpressionType)
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad expression type for NSVariableExpression"];
            return nil;
        }

        id variable = nil;
        @try
        {
            variable = [decoder decodeObjectOfClass:[NSString self] forKey:NSVariableKey];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }

        if (![variable isKindOfClass:[NSString self]])
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded variable %@", variable];
            return nil;
        }
        _variable = [variable copy];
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
    [coder encodeObject:[self variable] forKey:NSVariableKey];
}

- (NSUInteger)hash
{
    return [_variable hash];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSVariableExpression self]])
    {
        return NO;
    }
    NSString *myVariable = [self variable];
    NSString *otherVariable = [(NSVariableExpression *)other variable];
    return (myVariable == otherVariable) || [myVariable isEqual:otherVariable];
}

- (NSString *)variable
{
    return _variable;
}

- (NSString *)predicateFormat
{
    NSString *variable = [self variable];

    if ([_NSPredicateUtilities _isReservedWordInParser:variable])
    {
        return [NSString stringWithFormat:@"$#%@", variable];
    }
    else
    {
        return [NSString stringWithFormat:@"$%@", variable];
    }
}

- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateSubstitutionCheck(variables))
    {
        return nil;
    }

    NSString *var = [self variable];
    id value = (var != nil) ? [variables objectForKey:var] : nil;

    if (value == nil)
    {
        return self;
    }

    if (![value isKindOfClass:[NSExpression class]])
    {
        return [NSExpression expressionForConstantValue:(value == [NSNull null] ? nil : value)];
    }

    return value;
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }

    NSString *var = [self variable];
    id value = (var != nil) ? [context objectForKey:var] : nil;

    if (value == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Cannot evaluate unbound variable %@", [self variable]];
        return nil;
    }

    if (value == [NSNull null])
    {
        return nil;
    }

    if ([value isKindOfClass:[NSExpression class]])
    {
        return [value expressionValueWithObject:object context:context];
    }

    return value;
}

@end
