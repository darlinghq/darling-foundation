/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Host unit tests for indexed NSNotificationCenter dispatch and removal.
#include "mock.h"

@interface TestObs : NSObject {
@public
    int hits;
    NSNotificationCenter *center;
    id addOnHit;
    int removeSelfOnHit;
}
- (void)onNote:(NSNotification *)n;
@end
@implementation TestObs
- (void)onNote:(NSNotification *)n
{
    (void)n;
    hits++;
    if (removeSelfOnHit) { removeSelfOnHit = 0; [center removeObserver:self]; }
    if (addOnHit != nil) {
        id extra = addOnHit; addOnHit = nil;
        [center addObserver:extra selector:@selector(onNote:) name:@"Hot" object:nil];
    }
}
@end

static void reset_stats(void)
{
    g_name_eq_calls = g_array_copy_calls = g_malloc_calls = g_free_calls = g_array_enum_calls = 0;
}

int main(void)
{
    // Copy only the GCC legacy objc_class header (10 pointers, avoiding OOB read past [NSObject class]).
    memcpy(_NSConcreteStackBlock, [NSObject class], sizeof(void *) * 10);
    memcpy(_NSConcreteGlobalBlock, [NSObject class], sizeof(void *) * 10);
    NSNotificationCenter *nc = [[NSNotificationCenter alloc] init];

    // 1. 200 distinct named observers: posting an unrelated name does zero scans/copies/mallocs
    TestObs *obs[200];
    NSString *names[200];
    for (int i = 0; i < 200; i++) {
        char buf[32];
        snprintf(buf, sizeof(buf), "note-%d", i);
        names[i] = [NSString stringWithUTF8String:buf];
        obs[i] = [[TestObs alloc] init];
        [nc addObserver:obs[i] selector:@selector(onNote:) name:names[i] object:nil];
    }

    reset_stats();
    [nc postNotificationName:@"unregistered-201" object:nil];
    check("post miss: zero name scans, zero array copy, zero malloc",
        g_name_eq_calls == 0 && g_array_copy_calls == 0 && g_malloc_calls == 0);

    // 2. Posting matching 2 of 200 observers invokes only those 2 with zero copy/malloc
    TestObs *dup = [[TestObs alloc] init];
    [nc addObserver:dup selector:@selector(onNote:) name:names[42] object:nil];
    reset_stats();
    [nc postNotificationName:names[42] object:nil];
    check("post hit 2/200: exact targets and zero copy/malloc",
        obs[42]->hits == 1 && dup->hits == 1 && obs[41]->hits == 0 &&
        g_array_copy_calls == 0 && g_malloc_calls == 0 && g_name_eq_calls <= 2);

    // 3. removeObserver: on unregistered object is O(1) (zero array enumerations)
    TestObs *stranger = [[TestObs alloc] init];
    reset_stats();
    [nc removeObserver:stranger];
    check("removeObserver unregistered: zero scans/enums/allocs",
        g_name_eq_calls == 0 && g_array_enum_calls == 0 && g_malloc_calls == 0);

    // 4. Unnamed observer + post with name == nil
    TestObs *unnamed = [[TestObs alloc] init];
    [nc addObserver:unnamed selector:@selector(onNote:) name:nil object:nil];
    obs[1]->hits = 0;
    [nc postNotificationName:names[1] object:nil];
    check("unnamed observer receives named post", obs[1]->hits == 1 && unnamed->hits == 1);
    obs[0]->hits = 0; obs[1]->hits = 0; unnamed->hits = 0;
    [nc postNotificationName:nil object:nil];
    check("nil-name post delivers to all observers", obs[0]->hits == 1 && obs[1]->hits == 1 && unnamed->hits == 1);
    [nc removeObserver:unnamed];

    // 5. removeObserver:name:object: (all 4 nil combinations) + bucket pruning
    TestObs *multi = [[TestObs alloc] init];
    NSObject *srcA = [[NSObject alloc] init], *srcB = [[NSObject alloc] init];
    [nc addObserver:multi selector:@selector(onNote:) name:@"N1" object:srcA];
    [nc addObserver:multi selector:@selector(onNote:) name:@"N1" object:srcB];
    [nc addObserver:multi selector:@selector(onNote:) name:@"N2" object:srcA];
    [nc addObserver:multi selector:@selector(onNote:) name:@"N3" object:srcB];
    [nc removeObserver:multi name:@"N1" object:srcA];
    multi->hits = 0; [nc postNotificationName:@"N1" object:srcA];
    check("removeObserver name+obj removes exact entry", multi->hits == 0);
    [nc postNotificationName:@"N1" object:srcB];
    check("removeObserver name+obj keeps other obj", multi->hits == 1);
    [nc removeObserver:multi name:nil object:srcB];
    multi->hits = 0; [nc postNotificationName:@"N1" object:srcB]; [nc postNotificationName:@"N3" object:srcB];
    check("removeObserver name:nil object: removes all for obj", multi->hits == 0);
    [nc removeObserver:multi name:@"N2" object:nil];
    multi->hits = 0; [nc postNotificationName:@"N2" object:srcA];
    check("removeObserver name: object:nil removes name", multi->hits == 0);
    [nc addObserver:multi selector:@selector(onNote:) name:@"N4" object:srcA];
    [nc addObserver:multi selector:@selector(onNote:) name:nil object:nil];
    [nc removeObserver:multi name:@"N4" object:nil];
    multi->hits = 0; [nc postNotificationName:@"N5" object:nil];
    check("removeObserver non-nil name keeps unnamed observer", multi->hits == 1);
    [nc removeObserver:multi name:nil object:nil];
    multi->hits = 0; [nc postNotificationName:@"N5" object:nil];
    check("removeObserver name:nil object:nil removes all", multi->hits == 0);

    // 5b. removeObserver:name:object: dropping >32 entries exercises dropped buffer growth
    TestObs *manyObs = [[TestObs alloc] init];
    for (int i = 0; i < 40; i++) [nc addObserver:manyObs selector:@selector(onNote:) name:@"Drop40" object:nil];
    reset_stats();
    [nc removeObserver:manyObs name:@"Drop40" object:nil];
    check("removeObserver:name:object: >32 grows and frees buffer", g_malloc_calls > 0 && g_malloc_calls == g_free_calls);
    [nc postNotificationName:@"Drop40" object:nil];
    check("removeObserver:name:object: >32 removed all 40", manyObs->hits == 0);

    // 6. >32 matching observers exercises _growNotifBuf (32 -> 64 -> 128)
    TestObs *crowd[70];
    for (int i = 0; i < 70; i++) {
        crowd[i] = [[TestObs alloc] init];
        [nc addObserver:crowd[i] selector:@selector(onNote:) name:@"Crowd" object:nil];
    }
    reset_stats();
    [nc postNotificationName:@"Crowd" object:nil];
    int crowd_ok = 1;
    for (int i = 0; i < 70; i++) if (crowd[i]->hits != 1) crowd_ok = 0;
    check(">32 matching observers grow buffer cleanly", crowd_ok && g_malloc_calls > 0 && g_malloc_calls == g_free_calls);
    for (int i = 0; i < 70; i++) [nc removeObserver:crowd[i]];

    // 7. Duplicate registration delivers twice and removeObserver: drops both
    TestObs *dobs = [[TestObs alloc] init];
    [nc addObserver:dobs selector:@selector(onNote:) name:@"Dup" object:nil];
    [nc addObserver:dobs selector:@selector(onNote:) name:@"Dup" object:nil];
    [nc postNotificationName:@"Dup" object:nil];
    check("duplicate registration delivers twice", dobs->hits == 2);
    [nc removeObserver:dobs];
    dobs->hits = 0; [nc postNotificationName:@"Dup" object:nil];
    check("removeObserver drops both duplicates", dobs->hits == 0);

    // 8. Re-entrant remove and add inside handler (no deadlock/UAF)
    TestObs *re = [[TestObs alloc] init], *late = [[TestObs alloc] init];
    re->center = nc; re->removeSelfOnHit = 1; re->addOnHit = late;
    [nc addObserver:re selector:@selector(onNote:) name:@"Hot" object:nil];
    [nc postNotificationName:@"Hot" object:nil];
    check("reentrant handler remove+add safe", re->hits == 1 && late->hits == 0);
    [nc postNotificationName:@"Hot" object:nil];
    check("reentrant post-state updated", re->hits == 1 && late->hits == 1);
    [nc removeObserver:late];

    // 9. Block token registration + removeObserver:nil safety + removeObserver:token
    int blk_hits = 0, *bp = &blk_hits;
    id tok = [nc addObserverForName:@"Blk" object:nil queue:nil usingBlock:^(NSNotification *note) {
        (void)note; (*bp)++;
    }];
    [nc removeObserver:nil];
    [nc postNotificationName:@"Blk" object:nil];
    check("block observer fires and survives removeObserver:nil", blk_hits == 1);
    [nc removeObserver:tok];
    [nc postNotificationName:@"Blk" object:nil];
    check("block observer stops after removeObserver:", blk_hits == 1);

    // 10. Non-nil object filtering during post + dealloc
    TestObs *fobs = [[TestObs alloc] init];
    [nc addObserver:fobs selector:@selector(onNote:) name:@"Filt" object:srcA];
    [nc postNotificationName:@"Filt" object:srcB];
    int miss_hit = fobs->hits;
    [nc postNotificationName:@"Filt" object:srcA];
    check("post object filter matches only exact source", miss_hit == 0 && fobs->hits == 1);
    [nc removeObserver:fobs];
    NSNotificationCenter *tmp = [[NSNotificationCenter alloc] init];
    [tmp release];

    check("mock object table did not overflow", !g_table_overflow);
    check("zero dead messages", g_dead_messages == 0);
    return g_failures ? 1 : 0;
}
