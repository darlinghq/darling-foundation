#import <Foundation/Foundation.h>
#include <limits.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

static NSIndexSet *setFromMask(unsigned mask, unsigned width)
{
    NSMutableIndexSet *s = [NSMutableIndexSet indexSet];
    for (unsigned i = 0; i < width; i++)
    {
        if (mask & (1u << i)) [s addIndex:i];
    }
    return s;
}

static unsigned expectedShiftedMask(unsigned mask, unsigned index, int delta)
{
    unsigned out = 0;
    if (delta == 0) return mask;
    if (delta > 0)
    {
        for (unsigned i = 0; i < 8; i++)
        {
            if (!(mask & (1u << i))) continue;
            unsigned ni = (i >= index) ? (i + (unsigned)delta) : i;
            out |= (1u << ni);
        }
        return out;
    }
    unsigned neg = (unsigned)(-delta);
    unsigned delStart = (index > neg) ? (index - neg) : 0;
    unsigned delEnd = (neg > index) ? neg : index;
    for (unsigned i = 0; i < 8; i++)
    {
        if (!(mask & (1u << i))) continue;
        if (i < delStart) out |= (1u << i);
        else if (i >= delEnd) out |= (1u << (i - neg));
    }
    return out;
}

static void testShiftIndexes(void)
{
    /* 1. Single-range negative shift cases (previously shifted < index or wrong split half) */
    NSMutableIndexSet *s1 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 10)];
    [s1 shiftIndexesStartingAtIndex:15 by:-2];
    CHECK([s1 isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 8)]],
          "single range [10,20) shift(15, -2) wrong: first=%lu last=%lu count=%lu",
          (unsigned long)[s1 firstIndex], (unsigned long)[s1 lastIndex], (unsigned long)[s1 count]);

    NSMutableIndexSet *s2 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 5)];
    [s2 shiftIndexesStartingAtIndex:12 by:-10];
    CHECK([s2 isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(2, 3)]],
          "single range [10,15) shift(12, -10) wrong: first=%lu last=%lu count=%lu",
          (unsigned long)[s2 firstIndex], (unsigned long)[s2 lastIndex], (unsigned long)[s2 count]);

    NSMutableIndexSet *s3 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 10)];
    [s3 shiftIndexesStartingAtIndex:2 by:-5];
    CHECK([s3 isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 5)]],
          "single range [0,10) shift(2, -5) wrong");

    NSMutableIndexSet *s4 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 6)];
    [s4 shiftIndexesStartingAtIndex:0 by:-5];
    CHECK([s4 isEqualToIndexSet:[NSIndexSet indexSetWithIndex:0]], "single range [0,6) shift(0, -5) wrong");

    /* 2. Multi-range negative shift: UAF on full drop, sorting, merging, NSIntegerMin */
    NSMutableIndexSet *m1 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)];
    [m1 addIndexesInRange:NSMakeRange(10, 3)];
    [m1 shiftIndexesStartingAtIndex:5 by:-100];
    CHECK([m1 count] == 0 && [m1 firstIndex] == NSNotFound, "multi-range full negative shift failed");

    NSMutableIndexSet *m2 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(5, 3)];
    [m2 addIndexesInRange:NSMakeRange(20, 3)];
    [m2 shiftIndexesStartingAtIndex:20 by:-20];
    CHECK([m2 isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)]],
          "multi-range negative shift overwriting earlier range failed");

    NSMutableIndexSet *m3 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)];
    [m3 addIndexesInRange:NSMakeRange(10, 3)];
    [m3 shiftIndexesStartingAtIndex:10 by:-7];
    CHECK([m3 isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 6)]],
          "multi-range negative shift merge failed");

    NSMutableIndexSet *mMin = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)];
    [mMin addIndexesInRange:NSMakeRange(10, 3)];
    [mMin shiftIndexesStartingAtIndex:5 by:NSIntegerMin];
    CHECK([mMin count] == 0, "multi-range NSIntegerMin shift failed");

    /* 3. Positive shift overflow atomicity & exact NSNotFound - 1 boundary & index==NSNotFound negative shift */
    NSMutableIndexSet *ov = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)];
    [ov addIndexesInRange:NSMakeRange(NSNotFound - 3, 2)];
    NSIndexSet *ovBefore = [[ov copy] autorelease];
    BOOL threw = NO;
    @try { [ov shiftIndexesStartingAtIndex:0 by:5]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSRangeException]; }
    CHECK(threw && [ov isEqualToIndexSet:ovBefore], "positive shift overflow mutated set before raising");

    NSMutableIndexSet *edge = [NSMutableIndexSet indexSetWithIndex:0];
    [edge shiftIndexesStartingAtIndex:0 by:(NSInteger)(NSNotFound - 1)];
    CHECK([edge count] == 1 && [edge firstIndex] == NSNotFound - 1, "shift to NSNotFound - 1 failed");

    NSMutableIndexSet *hi = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(NSNotFound - 3, 3)];
    [hi shiftIndexesStartingAtIndex:NSNotFound by:-2];
    CHECK([hi count] == 1 && [hi firstIndex] == NSNotFound - 3, "shift(NSNotFound, -2) failed");

    /* Cache invalidation on negative shift across an empty gap (count/containsIndex populate cache first) */
    NSMutableIndexSet *cached = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)];
    [cached addIndexesInRange:NSMakeRange(20, 2)];
    CHECK([cached count] == 4 && [cached containsIndex:20] && ![cached containsIndex:15], "cache warmup failed");
    [cached shiftIndexesStartingAtIndex:18 by:-5];
    CHECK([cached count] == 4 && [cached containsIndex:15] && ![cached containsIndex:20],
          "negative shift across empty gap left stale cache");

    /* Positive shift with last >= NSNotFound must raise NSRangeException (no unsigned underflow) */
    NSMutableIndexSet *beyond = [NSMutableIndexSet indexSetWithIndex:NSNotFound];
    threw = NO;
    @try { [beyond shiftIndexesStartingAtIndex:0 by:1]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSRangeException]; }
    CHECK(threw, "positive shift with last == NSNotFound did not raise NSRangeException");

    /* 4. Exhaustive 8-bit oracle: all 256 subsets x index 0..8 x delta -9..+8 */
    int exhaustFails = 0;
    for (unsigned mask = 0; mask < 256 && exhaustFails < 5; mask++)
    {
        @autoreleasepool {
            NSIndexSet *base = setFromMask(mask, 8);
            for (unsigned idx = 0; idx <= 8 && exhaustFails < 5; idx++)
            {
                for (int d = -9; d <= 8 && exhaustFails < 5; d++)
                {
                    NSMutableIndexSet *got = [[base mutableCopy] autorelease];
                    [got shiftIndexesStartingAtIndex:idx by:d];
                    unsigned expMask = expectedShiftedMask(mask, idx, d);
                    NSIndexSet *exp = setFromMask(expMask, 16);
                    if (![got isEqualToIndexSet:exp])
                    {
                        fprintf(stderr, "FAIL: exhaustive shift mask=0x%02x idx=%u d=%d\n", mask, idx, d);
                        exhaustFails++;
                        gFailures++;
                    }
                }
            }
        }
    }
}

static void testStopAndOverflowEnumeration(void)
{
#if __BLOCKS__
    NSMutableIndexSet *multi = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 3)];
    [multi addIndexesInRange:NSMakeRange(10, 3)];
    [multi addIndexesInRange:NSMakeRange(20, 3)];

    /* 1. *stop = YES stops outer DL_FOREACH across multiple ranges */
    __block NSUInteger visited = 0;
    NSUInteger found = [multi indexWithOptions:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        visited++;
        if (idx == 2) *stop = YES;
        return NO;
    }];
    CHECK(found == NSNotFound && visited == 2, "indexWithOptions:0 ignored *stop across ranges (visited=%lu)", (unsigned long)visited);

    visited = 0;
    found = [multi indexInRange:NSMakeRange(0, 30) options:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        visited++;
        if (idx == 2) *stop = YES;
        return NO;
    }];
    CHECK(found == NSNotFound && visited == 2, "indexInRange:options:0 ignored *stop across ranges (visited=%lu)", (unsigned long)visited);

    visited = 0;
    NSIndexSet *res = [multi indexesWithOptions:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        visited++;
        if (idx == 2) *stop = YES;
        return YES;
    }];
    CHECK([res isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)]] && visited == 2,
          "indexesWithOptions:0 ignored *stop across ranges (visited=%lu count=%lu)",
          (unsigned long)visited, (unsigned long)[res count]);

    visited = 0;
    res = [multi indexesInRange:NSMakeRange(0, 30) options:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        visited++;
        if (idx == 2) *stop = YES;
        return YES;
    }];
    CHECK([res isEqualToIndexSet:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)]] && visited == 2,
          "indexesInRange:options:0 ignored *stop across ranges (visited=%lu count=%lu)",
          (unsigned long)visited, (unsigned long)[res count]);

    /* 2. Overflowing filter range NSMakeRange(5, NSUIntegerMax) on single-range and multi-range */
    NSRange huge = NSMakeRange(5, NSUIntegerMax);
    NSMutableIndexSet *expectedTail = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 3)];
    [expectedTail addIndexesInRange:NSMakeRange(20, 3)];

    NSMutableIndexSet *seenIdx = [NSMutableIndexSet indexSet];
    [multi enumerateIndexesInRange:huge options:0 usingBlock:^(NSUInteger idx, BOOL *stop) {
        (void)stop;
        [seenIdx addIndex:idx];
    }];
    CHECK([seenIdx isEqualToIndexSet:expectedTail], "enumerateIndexesInRange huge filter overflowed");

    NSMutableIndexSet *seenRng = [NSMutableIndexSet indexSet];
    [multi enumerateRangesInRange:huge options:0 usingBlock:^(NSRange r, BOOL *stop) {
        (void)stop;
        [seenRng addIndexesInRange:r];
    }];
    CHECK([seenRng isEqualToIndexSet:expectedTail], "enumerateRangesInRange huge filter overflowed");

    NSUInteger firstTail = [multi indexInRange:huge options:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        (void)stop;
        return idx >= 10;
    }];
    CHECK(firstTail == 10, "indexInRange huge filter overflowed (got %lu)", (unsigned long)firstTail);

    NSIndexSet *allTail = [multi indexesInRange:huge options:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        (void)idx; (void)stop;
        return YES;
    }];
    CHECK([allTail isEqualToIndexSet:expectedTail], "indexesInRange huge filter overflowed");

    NSIndexSet *single = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 3)];
    NSIndexSet *singleTail = [single indexesInRange:huge options:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
        (void)idx; (void)stop;
        return YES;
    }];
    CHECK([singleTail isEqualToIndexSet:single], "single-range indexesInRange huge filter overflowed");

    /* 3. Throwing predicate unwinds cleanly (including >64 ranges heap buffer in reverse path) */
    BOOL caught = NO;
    @try {
        (void)[multi indexesWithOptions:0 passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            (void)stop;
            if (idx == 10) [NSException raise:@"TestPredBoom" format:@"boom"];
            return YES;
        }];
    } @catch (NSException *e) { caught = [[e name] isEqualToString:@"TestPredBoom"]; }
    CHECK(caught, "throwing predicate in indexesWithOptions:0 did not propagate");

    NSMutableIndexSet *many = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < 70; i++) [many addIndex:i * 3];
    caught = NO;
    @try {
        (void)[many indexesWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            (void)stop;
            if (idx == 150) [NSException raise:@"TestPredBoom" format:@"boom"];
            return YES;
        }];
    } @catch (NSException *e) { caught = [[e name] isEqualToString:@"TestPredBoom"]; }
    CHECK(caught, "throwing predicate in reverse >64-range indexesWithOptions: did not propagate");
#endif
}

static void testRemovingTheVisitedIndex(void)
{
#if __BLOCKS__
    const NSRange all = NSMakeRange(0, 10);
    for (int method = 0; method < 8; method++)
    {
        // {1}, {3,4}, {6}: removing a whole range frees its node, and with one range left the list goes too
        NSMutableIndexSet *set = [NSMutableIndexSet indexSetWithIndex:1];
        [set addIndexesInRange:NSMakeRange(3, 2)];
        [set addIndex:6];
        NSIndexSet *before = [[set copy] autorelease];
        NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
        void (^remove)(NSUInteger, BOOL *) = ^(NSUInteger idx, BOOL *stop) {
            (void)stop;
            [seen addIndex:idx];
            [set removeIndex:idx];
        };
        BOOL (^removeAndPass)(NSUInteger, BOOL *) = ^BOOL(NSUInteger idx, BOOL *stop) {
            remove(idx, stop);
            return YES;
        };
        BOOL (^removeAndFail)(NSUInteger, BOOL *) = ^BOOL(NSUInteger idx, BOOL *stop) {
            remove(idx, stop);
            return NO;
        };
        void (^removeRange)(NSRange, BOOL *) = ^(NSRange range, BOOL *stop) {
            (void)stop;
            [seen addIndexesInRange:range];
            [set removeIndexesInRange:range];
        };
        switch (method)
        {
            case 0:
                CHECK([set indexWithOptions:0 passingTest:removeAndFail] == NSNotFound, "indexWithOptions: found one");
                break;
            case 1:
                CHECK([set indexInRange:all options:0 passingTest:removeAndFail] == NSNotFound, "indexInRange: found one");
                break;
            case 2:
                CHECK([[set indexesWithOptions:0 passingTest:removeAndPass] isEqualToIndexSet:before],
                      "indexesWithOptions: wrong result");
                break;
            case 3:
                CHECK([[set indexesInRange:all options:0 passingTest:removeAndPass] isEqualToIndexSet:before],
                      "indexesInRange: wrong result");
                break;
            case 4:
                [set enumerateIndexesUsingBlock:remove];
                break;
            case 5:
                [set enumerateIndexesInRange:all options:0 usingBlock:remove];
                break;
            case 6:
                [set enumerateRangesUsingBlock:removeRange];
                break;
            case 7:
                [set enumerateRangesInRange:all options:0 usingBlock:removeRange];
                break;
        }
        CHECK([seen isEqualToIndexSet:before], "method %d visited %lu of %lu indexes", method,
              (unsigned long)[seen count], (unsigned long)[before count]);
        CHECK([set count] == 0, "method %d left %lu indexes", method, (unsigned long)[set count]);
    }
#endif
}

int main(void)
{
    @autoreleasepool {
        testShiftIndexes();
        testStopAndOverflowEnumeration();
        testRemovingTheVisitedIndex();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
