//
//  NSKeyPathSpecifierExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import <Foundation/NSKeyedArchiver.h>
#import "_NSPredicateUtilities.h"

@implementation NSKeyPathSpecifierExpression

static NSString * const NSKeyPathKey = @"NSKeyPath";

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithObject:(id)keyPath
{
    self = [super initWithExpressionType:NSKeyPathSpecifierExpressionType];
    if (self != nil)
    {
        @try
        {
            _value = [keyPath copy];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }
    }
    return self;
}

- (void)dealloc
{
    [_value release];
    [super dealloc];
}

- (NSUInteger)hash
{
    return [[self keyPath] hash];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSKeyPathSpecifierExpression self]])
    {
        return NO;
    }
    NSString *myKeyPath = [self keyPath];
    NSString *otherKeyPath = [(NSKeyPathSpecifierExpression *)other keyPath];
    return (myKeyPath == otherKeyPath) || [myKeyPath isEqual:otherKeyPath];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithObject:_value];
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
        if ([self expressionType] != NSKeyPathSpecifierExpressionType)
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad expression type for NSKeyPathSpecifierExpression"];
            return nil;
        }

        id keyPath = nil;
        @try
        {
            keyPath = [decoder decodeObjectOfClass:[NSString self] forKey:NSKeyPathKey];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }

        if (![keyPath isKindOfClass:[NSString self]])
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded key path %@", keyPath];
            return nil;
        }
        _value = [keyPath copy];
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

    [coder encodeObject:_value forKey:NSKeyPathKey];
}

- (id)constantValue
{
    return _value;
}

- (NSString *)keyPath
{
    return _value;
}

- (NSString *)predicateFormat
{
    NSMutableString *desc = [NSMutableString string];

    BOOL useDot = NO;
    for (NSString *component in [[self keyPath] componentsSeparatedByString:@"."])
    {
        if (useDot)
        {
            [desc appendString:@"."];
        }
        if ([_NSPredicateUtilities _isReservedWordInParser:component])
        {
            [desc appendString:@"#"];
        }
        [desc appendString:component];
        useDot = YES;
    }

    return desc;
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }

    return _value;
}

@end
