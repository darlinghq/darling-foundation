// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test for NSIndexPath fixes: indexAtPosition: OOB/empty, NULL/overflow
// init, subclass preservation and designated-initializer dispatch on add/remove,
// getIndexes:NULL, fast compare/isEqual/hash, and keyed coding round-trips.
#import <Foundation/Foundation.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>

static int failures = 0;
static int sub_init_calls = 0;

static void check(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

@interface IPSub : NSIndexPath
@end

@implementation IPSub
- (instancetype)initWithIndexes:(const NSUInteger [])indexes length:(NSUInteger)length
{
    sub_init_calls++;
    return [super initWithIndexes:indexes length:length];
}
@end

int main(void)
{
    @autoreleasepool {
        // 1. Empty and boundary indexAtPosition:.
        NSIndexPath *empty = [NSIndexPath indexPathWithIndexes:NULL length:0];
        check("empty indexAtPosition:0 is NSNotFound", [empty indexAtPosition:0] == NSNotFound);
        check("empty removeLastIndex stays empty", [[empty indexPathByRemovingLastIndex] length] == 0);
        NSUInteger vals[3] = { 2, 130, 5 };
        NSIndexPath *p3 = [NSIndexPath indexPathWithIndexes:vals length:3];
        check("length-3 indexAtPosition:3 is NSNotFound", [p3 indexAtPosition:3] == NSNotFound);
        check("length-3 indexAtPosition:1 is 130", [p3 indexAtPosition:1] == 130);

        // 2. NULL and overflow guards.
        check("initWithIndexes:NULL length:3 returns nil", [[NSIndexPath alloc] initWithIndexes:NULL length:3] == nil);
        check("initWithIndexes overflow returns nil", [[NSIndexPath alloc] initWithIndexes:vals length:(SIZE_MAX / sizeof(NSUInteger)) + 1] == nil);
        [p3 getIndexes:NULL];
        check("getIndexes:NULL does not crash", YES);

        // 3. Subclass preservation and designated initializer dispatch.
        sub_init_calls = 0;
        IPSub *sub = [IPSub indexPathWithIndexes:vals length:2];
        NSIndexPath *subAdd = [sub indexPathByAddingIndex:9];
        NSIndexPath *subRem = [sub indexPathByRemovingLastIndex];
        check("addIndex preserves subclass and elements",
              [subAdd isKindOfClass:[IPSub class]] && [subAdd length] == 3 && [subAdd indexAtPosition:2] == 9);
        check("removeLastIndex preserves subclass and elements",
              [subRem isKindOfClass:[IPSub class]] && [subRem length] == 1 && [subRem indexAtPosition:0] == 2);
        check("subclass initWithIndexes:length: called for add/remove", sub_init_calls == 3);

        // 4. compare:, isEqual:, hash.
        NSIndexPath *p3b = [NSIndexPath indexPathWithIndexes:vals length:3];
        NSUInteger vals2[3] = { 2, 130, 6 };
        NSIndexPath *p3hi = [NSIndexPath indexPathWithIndexes:vals2 length:3];
        NSIndexPath *p2 = [NSIndexPath indexPathWithIndexes:vals length:2];
        check("isEqual exact paths", [p3 isEqual:p3b] && ![p3 isEqual:p3hi] && ![p3 isEqual:p2]);
        check("isEqual nil and non-IP", ![p3 isEqual:nil] && ![p3 isEqual:@"x"]);
        check("hash equal for equal paths", [p3 hash] == [p3b hash]);
        check("compare ordering", [p3 compare:p3b] == NSOrderedSame && [p3 compare:p3hi] == NSOrderedAscending && [p3 compare:p2] == NSOrderedDescending);
        check("compare self", [p3 compare:p3] == NSOrderedSame);
        check("cross-class equality", [[subAdd indexPathByRemovingLastIndex] isEqual:p2]);

        // 5. Keyed coding round-trip for length 0, 1, and large varints.
        NSData *arch0 = [NSKeyedArchiver archivedDataWithRootObject:empty];
        check("keyed round-trip empty", [empty isEqual:[NSKeyedUnarchiver unarchiveObjectWithData:arch0]]);
        NSIndexPath *p1 = [NSIndexPath indexPathWithIndex:42];
        NSData *arch1 = [NSKeyedArchiver archivedDataWithRootObject:p1];
        check("keyed round-trip single", [p1 isEqual:[NSKeyedUnarchiver unarchiveObjectWithData:arch1]]);
        NSUInteger big[3] = { NSUIntegerMax, 0, 128 };
        NSIndexPath *pBig = [NSIndexPath indexPathWithIndexes:big length:3];
        NSData *arch = [NSKeyedArchiver archivedDataWithRootObject:pBig];
        NSIndexPath *dec = [NSKeyedUnarchiver unarchiveObjectWithData:arch];
        check("keyed round-trip big varints", [pBig isEqual:dec]);

        printf("%s\n", failures ? "FAILED" : "ALL-PASS");
        return failures != 0;
    }
}
