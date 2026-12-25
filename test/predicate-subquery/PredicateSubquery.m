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
        CHECK([lhs expressionType] == NSFunctionExpressionType);
        NSExpression *operand = [lhs operand];
        CHECK([operand expressionType] == NSSubqueryExpressionType);
        CHECK([[(NSExpression *)operand variable] isEqualToString:@"n"]);

        NSPredicate *again = [NSPredicate predicateWithFormat:[sub predicateFormat]];
        CHECK([again isEqual:sub]);
        CHECK([again evaluateWithObject:folder(owner, 3, @[@NO])]);

        // nested SUBQUERY: folders that have at least one live note
        NSDictionary *tree = @{@"folders": @[folder(owner, 3, @[@NO]), folder(owner, 3, @[@YES]), folder(owner, 3, @[])]};
        NSPredicate *nested = [NSPredicate predicateWithFormat:@"SUBQUERY(folders, $f, SUBQUERY($f.notes, $n, $n.markedForDeletion != YES).@count > 0).@count == 1"];
        CHECK([nested evaluateWithObject:tree]);

        // an inner $x shadows the outer $x and the outer binding is restored afterwards
        NSDictionary *shadow = @{@"groups": @[@{@"items": @[@1, @5]}, @{@"items": @[@0, @1]}]};
        NSPredicate *shadowed = [NSPredicate predicateWithFormat:@"SUBQUERY(groups, $x, SUBQUERY($x.items, $x, $x > 1).@count > 0 AND $x.items.@count == 2).@count == 1"];
        CHECK([shadowed evaluateWithObject:shadow]);

        // NSSet and NSOrderedSet collections
        NSDictionary *sets = @{@"s": [NSSet setWithObjects:@1, @2, @3, nil], @"o": [NSOrderedSet orderedSetWithObjects:@1, @2, @3, nil]};
        CHECK([[NSPredicate predicateWithFormat:@"SUBQUERY(s, $v, $v > 1).@count == 2"] evaluateWithObject:sets]);
        CHECK([[NSPredicate predicateWithFormat:@"SUBQUERY(o, $v, $v > 1).@count == 2"] evaluateWithObject:sets]);

        // a nil collection yields nil, with or without a context
        NSPredicate *inner = [NSPredicate predicateWithFormat:@"$n == 1"];
        NSExpression *nilCollection = [NSExpression expressionForSubquery:[NSExpression expressionForConstantValue:nil] usingIteratorVariable:@"n" predicate:inner];
        CHECK([nilCollection expressionValueWithObject:nil context:nil] == nil);
        CHECK([nilCollection expressionValueWithObject:nil context:[NSMutableDictionary dictionary]] == nil);

        // equality and hash cover the collection
        NSExpression *c1 = [NSExpression expressionForSubquery:[NSExpression expressionForConstantValue:@[@1]] usingIteratorVariable:@"n" predicate:inner];
        NSExpression *c1again = [NSExpression expressionForSubquery:[NSExpression expressionForConstantValue:@[@1]] usingIteratorVariable:@"n" predicate:inner];
        NSExpression *c2 = [NSExpression expressionForSubquery:[NSExpression expressionForConstantValue:@[@2]] usingIteratorVariable:@"n" predicate:inner];
        CHECK([c1 isEqual:c1again]);
        CHECK([c1 hash] == [c1again hash]);
        CHECK(![c1 isEqual:c2]);

        // copy and secure-coding round trips keep the format and the semantics
        NSPredicate *copied = [[sub copy] autorelease];
        CHECK([copied isEqual:sub]);
        CHECK([[copied predicateFormat] isEqualToString:[sub predicateFormat]]);
        NSError *error = nil;
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:sub requiringSecureCoding:YES error:&error];
        CHECK(archive != nil);
        NSPredicate *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:archive error:&error];
        CHECK(decoded != nil);
        CHECK([decoded isEqual:sub]);
        CHECK([[decoded predicateFormat] isEqualToString:[sub predicateFormat]]);
        // a securely decoded predicate refuses evaluation until allowEvaluation is called
        [decoded allowEvaluation];
        CHECK([decoded evaluateWithObject:folder(owner, 3, @[@NO])]);

        // SELF is the documented evaluated-object expression type, which CoreData's SQL generator switches on
        CHECK([[NSExpression expressionForEvaluatedObject] expressionType] == NSEvaluatedObjectExpressionType);
        NSComparisonPredicate *selfIn = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF IN %@", @[@"a"]];
        CHECK([[selfIn leftExpression] expressionType] == NSEvaluatedObjectExpressionType);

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
