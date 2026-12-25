#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void)
{
    int failures = 0;
    @autoreleasepool {
        NSExpression *l = [NSExpression expressionForKeyPath:@"a"];
        NSExpression *r = [NSExpression expressionForConstantValue:@1];
        NSComparisonPredicate *p = [[NSComparisonPredicate alloc] initWithLeftExpression:l rightExpression:r
            modifier:NSDirectPredicateModifier type:NSEqualToPredicateOperatorType options:0];
        /* the accessors became properties; message and dot syntax must both compile */
        BOOL ok = p.predicateOperatorType == NSEqualToPredicateOperatorType
            && [p predicateOperatorType] == NSEqualToPredicateOperatorType
            && p.comparisonPredicateModifier == NSDirectPredicateModifier
            && p.leftExpression == l && [p rightExpression] == r && p.options == 0;
        printf("%s NSComparisonPredicate accessors as readonly properties\n", ok ? "PASS" : "FAIL");
        failures += !ok;
    }
    return failures;
}
