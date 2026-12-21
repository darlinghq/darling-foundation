#import <Foundation/NSArray.h>
#import <Foundation/NSOrderedSet.h>
#import <Foundation/NSSet.h>

@interface NSSortDescriptor : NSObject <NSSecureCoding, NSCopying>
{
    NSUInteger _sortDescriptorFlags;
    NSString *_key;
    SEL _selector;
    id _selectorOrBlock;
}

+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending;
+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
+ (id)sortDescriptorWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator;
#endif /* __BLOCKS__ */
#endif
- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending;
- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending selector:(SEL)selector;
@property(nullable, readonly, copy) NSString *key;
@property(readonly) BOOL ascending;
@property(nullable, readonly) SEL selector;
#if NS_BLOCKS_AVAILABLE
#if __BLOCKS__
- (id)initWithKey:(NSString *)key ascending:(BOOL)ascending comparator:(NSComparator)comparator;
#endif /* __BLOCKS__ */
#if __BLOCKS__
@property(nullable, readonly) NSComparator comparator;
#endif /* __BLOCKS__ */
#endif
- (NSComparisonResult)compareObject:(id)obj1 toObject:(id)obj2;
@property(readonly, retain) id reversedSortDescriptor;

@end

@interface NSSet (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors;

@end

@interface NSArray (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors;

@end

@interface NSMutableArray (NSSortDescriptorSorting)

- (void)sortUsingDescriptors:(NSArray *)sortDescriptors;

@end

@interface NSOrderedSet (NSSortDescriptorSorting)

- (NSArray *)sortedArrayUsingDescriptors:(NSArray *)sortDescriptors;

@end

@interface NSMutableOrderedSet (NSSortDescriptorSorting)

- (void)sortUsingDescriptors:(NSArray *)sortDescriptors;

@end

@interface NSSortDescriptor (NSSortDescriptorSecureCoding)
- (void)allowEvaluation;
@end
