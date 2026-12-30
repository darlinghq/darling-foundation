#import <Foundation/NSObject.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSOrderedSet.h>

typedef NS_OPTIONS(NSUInteger, NSPredicateEvaluationFlags) {
    NSPredicateEvaluationBlocked = 1 << 0,
};

@interface NSPredicate : NSObject <NSSecureCoding, NSCopying>
{
    NSPredicateEvaluationFlags _predicateFlags;
#if __OBJC2__
    NSUInteger reserved;
#endif
}

+ (nonnull NSPredicate *)predicateWithFormat:(nonnull NSString *)predicateFormat argumentArray:(nullable NSArray *)arguments;
+ (nonnull NSPredicate *)predicateWithFormat:(nonnull NSString *)predicateFormat, ...;
+ (nonnull NSPredicate *)predicateWithFormat:(nonnull NSString *)predicateFormat arguments:(va_list)args;
+ (NSPredicate *)predicateWithValue:(BOOL)value;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
+ (NSPredicate*)predicateWithBlock:(BOOL (^)(id evaluatedObject, NSDictionary *bindings))block;
#endif /* __BLOCKS__ */
#endif

@property (readonly, copy) NSString *predicateFormat;
- (NSPredicate *)predicateWithSubstitutionVariables:(NSDictionary *)variables;
- (BOOL)evaluateWithObject:(id)object;
- (BOOL)evaluateWithObject:(id)object substitutionVariables:(NSDictionary *)bindings;

- (void)allowEvaluation;

@end

@interface NSArray (NSPredicateSupport)

- (NSArray *)filteredArrayUsingPredicate:(NSPredicate *)predicate;

@end

@interface NSMutableArray (NSPredicateSupport)

- (void)filterUsingPredicate:(NSPredicate *)predicate;

@end

@interface NSSet (NSPredicateSupport)

- (NSSet *)filteredSetUsingPredicate:(NSPredicate *)predicate;

@end

@interface NSOrderedSet (NSPredicateSupport)

- (NSOrderedSet *)filteredOrderedSetUsingPredicate:(NSPredicate *)predicate;

@end

@interface NSMutableSet (NSPredicateSupport)

- (void)filterUsingPredicate:(NSPredicate *)predicate;

@end
