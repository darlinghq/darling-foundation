// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
#define expect(cond, what) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, what); failures++; } } while (0)

static BOOL keyPathRaises(NSExpression *expr)
{
    @try
    {
        (void)[expr keyPath];
        return NO;
    }
    @catch (NSException *e)
    {
        return YES;
    }
}

static void checkNonSelfKeyPath(NSString *fmt, NSString *expectedFmt, NSString *expectedKey, NSDictionary *bindings)
{
    NSComparisonPredicate *p = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:fmt];
    expect(p != nil, "non-SELF predicate parsed");
    expect([[p predicateFormat] isEqualToString:expectedFmt], "non-SELF predicateFormat matches");
    NSExpression *lhs = [p leftExpression];
    expect([lhs expressionType] == NSFunctionExpressionType, "non-SELF expressionType is NSFunctionExpressionType");
    expect([[lhs function] isEqualToString:@"valueForKeyPath:"], "non-SELF function is valueForKeyPath:");
    expect([[lhs operand] expressionType] == NSVariableExpressionType, "non-SELF operand is NSVariableExpressionType");
    expect([[lhs arguments] count] == 1, "non-SELF arguments count is 1");
    if ([[lhs arguments] count] == 1)
    {
        NSExpression *arg = [[lhs arguments] objectAtIndex:0];
        expect([arg expressionType] == NSKeyPathSpecifierExpressionType, "non-SELF arg is NSKeyPathSpecifierExpressionType");
        expect([[arg keyPath] isEqualToString:expectedKey], "non-SELF arg keyPath matches");
    }
    expect(keyPathRaises(lhs), "non-SELF keyPath raises");
    expect([p evaluateWithObject:nil substitutionVariables:bindings], "non-SELF evaluates YES");
}

int main(void)
{
    @autoreleasepool {
        // Group 1: SELF key paths remain NSKeyPathExpressionType.
        NSComparisonPredicate *singleSelf = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"owner != nil"];
        NSExpression *singleSelfLhs = [singleSelf leftExpression];
        expect([singleSelfLhs expressionType] == NSKeyPathExpressionType, "owner expressionType is NSKeyPathExpressionType");
        expect([[singleSelfLhs function] isEqualToString:@"valueForKey:"], "owner function is valueForKey:");
        expect([[singleSelfLhs keyPath] isEqualToString:@"owner"], "owner keyPath matches");

        NSComparisonPredicate *explicitSelf = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF.owner != nil"];
        NSExpression *explicitSelfLhs = [explicitSelf leftExpression];
        expect([explicitSelfLhs expressionType] == NSKeyPathExpressionType, "SELF.owner expressionType is NSKeyPathExpressionType");
        expect([[explicitSelfLhs function] isEqualToString:@"valueForKey:"], "SELF.owner function is valueForKey:");
        expect([[explicitSelfLhs keyPath] isEqualToString:@"owner"], "SELF.owner keyPath matches");

        NSComparisonPredicate *aggSelf = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"notes.@count > 0"];
        NSExpression *aggSelfLhs = [aggSelf leftExpression];
        expect([aggSelfLhs expressionType] == NSKeyPathExpressionType, "notes.@count expressionType is NSKeyPathExpressionType");
        expect([[aggSelfLhs function] isEqualToString:@"valueForKeyPath:"], "notes.@count function is valueForKeyPath:");
        expect([[aggSelfLhs keyPath] isEqualToString:@"notes.@count"], "notes.@count keyPath matches");

        // Group 2: non-SELF variable key paths report NSFunctionExpressionType and valueForKeyPath:.
        NSDictionary *ownerDict = [NSDictionary dictionaryWithObject:@"deep" forKey:@"name"];
        NSDictionary *inner = [NSDictionary dictionaryWithObjectsAndKeys:
            @"a", @"name",
            ownerDict, @"owner",
            nil];
        NSDictionary *varBindings = [NSDictionary dictionaryWithObject:inner forKey:@"x"];
        NSArray *twoItems = [NSArray arrayWithObjects:[NSNumber numberWithInt:1], [NSNumber numberWithInt:2], nil];
        NSDictionary *countBindings = [NSDictionary dictionaryWithObject:twoItems forKey:@"x"];

        checkNonSelfKeyPath(@"$x.name == 'a'", @"$x.name == \"a\"", @"name", varBindings);
        checkNonSelfKeyPath(@"$x.owner.name == 'deep'", @"$x.owner.name == \"deep\"", @"owner.name", varBindings);
        checkNonSelfKeyPath(@"$x.@count == 2", @"$x.@count == 2", @"@count", countBindings);

        // Group 3: copy and secure coding preserve expressionType and function.
        NSComparisonPredicate *varPred = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"$x.name == 'a'"];
        NSComparisonPredicate *varCopy = [[varPred copy] autorelease];
        expect([[[varCopy leftExpression] function] isEqualToString:@"valueForKeyPath:"], "copied non-SELF keeps valueForKeyPath:");
        expect([[varCopy leftExpression] expressionType] == NSFunctionExpressionType, "copied non-SELF keeps NSFunctionExpressionType");

        NSError *err = nil;
        NSData *varData = [NSKeyedArchiver archivedDataWithRootObject:varPred requiringSecureCoding:YES error:&err];
        expect(varData != nil && err == nil, "non-SELF archived cleanly");
        err = nil;
        NSComparisonPredicate *varDecoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:varData error:&err];
        expect(varDecoded != nil && err == nil, "non-SELF unarchived cleanly");
        expect([[varDecoded leftExpression] expressionType] == NSFunctionExpressionType, "decoded non-SELF keeps NSFunctionExpressionType");
        expect([[[varDecoded leftExpression] function] isEqualToString:@"valueForKeyPath:"], "decoded non-SELF keeps valueForKeyPath:");
        [varDecoded allowEvaluation];
        expect([varDecoded evaluateWithObject:nil substitutionVariables:varBindings], "decoded non-SELF evaluates YES");

        NSComparisonPredicate *selfCopy = [[singleSelf copy] autorelease];
        expect([[selfCopy leftExpression] expressionType] == NSKeyPathExpressionType, "copied SELF keeps NSKeyPathExpressionType");
        expect([[[selfCopy leftExpression] function] isEqualToString:@"valueForKey:"], "copied SELF keeps valueForKey:");
        expect([[[selfCopy leftExpression] keyPath] isEqualToString:@"owner"], "copied SELF keeps keyPath");

        err = nil;
        NSData *selfData = [NSKeyedArchiver archivedDataWithRootObject:singleSelf requiringSecureCoding:YES error:&err];
        expect(selfData != nil && err == nil, "SELF archived cleanly");
        err = nil;
        NSComparisonPredicate *selfDecoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSPredicate class] fromData:selfData error:&err];
        expect(selfDecoded != nil && err == nil, "SELF unarchived cleanly");
        expect([[selfDecoded leftExpression] expressionType] == NSKeyPathExpressionType, "decoded SELF keeps NSKeyPathExpressionType");
        expect([[[selfDecoded leftExpression] function] isEqualToString:@"valueForKey:"], "decoded SELF keeps valueForKey:");
        expect([[[selfDecoded leftExpression] keyPath] isEqualToString:@"owner"], "decoded SELF keeps keyPath");
    }

    if (failures) return 1;
    printf("PASS\n");
    return 0;
}
