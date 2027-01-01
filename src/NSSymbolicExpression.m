//
//  NSSymbolicExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import <Foundation/NSKeyedArchiver.h>

@implementation NSSymbolicExpression

static NSString * const NSTokenKey = @"NSToken";

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithString:(NSString *)string
{
    self = [super initWithExpressionType:NSSymbolicExpressionType];
    if (self != nil)
    {
        @try
        {
            _token = [string copy];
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
    [_token release];
    [super dealloc];
}

- (NSUInteger)hash
{
    return [_token hash];
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSSymbolicExpression self]])
    {
        return NO;
    }
    NSString *otherToken = ((NSSymbolicExpression *)other)->_token;
    return (_token == otherToken) || [_token isEqual:otherToken];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithString:_token];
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
        if ([self expressionType] != NSSymbolicExpressionType)
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad expression type for NSSymbolicExpression"];
            return nil;
        }

        id token = nil;
        @try
        {
            token = [decoder decodeObjectOfClass:[NSString self] forKey:NSTokenKey];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }

        if (![token isKindOfClass:[NSString self]])
        {
            [self release];
            [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded token %@", token];
            return nil;
        }
        _token = [token copy];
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

    [coder encodeObject:_token forKey:NSTokenKey];
}

- (id)constantValue
{
    return _token;
}

- (NSString *)predicateFormat
{
    return _token;
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }

    return self;
}

@end
