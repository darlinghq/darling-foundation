//
//  NSStringPredicateOperator.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSStringPredicateOperator.h"

static NSString * const NSFlagsKey = @"NSFlags";

@implementation NSStringPredicateOperator

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithOperatorType:(NSPredicateOperatorType)type modifier:(NSComparisonPredicateModifier)modifier variant:(NSUInteger)variant
{
    self = [super initWithOperatorType:type modifier:modifier];
    if (self != nil)
    {
        [self _setOptions:variant];
    }
    return self;
}

- (NSComparisonPredicateOptions)options
{
    return _flags;
}

- (NSComparisonPredicateOptions)flags
{
    return _flags;
}

- (void)_setOptions:(NSComparisonPredicateOptions)options
{
    _flags = options & 0x1f;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[self class] _newOperatorWithType:[self operatorType] modifier:[self modifier] options:_flags];
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSStringPredicateOperator class]])
    {
        return NO;
    }
    if ([other operatorType] != [self operatorType])
    {
        return NO;
    }
    if ([other modifier] != [self modifier])
    {
        return NO;
    }
    return [other flags] == [self flags];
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
            [self _setOptions:[decoder decodeIntegerForKey:NSFlagsKey]];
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

    [coder encodeInteger:[self flags] forKey:NSFlagsKey];
}

- (NSString *)_modifierString
{
    return comparisonPredicateOptionDescription(_flags);
}

@end
