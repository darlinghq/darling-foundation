// Tests -[NSOrderedSet sortedArrayUsingDescriptors:] on immutable and mutable
// ordered sets (empty, single/multi descriptors, tie stability, nil/empty
// descriptors).
// Public API docs: https://developer.apple.com/documentation/foundation/nsorderedset/sortedarray(using:)
#import <Foundation/NSSortDescriptor.h>
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface SortItem : NSObject {
    NSString *_group;
    NSInteger _rank;
}
+ (instancetype)itemWithGroup:(NSString *)group rank:(NSInteger)rank;
- (NSString *)group;
- (NSInteger)rank;
@end

@implementation SortItem
+ (instancetype)itemWithGroup:(NSString *)group rank:(NSInteger)rank {
    SortItem *it = [[self alloc] init];
    it->_group = [group copy];
    it->_rank = rank;
    return [it autorelease];
}
- (void)dealloc {
    [_group release];
    [super dealloc];
}
- (NSString *)group { return _group; }
- (NSInteger)rank { return _rank; }
@end

static int failures = 0;
#define CHECK(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg)); \
        failures++; \
    } \
} while (0)

int main(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    NSOrderedSet *empty = [NSOrderedSet orderedSet];
    NSSortDescriptor *byGroup = [NSSortDescriptor sortDescriptorWithKey:@"group" ascending:YES];
    NSSortDescriptor *byRankDesc = [NSSortDescriptor sortDescriptorWithKey:@"rank" ascending:NO];
    NSArray *sortedEmpty = [empty sortedArrayUsingDescriptors:@[byGroup]];
    CHECK(sortedEmpty != nil && [sortedEmpty count] == 0, "empty ordered set sorts to empty array");

    NSMutableOrderedSet *emptyMut = [NSMutableOrderedSet orderedSet];
    CHECK([[emptyMut sortedArrayUsingDescriptors:nil] count] == 0, "empty mutable nil descriptors");
    CHECK([[emptyMut sortedArrayUsingDescriptors:@[]] count] == 0, "empty mutable empty descriptors");

    SortItem *a = [SortItem itemWithGroup:@"b" rank:1];
    SortItem *b = [SortItem itemWithGroup:@"a" rank:2];
    SortItem *c = [SortItem itemWithGroup:@"a" rank:5];
    SortItem *d = [SortItem itemWithGroup:@"a" rank:5];

    NSMutableOrderedSet *mut = [NSMutableOrderedSet orderedSetWithObjects:a, b, c, d, nil];
    NSArray *multi = [mut sortedArrayUsingDescriptors:@[byGroup, byRankDesc]];
    CHECK([multi isKindOfClass:[NSArray class]] && ![multi isKindOfClass:[NSOrderedSet class]],
          "result is NSArray snapshot, not NSOrderedSet");
    CHECK([multi count] == 4, "mutable ordered set returns 4 items");
    CHECK([multi objectAtIndex:0] == c && [multi objectAtIndex:1] == d &&
          [multi objectAtIndex:2] == b && [multi objectAtIndex:3] == a,
          "multi-descriptor sort preserves equal-element order (c, d, b, a)");
    [mut removeAllObjects];
    CHECK([multi count] == 4 && [multi objectAtIndex:0] == c,
          "returned array is an independent snapshot after mutating source");

    NSOrderedSet *immut = [NSOrderedSet orderedSetWithObjects:a, b, c, nil];
    NSArray *single = [immut sortedArrayUsingDescriptors:@[byGroup]];
    CHECK([single count] == 3 && [single objectAtIndex:0] == b &&
          [single objectAtIndex:1] == c && [single objectAtIndex:2] == a,
          "immutable ordered set sort preserves input order on ties");
    NSArray *rev = [[immut reversedOrderedSet] sortedArrayUsingDescriptors:@[byGroup]];
    CHECK([rev count] == 3 && [rev objectAtIndex:0] == c &&
          [rev objectAtIndex:1] == b && [rev objectAtIndex:2] == a,
          "reversed ordered set preserves its reversed tie order");

    NSOrderedSet *nums = [NSOrderedSet orderedSetWithObjects:@2, @1, @3, nil];
    NSSortDescriptor *selfDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:NO];
    NSArray *selfSorted = [nums sortedArrayUsingDescriptors:@[selfDesc]];
    NSArray *expectedNums = @[@3, @2, @1];
    CHECK([selfSorted isEqualToArray:expectedNums], "key=nil descriptor sorts self");
    NSSortDescriptor *blkDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES comparator:^NSComparisonResult(id x, id y) {
        return [x compare:y];
    }];
    NSArray *expectedAsc = @[@1, @2, @3];
    CHECK([[nums sortedArrayUsingDescriptors:@[blkDesc]] isEqualToArray:expectedAsc], "block comparator descriptor sorts");

    NSArray *nilDesc = [immut sortedArrayUsingDescriptors:nil];
    NSArray *emptyDesc = [immut sortedArrayUsingDescriptors:@[]];
    NSArray *expectedOrder = @[a, b, c];
    CHECK([nilDesc isEqualToArray:expectedOrder], "nil descriptors keep order");
    CHECK([emptyDesc isEqualToArray:expectedOrder], "empty descriptors keep order");

    [pool drain];
    if (failures == 0)
        printf("PASS: ordered-set-sort-descriptors\n");
    return failures != 0;
}
