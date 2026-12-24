// CFLAGS: -framework Foundation
/*
 * Copyright (C) 2026 Cristian Magherusan-Stanciu
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Verifies indexed NSNotificationCenter dispatch, filtering, removal, and re-entrancy.
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface NotifObs : NSObject {
@public
    NSUInteger hits;
    NSNotificationCenter *center;
    BOOL removeSelf;
    id addExtra;
}
- (void)handle:(NSNotification *)note;
@end

@implementation NotifObs
- (void)handle:(NSNotification *)note {
    (void)note;
    hits++;
    if (removeSelf) { removeSelf = NO; [center removeObserver:self]; }
    if (addExtra != nil) {
        id x = addExtra; addExtra = nil;
        [center addObserver:x selector:@selector(handle:) name:@"Hot" object:nil];
    }
}
@end

static int failures;
static void check_result(const char *label, BOOL ok)
{
    printf("%s %s\n", ok ? "PASS" : "FAIL", label);
    failures += !ok;
}

int main(void)
{
    @autoreleasepool {
        NSNotificationCenter *nc = [[[NSNotificationCenter alloc] init] autorelease];
        NotifObs *a = [[[NotifObs alloc] init] autorelease];
        NotifObs *b = [[[NotifObs alloc] init] autorelease];
        NotifObs *any = [[[NotifObs alloc] init] autorelease];
        NSObject *src1 = [[[NSObject alloc] init] autorelease];
        NSObject *src2 = [[[NSObject alloc] init] autorelease];

        [nc addObserver:a selector:@selector(handle:) name:@"A" object:src1];
        [nc addObserver:a selector:@selector(handle:) name:@"B" object:src2];
        [nc addObserver:b selector:@selector(handle:) name:@"A" object:src2];
        [nc addObserver:any selector:@selector(handle:) name:nil object:nil];

        [nc postNotificationName:@"A" object:src1];
        check_result("named + object filter + unnamed", a->hits == 1 && b->hits == 0 && any->hits == 1);

        [nc removeObserver:a name:nil object:src1];
        a->hits = 0;
        [nc postNotificationName:@"A" object:src1];
        [nc postNotificationName:@"B" object:src2];
        check_result("removeObserver name:nil object:", a->hits == 1);

        [nc removeObserver:a];
        [nc removeObserver:b];
        [nc removeObserver:any];

        // >32 matching observers
        NSMutableArray *crowd = [NSMutableArray array];
        for (int i = 0; i < 65; i++) {
            NotifObs *o = [[[NotifObs alloc] init] autorelease];
            [crowd addObject:o];
            [nc addObserver:o selector:@selector(handle:) name:@"Crowd" object:nil];
        }
        [nc postNotificationName:@"Crowd" object:nil];
        BOOL allHit = YES;
        for (NotifObs *o in crowd) if (o->hits != 1) allHit = NO;
        check_result(">32 matching observers", allHit);
        for (NotifObs *o in crowd) [nc removeObserver:o];

        // Re-entrancy + duplicates + block token
        NotifObs *dup = [[[NotifObs alloc] init] autorelease];
        [nc addObserver:dup selector:@selector(handle:) name:@"Dup" object:nil];
        [nc addObserver:dup selector:@selector(handle:) name:@"Dup" object:nil];
        [nc postNotificationName:@"Dup" object:nil];
        check_result("duplicate delivery", dup->hits == 2);
        [nc removeObserver:dup];

        NotifObs *re = [[[NotifObs alloc] init] autorelease];
        NotifObs *late = [[[NotifObs alloc] init] autorelease];
        re->center = nc; re->removeSelf = YES; re->addExtra = late;
        [nc addObserver:re selector:@selector(handle:) name:@"Hot" object:nil];
        [nc postNotificationName:@"Hot" object:nil];
        [nc postNotificationName:@"Hot" object:nil];
        check_result("reentrant remove+add", re->hits == 1 && late->hits == 1);
        [nc removeObserver:late];

        __block int blkHits = 0;
        id tok = [nc addObserverForName:@"Blk" object:nil queue:nil usingBlock:^(NSNotification *n) {
            (void)n; blkHits++;
        }];
        [nc postNotificationName:@"Blk" object:nil];
        [nc removeObserver:nil];
        [nc postNotificationName:@"Blk" object:nil];
        [nc removeObserver:tok];
        [nc postNotificationName:@"Blk" object:nil];
        check_result("block token survives removeObserver:nil and stops after removal", blkHits == 2);
    }
    return failures ? 1 : 0;
}
