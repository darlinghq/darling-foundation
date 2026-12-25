#import <Foundation/Foundation.h>
#include <stdio.h>

/* Regression test: NSArray, NSSet, and NSOrderedSet -valueForKey: strip a single leading '@'
 * and dispatch to [super valueForKey:] (so @"@count" returns @(count), @"@self" returns self,
 * and @"@unknown" / @"@" / @"@sum.x" raise NSUnknownKeyException with the stripped key),
 * matching macOS KVC behavior. */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static BOOL raisesUnknownKey(id obj, NSString *key, NSString *expectedKey)
{
    @try {
        (void)[obj valueForKey:key];
        return NO;
    } @catch (NSException *e) {
        NSString *actualKey = [[e userInfo] objectForKey:@"NSUnknownUserInfoKey"];
        return [[e name] isEqualToString:NSUndefinedKeyException] &&
            [actualKey isEqualToString:expectedKey];
    }
}

static void checkCollection(id nonEmpty, id empty, id expectedMappedX, NSString *label)
{
    CHECK([[nonEmpty valueForKey:@"@count"] isEqual:@2]);
    CHECK([[empty valueForKey:@"@count"] isEqual:@0]);
    CHECK([nonEmpty valueForKey:@"@self"] == nonEmpty);
    CHECK([empty valueForKey:@"@self"] == empty);
    CHECK([[nonEmpty valueForKey:@"x"] isEqual:expectedMappedX]);
    CHECK([[empty valueForKey:@"x"] isEqual:empty]);
    CHECK([[empty valueForKey:nil] isEqual:empty]);
    CHECK([[empty valueForKey:@""] isEqual:empty]);
    CHECK(raisesUnknownKey(nonEmpty, @"@unknown", @"unknown"));
    CHECK(raisesUnknownKey(empty, @"@unknown", @"unknown"));
    CHECK(raisesUnknownKey(nonEmpty, @"@", @""));
    CHECK(raisesUnknownKey(empty, @"@", @""));
    CHECK(raisesUnknownKey(nonEmpty, @"@sum.x", @"sum.x"));
    CHECK(raisesUnknownKey(empty, @"@sum.x", @"sum.x"));
    (void)label;
}

int main(void)
{
    @autoreleasepool {
        NSDictionary *a = @{@"x": @1};
        NSDictionary *b = @{@"x": @2};

        NSArray *arr = @[a, b];
        NSArray *emptyArr = @[];
        checkCollection(arr, emptyArr, @[@1, @2], @"NSArray");
        CHECK([[arr valueForKey:@""] isEqual:@[[NSNull null], [NSNull null]]]);

        NSSet *set = [NSSet setWithObjects:a, b, nil];
        NSSet *emptySet = [NSSet set];
        checkCollection(set, emptySet, [NSSet setWithObjects:@1, @2, nil], @"NSSet");
        // Non-empty NSSet with @"" hits pre-existing NSSet.m:249 addObject:nil bug; omit here.

        NSOrderedSet *oset = [NSOrderedSet orderedSetWithObjects:a, b, nil];
        NSOrderedSet *emptyOset = [NSOrderedSet orderedSet];
        checkCollection(oset, emptyOset, [NSOrderedSet orderedSetWithObjects:@1, @2, nil], @"NSOrderedSet");
        CHECK([[oset valueForKey:@""] isEqual:[NSOrderedSet orderedSet]]);

        // Mutable and subclass checks
        NSMutableArray *marr = [NSMutableArray arrayWithObjects:a, b, nil];
        NSMutableSet *mset = [NSMutableSet setWithObjects:a, b, nil];
        NSMutableOrderedSet *moset = [NSMutableOrderedSet orderedSetWithObjects:a, b, nil];
        NSCountedSet *cset = [NSCountedSet setWithObjects:a, b, nil];
        CHECK([[marr valueForKey:@"@count"] isEqual:@2]);
        CHECK([[mset valueForKey:@"@count"] isEqual:@2]);
        CHECK([[moset valueForKey:@"@count"] isEqual:@2]);
        CHECK([[cset valueForKey:@"@count"] isEqual:@2]);
        CHECK(raisesUnknownKey(marr, @"@unknown", @"unknown"));
        CHECK(raisesUnknownKey(mset, @"@unknown", @"unknown"));
        CHECK(raisesUnknownKey(moset, @"@unknown", @"unknown"));
        CHECK(raisesUnknownKey(cset, @"@unknown", @"unknown"));
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
