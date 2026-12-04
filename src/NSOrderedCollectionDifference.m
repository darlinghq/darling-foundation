#if !defined(__ppc__) /* WHOLE-FILE: ordered collection differences are Mac OS X 10.15 and later */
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

// NSOrderedCollectionDifference: the ordered set of insertions and removals, its enumeration, inverse and
// transformation, from the public header and documentation.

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

#if __BLOCKS__
static NSArray *sortedChanges(NSArray *changes, BOOL descending)
{
    return [changes sortedArrayUsingComparator:^NSComparisonResult(NSOrderedCollectionChange *a, NSOrderedCollectionChange *b) {
        NSUInteger x = a.index, y = b.index;
        if (x == y) return NSOrderedSame;
        return (x < y) == !descending ? NSOrderedAscending : NSOrderedDescending;
    }];
}
#endif /* __BLOCKS__ */

@implementation NSOrderedCollectionDifference

- (instancetype)init
{
    return [self initWithChanges:[NSArray array]];
}

- (instancetype)initWithChanges:(NSArray *)changes
{
    return [self initWithInsertIndexes:[NSIndexSet indexSet] insertedObjects:[NSArray array] removeIndexes:[NSIndexSet indexSet] removedObjects:[NSArray array] additionalChanges:changes];
}

- (instancetype)initWithInsertIndexes:(NSIndexSet *)inserts insertedObjects:(NSArray *)insertedObjects removeIndexes:(NSIndexSet *)removes removedObjects:(NSArray *)removedObjects
{
    return [self initWithInsertIndexes:inserts insertedObjects:insertedObjects removeIndexes:removes removedObjects:removedObjects additionalChanges:[NSArray array]];
}

- (instancetype)initWithInsertIndexes:(NSIndexSet *)inserts insertedObjects:(NSArray *)insertedObjects removeIndexes:(NSIndexSet *)removes removedObjects:(NSArray *)removedObjects additionalChanges:(NSArray *)changes
{
    if (!inserts || !removes || !changes) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionDifference initWithInsertIndexes:...]: nil index set or changes array"];
    }
    if ((insertedObjects && [insertedObjects count] != [inserts count]) || (removedObjects && [removedObjects count] != [removes count])) {
        [self release];
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionDifference initWithInsertIndexes:...]: object count does not match index count"];
    }

    // Observed on macOS 26.7.3: an additional change may not repeat an index the index sets already cover, and
    // additional changes that carry objects need the matching objects array (tests/nsorderedcollectiondifference.m).
    NSMutableSet *covered = [NSMutableSet set];
    NSMutableArray *all = [NSMutableArray array];
    NSUInteger n = 0;
    for (NSUInteger i = [removes firstIndex]; i != NSNotFound; i = [removes indexGreaterThanIndex:i], n++) {
        [all addObject:[NSOrderedCollectionChange changeWithObject:removedObjects ? [removedObjects objectAtIndex:n] : nil type:NSCollectionChangeRemove index:i]];
        [covered addObject:[NSString stringWithFormat:@"%ld:%lu", (long)NSCollectionChangeRemove, (unsigned long)i]];
    }
    n = 0;
    for (NSUInteger i = [inserts firstIndex]; i != NSNotFound; i = [inserts indexGreaterThanIndex:i], n++) {
        [all addObject:[NSOrderedCollectionChange changeWithObject:insertedObjects ? [insertedObjects objectAtIndex:n] : nil type:NSCollectionChangeInsert index:i]];
        [covered addObject:[NSString stringWithFormat:@"%ld:%lu", (long)NSCollectionChangeInsert, (unsigned long)i]];
    }
    // Additional changes must be distinct from each other and from the index-set changes.
    NSMutableSet *seen = [NSMutableSet set];
    for (NSOrderedCollectionChange *c in changes) {
        BOOL isInsert = c.changeType == NSCollectionChangeInsert;
        NSString *key = [NSString stringWithFormat:@"%ld:%lu", (long)c.changeType, (unsigned long)c.index];
        if ([covered containsObject:key]) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"%@ index duplicated between index set and additional changes parameters", isInsert ? @"Insert" : @"Remove"];
        }
        if (c.object && (isInsert ? !insertedObjects : !removedObjects)) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"No %@ objects array provided, but additional changes included objects", isInsert ? @"inserted" : @"removed"];
        }
        if ([seen containsObject:key]) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionDifference initWithChanges:]: two %@ changes at index %lu",
                isInsert ? @"insertion" : @"removal", (unsigned long)c.index];
        }
        [seen addObject:key];
        [all addObject:c];
    }

    NSMutableArray *rem = [NSMutableArray array], *ins = [NSMutableArray array];
    for (NSOrderedCollectionChange *c in all)
        [c changeType] == NSCollectionChangeRemove ? [rem addObject:c] : [ins addObject:c];

    // A change that names an associated index must be matched by the opposite change that names it back.
    for (NSOrderedCollectionChange *c in all) {
        if (c.associatedIndex == NSNotFound) continue;
        NSArray *others = c.changeType == NSCollectionChangeRemove ? ins : rem;
        BOOL found = NO;
        for (NSOrderedCollectionChange *o in others)
            if (o.index == c.associatedIndex && o.associatedIndex == c.index) { found = YES; break; }
        if (!found) {
            [self release];
            [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionDifference initWithChanges:]: change at index %lu has an associated index %lu with no matching change",
                (unsigned long)c.index, (unsigned long)c.associatedIndex];
        }
    }

    if ((self = [super init])) {
        _removals = [sortedChanges(rem, NO) retain];
        _insertions = [sortedChanges(ins, NO) retain];
    }
    return self;
}

- (void)dealloc
{
    [_removals release];
    [_insertions release];
    [super dealloc];
}

- (NSArray *)insertions { return _insertions; }
- (NSArray *)removals { return _removals; }
- (BOOL)hasChanges { return [_removals count] || [_insertions count]; }

// The removals property is in ascending index order; enumeration visits the removals in descending index order,
// then the insertions in ascending order, the order in which they apply to an array (observed on macOS 26.7.3).
- (NSArray *)allChanges
{
    return [[[_removals reverseObjectEnumerator] allObjects] arrayByAddingObjectsFromArray:_insertions];
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)stackbuf count:(NSUInteger)len
{
    // The combined array is kept alive by the autorelease pool for the duration of the loop.
    if (state->state == 0) {
        state->extra[0] = (unsigned long)[self allChanges];
    }
    return [(NSArray *)state->extra[0] countByEnumeratingWithState:state objects:stackbuf count:len];
}

#if __BLOCKS__
- (NSOrderedCollectionDifference *)differenceByTransformingChangesWithBlock:(NSOrderedCollectionChange *(NS_NOESCAPE ^)(NSOrderedCollectionChange *))block
{
    if (!block) {
        [NSException raise:NSInvalidArgumentException format:@"*** -[NSOrderedCollectionDifference differenceByTransformingChangesWithBlock:]: nil block"];
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSOrderedCollectionChange *c in [self allChanges]) {
        NSOrderedCollectionChange *t = block(c);
        if (t) [out addObject:t]; // a nil result drops the change
    }
    return [[[NSOrderedCollectionDifference alloc] initWithChanges:out] autorelease];
}
#endif /* __BLOCKS__ */

- (instancetype)inverseDifference
{
    NSMutableArray *out = [NSMutableArray array];
    for (NSOrderedCollectionChange *c in [self allChanges]) {
        NSCollectionChangeType t = c.changeType == NSCollectionChangeInsert ? NSCollectionChangeRemove : NSCollectionChangeInsert;
        [out addObject:[NSOrderedCollectionChange changeWithObject:c.object type:t index:c.index associatedIndex:c.associatedIndex]];
    }
    return [[[[self class] alloc] initWithChanges:out] autorelease];
}

- (BOOL)isEqual:(id)other
{
    if (other == self) return YES;
    if (![other isKindOfClass:[NSOrderedCollectionDifference class]]) return NO;
    NSOrderedCollectionDifference *o = other;
    return [_removals isEqual:o->_removals] && [_insertions isEqual:o->_insertions];
}

- (NSUInteger)hash
{
    return [_removals count] * 31 + [_insertions count];
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p> {removals %@, insertions %@}", [self class], self, _removals, _insertions];
}

@end
#endif /* !__ppc__ */
