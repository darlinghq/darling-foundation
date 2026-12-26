#import <Foundation/NSObject.h>

@class NSString, NSMutableDictionary, NSPredicate;
@class NSArray<ObjectType>;

typedef NS_ENUM(NSUInteger, NSExpressionType) {
    NSConstantValueExpressionType = 0,
    NSEvaluatedObjectExpressionType,
    NSVariableExpressionType,
    NSKeyPathExpressionType,
    NSFunctionExpressionType,
    NSUnionSetExpressionType,
    NSIntersectSetExpressionType,
    NSMinusSetExpressionType,
    NSSubqueryExpressionType = 13,
    NSAggregateExpressionType
#if NS_BLOCKS_AVAILABLE
    ,
    NSBlockExpressionType = 19
#endif
    ,
    NSConditionalExpressionType = 20
};

NS_ASSUME_NONNULL_BEGIN

@interface NSExpression : NSObject <NSSecureCoding, NSCopying>
{
@package
    NSUInteger _expressionFlags;
#if __OBJC2__
    NSUInteger reserved;
#endif
    NSExpressionType _expressionType;
}

+ (NSExpression *)expressionWithFormat:(NSString *)format argumentArray:(NSArray *)arguments;
+ (NSExpression *)expressionWithFormat:(NSString *)format, ...;
+ (NSExpression *)expressionWithFormat:(NSString *)format arguments:(va_list)args;
+ (NSExpression *)expressionForConstantValue:(nullable id)obj;
+ (NSExpression *)expressionForEvaluatedObject;
+ (NSExpression *)expressionForVariable:(NSString *)string;
+ (NSExpression *)expressionForKeyPath:(NSString *)keyPath;
+ (NSExpression *)expressionForFunction:(NSString *)name arguments:(NSArray *)parameters;
+ (NSExpression *)expressionForConditional:(NSPredicate *)predicate trueExpression:(NSExpression *)trueExpression falseExpression:(NSExpression *)falseExpression;
+ (NSExpression *)expressionForAggregate:(NSArray *)subexpressions;
+ (NSExpression *)expressionForUnionSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForIntersectSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForMinusSet:(NSExpression *)left with:(NSExpression *)right;
+ (NSExpression *)expressionForSubquery:(NSExpression *)expression usingIteratorVariable:(NSString *)variable predicate:(id)predicate;
+ (NSExpression *)expressionForFunction:(NSExpression *)target selectorName:(NSString *)name arguments:(nullable NSArray *)parameters;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
+ (NSExpression *)expressionForBlock:(id (^)(id _Nullable evaluatedObject, NSArray *expressions, NSMutableDictionary * _Nullable context))block arguments:(nullable NSArray *)arguments;
#endif /* __BLOCKS__ */
#endif
- (instancetype)initWithExpressionType:(NSExpressionType)type;
@property (readonly) NSExpressionType expressionType;
@property (readonly, nullable) id constantValue;
@property (readonly) NSString *keyPath;
@property (readonly) NSString *function;
@property (readonly) NSString *variable;
@property (readonly) NSExpression *operand;
@property (readonly, nullable) NSArray<NSExpression *> *arguments;
@property (readonly) id collection;
@property (readonly) NSPredicate *predicate;
@property (readonly) NSExpression *trueExpression;
@property (readonly) NSExpression *falseExpression;
@property (readonly) NSExpression *leftExpression;
@property (readonly) NSExpression *rightExpression;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
@property (readonly, copy) id (^expressionBlock)(id _Nullable, NSArray *, NSMutableDictionary * _Nullable);
#endif /* __BLOCKS__ */
#endif
- (nullable id)expressionValueWithObject:(nullable id)object context:(nullable NSMutableDictionary *)context;

@end

NS_ASSUME_NONNULL_END
