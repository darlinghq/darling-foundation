#import <Foundation/Foundation.h>
#include <stdio.h>

int main(void)
{
    int failures = 0;
    @autoreleasepool {
        NSExpression *key = [NSExpression expressionForKeyPath:@"a.b"];
        /* the accessors became properties; message syntax and dot syntax must both compile */
        BOOL viaMessage = [key expressionType] == NSKeyPathExpressionType && [[key keyPath] isEqualToString:@"a.b"];
        BOOL viaProperty = key.expressionType == NSKeyPathExpressionType && [key.keyPath isEqualToString:@"a.b"];
        BOOL ok = viaMessage && viaProperty;
        printf("%s NSExpression accessors as readonly properties\n", ok ? "PASS" : "FAIL");
        failures += !ok;

        NSExpression *constant = [NSExpression expressionForConstantValue:nil];
        ok = constant.constantValue == nil && constant.expressionType == NSConstantValueExpressionType;
        printf("%s NSExpression constantValue nil\n", ok ? "PASS" : "FAIL");
        failures += !ok;
    }
    return failures;
}
