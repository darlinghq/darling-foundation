#import <Foundation/NSObject.h>
#import <Foundation/NSRange.h>

@interface NSIndexPath : NSObject <NSCopying, NSSecureCoding>
{
    NSUInteger *_indexes;
    NSUInteger _hash;
    NSUInteger _length;
}

+ (instancetype)indexPathWithIndex:(NSUInteger)index;
+ (instancetype)indexPathWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length;
- (instancetype)initWithIndex:(NSUInteger)index;
- (instancetype)initWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length;
- (NSIndexPath *)indexPathByAddingIndex:(NSUInteger)index;
- (NSIndexPath *)indexPathByRemovingLastIndex;
- (NSUInteger)indexAtPosition:(NSUInteger)position;
@property (readonly) NSUInteger length;
- (void)getIndexes:(NSUInteger *)indexes;
- (NSComparisonResult)compare:(NSIndexPath *)otherObject;

@end

@interface NSIndexPath (NSIndexPathRangeAccess)
- (void)getIndexes:(NSUInteger *)indexes range:(NSRange)positionRange;
@end
