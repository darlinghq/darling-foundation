// Copyright (C) 2026 Darling Team
//
// Guest test: NSScriptWhoseTest, NSLogicalTest and NSSpecifierTest. The expected values come from the
// public documentation for these classes (developer.apple.com, Foundation), not from observation of
// macOS. The empty and nil list results (AND is true, OR is false), the exception for a nil NOT
// subtest and what the documentation leaves open in a specifier test are the implementation's own choices,
// not documented behavior.
#import <Foundation/Foundation.h>

static int failures;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

// A test whose result is fixed, to feed the logical combinations.
@interface FixedTest : NSScriptWhoseTest
{
    BOOL _value;
}
- (instancetype)initWithValue:(BOOL)value;
@end

@implementation FixedTest
- (instancetype)initWithValue:(BOOL)value
{
    if ((self = [super init]))
        _value = value;
    return self;
}
- (BOOL)isTrue
{
    return _value;
}
@end

static int counted;

// A true test that counts how often it is asked.
@interface CountingTest : NSScriptWhoseTest
@end

@implementation CountingTest
- (BOOL)isTrue
{
    counted++;
    return YES;
}
@end

static NSScriptWhoseTest *constant(BOOL value)
{
    return [[FixedTest alloc] initWithValue:value];
}

static BOOL andOf(NSArray *tests)
{
    return [[[NSLogicalTest alloc] initAndTestWithTests:tests] isTrue];
}

static BOOL orOf(NSArray *tests)
{
    return [[[NSLogicalTest alloc] initOrTestWithTests:tests] isTrue];
}

static BOOL notOf(NSScriptWhoseTest *test)
{
    return [[[NSLogicalTest alloc] initNotTestWithTest:test] isTrue];
}

// An object with its own scripting comparisons, which say what a plain comparison would not.
@interface WTWord : NSObject
@end
@implementation WTWord
- (BOOL)scriptingIsEqualTo:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
- (BOOL)scriptingIsLessThan:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
- (BOOL)scriptingBeginsWith:(id)object { return [object isEqual:[NSNumber numberWithInt:7]]; }
@end

// Only the ordering methods, about its own rank and a number.
@interface WTRank : NSObject
@end
@implementation WTRank
- (BOOL)scriptingIsLessThanOrEqualTo:(id)object { return 2 <= [object intValue]; }
- (BOOL)scriptingIsLessThan:(id)object { return 2 < [object intValue]; }
- (BOOL)scriptingIsGreaterThanOrEqualTo:(id)object { return 2 >= [object intValue]; }
- (BOOL)scriptingIsGreaterThan:(id)object { return 2 > [object intValue]; }
@end

@interface WTItem : NSObject
{
@public
    id value;
}
@end
@implementation WTItem
- (id)value { return value; }
@end

static NSScriptClassDescription *itemDescription(void)
{
    static NSScriptClassDescription *description;
    if (description == nil)
        description = [[NSScriptClassDescription alloc] initWithSuiteName:@"WTSuite" className:@"WTItem"
            dictionary:[NSDictionary dictionaryWithObject:@"witm" forKey:@"AppleEventCode"]];
    return description;
}

// A property of the object being tested.
static NSPropertySpecifier *ofTested(NSString *key)
{
    NSPropertySpecifier *specifier = [[[NSPropertySpecifier alloc]
        initWithContainerClassDescription:itemDescription() containerSpecifier:nil key:key] autorelease];
    [specifier setContainerIsObjectBeingTested:YES];
    return specifier;
}

static BOOL passes(id value, NSTestComparisonOperation operation, id other)
{
    WTItem *item = [[[WTItem alloc] init] autorelease];
    item->value = value;
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:item];
    BOOL result = [[[[NSSpecifierTest alloc] initWithObjectSpecifier:ofTested(@"value") comparisonOperator:operation
        testObject:other] autorelease] isTrue];
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:nil];
    return result;
}

static void testSpecifierTests(void)
{
    NSNumber *one = [NSNumber numberWithInt:1], *two = [NSNumber numberWithInt:2];
    report("equal", passes(one, NSEqualToComparison, [NSNumber numberWithInt:1])
        && !passes(one, NSEqualToComparison, two) && !passes(@"1", NSEqualToComparison, one));
    report("less than", passes(one, NSLessThanComparison, two) && !passes(two, NSLessThanComparison, two)
        && !passes(two, NSLessThanComparison, one));
    report("less than or equal", passes(one, NSLessThanOrEqualToComparison, two)
        && passes(two, NSLessThanOrEqualToComparison, two) && !passes(two, NSLessThanOrEqualToComparison, one));
    report("greater than", passes(two, NSGreaterThanComparison, one) && !passes(two, NSGreaterThanComparison, two)
        && !passes(one, NSGreaterThanComparison, two));
    report("greater than or equal", passes(two, NSGreaterThanOrEqualToComparison, one)
        && passes(two, NSGreaterThanOrEqualToComparison, two) && !passes(one, NSGreaterThanOrEqualToComparison, two));

    report("string begins", passes(@"abc", NSBeginsWithComparison, @"ab")
        && !passes(@"abc", NSBeginsWithComparison, @"bc") && !passes(@"abc", NSBeginsWithComparison, @"AB"));
    report("string ends", passes(@"abc", NSEndsWithComparison, @"bc") && !passes(@"abc", NSEndsWithComparison, @"ab"));
    report("string contains", passes(@"abc", NSContainsComparison, @"b") && !passes(@"abc", NSContainsComparison, @"d")
        && !passes(@"abc", NSContainsComparison, @"") && !passes(@"1", NSContainsComparison, one)
        && !passes(one, NSContainsComparison, one));
    NSAttributedString *styled = [[[NSAttributedString alloc] initWithString:@"abc"] autorelease];
    report("attributed string", passes(styled, NSEqualToComparison, @"abc")
        && passes(styled, NSBeginsWithComparison, @"a"));

    NSArray *list = [NSArray arrayWithObjects:@"a", @"b", @"c", nil];
    NSArray *head = [NSArray arrayWithObjects:@"a", @"b", nil], *tail = [NSArray arrayWithObjects:@"b", @"c", nil];
    NSArray *gap = [NSArray arrayWithObjects:@"a", @"c", nil];
    report("list begins", passes(list, NSBeginsWithComparison, head) && !passes(list, NSBeginsWithComparison, tail)
        && passes(list, NSBeginsWithComparison, @"a") && !passes(list, NSBeginsWithComparison, @"b"));
    report("list ends", passes(list, NSEndsWithComparison, tail) && !passes(list, NSEndsWithComparison, head)
        && passes(list, NSEndsWithComparison, @"c"));
    report("list contains", passes(list, NSContainsComparison, tail) && passes(list, NSContainsComparison, @"b")
        && !passes(list, NSContainsComparison, gap) && !passes(list, NSContainsComparison, [NSArray array]));

    WTWord *word = [[[WTWord alloc] init] autorelease];
    NSNumber *seven = [NSNumber numberWithInt:7];
    report("the value's scripting comparison", passes(word, NSEqualToComparison, seven)
        && !passes(word, NSEqualToComparison, word) && passes(word, NSBeginsWithComparison, seven));
    report("the test object's inverse", passes(seven, NSEqualToComparison, word)
        && passes(seven, NSGreaterThanComparison, word) && !passes(one, NSGreaterThanComparison, word));

    // Whether 1, 2 and 3 pass against the rank 2: a different answer for each operator, so no inverse can stand in
    // for another.
    NSTestComparisonOperation orderings[] = { NSLessThanComparison, NSLessThanOrEqualToComparison,
        NSGreaterThanComparison, NSGreaterThanOrEqualToComparison };
    const char *expected[] = { "100", "110", "001", "011" };
    WTRank *rank = [[[WTRank alloc] init] autorelease];
    BOOL inverses = YES;
    for (int i = 0; i < 4; i++)
        for (int v = 1; v <= 3; v++)
            inverses = inverses && passes([NSNumber numberWithInt:v], orderings[i], rank) == (expected[i][v - 1] == '1');
    report("the test object's inverse of each ordering", inverses);

    report("nil passes nothing", !passes(nil, NSEqualToComparison, one) && !passes(one, NSEqualToComparison, nil)
        && !passes(nil, NSEqualToComparison, nil) && !passes(nil, NSContainsComparison, one));
    report("NSNull is a value", passes([NSNull null], NSEqualToComparison, [NSNull null])
        && !passes([NSNull null], NSEqualToComparison, one));
    report("a specifier as test object", passes(one, NSEqualToComparison, ofTested(@"value"))
        && !passes(one, NSEqualToComparison, ofTested(@"missing")));
    report("unknown key", !passes(one, NSEqualToComparison, ofTested(@"missing"))
        && !andOf([NSArray arrayWithObject:[[[NSSpecifierTest alloc] initWithObjectSpecifier:ofTested(@"missing")
            comparisonOperator:NSEqualToComparison testObject:one] autorelease]]));
    report("no specifier", ![[[[NSSpecifierTest alloc] initWithObjectSpecifier:nil
        comparisonOperator:NSEqualToComparison testObject:@"x"] autorelease] isTrue]);

    BOOL raised = NO;
    @try {
        passes(one, (NSTestComparisonOperation)99, one);
    } @catch (NSException *e) {
        raised = [[e name] isEqualToString:NSInternalInconsistencyException];
    }
    report("unknown operator raises", raised);
    [[NSScriptExecutionContext sharedScriptExecutionContext] setObjectBeingTested:nil];
}

int main(void)
{
    @autoreleasepool {
        NSScriptWhoseTest *T = constant(YES);
        NSScriptWhoseTest *F = constant(NO);

        report("NSScriptWhoseTest superclass is NSObject", [NSScriptWhoseTest superclass] == [NSObject class]);
        report("NSLogicalTest superclass is NSScriptWhoseTest", [NSLogicalTest superclass] == [NSScriptWhoseTest class]);
        report("NSSpecifierTest superclass is NSScriptWhoseTest", [NSSpecifierTest superclass] == [NSScriptWhoseTest class]);

        report("base isTrue is NO", ![[[NSScriptWhoseTest alloc] init] isTrue]);

        report("and: T T", andOf(@[T, T]));
        report("and: T F", !andOf(@[T, F]));
        report("and: F T", !andOf(@[F, T]));
        report("and: F F", !andOf(@[F, F]));
        report("and: single true", andOf(@[T]));
        report("and: single false", !andOf(@[F]));
        report("and: three with one false", !andOf(@[T, T, F]));

        report("or: T T", orOf(@[T, T]));
        report("or: T F", orOf(@[T, F]));
        report("or: F T", orOf(@[F, T]));
        report("or: F F", !orOf(@[F, F]));
        report("or: single true", orOf(@[T]));
        report("or: single false", !orOf(@[F]));
        report("or: three with one true", orOf(@[F, F, T]));

        report("not: true", !notOf(T));
        report("not: false", notOf(F));

        // Implementation choices, not documented.
        report("empty and is true", andOf(@[]));
        report("empty or is false", !orOf(@[]));
        report("nil and behaves like empty", andOf(nil));
        report("nil or behaves like empty", !orOf(nil));

        NSScriptWhoseTest *C = [[CountingTest alloc] init];
        andOf([NSArray arrayWithObjects:F, C, nil]);
        orOf([NSArray arrayWithObjects:T, C, nil]);
        report("and, or stop at the deciding test", counted == 0);
        andOf([NSArray arrayWithObjects:T, C, nil]);
        orOf([NSArray arrayWithObjects:F, C, nil]);
        report("and, or ask the rest", counted == 2);

        BOOL raised = NO;
        @try {
            [[NSLogicalTest alloc] initNotTestWithTest:nil];
        } @catch (NSException *e) {
            raised = [[e name] isEqualToString:NSInvalidArgumentException];
        }
        report("not with a nil test raises NSInvalidArgumentException", raised);

        // Plain NSArray locals: the header types the elements as NSSpecifierTest, but any test is accepted.
        NSArray *innerAnd = @[T, F];
        NSArray *nestedTests = @[[[NSLogicalTest alloc] initAndTestWithTests:innerAnd], [[NSLogicalTest alloc] initNotTestWithTest:F]];
        NSScriptWhoseTest *nested = [[NSLogicalTest alloc] initOrTestWithTests:nestedTests];
        report("nested or(and(T, F), not(F))", [nested isTrue]);

        NSMutableArray *mutableTests = [NSMutableArray arrayWithObject:T];
        NSLogicalTest *copied = [[NSLogicalTest alloc] initAndTestWithTests:mutableTests];
        [mutableTests addObject:F];
        report("later changes to the passed array do not affect the test", [copied isTrue]);

        report("logical tests are NSScriptWhoseTest instances", [nested isKindOfClass:[NSScriptWhoseTest class]]);

        report("comparison operator numbers", NSEqualToComparison == 0 && NSLessThanOrEqualToComparison == 1
            && NSLessThanComparison == 2 && NSGreaterThanOrEqualToComparison == 3 && NSGreaterThanComparison == 4
            && NSBeginsWithComparison == 5 && NSEndsWithComparison == 6 && NSContainsComparison == 7);

        testSpecifierTests();
    }
    printf("%s\n", failures ? "FAILED" : "PASSED");
    return failures != 0;
}
