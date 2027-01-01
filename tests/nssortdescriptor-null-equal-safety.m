// Regression tests for NSSortDescriptor:
// - NSNull ordered like nil for selectors it lacks; passed on to comparator blocks
// - isEqual: and hash (selector, nil key, and block comparator)
// - Non-normalized comparison return values (e.g. -5 / +3) when descending
// - initWithKey:ascending:comparator:nil raises NSInvalidArgumentException
// - reversedSortDescriptor and compareObject:toObject: respect subclasses & -key overrides
// - NSArray/NSMutableArray/NSSet empty/single fast-paths, ownership, descriptor snapshot, and exception safety
// Build: clang nssortdescriptor-null-equal-safety.m -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures = 0;

static void expect(int cond, const char *name, int line)
{
    if (!cond)
    {
        printf("FAIL line %d: %s\n", line, name);
        failures++;
    }
}

#define EXPECT(cond, name) expect((cond), (name), __LINE__)

static int gBoxDeallocs = 0;

@interface NSNull (SortDescriptorTest)
- (NSComparisonResult)testCompareFromNull:(id)other;
@end

@implementation NSNull (SortDescriptorTest)
- (NSComparisonResult)testCompareFromNull:(id)other
{
    return NSOrderedDescending;
}
@end

@interface WideCompareBox : NSObject
{
    int _v;
}
- (id)initWithInt:(int)v;
- (int)intVal;
- (NSComparisonResult)wideCompare:(WideCompareBox *)other;
@end

@implementation WideCompareBox
- (id)initWithInt:(int)v
{
    self = [super init];
    if (self != nil)
    {
        _v = v;
    }
    return self;
}
- (void)dealloc
{
    gBoxDeallocs++;
    [super dealloc];
}
- (int)intVal { return _v; }
- (NSComparisonResult)wideCompare:(WideCompareBox *)other
{
    // Deliberately returns values outside {-1, 0, 1}.
    return (NSComparisonResult)(_v - other->_v);
}
@end

@interface SubSortDescriptor : NSSortDescriptor
@end

@implementation SubSortDescriptor
@end

@interface KeyOverrideDescriptor : NSSortDescriptor
- (NSString *)storedKey;
@end

@implementation KeyOverrideDescriptor
- (NSString *)key
{
    return @"v";
}
- (NSString *)storedKey
{
    return [super key];
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. NSNull handling in compareObject:toObject: and sorting.
    NSSortDescriptor *asc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES];
    NSSortDescriptor *desc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:NO];
    NSNull *nullVal = [NSNull null];

    EXPECT([asc compareObject:nullVal toObject:nil] == NSOrderedSame, "asc NSNull vs nil is Same");
    EXPECT([asc compareObject:nil toObject:nullVal] == NSOrderedSame, "asc nil vs NSNull is Same");
    EXPECT([asc compareObject:nullVal toObject:nullVal] == NSOrderedSame, "asc NSNull vs NSNull is Same");
    EXPECT([asc compareObject:nullVal toObject:@"a"] == NSOrderedAscending, "asc NSNull < a");
    EXPECT([asc compareObject:@"a" toObject:nullVal] == NSOrderedDescending, "asc a > NSNull");
    EXPECT([desc compareObject:nullVal toObject:@"a"] == NSOrderedDescending, "desc NSNull > a");
    EXPECT([desc compareObject:@"a" toObject:nullVal] == NSOrderedAscending, "desc a < NSNull");

    NSDictionary *dB = [NSDictionary dictionaryWithObject:@"b" forKey:@"v"];
    NSDictionary *dNull = [NSDictionary dictionaryWithObject:nullVal forKey:@"v"];
    NSDictionary *dA = [NSDictionary dictionaryWithObject:@"a" forKey:@"v"];
    NSArray *dicts = [NSArray arrayWithObjects:dB, dNull, dA, nil];
    NSSortDescriptor *byVAsc = [NSSortDescriptor sortDescriptorWithKey:@"v" ascending:YES];
    NSSortDescriptor *byVDesc = [NSSortDescriptor sortDescriptorWithKey:@"v" ascending:NO];
    NSArray *sortedAsc = [dicts sortedArrayUsingDescriptors:[NSArray arrayWithObject:byVAsc]];
    EXPECT([sortedAsc count] == 3 &&
           [sortedAsc objectAtIndex:0] == dNull &&
           [sortedAsc objectAtIndex:1] == dA &&
           [sortedAsc objectAtIndex:2] == dB,
        "ascending sort puts NSNull first");
    NSArray *sortedDesc = [dicts sortedArrayUsingDescriptors:[NSArray arrayWithObject:byVDesc]];
    EXPECT([sortedDesc count] == 3 &&
           [sortedDesc objectAtIndex:0] == dB &&
           [sortedDesc objectAtIndex:1] == dA &&
           [sortedDesc objectAtIndex:2] == dNull,
        "descending sort puts NSNull last");

    // 2. isEqual: and hash.
    NSSortDescriptor *k1 = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES];
    NSSortDescriptor *k2 = [NSSortDescriptor sortDescriptorWithKey:[NSString stringWithFormat:@"%s", "name"] ascending:YES selector:@selector(compare:)];
    NSSortDescriptor *kDesc = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:NO];
    NSSortDescriptor *kOther = [NSSortDescriptor sortDescriptorWithKey:@"other" ascending:YES];
    NSSortDescriptor *kSel = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)];
    NSSortDescriptor *kNil1 = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES];
    NSSortDescriptor *kNil2 = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES selector:@selector(compare:)];

    EXPECT([k1 isEqual:k2] && [k2 isEqual:k1], "equal key/asc/selector descriptors are equal");
    EXPECT([k1 hash] == [k2 hash], "equal descriptors have equal hash");
    NSSet *dedup = [NSSet setWithObjects:k1, k2, nil];
    EXPECT([dedup count] == 1, "equal descriptors deduplicate in NSSet");
    EXPECT([kNil1 isEqual:kNil2] && [kNil1 hash] == [kNil2 hash], "equal nil-key descriptors are equal with same hash");
    EXPECT(![k1 isEqual:kDesc], "different ascending compares unequal");
    EXPECT(![k1 isEqual:kOther], "different key compares unequal");
    EXPECT(![k1 isEqual:kSel], "different selector compares unequal");
    EXPECT(![k1 isEqual:kNil1] && ![kNil1 isEqual:k1], "non-nil vs nil key compares unequal symmetrically");
    EXPECT(![k1 isEqual:@"name"] && ![k1 isEqual:nil], "non-descriptor and nil compare unequal");

    // 3. Non-normalized comparison return values when ascending and descending.
    WideCompareBox *w1 = [[[WideCompareBox alloc] initWithInt:1] autorelease];
    WideCompareBox *w6 = [[[WideCompareBox alloc] initWithInt:6] autorelease];
    NSSortDescriptor *wideAsc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES selector:@selector(wideCompare:)];
    NSSortDescriptor *wideDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:NO selector:@selector(wideCompare:)];
    EXPECT([wideAsc compareObject:w1 toObject:w6] == NSOrderedAscending, "wide asc normalizes -5 to NSOrderedAscending");
    EXPECT([wideAsc compareObject:w6 toObject:w1] == NSOrderedDescending, "wide asc normalizes +5 to NSOrderedDescending");
    EXPECT([wideDesc compareObject:w1 toObject:w6] == NSOrderedDescending, "wide desc normalizes -5 to NSOrderedDescending");
    EXPECT([wideDesc compareObject:w6 toObject:w1] == NSOrderedAscending, "wide desc normalizes +5 to NSOrderedAscending");
    EXPECT([wideDesc compareObject:w1 toObject:[[[WideCompareBox alloc] initWithInt:1] autorelease]] == NSOrderedSame,
        "wide desc returns NSOrderedSame for 0");

    // 4. Subclass preservation and -key override in compareObject:toObject: and reversedSortDescriptor.
    SubSortDescriptor *subSel = [[[SubSortDescriptor alloc] initWithKey:@"name" ascending:YES selector:@selector(caseInsensitiveCompare:)] autorelease];
    id subRev = [subSel reversedSortDescriptor];
    EXPECT([subRev isKindOfClass:[SubSortDescriptor class]] && ![subRev ascending] &&
           [[subRev key] isEqualToString:@"name"] && [subRev selector] == @selector(caseInsensitiveCompare:),
        "reversedSortDescriptor preserves subclass and selector");
    EXPECT([[subRev reversedSortDescriptor] isEqual:subSel], "double reverse equals original");

    KeyOverrideDescriptor *ko = [[[KeyOverrideDescriptor alloc] initWithKey:nil ascending:YES] autorelease];
    EXPECT([ko compareObject:dA toObject:dB] == NSOrderedAscending, "compareObject:toObject: uses [self key] override");
    KeyOverrideDescriptor *koRev = (KeyOverrideDescriptor *)[ko reversedSortDescriptor];
    EXPECT([koRev isKindOfClass:[KeyOverrideDescriptor class]] &&
           [[koRev storedKey] isEqualToString:@"v"] &&
           [koRev compareObject:dA toObject:dB] == NSOrderedDescending,
        "reversedSortDescriptor passes [self key] override to initializer");

#if __BLOCKS__
    // 5. Block comparator nil guard, equality/hash (same vs distinct blocks), NSNull handling, and subclass reverse.
    volatile int nilCompCaught = 0;
    @try
    {
        NSSortDescriptor *bad = [[NSSortDescriptor alloc] initWithKey:@"name" ascending:YES comparator:nil];
        [bad release];
    }
    @catch (NSException *ex)
    {
        if ([[ex name] isEqualToString:NSInvalidArgumentException])
        {
            nilCompCaught = 1;
        }
    }
    EXPECT(nilCompCaught == 1, "initWithKey:ascending:comparator:nil raises NSInvalidArgumentException");

    NSComparator cmp = ^NSComparisonResult(id a, id b) {
        return [a compare:b];
    };
    NSComparator cmpOther = ^NSComparisonResult(id a, id b) {
        return [b compare:a];
    };
    NSSortDescriptor *b1 = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES comparator:cmp];
    NSSortDescriptor *b2 = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES comparator:cmp];
    NSSortDescriptor *bOther = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES comparator:cmpOther];
    EXPECT([b1 isEqual:b2] && [b1 hash] == [b2 hash], "same comparator block descriptors equal with same hash");
    EXPECT(![b1 isEqual:bOther], "distinct comparator blocks compare unequal");
    EXPECT(![b1 isEqual:k1] && ![k1 isEqual:b1], "comparator descriptor != selector descriptor");

    __block int blkCalledOnNull = 0;
    NSSortDescriptor *blkNullDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES comparator:^NSComparisonResult(id a, id b) {
        if (a == nullVal || b == nullVal)
        {
            blkCalledOnNull++;
            // NSNull last, unlike the nil ordering.
            return a == nullVal ? NSOrderedDescending : NSOrderedAscending;
        }
        return [a compare:b];
    }];
    EXPECT([blkNullDesc compareObject:nullVal toObject:@"a"] == NSOrderedDescending &&
           [blkNullDesc compareObject:@"a" toObject:nullVal] == NSOrderedAscending &&
           blkCalledOnNull == 2,
        "comparator block is called with NSNull and its order is used");
    EXPECT([blkNullDesc compareObject:nullVal toObject:nil] == NSOrderedDescending && blkCalledOnNull == 2,
        "nil is ordered before NSNull without calling the block");

    NSSortDescriptor *nullAware = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES selector:@selector(testCompareFromNull:)];
    EXPECT([nullAware compareObject:nullVal toObject:@"a"] == NSOrderedDescending,
        "a selector NSNull responds to is sent to it");

    SubSortDescriptor *subBlk = [[[SubSortDescriptor alloc] initWithKey:@"name" ascending:YES comparator:cmp] autorelease];
    id subBlkRev = [subBlk reversedSortDescriptor];
    EXPECT([subBlkRev isKindOfClass:[SubSortDescriptor class]] && ![subBlkRev ascending] && [subBlkRev comparator] == [subBlk comparator],
        "reversedSortDescriptor preserves subclass for block comparator");
#endif

    // 6. NSArray / NSMutableArray / NSSet empty/single fast-paths, ownership, snapshot, and exception safety.
    NSArray *emptyArr = [NSArray array];
    NSMutableArray *emptyMut = [NSMutableArray array];
    NSSet *emptySet = [NSSet set];
    EXPECT([[emptyArr sortedArrayUsingDescriptors:[NSArray arrayWithObject:asc]] count] == 0, "empty NSArray sorts to empty");
    EXPECT([[emptySet sortedArrayUsingDescriptors:[NSArray arrayWithObject:asc]] count] == 0, "empty NSSet sorts to empty");
    [emptyMut sortUsingDescriptors:[NSArray arrayWithObject:asc]];
    EXPECT([emptyMut count] == 0, "empty NSMutableArray sort is no-op");

    NSSortDescriptor *badKey = [NSSortDescriptor sortDescriptorWithKey:@"nonexistentKey" ascending:YES];
    NSArray *badDescs = [NSArray arrayWithObject:badKey];
    NSMutableArray *oneMut = [NSMutableArray arrayWithObject:@"only"];
    NSArray *oneCopy = [oneMut sortedArrayUsingDescriptors:badDescs];
    EXPECT(oneCopy != oneMut && [oneCopy classForCoder] == [NSArray class] &&
           [oneCopy count] == 1 && [[oneCopy objectAtIndex:0] isEqualToString:@"only"],
        "single-element NSMutableArray sortedArrayUsingDescriptors: returns immutable copy without calling descriptor");
    [oneMut sortUsingDescriptors:badDescs];
    EXPECT([oneMut count] == 1 && [[oneMut objectAtIndex:0] isEqualToString:@"only"],
        "single-element NSMutableArray sortUsingDescriptors: is a no-op");
    NSSet *oneSet = [NSSet setWithObject:@"only"];
    EXPECT([[oneSet sortedArrayUsingDescriptors:[NSArray arrayWithObject:asc]] count] == 1,
        "single-element NSSet sorts cleanly");

    NSMutableArray *ma = [NSMutableArray arrayWithObjects:@"c", @"a", @"b", nil];
    NSArray *copyOnEmpty = [ma sortedArrayUsingDescriptors:[NSArray array]];
    EXPECT(copyOnEmpty != ma && [copyOnEmpty classForCoder] == [NSArray class] && [copyOnEmpty isEqualToArray:ma],
        "NSMutableArray sortedArrayUsingDescriptors:@[] returns immutable copy");
    NSArray *copyOnNil = [ma sortedArrayUsingDescriptors:nil];
    EXPECT(copyOnNil != ma && [copyOnNil isEqualToArray:ma], "sortedArrayUsingDescriptors:nil returns copy");

    [ma sortUsingDescriptors:nil];
    [ma sortUsingDescriptors:[NSArray array]];
    EXPECT([[ma objectAtIndex:0] isEqualToString:@"c"] && [[ma objectAtIndex:2] isEqualToString:@"b"],
        "sortUsingDescriptors: nil/empty leaves NSMutableArray unchanged");

    NSSet *strSet = [NSSet setWithObjects:@"c", @"a", @"b", nil];
    EXPECT([[strSet sortedArrayUsingDescriptors:nil] count] == 3, "NSSet sortedArrayUsingDescriptors:nil returns all objects");
    EXPECT([[strSet sortedArrayUsingDescriptors:[NSArray array]] count] == 3, "NSSet sortedArrayUsingDescriptors:@[] returns all objects");

    // Exclusively owned heap elements in NSMutableArray stay alive across sortUsingDescriptors:.
    NSMutableArray *owned = [[NSMutableArray alloc] init];
    NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
    [owned addObject:[[[WideCompareBox alloc] initWithInt:30] autorelease]];
    [owned addObject:[[[WideCompareBox alloc] initWithInt:10] autorelease]];
    [owned addObject:[[[WideCompareBox alloc] initWithInt:20] autorelease]];
    [inner drain];
    int deallocsBefore = gBoxDeallocs;
    [owned sortUsingDescriptors:[NSArray arrayWithObject:wideAsc]];
    EXPECT(gBoxDeallocs == deallocsBefore && [owned count] == 3 &&
           [[owned objectAtIndex:0] intVal] == 10 &&
           [[owned objectAtIndex:1] intVal] == 20 &&
           [[owned objectAtIndex:2] intVal] == 30,
        "NSMutableArray sortUsingDescriptors: retains exclusively owned heap elements");
    [owned release];
    EXPECT(gBoxDeallocs == deallocsBefore + 3, "exclusively owned elements deallocate once on array release");

    // Exception safety on NSArray / NSMutableArray / NSSet.
    volatile int arrCaught = 0;
    @try
    {
        (void)[ma sortedArrayUsingDescriptors:badDescs];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        arrCaught = 1;
    }
    EXPECT(arrCaught == 1, "NSArray sortedArrayUsingDescriptors: propagates exception cleanly");

    volatile int mutCaught = 0;
    @try
    {
        [ma sortUsingDescriptors:badDescs];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        mutCaught = 1;
    }
    EXPECT(mutCaught == 1 && [[ma objectAtIndex:0] isEqualToString:@"c"] && [[ma objectAtIndex:2] isEqualToString:@"b"],
        "NSMutableArray sortUsingDescriptors: propagates exception and preserves array");

    volatile int setCaught = 0;
    @try
    {
        (void)[strSet sortedArrayUsingDescriptors:badDescs];
    }
    @catch (NSException *ex)
    {
        (void)ex;
        setCaught = 1;
    }
    EXPECT(setCaught == 1, "NSSet sortedArrayUsingDescriptors: propagates exception cleanly");

#if __BLOCKS__
    // Mutating sortDescriptors array inside comparator does not crash or corrupt sort.
    NSMutableArray *mutDescArr = [NSMutableArray array];
    NSSortDescriptor *mutatingDesc = [NSSortDescriptor sortDescriptorWithKey:nil ascending:YES comparator:^NSComparisonResult(id a, id b) {
        [mutDescArr removeAllObjects];
        return [a compare:b];
    }];
    [mutDescArr addObject:mutatingDesc];
    NSArray *snapSorted = [ma sortedArrayUsingDescriptors:mutDescArr];
    EXPECT([[snapSorted objectAtIndex:0] isEqualToString:@"a"] && [[snapSorted objectAtIndex:2] isEqualToString:@"c"],
        "NSArray sortedArrayUsingDescriptors: snapshots descriptors");

    [mutDescArr addObject:mutatingDesc];
    [ma sortUsingDescriptors:mutDescArr];
    EXPECT([[ma objectAtIndex:0] isEqualToString:@"a"] && [[ma objectAtIndex:2] isEqualToString:@"c"],
        "NSMutableArray sortUsingDescriptors: snapshots descriptors");

    [mutDescArr addObject:mutatingDesc];
    NSArray *setSnapSorted = [strSet sortedArrayUsingDescriptors:mutDescArr];
    EXPECT([[setSnapSorted objectAtIndex:0] isEqualToString:@"a"] && [[setSnapSorted objectAtIndex:2] isEqualToString:@"c"],
        "NSSet sortedArrayUsingDescriptors: snapshots descriptors");
#endif

    [pool drain];
    if (failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    printf("FAILED (%d)\n", failures);
    return 1;
}
