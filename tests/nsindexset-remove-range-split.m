// NSMutableIndexSet: removing a range from the middle of a single range, or of a
// range inside a multi-range set, leaves the two remaining pieces in ascending order.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

static NSString *enumerated(NSIndexSet *set)
{
    NSMutableString *result = [NSMutableString string];
    [set enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) { [result appendFormat:@"%lu ", (unsigned long)index]; }];
    return result;
}

int main(void)
{
    @autoreleasepool
    {
        NSMutableIndexSet *set = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 10)];
        [set removeIndexesInRange:NSMakeRange(3, 3)];
        CHECK([enumerated(set) isEqualToString:@"0 1 2 6 7 8 9 "]);
        CHECK([set firstIndex] == 0 && [set lastIndex] == 9 && [set count] == 7);
        CHECK([set containsIndex:2] && ![set containsIndex:3] && ![set containsIndex:5] && [set containsIndex:6]);
        CHECK([set indexGreaterThanIndex:2] == 6);
        CHECK([set indexLessThanIndex:6] == 2);

        // Split the higher piece again.
        [set removeIndexesInRange:NSMakeRange(7, 1)];
        CHECK([enumerated(set) isEqualToString:@"0 1 2 6 8 9 "]);
        CHECK([set count] == 6 && [set lastIndex] == 9);
        CHECK([set indexGreaterThanIndex:6] == 8 && [set indexLessThanIndex:8] == 6);

        // Split inside a multi-range set.
        NSMutableIndexSet *multi = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 10)];
        [multi addIndexesInRange:NSMakeRange(100, 10)];
        [multi removeIndexesInRange:NSMakeRange(4, 2)];
        CHECK([multi count] == 18);
        CHECK([multi indexGreaterThanIndex:3] == 6);
        CHECK([multi indexGreaterThanIndex:9] == 100);
        CHECK([multi lastIndex] == 109);
        __block NSUInteger previous = NSNotFound; __block BOOL ascending = YES;
        [multi enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) { if (previous != NSNotFound && i <= previous) ascending = NO; previous = i; }];
        CHECK(ascending);
    }
    if (failures != 0) { printf("%d failures\n", failures); return 1; }
    printf("PASS: NSMutableIndexSet remove-range split keeps ascending order\n");
    return 0;
}
