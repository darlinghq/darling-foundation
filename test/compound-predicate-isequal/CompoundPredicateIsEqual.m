#import <Foundation/Foundation.h>
#include <stdio.h>

/* Regression test: -[NSCompoundPredicate isEqual:] must compare compoundPredicateType
 * against other (not self), so AND, OR, and NOT with identical subpredicates are not equal. */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static NSPredicate *archiveRoundTrip(NSPredicate *p)
{
    NSError *err = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:p requiringSecureCoding:YES error:&err];
    CHECK(data != nil);
    CHECK(err == nil);
    err = nil;
    NSPredicate *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:data error:&err];
    CHECK(decoded != nil);
    CHECK(err == nil);
    return decoded;
}

int main(void)
{
    @autoreleasepool {
        NSPredicate *p1 = [NSPredicate predicateWithFormat:@"a == 1"];
        NSPredicate *p2 = [NSPredicate predicateWithFormat:@"b == 2"];
        NSPredicate *p3 = [NSPredicate predicateWithFormat:@"c == 3"];

        NSPredicate *and12 = [NSCompoundPredicate andPredicateWithSubpredicates:@[p1, p2]];
        NSPredicate *and12b = [NSCompoundPredicate andPredicateWithSubpredicates:@[p1, p2]];
        NSPredicate *or12 = [NSCompoundPredicate orPredicateWithSubpredicates:@[p1, p2]];
        NSPredicate *and13 = [NSCompoundPredicate andPredicateWithSubpredicates:@[p1, p3]];
        NSPredicate *and21 = [NSCompoundPredicate andPredicateWithSubpredicates:@[p2, p1]];

        // 1. AND vs OR with identical subpredicates, reflexivity, and empty AND vs OR
        CHECK([and12 isEqual:and12]);
        CHECK([and12 isEqual:and12b]);
        CHECK([and12 hash] == [and12b hash]);
        CHECK(![and12 isEqual:or12]);
        CHECK(![or12 isEqual:and12]);
        CHECK([and12 hash] != [or12 hash]);

        NSPredicate *andEmpty = [NSCompoundPredicate andPredicateWithSubpredicates:@[]];
        NSPredicate *orEmpty = [NSCompoundPredicate orPredicateWithSubpredicates:@[]];
        CHECK(![andEmpty isEqual:orEmpty]);
        CHECK(![orEmpty isEqual:andEmpty]);
        CHECK([andEmpty hash] != [orEmpty hash]);

        // 2. NOT vs AND vs OR with identical single subpredicate
        NSPredicate *not1 = [NSCompoundPredicate notPredicateWithSubpredicate:p1];
        NSPredicate *and1 = [NSCompoundPredicate andPredicateWithSubpredicates:@[p1]];
        NSPredicate *or1 = [NSCompoundPredicate orPredicateWithSubpredicates:@[p1]];
        CHECK(![not1 isEqual:and1]);
        CHECK(![and1 isEqual:not1]);
        CHECK(![not1 isEqual:or1]);
        CHECK(![or1 isEqual:not1]);
        CHECK(![and1 isEqual:or1]);
        CHECK(![or1 isEqual:and1]);
        CHECK([not1 hash] != [and1 hash]);
        CHECK([not1 hash] != [or1 hash]);
        CHECK([and1 hash] != [or1 hash]);

        // 3. Different subpredicates or order
        CHECK(![and12 isEqual:and13]);
        CHECK(![and12 isEqual:and21]);

        // 4. Copy and secure coding round-trips preserve equality and inequality
        NSPredicate *andCopy = [[and12 copy] autorelease];
        NSPredicate *orCopy = [[or12 copy] autorelease];
        NSPredicate *notCopy = [[not1 copy] autorelease];
        CHECK([andCopy isEqual:and12]);
        CHECK([andCopy hash] == [and12 hash]);
        CHECK([orCopy isEqual:or12]);
        CHECK([orCopy hash] == [or12 hash]);
        CHECK([notCopy isEqual:not1]);
        CHECK([notCopy hash] == [not1 hash]);
        CHECK(![andCopy isEqual:orCopy]);

        NSPredicate *andDec = archiveRoundTrip(and12);
        NSPredicate *orDec = archiveRoundTrip(or12);
        NSPredicate *notDec = archiveRoundTrip(not1);
        CHECK([andDec isEqual:and12]);
        CHECK([andDec hash] == [and12 hash]);
        CHECK([orDec isEqual:or12]);
        CHECK([orDec hash] == [or12 hash]);
        CHECK([notDec isEqual:not1]);
        CHECK([notDec hash] == [not1 hash]);
        CHECK(![andDec isEqual:orDec]);
        CHECK(![orDec isEqual:andDec]);

        // 5. Non-NSCompoundPredicate comparisons
        CHECK(![and12 isEqual:p1]);
        CHECK(![and12 isEqual:nil]);
        CHECK(![and12 isEqual:@"a == 1 AND b == 2"]);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
