/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Team

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Difference calculation and application for NSArray, NSMutableArray, NSOrderedSet and NSMutableOrderedSet.

#import <Foundation/NSOrderedCollectionDifference.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSOrderedSet.h>
#import <Foundation/NSException.h>
#import <Foundation/NSString.h>
#import <Foundation/NSNull.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSValue.h>
#import <stdlib.h>

// Myers' O(ND) shortest edit script. `eq(i, j)` compares element i of the old sequence with element j of the new one.
static void computeEdits(NSUInteger n, NSUInteger m, BOOL (^eq)(NSUInteger, NSUInteger), NSMutableIndexSet *removes, NSMutableIndexSet *inserts)
{
    if (n == 0) { if (m) [inserts addIndexesInRange:NSMakeRange(0, m)]; return; }
    if (m == 0) { [removes addIndexesInRange:NSMakeRange(0, n)]; return; }
    NSInteger max = (NSInteger)(n + m), width = 2 * max + 1;
    NSInteger *v = calloc(width, sizeof(NSInteger));
    NSInteger **trace = calloc(max + 1, sizeof(NSInteger *));
    NSInteger found = -1;
    for (NSInteger d = 0; d <= max && found < 0; d++) {
        trace[d] = malloc(width * sizeof(NSInteger));
        for (NSInteger k = -d; k <= d; k += 2) {
            NSInteger x;
            if (k == -d || (k != d && v[max + k - 1] < v[max + k + 1])) x = v[max + k + 1];
            else x = v[max + k - 1] + 1;
            NSInteger y = x - k;
            while (x < (NSInteger)n && y < (NSInteger)m && eq((NSUInteger)x, (NSUInteger)y)) { x++; y++; }
            v[max + k] = x;
            if (x >= (NSInteger)n && y >= (NSInteger)m) { found = d; break; }
        }
        memcpy(trace[d], v, width * sizeof(NSInteger));
    }
    NSInteger x = (NSInteger)n, y = (NSInteger)m;
    for (NSInteger d = found; d > 0; d--) {
        NSInteger *pv = trace[d - 1];
        NSInteger k = x - y, prevK;
        if (k == -d || (k != d && pv[max + k - 1] < pv[max + k + 1])) prevK = k + 1; else prevK = k - 1;
        NSInteger prevX = pv[max + prevK], prevY = prevX - prevK;
        while (x > prevX && y > prevY) { x--; y--; }
        if (x == prevX) [inserts addIndex:(NSUInteger)prevY]; else [removes addIndex:(NSUInteger)prevX];
        x = prevX; y = prevY;
    }
    for (NSInteger d = 0; d <= max; d++) free(trace[d]);
    free(trace);
    free(v);
}

static NSOrderedCollectionDifference *makeDifference(NSArray *oldObjects, NSArray *newObjects, NSOrderedCollectionDifferenceCalculationOptions options, BOOL (^test)(id, id))
{
    NSMutableIndexSet *removes = [NSMutableIndexSet indexSet], *inserts = [NSMutableIndexSet indexSet];
    computeEdits([oldObjects count], [newObjects count], ^BOOL(NSUInteger i, NSUInteger j) {
        id a = oldObjects[i], b = newObjects[j];
        return test ? test(a, b) : (a == b || [a isEqual:b]);
    }, removes, inserts);

    NSMutableArray *changes = [NSMutableArray array];
    BOOL omitOld = options & NSOrderedCollectionDifferenceCalculationOmitRemovedObjects;
    BOOL omitNew = options & NSOrderedCollectionDifferenceCalculationOmitInsertedObjects;
    NSMutableDictionary *assoc = nil; // removal index -> insertion index
    if (options & NSOrderedCollectionDifferenceCalculationInferMoves) {
        // A move is a removal and an insertion that are equivalent to each other and to nothing else
        // among the removed and inserted elements.
        assoc = [NSMutableDictionary dictionary];
        NSArray *rl = nil, *il = nil;
        NSMutableArray *r = [NSMutableArray array], *i2 = [NSMutableArray array];
        for (NSUInteger i = [removes firstIndex]; i != NSNotFound; i = [removes indexGreaterThanIndex:i]) [r addObject:@(i)];
        for (NSUInteger i = [inserts firstIndex]; i != NSNotFound; i = [inserts indexGreaterThanIndex:i]) [i2 addObject:@(i)];
        rl = r; il = i2;
        for (NSNumber *ri in rl) {
            id a = oldObjects[[ri unsignedIntegerValue]];
            NSNumber *match = nil; NSUInteger matches = 0;
            for (NSNumber *ii in il) {
                id b = newObjects[[ii unsignedIntegerValue]];
                if (test ? test(a, b) : (a == b || [a isEqual:b])) { match = ii; matches++; }
            }
            if (matches != 1) continue;
            NSUInteger back = 0;
            for (NSNumber *rj in rl) {
                id a2 = oldObjects[[rj unsignedIntegerValue]];
                id b = newObjects[[match unsignedIntegerValue]];
                if (test ? test(a2, b) : (a2 == b || [a2 isEqual:b])) back++;
            }
            if (back == 1) assoc[ri] = match;
        }
    }
    NSMutableDictionary *back = [NSMutableDictionary dictionary];
    [assoc enumerateKeysAndObjectsUsingBlock:^(NSNumber *k, NSNumber *val, BOOL *stop) { back[val] = k; }];
    for (NSUInteger i = [removes firstIndex]; i != NSNotFound; i = [removes indexGreaterThanIndex:i]) {
        NSNumber *a = assoc[@(i)];
        [changes addObject:[NSOrderedCollectionChange changeWithObject:omitOld ? nil : oldObjects[i] type:NSCollectionChangeRemove index:i associatedIndex:a ? [a unsignedIntegerValue] : NSNotFound]];
    }
    for (NSUInteger i = [inserts firstIndex]; i != NSNotFound; i = [inserts indexGreaterThanIndex:i]) {
        NSNumber *a = back[@(i)];
        [changes addObject:[NSOrderedCollectionChange changeWithObject:omitNew ? nil : newObjects[i] type:NSCollectionChangeInsert index:i associatedIndex:a ? [a unsignedIntegerValue] : NSNotFound]];
    }
    return [[[NSOrderedCollectionDifference alloc] initWithChanges:changes] autorelease];
}

// Applies removals (descending) then insertions (ascending). Returns nil with *reason set when the
// difference does not fit the collection.
static NSMutableArray *applyToArray(NSArray *source, NSOrderedCollectionDifference *difference, NSString **reason, BOOL *rangeProblem)
{
    NSMutableArray *result = [[source mutableCopy] autorelease];
    for (NSOrderedCollectionChange *c in difference.removals) {
        if (c.index >= [result count]) {
            *reason = [NSString stringWithFormat:@"removal index %lu beyond the end of the collection (count %lu)", (unsigned long)c.index, (unsigned long)[result count]];
            *rangeProblem = YES;
            return nil;
        }
        [result removeObjectAtIndex:c.index];
    }
    for (NSOrderedCollectionChange *c in difference.insertions) {
        if (c.index > [result count]) {
            *reason = [NSString stringWithFormat:@"insertion index %lu beyond the end of the collection (count %lu)", (unsigned long)c.index, (unsigned long)[result count]];
            *rangeProblem = YES;
            return nil;
        }
        if (!c.object) {
            *reason = [NSString stringWithFormat:@"insertion at index %lu carries no object", (unsigned long)c.index];
            *rangeProblem = NO;
            return nil;
        }
        [result insertObject:c.object atIndex:c.index];
    }
    return result;
}

@implementation NSArray (NSArrayDiffing)

- (NSOrderedCollectionDifference *)differenceFromArray:(NSArray *)other withOptions:(NSOrderedCollectionDifferenceCalculationOptions)options usingEquivalenceTest:(BOOL (NS_NOESCAPE ^)(id, id))block
{
    if (!other) [NSException raise:NSInvalidArgumentException format:@"*** -[NSArray differenceFromArray:]: nil array"];
    return makeDifference(other, self, options, block);
}

- (NSOrderedCollectionDifference *)differenceFromArray:(NSArray *)other withOptions:(NSOrderedCollectionDifferenceCalculationOptions)options
{
    return [self differenceFromArray:other withOptions:options usingEquivalenceTest:nil];
}

- (NSOrderedCollectionDifference *)differenceFromArray:(NSArray *)other
{
    return [self differenceFromArray:other withOptions:0 usingEquivalenceTest:nil];
}

- (NSArray *)arrayByApplyingDifference:(NSOrderedCollectionDifference *)difference
{
    NSString *reason; BOOL range;
    NSMutableArray *r = applyToArray(self, difference, &reason, &range);
    return r ? [[r copy] autorelease] : nil;
}

@end

@implementation NSMutableArray (NSMutableArrayDiffing)

- (void)applyDifference:(NSOrderedCollectionDifference *)difference
{
    NSString *reason; BOOL range;
    NSMutableArray *r = applyToArray(self, difference, &reason, &range);
    if (!r) [NSException raise:range ? NSRangeException : NSInvalidArgumentException format:@"*** -[NSMutableArray applyDifference:]: %@", reason];
    [self setArray:r];
}

@end

@implementation NSOrderedSet (NSOrderedSetDiffing)

- (NSOrderedCollectionDifference *)differenceFromOrderedSet:(NSOrderedSet *)other withOptions:(NSOrderedCollectionDifferenceCalculationOptions)options usingEquivalenceTest:(BOOL (NS_NOESCAPE ^)(id, id))block
{
    if (!other) [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedSet differenceFromOrderedSet:]: nil ordered set"];
    return makeDifference([other array], [self array], options, block);
}

- (NSOrderedCollectionDifference *)differenceFromOrderedSet:(NSOrderedSet *)other withOptions:(NSOrderedCollectionDifferenceCalculationOptions)options
{
    return [self differenceFromOrderedSet:other withOptions:options usingEquivalenceTest:nil];
}

- (NSOrderedCollectionDifference *)differenceFromOrderedSet:(NSOrderedSet *)other
{
    return [self differenceFromOrderedSet:other withOptions:0 usingEquivalenceTest:nil];
}

// QUIRK: a set cannot hold an inserted member twice; a difference that would insert a member the set
// already holds after the removals does not fit, so it yields nil (raises for the mutable variant).
// Evidence tier: inference from NSMutableOrderedSet insertObject:atIndex: documentation; test: nsarray-difference.m (test_ordered_set).
static NSOrderedSet *applyToSet(NSOrderedSet *source, NSOrderedCollectionDifference *difference, NSString **reason, BOOL *range)
{
    NSMutableArray *list = [NSMutableArray arrayWithArray:[source array]];
    NSMutableArray *res = applyToArray(list, difference, reason, range);
    if (!res) return nil;
    NSOrderedSet *set = [NSOrderedSet orderedSetWithArray:res];
    if ([set count] != [res count]) {
        *reason = @"the difference inserts a member the ordered set already contains";
        *range = NO;
        return nil;
    }
    return set;
}

- (NSOrderedSet *)orderedSetByApplyingDifference:(NSOrderedCollectionDifference *)difference
{
    NSString *reason; BOOL range;
    return applyToSet(self, difference, &reason, &range);
}

@end

@implementation NSMutableOrderedSet (NSMutableOrderedSetDiffing)

- (void)applyDifference:(NSOrderedCollectionDifference *)difference
{
    NSString *reason; BOOL range;
    NSOrderedSet *r = applyToSet(self, difference, &reason, &range);
    if (!r) [NSException raise:range ? NSRangeException : NSInvalidArgumentException format:@"*** -[NSMutableOrderedSet applyDifference:]: %@", reason];
    [self removeAllObjects];
    [self addObjectsFromArray:[r array]];
}

@end
