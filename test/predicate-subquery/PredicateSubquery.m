#import <Foundation/Foundation.h>
#include <stdio.h>

/* The format Notes passes at startup: SUBQUERY(collection, $var, predicate) is an expression, usable with
 * a key path such as .@count; self and the operators are case-insensitive / alternate spellings. */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static NSDictionary *folder(id owner, int type, NSArray *deletedFlags)
{
    NSMutableArray *notes = [NSMutableArray array];
    for (NSNumber *flag in deletedFlags)
    {
        [notes addObject:@{@"markedForDeletion": flag}];
    }
    return @{@"owner": owner, @"folderType": @(type), @"notes": notes};
}

int main(void)
{
    @autoreleasepool {
        NSString *format = @"owner != self && folderType != %d && (folderType != %d || SUBQUERY(notes, $n, $n.markedForDeletion != YES).@count > 0)";
        NSPredicate *p = [NSPredicate predicateWithFormat:format, 1, 3];
        CHECK(p != nil);

        id owner = @"someone";
        // folderType 2: passes the first two clauses and the (!= 3) branch
        CHECK([p evaluateWithObject:folder(owner, 2, @[])]);
        // folderType 3: needs a live note
        CHECK([p evaluateWithObject:folder(owner, 3, @[@YES, @NO])]);
        CHECK(![p evaluateWithObject:folder(owner, 3, @[@YES])]);
        CHECK(![p evaluateWithObject:folder(owner, 3, @[])]);
        // folderType 1 is excluded outright
        CHECK(![p evaluateWithObject:folder(owner, 1, @[@NO])]);

        NSPredicate *sub = [NSPredicate predicateWithFormat:@"SUBQUERY(notes, $n, $n.markedForDeletion != YES).@count > 0"];
        CHECK([sub evaluateWithObject:folder(owner, 3, @[@NO])]);
        CHECK(![sub evaluateWithObject:folder(owner, 3, @[@YES])]);

        NSPredicate *lower = [NSPredicate predicateWithFormat:@"subquery(notes, $n, $n.markedForDeletion == YES).@count == 2"];
        CHECK([lower evaluateWithObject:folder(owner, 3, @[@YES, @YES, @NO])]);

        // the subquery expression is built, and round-trips through predicateFormat
        NSComparisonPredicate *cmp = (NSComparisonPredicate *)sub;
        NSExpression *lhs = [cmp leftExpression];
        CHECK([lhs expressionType] == NSKeyPathExpressionType);
        NSExpression *operand = [lhs operand];
        CHECK([operand expressionType] == NSSubqueryExpressionType);
        CHECK([[(NSExpression *)operand variable] isEqualToString:@"n"]);

        NSPredicate *again = [NSPredicate predicateWithFormat:[sub predicateFormat]];
        CHECK([again isEqual:sub]);
        CHECK([again evaluateWithObject:folder(owner, 3, @[@NO])]);

        NSPredicate *lowerSelf = [NSPredicate predicateWithFormat:@"self == 'a' || self == 'b'"];
        CHECK([lowerSelf evaluateWithObject:@"b"]);
        CHECK(![lowerSelf evaluateWithObject:@"c"]);

        BOOL raised = NO;
        @try { [NSPredicate predicateWithFormat:@"SUBQUERY(notes, $n).@count > 0"]; }
        @catch (NSException *e) { raised = YES; }
        CHECK(raised);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
