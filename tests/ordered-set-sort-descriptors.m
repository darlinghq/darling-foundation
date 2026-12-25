// Tests -[NSOrderedSet sortedArrayUsingDescriptors:] and
// -[NSMutableOrderedSet sortUsingDescriptors:] on immutable and mutable
// ordered sets (empty, single/multi descriptors, tie stability, nil/empty
// descriptors, single-element, exclusive-ownership retention, exception safety).
// Public API docs:
// https://developer.apple.com/documentation/foundation/nsorderedset/sortedarray(using:)
// https://developer.apple.com/documentation/foundation/nsmutableorderedset/sort(using:)
#import <Foundation/NSSortDescriptor.h>
#import <Foundation/Foundation.h>
#include <stdio.h>

static int gSortItemDeallocs = 0;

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
    gSortItemDeallocs++;
    [_group release];
    [super dealloc];
}
- (NSString *)group { return _group; }
- (NSInteger)rank { return _rank; }
@end

@interface KVOHolder : NSObject {
    NSMutableOrderedSet *_items;
}
@property (nonatomic, retain) NSMutableOrderedSet *items;
@end

@implementation KVOHolder
@synthesize items = _items;
- (id)init {
    self = [super init];
    if (self) _items = [[NSMutableOrderedSet alloc] init];
    return self;
}
- (void)dealloc {
    [_items release];
    [super dealloc];
}
@end

@interface KVOTracker : NSObject {
    int _count;
    NSKeyValueChange _lastKind;
    NSIndexSet *_lastIndexes;
}
- (int)count;
- (NSKeyValueChange)lastKind;
- (NSIndexSet *)lastIndexes;
@end

@implementation KVOTracker
- (void)dealloc {
    [_lastIndexes release];
    [super dealloc];
}
- (int)count { return _count; }
- (NSKeyValueChange)lastKind { return _lastKind; }
- (NSIndexSet *)lastIndexes { return _lastIndexes; }
- (void)observeValueForKeyPath:(NSString *)kp ofObject:(id)obj change:(NSDictionary *)change context:(void *)ctx {
    _count++;
    _lastKind = [[change objectForKey:NSKeyValueChangeKindKey] unsignedIntegerValue];
    [_lastIndexes release];
    _lastIndexes = [[change objectForKey:NSKeyValueChangeIndexesKey] copy];
}
@end

@interface CustomMutableOrderedSet : NSMutableOrderedSet {
    NSMutableOrderedSet *_backing;
}
@end

@implementation CustomMutableOrderedSet
- (id)init {
    self = [super init];
    if (self) _backing = [[NSMutableOrderedSet alloc] init];
    return self;
}
- (void)dealloc {
    [_backing release];
    [super dealloc];
}
- (NSUInteger)count { return [_backing count]; }
- (id)objectAtIndex:(NSUInteger)idx { return [_backing objectAtIndex:idx]; }
- (NSUInteger)indexOfObject:(id)object { return [_backing indexOfObject:object]; }
- (void)insertObject:(id)object atIndex:(NSUInteger)idx { [_backing insertObject:object atIndex:idx]; }
- (void)removeObjectAtIndex:(NSUInteger)idx { [_backing removeObjectAtIndex:idx]; }
- (void)replaceObjectAtIndex:(NSUInteger)idx withObject:(id)object { [_backing replaceObjectAtIndex:idx withObject:object]; }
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

    // In-place -[NSMutableOrderedSet sortUsingDescriptors:]
    NSMutableOrderedSet *mutEmpty = [NSMutableOrderedSet orderedSet];
    [mutEmpty sortUsingDescriptors:@[byGroup]];
    [mutEmpty sortUsingDescriptors:nil];
    CHECK([mutEmpty count] == 0, "sortUsingDescriptors: on empty mutable ordered set is a no-op");

    NSMutableOrderedSet *mutOne = [NSMutableOrderedSet orderedSetWithObject:a];
    [mutOne sortUsingDescriptors:@[byGroup]];
    CHECK([mutOne count] == 1 && [mutOne objectAtIndex:0] == a, "sortUsingDescriptors: on single-element set keeps element");

    NSArray *expectedMut = @[a, b, c, d];
    NSMutableOrderedSet *mutInPlace = [NSMutableOrderedSet orderedSetWithObjects:a, b, c, d, nil];
    [mutInPlace sortUsingDescriptors:nil];
    CHECK([[mutInPlace array] isEqualToArray:expectedMut], "sortUsingDescriptors:nil preserves order");
    [mutInPlace sortUsingDescriptors:@[]];
    CHECK([[mutInPlace array] isEqualToArray:expectedMut], "sortUsingDescriptors:@[] preserves order");

    [mutInPlace sortUsingDescriptors:@[byGroup, byRankDesc]];
    CHECK([mutInPlace count] == 4 &&
          [mutInPlace objectAtIndex:0] == c && [mutInPlace objectAtIndex:1] == d &&
          [mutInPlace objectAtIndex:2] == b && [mutInPlace objectAtIndex:3] == a,
          "sortUsingDescriptors: sorts in place with multi-descriptor tie stability (c, d, b, a)");
    CHECK([mutInPlace containsObject:a] &&
          [mutInPlace indexOfObject:c] == 0 && [mutInPlace indexOfObject:d] == 1 &&
          [mutInPlace indexOfObject:b] == 2 && [mutInPlace indexOfObject:a] == 3,
          "hash/index table remains consistent for all 4 elements after sortUsingDescriptors:");

    // key == nil, selector:, and block comparator on NSMutableOrderedSet, plus mutable descriptors snapshot
    NSMutableOrderedSet *mutNums = [NSMutableOrderedSet orderedSetWithObjects:@2, @1, @3, nil];
    [mutNums sortUsingDescriptors:@[selfDesc]];
    CHECK([[mutNums array] isEqualToArray:expectedNums], "mutable key=nil descending sort");
    NSMutableArray *mutDescArr = [NSMutableArray array];
    NSSortDescriptor *mutatingDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES comparator:^NSComparisonResult(id x, id y) {
        [mutDescArr removeAllObjects];
        return [x compare:y];
    }];
    [mutDescArr addObject:mutatingDesc];
    [mutNums sortUsingDescriptors:mutDescArr];
    CHECK([[mutNums array] isEqualToArray:expectedAsc], "mutable sortUsingDescriptors: snapshots descriptors across comparator");
    NSMutableOrderedSet *mutStrs = [NSMutableOrderedSet orderedSetWithObjects:@"b", @"A", @"c", nil];
    NSSortDescriptor *caseInsens = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES selector:@selector(caseInsensitiveCompare:)];
    [mutStrs sortUsingDescriptors:@[caseInsens]];
    NSArray *expectedStrs = @[@"A", @"b", @"c"];
    CHECK([[mutStrs array] isEqualToArray:expectedStrs], "mutable sortUsingDescriptors: supports custom selector");

    // Exclusive ownership: elements held only by the mutable ordered set stay alive and balance deallocs.
    NSMutableOrderedSet *owned = [[NSMutableOrderedSet alloc] init];
    {
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        [owned addObject:[SortItem itemWithGroup:@"z" rank:1]];
        [owned addObject:[SortItem itemWithGroup:@"a" rank:2]];
        [owned addObject:[SortItem itemWithGroup:@"m" rank:3]];
        [inner drain];
    }
    int deallocBefore = gSortItemDeallocs;
    [owned sortUsingDescriptors:@[byGroup]];
    CHECK(gSortItemDeallocs == deallocBefore && [owned count] == 3 &&
          [[[owned objectAtIndex:0] group] isEqualToString:@"a"] &&
          [[[owned objectAtIndex:1] group] isEqualToString:@"m"] &&
          [[[owned objectAtIndex:2] group] isEqualToString:@"z"],
          "sortUsingDescriptors: retains exclusively owned elements safely");
    [owned release];
    CHECK(gSortItemDeallocs == deallocBefore + 3, "sortUsingDescriptors: releases all 3 owned elements on set dealloc");

    // KVO proxy: emits a single NSKeyValueChangeReplacement for 0..<count.
    NSArray *expectedABC = @[@"a", @"b", @"c"];
    KVOHolder *holder = [[KVOHolder alloc] init];
    [holder.items addObjectsFromArray:@[@"c", @"a", @"b"]];
    KVOTracker *tracker = [[KVOTracker alloc] init];
    [holder addObserver:tracker forKeyPath:@"items" options:0 context:NULL];
    NSMutableOrderedSet *proxy = [holder mutableOrderedSetValueForKey:@"items"];
    [proxy sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:nil ascending:YES]]];
    [holder removeObserver:tracker forKeyPath:@"items"];
    CHECK([[holder.items array] isEqualToArray:expectedABC], "KVO proxy sortUsingDescriptors: sorts backing set");
    CHECK([tracker count] == 1 && [tracker lastKind] == NSKeyValueChangeReplacement &&
          [[tracker lastIndexes] isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)]],
          "KVO proxy emits a single NSKeyValueChangeReplacement notification for 0..<count");
    [tracker release];
    [holder release];

    // Custom primitive-only NSMutableOrderedSet subclass.
    CustomMutableOrderedSet *custom = [[CustomMutableOrderedSet alloc] init];
    [custom addObjectsFromArray:@[@"c", @"a", @"b"]];
    [custom sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:nil ascending:YES]]];
    CHECK([[custom array] isEqualToArray:expectedABC], "custom NSMutableOrderedSet subclass sorts in place");
    [custom release];

    // Exception safety: throwing comparator/key leaves ordered set unchanged.
    NSMutableOrderedSet *excSet = [NSMutableOrderedSet orderedSetWithObjects:a, b, nil];
    NSSortDescriptor *badKey = [NSSortDescriptor sortDescriptorWithKey:@"nonexistentKey" ascending:YES];
    BOOL threw = NO;
    @try {
        [excSet sortUsingDescriptors:@[badKey]];
    } @catch (NSException *ex) {
        threw = YES;
    }
    CHECK(threw && [excSet count] == 2 && [excSet objectAtIndex:0] == a && [excSet objectAtIndex:1] == b,
          "sortUsingDescriptors: preserves elements when descriptor raises");

    [pool drain];
    if (failures == 0)
        printf("PASS: ordered-set-sort-descriptors\n");
    return failures != 0;
}
