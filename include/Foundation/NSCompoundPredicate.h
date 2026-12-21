#import <Foundation/NSPredicate.h>

@class NSArray<ObjectType>;

typedef NS_ENUM(NSUInteger, NSCompoundPredicateType) {
    NSNotPredicateType = 0,

    NSAndPredicateType,
    NSOrPredicateType,
};

NS_ASSUME_NONNULL_BEGIN

@interface NSCompoundPredicate : NSPredicate
{
    void *_reserved2;
    NSCompoundPredicateType _type;
    NSArray *_subpredicates;
}

+ (NSCompoundPredicate *)andPredicateWithSubpredicates:(NSArray<NSPredicate *> *)subpredicates;
+ (NSCompoundPredicate *)orPredicateWithSubpredicates:(NSArray<NSPredicate *> *)subpredicates;
+ (NSCompoundPredicate *)notPredicateWithSubpredicate:(NSPredicate *)predicate;
- (instancetype)initWithType:(NSCompoundPredicateType)type subpredicates:(NSArray<NSPredicate *> *)subpredicates;
@property (readonly) NSCompoundPredicateType compoundPredicateType;
@property (readonly, copy) NSArray<NSPredicate *> *subpredicates;

@end

NS_ASSUME_NONNULL_END
