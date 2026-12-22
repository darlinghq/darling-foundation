#import <Foundation/NSExpression.h>

#import <Foundation/NSException.h>
#import "NSPredicateInternal.h"

#define NSKeyPathSpecifierExpressionType 10
#define NSSymbolicExpressionType 11
#define NSAnyKeyExpressionType 16
#define NSVariableAssignmentExpressionType 16
#define NSTernaryExpressionType NSConditionalExpressionType
#define NSSelfExpressionType NSEvaluatedObjectExpressionType

#define NSSelfExpressionHash 8421

#define NSSymbolicFirstElement @"FIRST"
#define NSSymbolicLastElement @"LAST"
#define NSSymbolicSizeAccessor @"SIZE"

@interface NSExpression (Internal)
- (void)allowEvaluation;
- (BOOL)_allowsEvaluation;
- (void)acceptVisitor:(id)visitor flags:(NSPredicateVisitorFlags)flags;
- (NSString *)predicateFormat;
- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context;
- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables;
- (BOOL)_shouldUseParensWithDescription;
+ (NSExpression *)_newKeyPathExpressionForString:(NSString *)string;
@end

CF_PRIVATE
@interface NSAggregateExpression : NSExpression
{
    id _collection;
}
- (id)initWithCollection:(id)collection;
@end

CF_PRIVATE
@interface NSAnyKeyExpression : NSExpression
@end

#if __BLOCKS__ /* the Block classes are post-10.5 */
@interface NSBlockExpression : NSExpression
{
    id (^_block)(id, NSArray *, NSMutableDictionary *);
    NSArray *_arguments;
}
- (id)initWithType:(NSExpressionType)type block:(id (^)(id, NSArray *, NSMutableDictionary *))block arguments:(NSArray *)arguments;
@end
#endif

@interface NSConstantValueExpression : NSExpression
{
    id constantValue;
}
- (id)initWithObject:(id)object;
@end

@interface NSFunctionExpression : NSExpression
{
    NSExpression *_operand;
    SEL _selector;
    NSArray *_arguments;
}
- (id)initWithSelector:(SEL)selector argumentArray:(NSArray *)argumentArray;
- (id)initWithTarget:(id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments;
- (id)initWithExpressionType:(NSExpressionType)type operand:(id)operand selector:(SEL)selector argumentArray:(NSArray *)args;
@end

@interface NSKeyPathExpression : NSFunctionExpression
- (id)initWithKeyPath:(NSExpression *)keyPath;
- (id)initWithOperand:(NSExpression *)operand andKeyPath:(NSExpression *)keyPath;
- (NSExpression *)pathExpression;
@end

@interface NSKeyPathSpecifierExpression : NSExpression
{
    NSString *_value;
}
- (id)initWithObject:(id)object;
@end

@interface NSSelfExpression : NSExpression
+ (id)defaultInstance;
@end

@interface NSSetExpression : NSExpression
{
    NSExpression *_left;
    NSExpression *_right;
}
- (id)initWithType:(NSExpressionType)type leftExpression:(NSExpression *)left rightExpression:(NSExpression *)right;
@end

@interface NSSubqueryExpression : NSExpression
{
    NSExpression *_collection;
    NSExpression *_variableExpression;
    NSPredicate *_subpredicate;
}
- (id)initWithExpression:(NSExpression *)expression usingIteratorVariable:(NSString *)variable predicate:(NSPredicate *)predicate;
@end

CF_PRIVATE
@interface NSSymbolicExpression : NSExpression
{
    NSString *_token;
}
- (id)initWithString:(NSString *)string;
@end

@interface NSTernaryExpression : NSExpression
{
    NSPredicate *_predicate;
    NSExpression *_trueExpression;
    NSExpression *_falseExpression;
}
- (id)initWithPredicate:(NSPredicate *)predicate trueExpression:(NSExpression *)trueExpression falseExpression:(NSExpression *)falseExpression;
@end

@class NSVariableExpression;

CF_PRIVATE
@interface NSVariableAssignmentExpression : NSExpression
{
    NSVariableExpression *_assignmentVariable;
    NSExpression *_subexpression;
}
- (id)initWithAssignmentVariable:(NSString *)variableName expression:(NSExpression *)expression;
@end

@interface NSVariableExpression : NSExpression
{
    NSString *_variable;
}

- (id)initWithObject:(id)object;
@end

static inline BOOL _NSExpressionEvaluationCheck(NSExpression *expression)
{
    if (![expression _allowsEvaluation])
    {
        [NSException raise:NSInternalInconsistencyException format:@"This object has had evaluation disabled"];
        return NO;
    }
    return YES;
}
