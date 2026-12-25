/* Host unit-test harness for src/NSIndexSet.m. */
#include "mock.h"
#include "utlist.h"

#define malloc track_malloc
#define free track_free
#include "indexset_body.inc"
#undef malloc
#undef free

static int g_pass = 0, g_fail = 0;
static void check(const char *name, int ok) {
    if (ok) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}
static void reset_counters(void) { g_mallocs = g_frees = g_live_allocs = 0; g_cfarray_creates = g_cfarray_live = 0; g_fail_alloc = 0; }

int main(void) {
    /* 1. Multi-range build, single cache allocation across 1000 lookups, zero CFArray creates. */
    reset_counters();
    NSMutableIndexSet *m = [[NSMutableIndexSet alloc] init];
    for (NSUInteger i = 0; i < 64; i++) [m addIndexesInRange:NSMakeRange(i * 10, 3)];
    size_t allocsAfterBuild = g_mallocs;
    check("multi count == 192", [m count] == 192);
    check("multi rangeCount == 64", [m rangeCount] == 64);
    check("cache built once with 0 CFArray", (g_mallocs - allocsAfterBuild) == 1 && g_cfarray_creates == 0);
    for (NSUInteger k = 0; k < 1000; k++) {
        assert([m containsIndex:(k % 64) * 10 + 1]);
        assert(![m containsIndex:(k % 64) * 10 + 5]);
    }
    check("1000 lookups reuse single cache", (g_mallocs - allocsAfterBuild) == 1);
    check("rangeAtIndex 0 and 63", NSEqualRanges([m rangeAtIndex:0], NSMakeRange(0, 3)) && NSEqualRanges([m rangeAtIndex:63], NSMakeRange(630, 3)));
    check("indexGreaterThanOrEqualTo range end == 22", [m indexGreaterThanOrEqualToIndex:22] == 22);
    check("indexGreaterThanOrEqualTo gap == 30", [m indexGreaterThanOrEqualToIndex:23] == 30);
    check("indexGreaterThanIndex edge == 30 / NSNotFound", [m indexGreaterThanIndex:22] == 30 && [m indexGreaterThanIndex:632] == NSNotFound);
    check("indexGreaterThanIndex NSUIntegerMax == NSNotFound", [m indexGreaterThanIndex:NSUIntegerMax] == NSNotFound);
    check("indexLessThanOrEqualToIndex gap/hit", [m indexLessThanOrEqualToIndex:25] == 22 && [m indexLessThanOrEqualToIndex:21] == 21);
    check("indexLessThanIndex edge == 12 / NSNotFound", [m indexLessThanIndex:20] == 12 && [m indexLessThanIndex:0] == NSNotFound);
    check("containsIndexesInRange hit/miss", [m containsIndexesInRange:NSMakeRange(50, 3)] && ![m containsIndexesInRange:NSMakeRange(50, 4)]);
    check("intersectsIndexesInRange hit/miss", [m intersectsIndexesInRange:NSMakeRange(49, 2)] && ![m intersectsIndexesInRange:NSMakeRange(53, 7)]);
    check("countOfIndexesInRange == 6", [m countOfIndexesInRange:NSMakeRange(12, 20)] == 6);

    /* 2. Empty {0,0} and overflow ranges. */
    check("empty {0,0} intersects == NO", ![m intersectsIndexesInRange:NSMakeRange(0, 0)]);
    check("empty {0,0} count == 0", [m countOfIndexesInRange:NSMakeRange(0, 0)] == 0);
    NSUInteger buf[4] = {99, 99, 99, 99};
    NSRange emptyR = NSMakeRange(0, 0);
    check("empty {0,0} getIndexes == 0", [m getIndexes:buf maxCount:4 inIndexRange:&emptyR] == 0);
    check("overflow containsIndexesInRange == NO", ![m containsIndexesInRange:NSMakeRange(NSUIntegerMax, 2)]);
    check("overflow intersectsIndexesInRange == NO", ![m intersectsIndexesInRange:NSMakeRange(NSUIntegerMax, 2)]);

    /* 3. OOM fallback on cache build still returns accurate answers. */
    NSMutableIndexSet *oom = [[NSMutableIndexSet alloc] init];
    [oom addIndexesInRange:NSMakeRange(0, 3)];
    [oom addIndexesInRange:NSMakeRange(10, 3)];
    g_fail_alloc = 1;
    check("OOM fallback count/contains/geq", [oom count] == 6 && [oom containsIndex:12] && [oom indexGreaterThanOrEqualToIndex:2] == 2 && [oom indexGreaterThanOrEqualToIndex:12] == 12);
    g_fail_alloc = 0;
    [oom release];

    /* 4. Zero-alloc reverse enumeration & subrange clipping. */
    size_t beforeRev = g_mallocs;
    __block NSUInteger seen = 0, last = NSUIntegerMax;
    __block BOOL desc = YES;
    NSRange sub = NSMakeRange(11, 21);
    [m enumerateIndexesInRange:sub options:NSEnumerationReverse usingBlock:^(NSUInteger idx, BOOL *stop) {
        (void)stop; if (idx >= last) desc = NO; last = idx; seen++;
    }];
    __block NSUInteger clipped = 0;
    __block BOOL clipOk = YES;
    [m enumerateRangesInRange:sub options:NSEnumerationReverse usingBlock:^(NSRange r, BOOL *stop) {
        (void)stop; clipped++; if (r.location < 11 || NSMaxRange(r) > 32) clipOk = NO;
    }];
    NSUInteger revHit = [m indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) { (void)stop; return idx == 0; }];
    size_t revWalkAllocs = g_mallocs - beforeRev;
    size_t beforeRevSet = g_mallocs;
    NSIndexSet *revSet = [m indexesInRange:sub options:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) { (void)stop; return idx % 2 == 0; }];
    size_t revSetAllocs = g_mallocs - beforeRevSet; /* exactly 4 RangeList nodes (single->multi=2 + 2) */
    check("reverse enum exact/desc/clip/0", desc && seen == 7 && last == 11 && clipped == 3 && clipOk && revHit == 0 && [revSet count] == 4);
    check("reverse enum zero temp mallocs", revWalkAllocs == 0 && revSetAllocs == 4);
    [revSet release];

    /* 5. Concurrent paths (stack buffer <= 256). */
    NSIndexSet *evens = [m indexesWithOptions:NSEnumerationConcurrent passingTest:^BOOL(NSUInteger idx, BOOL *stop) { (void)stop; return (idx % 2) == 0; }];
    size_t beforeChit = g_mallocs;
    NSUInteger chit = [m indexWithOptions:NSEnumerationConcurrent passingTest:^BOOL(NSUInteger idx, BOOL *stop) { (void)stop; return idx == 311; }];
    size_t chitAllocs = g_mallocs - beforeChit;
    check("concurrent indexes/index exact", [evens count] == 128 && chit == 311);
    check("concurrent indexWithOptions uses stack buffer (0 mallocs)", chitAllocs == 0);
    [evens release];

    /* 6. isEqualToIndexSet (O(R), 0 allocs), containsIndexes, copyWithZone. */
    NSIndexSet *imm = [[NSIndexSet alloc] initWithIndexSet:m];
    size_t beforeEq = g_mallocs;
    check("isEqualToIndexSet true/nil/self", [m isEqualToIndexSet:imm] && ![m isEqualToIndexSet:nil] && [m isEqualToIndexSet:m]);
    check("isEqualToIndexSet zero allocs", g_mallocs == beforeEq);
    NSIndexSet *immCopy = [imm copyWithZone:NULL];
    check("immutable copyWithZone retains self", immCopy == imm);
    [immCopy release];
    NSIndexSet *empty = [NSIndexSet indexSet];
    check("empty containsIndexes:empty == YES", [empty containsIndexes:empty]);
    check("multi containsIndexes:imm == YES", [m containsIndexes:imm]);
    [imm release];

    /* 7. addIndexes O(R), removeIndexes:self, remove all/head/middle, overflow, shifts. */
    NSMutableIndexSet *other = [[NSMutableIndexSet alloc] init];
    [other addIndexes:m];
    NSMutableIndexSet *m63 = [[NSMutableIndexSet alloc] initWithIndexSet:m];
    [m63 removeIndexesInRange:NSMakeRange(630, 3)];
    check("isEqual single vs multi & diff rangeCount", ![other isEqualToIndexSet:[NSIndexSet indexSetWithIndex:0]] && ![other isEqualToIndexSet:m63]);
    [m63 release];
    check("addIndexes O(R) equals m", [other isEqualToIndexSet:m]);
    [other removeIndexes:other];
    check("removeIndexes:self empties", [other count] == 0);
    [other addIndexesInRange:NSMakeRange(0, 2)];
    [other addIndexesInRange:NSMakeRange(10, 2)];
    [other removeIndexesInRange:NSMakeRange(0, 20)];
    check("removeIndexesInRange removes all ranges cleanly", [other count] == 0 && [other firstIndex] == NSNotFound);
    [other addIndexesInRange:NSMakeRange(0, 2)];
    [other addIndexesInRange:NSMakeRange(10, 2)];
    [other addIndexesInRange:NSMakeRange(20, 2)];
    [other removeIndexesInRange:NSMakeRange(10, 2)];
    check("removeIndexesInRange middle of 3 leaves 2", [other count] == 4 && [other rangeCount] == 2 && [other firstIndex] == 0 && [other lastIndex] == 21);
    [other removeIndexesInRange:NSMakeRange(0, 2)];
    check("removeIndexesInRange head collapses to single", [other count] == 2 && [other firstIndex] == 20 && [other lastIndex] == 21);
    [other addIndexesInRange:NSMakeRange(0, 2)];
    [other addIndexesInRange:NSMakeRange(10, 2)];
    [other removeIndexesInRange:NSMakeRange(0, 2)];
    check("removeIndexesInRange head of 3 keeps tail", [other count] == 4 && [other firstIndex] == 10 && [other lastIndex] == 21);
    [other release];

    NSMutableIndexSet *ovf = [[NSMutableIndexSet alloc] initWithIndexesInRange:NSMakeRange(10, 5)];
    [ovf removeIndexesInRange:NSMakeRange(5, NSUIntegerMax)];
    check("removeIndexesInRange single overflow clears", [ovf count] == 0);
    [ovf addIndexesInRange:NSMakeRange(NSUIntegerMax, 1)];
    [ovf removeIndexesInRange:NSMakeRange(NSUIntegerMax, 2)];
    check("removeIndexesInRange NSUIntegerMax overflow clears", [ovf count] == 0);
    [ovf release];

    /* Boundary indexLessThanOrEqualToIndex / indexGreaterThanOrEqualToIndex / empty copy / getIndexes edges. */
    check("indexLessThanOrEqualToIndex 0 / NSUIntegerMax", [m indexLessThanOrEqualToIndex:0] == 0 && [m indexLessThanOrEqualToIndex:NSUIntegerMax] == 632);
    check("indexGreaterThanOrEqualToIndex NSUIntegerMax == NSNotFound", [m indexGreaterThanOrEqualToIndex:NSUIntegerMax] == NSNotFound);
    check("indexLessThanIndex NSUIntegerMax == 632", [m indexLessThanIndex:NSUIntegerMax] == 632);
    check("getIndexes bufferSize 0 == 0", [m getIndexes:buf maxCount:0 inIndexRange:NULL] == 0);
    NSUInteger gotAll[4];
    check("getIndexes range NULL reads first 4", [m getIndexes:gotAll maxCount:4 inIndexRange:NULL] == 4 && gotAll[0] == 0 && gotAll[3] == 10);
    NSMutableIndexSet *emptyMut = [[NSMutableIndexSet alloc] init];
    check("empty NSMutableIndexSet copy returns singleton", [emptyMut copyWithZone:NULL] == empty);
    [emptyMut release];

    /* Concurrent heap paths (> 256 indexes, > 64 ranges), empty subrange, and Concurrent|Reverse. */
    NSMutableIndexSet *big = [[NSMutableIndexSet alloc] init];
    for (NSUInteger i = 0; i < 100; i++) [big addIndexesInRange:NSMakeRange(i * 10, 3)];
    __block NSUInteger bigSeen = 0;
    [big enumerateRangesInRange:NSMakeRange(5, 0) options:NSEnumerationConcurrent usingBlock:^(NSRange r, BOOL *stop) { (void)r; (void)stop; bigSeen++; }];
    check("concurrent ranges empty subrange skips", bigSeen == 0);
    [big enumerateRangesWithOptions:(NSEnumerationConcurrent | NSEnumerationReverse) usingBlock:^(NSRange r, BOOL *stop) { (void)r; (void)stop; bigSeen++; }];
    check("concurrent reverse >64 ranges exact", bigSeen == 100);
    NSUInteger bigHit = [big indexWithOptions:(NSEnumerationConcurrent | NSEnumerationReverse) passingTest:^BOOL(NSUInteger idx, BOOL *stop) { (void)stop; return idx == 991; }];
    check("concurrent reverse >256 indexes hit", bigHit == 991);
    [big release];

    /* Multi-range OOM fallbacks. */
    NSMutableIndexSet *oom2 = [[NSMutableIndexSet alloc] init];
    [oom2 addIndexesInRange:NSMakeRange(0, 3)];
    [oom2 addIndexesInRange:NSMakeRange(10, 3)];
    g_fail_alloc = 1;
    NSUInteger obuf[6];
    check("OOM fallback rangeAtIndex/leq/get/count/contains/intersects",
          NSEqualRanges([oom2 rangeAtIndex:1], NSMakeRange(10, 3)) &&
          [oom2 indexLessThanOrEqualToIndex:11] == 11 &&
          [oom2 getIndexes:obuf maxCount:6 inIndexRange:NULL] == 6 &&
          [oom2 countOfIndexesInRange:NSMakeRange(2, 10)] == 3 &&
          [oom2 containsIndexesInRange:NSMakeRange(10, 3)] &&
          [oom2 intersectsIndexesInRange:NSMakeRange(2, 9)]);
    g_fail_alloc = 0;
    [oom2 release];

    NSMutableIndexSet *sh = [[NSMutableIndexSet alloc] initWithIndexesInRange:NSMakeRange(0, 10)];
    [sh shiftIndexesStartingAtIndex:5 by:10];
    check("shift single split", [sh count] == 10 && [sh containsIndex:4] && ![sh containsIndex:5] && [sh containsIndex:15] && [sh lastIndex] == 19);
    [sh shiftIndexesStartingAtIndex:17 by:5];
    check("shift multi tail split", [sh count] == 10 && [sh containsIndex:16] && ![sh containsIndex:17] && [sh containsIndex:22] && [sh lastIndex] == 24);
    [sh addIndexesInRange:NSMakeRange(40, 5)];
    [sh shiftIndexesStartingAtIndex:23 by:3];
    __block NSUInteger shRevCnt = 0, shPrevLoc = NSUIntegerMax;
    __block BOOL shRevDesc = YES;
    [sh enumerateRangesWithOptions:NSEnumerationReverse usingBlock:^(NSRange r, BOOL *stop) {
        (void)stop; if (r.location >= shPrevLoc) shRevDesc = NO; shPrevLoc = r.location; shRevCnt++;
    }];
    check("shift non-tail multi split keeps tail & prev links", [sh containsIndex:22] && ![sh containsIndex:23] && [sh containsIndex:26] && [sh lastIndex] == 47 && shRevDesc && shRevCnt == 5);
    [sh release];

    /* 8. dealloc frees cache + all RangeList nodes. */
    [m release];
    check("all allocations and CFArrays freed (0 leaks)", g_live_allocs == 0 && g_cfarray_live == 0 && g_dead_messages == 0);

    printf("RESULT: %d passed, %d failed (mallocs=%zu, live_allocs=%zu, cfarray_creates=%zu, cfarray_live=%zu, dead_msgs=%zu)\n",
           g_pass, g_fail, g_mallocs, g_live_allocs, g_cfarray_creates, g_cfarray_live, g_dead_messages);
    return g_fail ? 1 : 0;
}
