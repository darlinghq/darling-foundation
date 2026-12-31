//
//  NSCustomPredicateOperator.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSCustomPredicateOperator.h"

#import <Foundation/NSKeyedArchiver.h>
#import <objc/message.h>

static NSString * const NSSelectorNameKey = @"NSSelectorName";

@implementation NSCustomPredicateOperator

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)initWithCustomSelector:(SEL)customSelector modifier:(NSComparisonPredicateModifier)modifier
{
    self = [super initWithOperatorType:NSCustomSelectorPredicateOperatorType modifier:modifier];
    if (self != nil)
    {
        _selector = customSelector;
    }
    return self;
}

- (BOOL)performPrimitiveOperationUsingObject:(id)target andObject:(id)arg
{
    if (target == nil)
    {
        [NSException raise:NSInvalidArgumentException format:@"Cannot perform operation on nil target"];
        return NO;
    }

    return ((BOOL (*)(id, SEL, id))objc_msgSend)(target, [self selector], arg);
}

- (id)symbol
{
    return NSStringFromSelector(_selector);
}

- (BOOL)isEqual:(id)other
{
    if (other == self)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSCustomPredicateOperator class]])
    {
        return NO;
    }
    if ([other operatorType] != [self operatorType])
    {
        return NO;
    }
    if ([other selector] != [self selector])
    {
        return NO;
    }
    return [other modifier] == [self modifier];
}

- (SEL)selector
{
    return _selector;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithCustomSelector:[self selector] modifier:[self modifier]];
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
            NSString *selName = [decoder decodeObjectOfClass:[NSString self] forKey:NSSelectorNameKey];
            if (![selName isKindOfClass:[NSString self]] || [selName length] == 0)
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad selector name %@", selName];
            }
            _selector = NSSelectorFromString(selName);
            if (_selector == NULL)
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Invalid selector name %@", selName];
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

    [coder encodeObject:NSStringFromSelector(_selector) forKey:NSSelectorNameKey];
}

@end
