// NSOrderedCollectionDifference: construction, validation, supersession of implied changes, transform and inverse.
#import <Foundation/Foundation.h>
static int fails, checks;
#define CK(c, ...) do { checks++; if (!(c)) { fails++; printf("FAIL line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static void test_init_validation(void)
{
    NSOrderedCollectionDifference *d = [[NSOrderedCollectionDifference alloc] initWithInsertIndexes:[NSIndexSet indexSetWithIndex:1] insertedObjects:@[@"n"] removeIndexes:[NSIndexSet indexSetWithIndex:0] removedObjects:@[@"o"]];
    CK([d.insertions count] == 1 && [d.removals count] == 1, "index-set init");
    BOOL raised = NO;
    @try { (void)[[NSOrderedCollectionDifference alloc] initWithInsertIndexes:[NSIndexSet indexSetWithIndex:1] insertedObjects:@[@"a", @"b"] removeIndexes:[NSIndexSet indexSet] removedObjects:nil]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "object count mismatch raises");
    raised = NO;
    @try { (void)[[NSOrderedCollectionDifference alloc] initWithChanges:@[[NSOrderedCollectionChange changeWithObject:@"a" type:NSCollectionChangeInsert index:0], [NSOrderedCollectionChange changeWithObject:@"b" type:NSCollectionChangeInsert index:0]]]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "duplicate insertion index raises");
    raised = NO;
    @try { (void)[[NSOrderedCollectionDifference alloc] initWithChanges:@[[NSOrderedCollectionChange changeWithObject:@"a" type:NSCollectionChangeInsert index:0 associatedIndex:4]]]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "unmatched associated index raises");
    // test_additional_changes_supersede
    NSOrderedCollectionDifference *s = [[NSOrderedCollectionDifference alloc] initWithInsertIndexes:[NSIndexSet indexSetWithIndex:2] insertedObjects:nil removeIndexes:[NSIndexSet indexSetWithIndex:0] removedObjects:nil additionalChanges:@[[NSOrderedCollectionChange changeWithObject:@"q" type:NSCollectionChangeInsert index:2 associatedIndex:0], [NSOrderedCollectionChange changeWithObject:@"q" type:NSCollectionChangeRemove index:0 associatedIndex:2]]];
    CK([s.insertions count] == 1 && [[s.insertions[0] object] isEqual:@"q"] && [s.insertions[0] associatedIndex] == 0, "additional change supersedes the implied one");
    CK((![[NSOrderedCollectionDifference alloc] initWithChanges:@[]].hasChanges), "empty difference has no changes");
    NSOrderedCollectionDifference *t = [d differenceByTransformingChangesWithBlock:^NSOrderedCollectionChange *(NSOrderedCollectionChange *c) {
        return [NSOrderedCollectionChange changeWithObject:[c.object uppercaseString] type:c.changeType index:c.index associatedIndex:c.associatedIndex];
    }];
    CK([[t.insertions[0] object] isEqual:@"N"] && [[t.removals[0] object] isEqual:@"O"], "transformed objects");
    raised = NO;
    @try { (void)[d differenceByTransformingChangesWithBlock:nil]; } @catch (NSException *e) { raised = YES; }
    CK(raised, "nil transform block raises");
    NSOrderedCollectionDifference *hi = [[NSOrderedCollectionDifference alloc] initWithChanges:@[[NSOrderedCollectionChange changeWithObject:@"a" type:NSCollectionChangeInsert index:1], [NSOrderedCollectionChange changeWithObject:@"b" type:NSCollectionChangeInsert index:(NSUInteger)NSIntegerMax + 1UL]]];
    CK([hi.insertions[0] index] == 1 && [hi.insertions[1] index] == (NSUInteger)NSIntegerMax + 1UL, "unsigned index sorting handles values > NSIntegerMax");
    CK([d isEqual:[d inverseDifference]] == NO && [[d inverseDifference].insertions count] == 1, "inverse swaps kinds");
    CK([[[d inverseDifference] inverseDifference] isEqual:d], "double inverse is equal");
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        test_init_validation();
    }
    printf("%s: %d checks, %d failures\n", fails ? "FAIL" : "PASS", checks, fails);
    return fails != 0;
}
