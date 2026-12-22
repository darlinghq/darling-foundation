#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failures++; } } while (0)

int main(void)
{
    @autoreleasepool {
        NSExpression *yes = [NSExpression expressionForConstantValue:@"yes"];
        NSExpression *no = [NSExpression expressionForConstantValue:@"no"];
        NSExpression *whenTrue = [NSExpression expressionForConditional:[NSPredicate predicateWithValue:YES]
            trueExpression:yes falseExpression:no];
        NSExpression *whenFalse = [NSExpression expressionForConditional:[NSPredicate predicateWithValue:NO]
            trueExpression:yes falseExpression:no];

        expect(whenTrue != nil, "conditional expression created");
        expect([whenTrue expressionType] == NSConditionalExpressionType, "expressionType is NSConditionalExpressionType");
        expect(NSConditionalExpressionType == 20, "NSConditionalExpressionType is 20");
        expect([[whenTrue expressionValueWithObject:nil context:nil] isEqual:@"yes"], "true predicate selects true branch");
        expect([[whenFalse expressionValueWithObject:nil context:nil] isEqual:@"no"], "false predicate selects false branch");
    }
    if (failures) return 1;
    printf("PASS\n");
    return 0;
}
