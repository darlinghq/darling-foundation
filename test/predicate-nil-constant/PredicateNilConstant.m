#import <Foundation/Foundation.h>
#include <stdio.h>

/* Regression test: NSPredicate nil/NULL/NIL constant expressions store nil (not NSNull),
 * format as "nil" (not "<null>"), compare equal when both values are nil, and survive
 * copy / secure-coding round trips without calling NSClassFromString(nil). */

static int failures;

#define CHECK(...) do { if (!(__VA_ARGS__)) { printf("FAIL line %d: %s\n", __LINE__, #__VA_ARGS__); failures++; } } while (0)

static void checkNilRhs(NSString *format)
{
    NSPredicate *p = [NSPredicate predicateWithFormat:format];
    CHECK([p isKindOfClass:[NSComparisonPredicate class]]);
    NSComparisonPredicate *cmp = (NSComparisonPredicate *)p;
    NSExpression *rhs = [cmp rightExpression];
    CHECK([rhs expressionType] == NSConstantValueExpressionType);
    CHECK([rhs constantValue] == nil);
    CHECK([[rhs description] isEqualToString:@"nil"]);
    CHECK([[p predicateFormat] rangeOfString:@"<null>"].location == NSNotFound);
    CHECK([[p predicateFormat] hasSuffix:@"nil"]);

    NSPredicate *reparsed = [NSPredicate predicateWithFormat:[p predicateFormat]];
    CHECK([reparsed isEqual:p]);
}

int main(void)
{
    @autoreleasepool {
        // 1. Parser builds nil constant expressions for nil, NULL, NIL, and SUBQUERY != nil
        checkNilRhs(@"x == nil");
        checkNilRhs(@"x != nil");
        checkNilRhs(@"x == NULL");
        checkNilRhs(@"x == NIL");
        checkNilRhs(@"SUBQUERY(notes, $n, $n.x == 1) != nil");

        // 2. Nil constant equality vs formatted nil arg, NSNull, and 0
        NSPredicate *eqNil = [NSPredicate predicateWithFormat:@"x == nil"];
        NSPredicate *eqArgNil = [NSPredicate predicateWithFormat:@"x == %@", nil];
        NSPredicate *eqNSNull = [NSPredicate predicateWithFormat:@"x == %@", [NSNull null]];
        NSPredicate *eqZero = [NSPredicate predicateWithFormat:@"x == %@", @0];
        CHECK([eqNil isEqual:eqArgNil]);
        CHECK([eqNil hash] == [eqArgNil hash]);
        CHECK(![eqNil isEqual:eqNSNull]);
        CHECK(![eqNil isEqual:eqZero]);

        // 3. NSExpression copy equality and inequality against NSNull / @0
        NSExpression *exprNil = [NSExpression expressionForConstantValue:nil];
        NSExpression *exprCopy = [[exprNil copy] autorelease];
        NSExpression *exprNSNull = [NSExpression expressionForConstantValue:[NSNull null]];
        NSExpression *exprZero = [NSExpression expressionForConstantValue:@0];
        CHECK([[exprNil description] isEqualToString:@"nil"]);
        CHECK([exprNil isEqual:exprCopy]);
        CHECK([exprNil hash] == [exprCopy hash]);
        CHECK(![exprNil isEqual:exprNSNull]);
        CHECK(![exprNil isEqual:exprZero]);
        CHECK(![exprNSNull isEqual:exprNil]);

        // 4. Secure coding round trip preserves nil constant
        NSError *err = nil;
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:eqNil requiringSecureCoding:YES error:&err];
        CHECK(archive != nil);
        CHECK(err == nil);
        err = nil;
        NSPredicate *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:archive error:&err];
        CHECK(decoded != nil);
        CHECK(err == nil);
        CHECK([decoded isKindOfClass:[NSComparisonPredicate class]]);
        CHECK([[(NSComparisonPredicate *)decoded rightExpression] constantValue] == nil);
        CHECK([[decoded predicateFormat] isEqualToString:[eqNil predicateFormat]]);
        CHECK([decoded isEqual:eqNil]);
        [decoded allowEvaluation];
        CHECK([decoded evaluateWithObject:@{}]);
        CHECK([decoded evaluateWithObject:@{@"x": [NSNull null]}]);
        CHECK(![decoded evaluateWithObject:@{@"x": @1}]);

        // 5. Evaluation of x == nil, x != nil, nil on LHS, and SUBQUERY != nil
        NSPredicate *neqNil = [NSPredicate predicateWithFormat:@"x != nil"];
        CHECK([eqNil evaluateWithObject:@{}]);
        CHECK([eqNil evaluateWithObject:@{@"x": [NSNull null]}]);
        CHECK(![eqNil evaluateWithObject:@{@"x": @1}]);
        CHECK(![neqNil evaluateWithObject:@{}]);
        CHECK(![neqNil evaluateWithObject:@{@"x": [NSNull null]}]);
        CHECK([neqNil evaluateWithObject:@{@"x": @1}]);

        NSPredicate *nilEqX = [NSPredicate predicateWithFormat:@"nil == x"];
        NSPredicate *nilNeqX = [NSPredicate predicateWithFormat:@"nil != x"];
        NSPredicate *nilEqNil = [NSPredicate predicateWithFormat:@"nil == nil"];
        CHECK([[nilEqX predicateFormat] isEqualToString:@"nil == x"]);
        CHECK([[nilNeqX predicateFormat] isEqualToString:@"nil != x"]);
        CHECK([[nilEqNil predicateFormat] isEqualToString:@"nil == nil"]);
        CHECK([nilEqX evaluateWithObject:@{}]);
        CHECK([nilEqX evaluateWithObject:@{@"x": [NSNull null]}]);
        CHECK(![nilEqX evaluateWithObject:@{@"x": @1}]);
        CHECK(![nilNeqX evaluateWithObject:@{}]);
        CHECK([nilNeqX evaluateWithObject:@{@"x": @1}]);
        CHECK([nilEqNil evaluateWithObject:@{}]);

        NSPredicate *subNeqNil = [NSPredicate predicateWithFormat:@"SUBQUERY(notes, $n, $n.x == 1) != nil"];
        CHECK([subNeqNil evaluateWithObject:@{@"notes": @[@{@"x": @1}]}]);
        CHECK([subNeqNil evaluateWithObject:@{@"notes": @[@{@"x": @2}]}]);

        // 6. Aggregate format with nil, substitutionVariables with NSNull, and $tmp := nil assignment
        NSPredicate *inNil = [NSPredicate predicateWithFormat:@"x IN {nil}"];
        CHECK([[inNil predicateFormat] rangeOfString:@"<null>"].location == NSNotFound);
        CHECK([[inNil predicateFormat] isEqualToString:@"x IN {nil}"]);

        NSPredicate *substNil = [[NSPredicate predicateWithFormat:@"x == $NAME"] predicateWithSubstitutionVariables:@{@"NAME": [NSNull null]}];
        CHECK([substNil isEqual:eqNil]);

        NSPredicate *assignNil = [NSPredicate predicateWithFormat:@"SUBQUERY(items, $i, ($tmp := nil) == nil AND $tmp == nil).@count == 1"];
        CHECK([assignNil evaluateWithObject:@{@"items": @[@1]}]);
    }
    puts(failures ? "FAILED" : "PASS");
    return failures != 0;
}
