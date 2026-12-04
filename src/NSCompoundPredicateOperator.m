//
//  NSCompoundPredicateOperator.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSCompoundPredicateOperator.h"
#include "CFOnce.h"

#if !DARLING_NO_LIBDISPATCH
#import <dispatch/dispatch.h>
#endif
#import <Foundation/NSCompoundPredicate.h>

@implementation NSCompoundPredicateOperator

+ (NSCompoundPredicateOperator *)notPredicateOperator
{
    static NSCompoundPredicateOperator *notPO;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        notPO = [[NSCompoundPredicateOperator alloc] initWithOperatorType:(NSPredicateOperatorType)NSNotPredicateType];
    CF_ONCE_END(once);
    return notPO;
}

+ (NSCompoundPredicateOperator *)orPredicateOperator
{
    static NSCompoundPredicateOperator *orPO;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        orPO = [[NSCompoundPredicateOperator alloc] initWithOperatorType:(NSPredicateOperatorType)NSOrPredicateType];
    CF_ONCE_END(once);
    return orPO;
}

+ (NSCompoundPredicateOperator *)andPredicateOperator
{
    static NSCompoundPredicateOperator *andPO;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        andPO = [[NSCompoundPredicateOperator alloc] initWithOperatorType:(NSPredicateOperatorType)NSAndPredicateType];
    CF_ONCE_END(once);
    return andPO;
}

- (BOOL)evaluatePredicates:(NSArray *)predicates withObject:(id)object substitutionVariables:(NSDictionary *)variables
{
    switch ((NSUInteger)[self operatorType])
    {
        case NSNotPredicateType:
        {
            NSPredicate *pred = [predicates objectAtIndex:0];
            return ![pred evaluateWithObject:object substitutionVariables:variables];
        }
        case NSAndPredicateType:
        {
            for (NSPredicate *pred in predicates)
            {
                if (![pred evaluateWithObject:object substitutionVariables:variables])
                {
                    return NO;
                }
            }
            return YES;
        }
        case NSOrPredicateType:
        {
            for (NSPredicate *pred in predicates)
            {
                if ([pred evaluateWithObject:object substitutionVariables:variables])
                {
                    return YES;
                }
            }
            return NO;
        }
        default:
        {
            [NSException raise:NSInternalInconsistencyException format:@"Bad compound predicate operator type %ld", (long)[self operatorType]];
            return NO;
        }
    }
}

- (BOOL)evaluatePredicates:(id)predicates withObject:(id)object
{
    return [self evaluatePredicates:predicates withObject:object substitutionVariables:nil];
}

- (NSString *)symbol
{
    switch ((NSUInteger)[self operatorType])
    {
        case NSNotPredicateType:
            return @"NOT";
        case NSAndPredicateType:
            return @"AND";
        case NSOrPredicateType:
            return @"OR";
        default:
            [NSException raise:NSInternalInconsistencyException format:@"Bad compound predicate operator type %ld", (long)[self operatorType]];
            return nil;
    }
}

- (NSString *)predicateFormat
{
    return [self symbol];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self retain];
}

@end
