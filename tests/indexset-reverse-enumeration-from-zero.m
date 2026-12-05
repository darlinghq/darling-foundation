// SPDX-License-Identifier: GPL-3.0-or-later
//
// -[NSIndexSet indexWithOptions:passingTest:] and -[NSIndexSet indexesWithOptions:passingTest:] with
// NSEnumerationReverse visit the indexes from the largest to the smallest and then stop, also when the set starts at
// index 0 (developer.apple.com/documentation/foundation/nsindexset/indexwithoptions(_:passingtest:)). The old
// reverse loop compared a signed counter with the unsigned start of the range, so for a range starting at 0 it
// never ended. The test stops the visit itself after a bounded number of calls, so the old behaviour is a FAIL
// instead of a hang. Guest test. Built without ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expect(BOOL ok, const char *what)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", what);
    if (!ok) failures++;
}

enum { LIMIT = 16 };
static NSUInteger visited[LIMIT + 1];

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // A single range that starts at 0.
    NSIndexSet *zeroBased = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 3)];
    {
        __block int count = 0;
        NSUInteger result = [zeroBased indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            visited[count] = idx;
            if (++count >= LIMIT) *stop = YES;
            return NO;
        }];
        expect(count == 3 && visited[0] == 2 && visited[1] == 1 && visited[2] == 0, "indexWithOptions reverse visits 2, 1, 0 and stops");
        expect(result == NSNotFound, "indexWithOptions reverse finds nothing when no index passes");
    }
    {
        __block int count = 0;
        NSUInteger result = [zeroBased indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            count++;
            return idx == 0;
        }];
        expect(result == 0 && count == 3, "indexWithOptions reverse returns 0 when only index 0 passes");
    }
    {
        __block int count = 0;
        NSIndexSet *passing = [zeroBased indexesWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            if (++count >= LIMIT) *stop = YES;
            return idx != 1;
        }];
        expect(count == 3 && [passing count] == 2 && [passing containsIndex:0] && [passing containsIndex:2], "indexesWithOptions reverse visits 0 to 2 once");
    }

    // The smallest case: the single index 0.
    NSIndexSet *zero = [NSIndexSet indexSetWithIndex:0];
    {
        __block int count = 0;
        [zero indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            if (++count >= LIMIT) *stop = YES;
            return NO;
        }];
        expect(count == 1, "indexWithOptions reverse on {0} visits one index");
    }

    // A range that does not start at 0 was fine before and stays so.
    NSIndexSet *shifted = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(5, 3)];
    {
        __block int count = 0;
        [shifted indexWithOptions:NSEnumerationReverse passingTest:^BOOL(NSUInteger idx, BOOL *stop) {
            visited[count] = idx;
            if (++count >= LIMIT) *stop = YES;
            return NO;
        }];
        expect(count == 3 && visited[0] == 7 && visited[1] == 6 && visited[2] == 5, "indexWithOptions reverse visits 7, 6, 5 for {5..7}");
    }

    [pool drain];
    printf("%s\n", failures ? "FAIL" : "PASS");
    return failures ? 1 : 0;
}
