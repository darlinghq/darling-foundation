// Copyright (C) 2026 Lubos Dolezel
// Guest test: an index set of more disjoint ranges than fit in the first stack-sized cache (32) works:
// counting, membership, range enumeration, removal and copies, adding in ascending, descending and
// shuffled order. No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;
static void report_check(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static BOOL verify_set(NSIndexSet *set, NSUInteger n)
{
    if ([set count] != n)
        return NO;
    __block NSUInteger ranges = 0, expected = 0;
    __block BOOL ordered = YES;
    [set enumerateRangesUsingBlock:^(NSRange range, BOOL *stop) {
        if (range.length != 1 || range.location != expected)
            ordered = NO;
        expected += 3;
        ranges++;
    }];
    if (!ordered || ranges != n)
        return NO;
    for (NSUInteger i = 0; i < n; i++)
        if (![set containsIndex:i * 3] || [set containsIndex:i * 3 + 1])
            return NO;
    return [set firstIndex] == 0 && [set lastIndex] == (n - 1) * 3;
}

int main(void)
{
    @autoreleasepool {
        const NSUInteger n = 1000;
        NSMutableIndexSet *ascending = [NSMutableIndexSet indexSet];
        for (NSUInteger i = 0; i < n; i++)
            [ascending addIndex:i * 3];
        report_check("ascending adds of 1000 ranges", verify_set(ascending, n));

        NSMutableIndexSet *descending = [NSMutableIndexSet indexSet];
        for (NSUInteger i = n; i-- > 0;)
            [descending addIndex:i * 3];
        report_check("descending adds of 1000 ranges", verify_set(descending, n));

        NSMutableIndexSet *shuffled = [NSMutableIndexSet indexSet];
        NSUInteger *order = malloc(n * sizeof(NSUInteger));
        for (NSUInteger i = 0; i < n; i++)
            order[i] = i;
        srandom(7);
        for (NSUInteger i = n - 1; i > 0; i--) {
            NSUInteger j = random() % (i + 1), t = order[i];
            order[i] = order[j];
            order[j] = t;
        }
        for (NSUInteger i = 0; i < n; i++)
            [shuffled addIndex:order[i] * 3];
        free(order);
        report_check("shuffled adds of 1000 ranges", verify_set(shuffled, n));
        report_check("equal sets", [ascending isEqualToIndexSet:descending] && [descending isEqualToIndexSet:shuffled]);
        report_check("a copy has the same ranges", verify_set([[ascending copy] autorelease], n));

        NSUInteger exactly33 = 33;
        NSMutableIndexSet *edge = [NSMutableIndexSet indexSet];
        for (NSUInteger i = 0; i < exactly33; i++)
            [edge addIndex:i * 3];
        report_check("33 ranges", verify_set(edge, exactly33));
        [edge removeIndex:3 * 16];
        report_check("removing one of 33 ranges", [edge count] == exactly33 - 1 && ![edge containsIndex:3 * 16]);

        NSMutableIndexSet *removed = [[ascending mutableCopy] autorelease];
        [removed removeIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 1500)]];
        report_check("removing the first half", [removed count] == 500 && [removed firstIndex] == 1500);
    }
    puts(failures ? "FAILED" : "ALL PASSED");
    return failures ? 1 : 0;
}
