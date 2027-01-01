//
//  NSVariableAssignmentExpression.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import "NSExpressionInternal.h"

#import "_NSPredicateUtilities.h"

#import <Foundation/NSDictionary.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSNull.h>

static NSString * const NSAssignmentVariableKey = @"NSAssignmentVariable";
static NSString * const NSSubexpressionKey = @"NSSubexpression";

@implementation NSVariableAssignmentExpression

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)dealloc
{
    [_assignmentVariable release];
    [_subexpression release];
    [super dealloc];
}

- (id)initWithAssignmentExpression:(NSVariableExpression *)assignmentExpression expression:(NSExpression *)expression
{
    self = [super initWithExpressionType:NSVariableExpressionType];
    if (self != nil)
    {
        _assignmentVariable = [assignmentExpression retain];
        _subexpression = [expression retain];
    }
    return self;
}

- (id)initWithAssignmentVariable:(NSString *)variableName expression:(NSExpression *)expression
{
    NSVariableExpression *assignmentExpression = [[[NSVariableExpression alloc] initWithObject:variableName] autorelease];
    return [self initWithAssignmentExpression:assignmentExpression expression:expression];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSVariableExpression *assignmentVariable = [_assignmentVariable copyWithZone:zone];
    NSExpression *subexpression = [_subexpression copyWithZone:zone];

    NSVariableAssignmentExpression *copy = [[[self class] allocWithZone:zone] initWithAssignmentExpression:assignmentVariable expression:subexpression];

    [assignmentVariable release];
    [subexpression release];

    return copy;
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
            NSSet *predicateAllowedClasses = [_NSPredicateUtilities _expressionClassesForSecureCoding];
            NSSet *allowedClasses = _NSPredicateAllowedClasses(decoder, predicateAllowedClasses);

            NSString *variable = [decoder decodeObjectOfClass:[NSString self] forKey:NSAssignmentVariableKey];
            if (![variable isKindOfClass:[NSString self]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Could not decode variable name"];
            }
            _assignmentVariable = [[NSVariableExpression alloc] initWithObject:variable];
            if ([decoder requiresSecureCoding])
            {
                _assignmentVariable->_expressionFlags |= NSPredicateEvaluationBlocked;
            }

            _subexpression = [[decoder decodeObjectOfClasses:allowedClasses forKey:NSSubexpressionKey] retain];

            if (![_subexpression isKindOfClass:[NSExpression self]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded expression %@", _subexpression];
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

    [coder encodeObject:[self variable] forKey:NSAssignmentVariableKey];
    [coder encodeObject:[self subexpression] forKey:NSSubexpressionKey];
}

- (NSUInteger)hash
{
    NSUInteger variableHash = [[self variable] hash];
    NSUInteger subexpressionHash = [_subexpression hash];

    return variableHash ^ subexpressionHash;
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSVariableAssignmentExpression self]])
    {
        return NO;
    }
    id otherVar = [other assignmentVariable];
    if (_assignmentVariable != otherVar && ![_assignmentVariable isEqual:otherVar])
    {
        return NO;
    }
    id otherSub = [other subexpression];
    if (_subexpression != otherSub && ![_subexpression isEqual:otherSub])
    {
        return NO;
    }
    return YES;
}

- (NSExpression *)subexpression
{
    return _subexpression;
}

- (NSString *)variable
{
    return [_assignmentVariable variable];
}

- (id)assignmentVariable
{
    return _assignmentVariable;
}

- (NSString *)predicateFormat
{
    NSExpression *subexpression = [self subexpression];

    NSString *expDescription = [subexpression predicateFormat];
    NSString *varDescription = [[self assignmentVariable] predicateFormat];

    if ([subexpression _shouldUseParensWithDescription])
    {
        return [NSString stringWithFormat:@"%@ := (%@)", varDescription, expDescription];
    }
    else
    {
        return [NSString stringWithFormat:@"%@ := %@", varDescription, expDescription];
    }
}

- (void)allowEvaluation
{
    [_assignmentVariable allowEvaluation];
    [_subexpression allowEvaluation];

    [super allowEvaluation];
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

    [[self assignmentVariable] acceptVisitor:visitor flags:flags];
    [[self subexpression] acceptVisitor:visitor flags:flags];

    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicateExpression:self];
    }
}

- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateSubstitutionCheck(variables))
    {
        return nil;
    }

    NSVariableExpression *newAssignmentVariable = (NSVariableExpression *)[[self assignmentVariable] _expressionWithSubstitutionVariables:variables];
    NSExpression *newSubexpression = [[self subexpression] _expressionWithSubstitutionVariables:variables];

    return [[[[self class] alloc] initWithAssignmentExpression:newAssignmentVariable expression:newSubexpression] autorelease];
}

- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    if (!_NSExpressionEvaluationCheck(self))
    {
        return nil;
    }

    if (context == nil)
    {
        [NSException raise:NSInternalInconsistencyException format:@"Cannot evaluate variable assignment with nil bindings"];
        return nil;
    }

    id value = [[self subexpression] expressionValueWithObject:object context:context];
    [context setObject:(value != nil ? value : [NSNull null]) forKey:[self variable]];
    return value;
}

@end
