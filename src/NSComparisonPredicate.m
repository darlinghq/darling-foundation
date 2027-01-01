//
//  NSComparisonPredicate.m
//  Foundation
//
//  Copyright (c) 2014 Apportable. All rights reserved.
//

#import <Foundation/NSComparisonPredicate.h>

#import "NSExpressionInternal.h"
#import "NSNestedDictionary.h"
#import "NSPredicateOperator.h"
#import "NSPredicateInternal.h"
#import "_NSPredicateUtilities.h"

#import <Foundation/NSException.h>
#import <Foundation/NSKeyedArchiver.h>

static NSString * const NSLeftExpressionKey = @"NSLeftExpression";
static NSString * const NSRightExpressionKey = @"NSRightExpression";
static NSString * const NSPredicateOperatorKey = @"NSPredicateOperator";

@implementation NSComparisonPredicate

+ (BOOL)supportsSecureCoding
{
    return YES;
}

+ (NSPredicate *)predicateWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs
{
    return [[[self alloc] initWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs] autorelease];
}

+ (NSPredicate *)predicateWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftKeyPath:(NSExpression *)lhs rightKeyPath:(NSExpression *)rhs
{
    return [[[self alloc] initWithPredicateOperator:predicateOperator leftKeyPath:lhs rightKeyPath:rhs] autorelease];
}

+ (NSPredicate *)predicateWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftKeyPath:(NSExpression *)lhs rightValue:(NSExpression *)rhs
{
    return [[[self alloc] initWithPredicateOperator:predicateOperator leftKeyPath:lhs rightValue:rhs] autorelease];}

+ (NSPredicate *)predicateWithLeftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs modifier:(NSComparisonPredicateModifier)modifier type:(NSPredicateOperatorType)type options:(NSComparisonPredicateOptions)options
{
    return [[[self alloc] initWithLeftExpression:lhs rightExpression:rhs modifier:modifier type:type options:options] autorelease];
}

+ (NSPredicate *)predicateWithLeftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs customSelector:(SEL)selector
{
    return [[[self alloc] initWithLeftExpression:lhs rightExpression:rhs customSelector:selector] autorelease];
}

- (id)initWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs
{
    if (predicateOperator == nil || lhs == nil || rhs == nil)
    {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"Cannot initialize predicate with nil operator or expressions"];
        return nil;
    }

    self = [super init];
    if (self != nil)
    {
        _predicateOperator = [predicateOperator retain];
        _lhs = [lhs retain];
        _rhs = [rhs retain];
    }
    return self;
}

- (id)initWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftKeyPath:(NSExpression *)lhs rightValue:(NSExpression *)rhs
{
    NSKeyPathExpression *left = nil;
    NSConstantValueExpression *right = nil;
    @try
    {
        left = [[[NSKeyPathExpression alloc] initWithKeyPath:lhs] autorelease];
        right = [[[NSConstantValueExpression alloc] initWithObject:rhs] autorelease];
    }
    @catch (id exc)
    {
        [self release];
        @throw;
    }

    return [self initWithPredicateOperator:predicateOperator leftExpression:left rightExpression:right];
}

- (id)initWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftKeyPath:(NSExpression *)lhs rightKeyPath:(NSExpression *)rhs
{
    NSKeyPathExpression *left = nil;
    NSKeyPathExpression *right = nil;
    @try
    {
        left = [[[NSKeyPathExpression alloc] initWithKeyPath:lhs] autorelease];
        right = [[[NSKeyPathExpression alloc] initWithKeyPath:rhs] autorelease];
    }
    @catch (id exc)
    {
        [self release];
        @throw;
    }

    return [self initWithPredicateOperator:predicateOperator leftExpression:left rightExpression:right];
}

- (id)initWithLeftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs modifier:(NSComparisonPredicateModifier)modifier type:(NSPredicateOperatorType)type options:(NSComparisonPredicateOptions)options
{
    NSPredicateOperator *predicateOperator = nil;
    @try
    {
        predicateOperator = [[NSPredicateOperator _newOperatorWithType:type modifier:modifier options:options] autorelease];
    }
    @catch (id exc)
    {
        [self release];
        @throw;
    }
    return [self initWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs];
}

- (id)initWithLeftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs customSelector:(SEL)selector
{
    NSPredicateOperator *predicateOperator = [NSPredicateOperator operatorWithCustomSelector:selector modifier:0];
    return [self initWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs];
}

- (void)dealloc
{
    [_predicateOperator release];
    [_lhs release];
    [_rhs release];
    [super dealloc];
}

- (id)copyWithZone:(NSZone *)zone
{
    NSPredicateOperator *predicateOperator = [[self predicateOperator] copyWithZone:zone];
    NSExpression *lhs = [[self leftExpression] copyWithZone:zone];
    NSExpression *rhs = [[self rightExpression] copyWithZone:zone];

    NSComparisonPredicate *copy = [[[self class] allocWithZone:zone] initWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs];

    [predicateOperator release];
    [lhs release];
    [rhs release];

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
            NSSet *predicateAllowedExpressionClasses = [_NSPredicateUtilities _extendedExpressionClassesForSecureCoding];
            NSSet *predicateAllowedOperatorClasses = [_NSPredicateUtilities _operatorClassesForSecureCoding];

            NSSet *allowedExpressionClasses = _NSPredicateAllowedClasses(decoder, predicateAllowedExpressionClasses);
            NSSet *allowedOperatorClasses = _NSPredicateAllowedClasses(decoder, predicateAllowedOperatorClasses);

            _lhs = [[decoder decodeObjectOfClasses:allowedExpressionClasses forKey:NSLeftExpressionKey] retain];
            _rhs = [[decoder decodeObjectOfClasses:allowedExpressionClasses forKey:NSRightExpressionKey] retain];
            _predicateOperator = [[decoder decodeObjectOfClasses:allowedOperatorClasses forKey:NSPredicateOperatorKey] retain];

            if (![_lhs isKindOfClass:[NSExpression self]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded expression %@", _lhs];
            }
            if (![_rhs isKindOfClass:[NSExpression self]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded expression %@", _rhs];
            }
            if (![_predicateOperator isKindOfClass:[NSPredicateOperator self]])
            {
                [NSException raise:NSInvalidUnarchiveOperationException format:@"Bad decoded operator %@", _predicateOperator];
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

    [coder encodeObject:[self leftExpression] forKey:NSLeftExpressionKey];
    [coder encodeObject:[self rightExpression] forKey:NSRightExpressionKey];
    [coder encodeObject:[self predicateOperator] forKey:NSPredicateOperatorKey];
}

- (NSComparisonPredicateOptions)options
{
    return [[self predicateOperator] options];
}

- (NSPredicateOperator *)predicateOperator
{
    return _predicateOperator;
}

- (NSExpression *)leftExpression
{
    return _lhs;
}

- (NSExpression *)rightExpression
{
    return _rhs;
}

- (NSPredicate *)predicateWithSubstitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateSubstitutionCheck(variables))
    {
        return nil;
    }

    NSExpression *newLeft = [[self leftExpression] _expressionWithSubstitutionVariables:variables];
    NSExpression *newRight = [[self rightExpression] _expressionWithSubstitutionVariables:variables];
    NSPredicateOperator *op = [self predicateOperator];

    return [[[[self class] alloc] initWithPredicateOperator:op leftExpression:newLeft rightExpression:newRight] autorelease];
}

- (void)acceptVisitor:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    if ((flags & NSPredicateVisitorVisitInternalNodes) != 0)
    {
        [visitor visitPredicate:self];
    }

    BOOL visitOperators = (flags & NSPredicateVisitorVisitOperators) != 0;
    BOOL operatorsBefore = (flags & NSPredicateVisitorVisitOperatorsBefore) != 0;
    if (visitOperators && operatorsBefore)
    {
        [self _acceptOperator:visitor flags:flags];
    }

    if ((flags & NSPredicateVisitorVisitExpressions) != 0)
    {
        [self _acceptExpressions:visitor flags:flags];
    }

    if (visitOperators && !operatorsBefore)
    {
        [self _acceptOperator:visitor flags:flags];
    }

    if ((flags & NSPredicateVisitorVisitInternalNodes) == 0)
    {
        [visitor visitPredicate:self];
    }
}

- (void)_acceptExpressions:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    [_lhs acceptVisitor:visitor flags:flags];
    [_rhs acceptVisitor:visitor flags:flags];
}

- (void)_acceptOperator:(id)visitor flags:(NSPredicateVisitorFlags)flags
{
    [_predicateOperator acceptVisitor:visitor flags:flags];
}

- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)variables
{
    if (!_NSPredicateEvaluationCheck(self))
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
        id leftValue = [[self leftExpression] expressionValueWithObject:object context:nestedDict];
        id rightValue = [[self rightExpression] expressionValueWithObject:object context:nestedDict];
        NSPredicateOperator *op = [self predicateOperator];
        evaluation = [op performOperationUsingObject:leftValue andObject:rightValue];
    }
    @finally
    {
        [ownedNested release];
    }

    return evaluation;
}

- (NSUInteger)hash
{
    NSUInteger predicateOperatorHash = [[self predicateOperator] hash];
    NSUInteger leftHash = [[self leftExpression] hash];
    NSUInteger rightHash = [[self rightExpression] hash];

    return predicateOperatorHash ^ leftHash ^ rightHash;
}

- (BOOL)isEqual:(id)other
{
    if (self == other)
    {
        return YES;
    }
    if (![other isKindOfClass:[NSComparisonPredicate self]])
    {
        return NO;
    }
    if (![[other leftExpression] isEqual:[self leftExpression]])
    {
        return NO;
    }
    if (![[other rightExpression] isEqual:[self rightExpression]])
    {
        return NO;
    }
    return [[other predicateOperator] isEqual:[self predicateOperator]];
}

- (void)setPredicateOperator:(NSPredicateOperator *)predicateOperator
{
    NSPredicateOperator *currentPredicateOperator = [self predicateOperator];

    if (predicateOperator != currentPredicateOperator)
    {
        _predicateOperator = [predicateOperator retain];
        [currentPredicateOperator release];
    }
}

- (SEL)customSelector
{
    return [[self predicateOperator] selector];
}

- (NSComparisonPredicateModifier)comparisonPredicateModifier
{
    return [[self predicateOperator] modifier];
}

- (NSPredicateOperatorType)predicateOperatorType
{
    return [[self predicateOperator] operatorType];
}

- (NSString *)predicateFormat
{
    NSString *modifierDescription = nil;
    switch ([self comparisonPredicateModifier])
    {
        case NSDirectPredicateModifier:
            modifierDescription = @"";
            break;
        case NSAllPredicateModifier:
            modifierDescription = @"ALL ";
            break;
        case NSAnyPredicateModifier:
            modifierDescription = @"ANY ";
            break;
    }

    NSString *leftDescription = [[self leftExpression] predicateFormat];
    NSString *rightDescription = [[self rightExpression] predicateFormat];
    NSString *predicateOperatorDescription = [[self predicateOperator] predicateFormat];

    return [NSString stringWithFormat:@"%@%@ %@ %@", modifierDescription, leftDescription, predicateOperatorDescription, rightDescription];
}

- (void)allowEvaluation
{
    [_lhs allowEvaluation];
    [_rhs allowEvaluation];

    [super allowEvaluation];
}

- (id)keyPathExpressionForString:(NSString *)string
{
    return [[NSExpression _newKeyPathExpressionForString:string] autorelease];
}

@end
