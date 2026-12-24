// Tests for NSIndexSet / NSMutableIndexSet cache, binary search, reverse enum, and mutator fixes.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int g_failures;

static void check(const char *label, int ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    g_failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        // 1. Multi-range set with > 32 ranges (exercises flat-array cache + binary search).
        NSMutableIndexSet *m = [NSMutableIndexSet indexSet];
        for (NSUInteger i = 0; i < 64; i++)
            [m addIndexesInRange:NSMakeRange(i * 10, 3)];
        check("multi count == 192", [m count] == 192);
        check("multi rangeAtIndex 0", NSEqualRanges([m rangeAtIndex:0], NSMakeRange(0, 3)));
        check("multi rangeAtIndex 63", NSEqualRanges([m rangeAtIndex:63], NSMakeRange(630, 3)));
        check("multi containsIndex hit/miss", [m containsIndex:312] && ![m containsIndex:313]);
        check("multi indexGreaterThanOrEqualTo range end", [m indexGreaterThanOrEqualToIndex:22] == 22);
        check("multi indexGreaterThanOrEqualTo gap", [m indexGreaterThanOrEqualToIndex:23] == 30);
        check("multi indexGreaterThanIndex edge", [m indexGreaterThanIndex:22] == 30 && [m indexGreaterThanIndex:632] == NSNotFound);
        check("multi indexLessThanOrEqualToIndex gap/hit", [m indexLessThanOrEqualToIndex:25] == 22 && [m indexLessThanOrEqualToIndex:21] == 21);
        check("multi indexLessThanIndex edge", [m indexLessThanIndex:20] == 12 && [m indexLessThanIndex:0] == NSNotFound);
        check("multi containsIndexesInRange", [m containsIndexesInRange:NSMakeRange(50, 3)] && ![m containsIndexesInRange:NSMakeRange(50, 4)]);
        check("multi intersectsIndexesInRange", [m intersectsIndexesInRange:NSMakeRange(49, 2)] && ![m intersectsIndexesInRange:NSMakeRange(53, 7)]);
        check("multi countOfIndexesInRange", [m countOfIndexesInRange:NSMakeRange(12, 20)] == 6);

        // 2. Empty {0, 0} and overflow ranges.
        check("empty range intersects == NO", ![m intersectsIndexesInRange:NSMakeRange(0, 0)]);
        check("empty range count == 0", [m countOfIndexesInRange:NSMakeRange(0, 0)] == 0);
        NSUInteger buf[4] = {99, 99, 99, 99};
        NSRange emptyR = NSMakeRange(0, 0);
        check("empty range getIndexes == 0", [m getIndexes:buf maxCount:4 inIndexRange:&emptyR] == 0);
        check("overflow containsIndexesInRange == NO", ![m containsIndexesInRange:NSMakeRange(NSUIntegerMax, 2)]);

        // 3. Equality, containsIndexes (including empty), copyWithZone.
        NSIndexSet *imm = [m copy];
        NSIndexSet *imm2 = [imm copy];
        check("immutable copy retains self", imm2 == imm);
        check("isEqualToIndexSet true", [m isEqualToIndexSet:imm]);
        check("isEqualToIndexSet nil false", ![m isEqualToIndexSet:nil]);
        NSIndexSet *empty = [NSIndexSet indexSet];
        check("empty containsIndexes:empty == YES", [empty containsIndexes:empty]);
        check("multi containsIndexes:imm == YES", [m containsIndexes:imm]);
        [imm2 release];
        [imm release];

        // 4. Reverse enumeration from 0 & subrange clipping.
        __block NSUInteger lastSeen = NSUIntegerMax;
        __block BOOL strictDesc = YES;
        __block NSUInteger seenCount = 0;
        NSRange sub = NSMakeRange(11, 21); // covers [11,2] (11,12), [20,3] (20,21,22), [30,2] (30,31)
        [m enumerateIndexesInRange:sub options:NSEnumerationReverse usingBlock:^(NSUInteger idx, BOOL *stop) {
            if (idx >= lastSeen) strictDesc = NO;
            lastSeen = idx;
            seenCount++;
        }];
        check("reverse enum subrange exact & desc", strictDesc && seenCount == 7 && lastSeen == 11);

        __block NSUInteger clippedRanges = 0;
        __block BOOL allClipped = YES;
        [m enumerateRangesInRange:sub options:NSEnumerationReverse usingBlock:^(NSRange r, BOOL *stop) {
            clippedRanges++;
            if (r.location < 11 || NSMaxRange(r) > 32) allClipped = NO;
        }];
        check("reverse enumerateRangesInRange clips", clippedRanges == 3 && allClipped);

        NSUInteger revIdx = [m indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            return idx == 0;
        }];
        check("reverse indexWithOptions reaches 0", revIdx == 0);

        // 5. Concurrent index/indexes passingTest.
        NSIndexSet *evens = [m indexesWithOptions:NSEnumerationConcurrent passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            return (idx % 2) == 0;
        }];
        check("concurrent indexesWithOptions count", [evens count] == 128);
        NSUInteger hit = [m indexWithOptions:NSEnumerationConcurrent passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            return idx == 311;
        }];
        check("concurrent indexWithOptions hit", hit == 311);

        // 6. NSMutableIndexSet addIndexes, removeIndexes:self, remove all ranges, shifts.
        NSMutableIndexSet *other = [NSMutableIndexSet indexSet];
        [other addIndexes:m];
        check("addIndexes O(R) equals", [other isEqualToIndexSet:m]);
        [other removeIndexes:other];
        check("removeIndexes:self empties", [other count] == 0);

        [other addIndexesInRange:NSMakeRange(0, 2)];
        [other addIndexesInRange:NSMakeRange(10, 2)];
        [other removeIndexesInRange:NSMakeRange(0, 20)];
        check("removeIndexesInRange removes all ranges cleanly", [other count] == 0 && [other firstIndex] == NSNotFound);

        NSMutableIndexSet *sh1 = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 10)];
        [sh1 shiftIndexesStartingAtIndex:5 by:10];
        check("shift single split", [sh1 count] == 10 && [sh1 containsIndex:4] && ![sh1 containsIndex:5] && [sh1 containsIndex:15] && [sh1 lastIndex] == 19);
        [sh1 shiftIndexesStartingAtIndex:17 by:5];
        check("shift multi split", [sh1 count] == 10 && [sh1 containsIndex:16] && ![sh1 containsIndex:17] && [sh1 containsIndex:22] && [sh1 lastIndex] == 24);

        // Single-range overflow remove.
        NSMutableIndexSet *ovf = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(10, 5)];
        [ovf removeIndexesInRange:NSMakeRange(5, NSUIntegerMax)];
        check("single-range overflow remove clears", [ovf count] == 0);
        // Multi-range head and middle range removal.
        NSMutableIndexSet *hm = [NSMutableIndexSet indexSet];
        [hm addIndexesInRange:NSMakeRange(0, 2)];
        [hm addIndexesInRange:NSMakeRange(10, 2)];
        [hm addIndexesInRange:NSMakeRange(20, 2)];
        [hm removeIndexesInRange:NSMakeRange(0, 2)];
        check("remove first range of 3", [hm count] == 4 && [hm firstIndex] == 10 && [hm lastIndex] == 21);
        [hm addIndexesInRange:NSMakeRange(30, 5)];
        [hm shiftIndexesStartingAtIndex:21 by:2];
        __block NSUInteger hmRevCnt = 0, hmPrevLoc = NSUIntegerMax;
        __block BOOL hmRevDesc = YES;
        [hm enumerateRangesWithOptions:NSEnumerationReverse usingBlock:^(NSRange r, BOOL *stop) {
            if (r.location >= hmPrevLoc) hmRevDesc = NO;
            hmPrevLoc = r.location;
            hmRevCnt++;
        }];
        check("shift non-tail multi split", [hm containsIndex:20] && ![hm containsIndex:21] && [hm containsIndex:23] && [hm lastIndex] == 36 && hmRevDesc && hmRevCnt == 4);
    }
    printf("%s (%d failures)\n", g_failures ? "FAILED" : "ALL PASSED", g_failures);
    return g_failures ? 1 : 0;
}
