#if __BLOCKS__ /* whole file: expressionForBlock: is post-10.5 and the class is built on a Block */
//
//  NSBlockExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import <Foundation/NSDictionary.h>
#import <Foundation/NSNull.h>

@implementation NSBlockExpression

+ (BOOL)supportsSecureCoding
{
    return NO;
}

#if __BLOCKS__
- (id)initWithType:(NSExpressionType)type block:(id (^)(id, NSArray *, NSMutableDictionary *))block arguments:(NSArray *)arguments
{
    self = [super initWithExpressionType:type];
    if (self != nil)
    {
        @try
        {
            _block = [block copy];
            _arguments = [arguments copy];
        }
        @catch (id exc)
        {
            [self release];
            @throw;
        }
    }
    return self;
}
#endif /* __BLOCKS__ */

- (void)dealloc
{
    [_block release];
    [_arguments release];
    [super dealloc];
}

- (id)initWithCoder:(NSCoder *)decoder
{
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"Cannot decode block expressions"];
    return nil;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [NSException raise:NSInvalidArgumentException format:@"Cannot encode block expressions"];
}

- (void)allowEvaluation
{
    for (NSExpression *e in _arguments)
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

    NSMutableArray *newArguments = nil;
    if (_arguments != nil)
    {
        newArguments = [NSMutableArray arrayWithCapacity:[_arguments count]];
        for (NSExpression *e in _arguments)
        {
            NSExpression *sub = [e _expressionWithSubstitutionVariables:variables];
            if (sub != nil)
            {
                [newArguments addObject:sub];
            }
        }
    }

    return [[[[self class] alloc] initWithType:[self expressionType] block:_block arguments:newArguments] autorelease];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithType:[self expressionType] block:_block arguments:_arguments];
}

- (NSArray *)arguments
{
    return _arguments;
}

#if __BLOCKS__
- (id (^)(id, NSArray *, NSMutableDictionary *))expressionBlock
{
    return _block;
}
#endif /* __BLOCKS__ */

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

    for (NSExpression *e in _arguments)
    {
        [e acceptVisitor:visitor flags:flags];
    }

    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicateExpression:self];
    }
}

- (NSString *)predicateFormat
{
    return [NSString stringWithFormat:@"BLOCK(%p, %p)", _block, _arguments];
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }
    if (_block == NULL)
    {
        return nil;
    }

    NSMutableArray *evaluatedArguments = [NSMutableArray arrayWithCapacity:[_arguments count]];

    for (NSExpression *e in _arguments)
    {
        id val = [e expressionValueWithObject:object context:context];
        [evaluatedArguments addObject:(val != nil ? val : [NSNull null])];
    }

    return _block(object, evaluatedArguments, context);
}

@end
#endif /* __BLOCKS__ */
