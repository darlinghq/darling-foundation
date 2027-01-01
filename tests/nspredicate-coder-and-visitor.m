#import <Foundation/Foundation.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

typedef NS_OPTIONS(NSUInteger, TestPredicateVisitorFlags) {
    TestVisitExpressions = 1 << 0,
    TestVisitOperators = 1 << 1,
    TestVisitInternalNodes = 1 << 2,
    TestVisitOperatorsBefore = 1 << 3,
};

@interface NSPredicate (TestVisitorPriv)
- (void)acceptVisitor:(id)visitor flags:(TestPredicateVisitorFlags)flags;
@end

static int gCompDeallocs = 0;
@interface TrackedCompPred : NSComparisonPredicate
@end
@implementation TrackedCompPred
- (void)dealloc { gCompDeallocs++; [super dealloc]; }
@end

static int gCompoundDeallocs = 0;
@interface TrackedCompoundPred : NSCompoundPredicate
@end
@implementation TrackedCompoundPred
- (void)dealloc { gCompoundDeallocs++; [super dealloc]; }
@end

static int gTrackedExprLive = 0;
@interface TrackedExpr : NSExpression
@end
@implementation TrackedExpr
- (id)init
{
    self = [super initWithExpressionType:NSConstantValueExpressionType];
    if (self != nil) gTrackedExprLive++;
    return self;
}
- (void)dealloc { gTrackedExprLive--; [super dealloc]; }
@end

@interface NonKeyedCoder : NSCoder
@end
@implementation NonKeyedCoder
- (BOOL)allowsKeyedCoding { return NO; }
@end

@interface FakeKeyedCoder : NSCoder {
    NSDictionary *_values;
    NSString *_throwOnKey;
}
@property (nonatomic, retain) NSDictionary *values;
@property (nonatomic, copy) NSString *throwOnKey;
@end

@implementation FakeKeyedCoder
@synthesize values = _values;
@synthesize throwOnKey = _throwOnKey;
- (void)dealloc
{
    [_values release];
    [_throwOnKey release];
    [super dealloc];
}
- (BOOL)allowsKeyedCoding { return YES; }
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key
{
    (void)classes;
    if (_throwOnKey != nil && [_throwOnKey isEqualToString:key])
    {
        [NSException raise:@"TestCoderBoom" format:@"boom on %@", key];
    }
    return [_values objectForKey:key];
}
- (NSInteger)decodeIntegerForKey:(NSString *)key
{
    NSNumber *n = [_values objectForKey:key];
    return n != nil ? [n integerValue] : 0;
}
@end

@interface RecordingVisitor : NSObject {
    NSMutableArray *_events;
    NSExpression *_lhs;
    NSExpression *_rhs;
}
@property (nonatomic, readonly) NSMutableArray *events;
@property (nonatomic, retain) NSExpression *lhs;
@property (nonatomic, retain) NSExpression *rhs;
@end

@implementation RecordingVisitor
@synthesize events = _events;
@synthesize lhs = _lhs;
@synthesize rhs = _rhs;
- (id)initWithLeft:(NSExpression *)lhs right:(NSExpression *)rhs
{
    self = [super init];
    if (self != nil)
    {
        _events = [[NSMutableArray alloc] init];
        _lhs = [lhs retain];
        _rhs = [rhs retain];
    }
    return self;
}
- (void)dealloc
{
    [_events release];
    [_lhs release];
    [_rhs release];
    [super dealloc];
}
- (void)visitPredicate:(NSPredicate *)predicate { (void)predicate; [_events addObject:@"P"]; }
- (void)visitPredicateOperator:(id)op { (void)op; [_events addObject:@"O"]; }
- (void)visitPredicateExpression:(NSExpression *)expr
{
    if (expr == _lhs) [_events addObject:@"L"];
    else if (expr == _rhs) [_events addObject:@"R"];
    else [_events addObject:@"E"];
}
@end

static void testComparisonPredicate(void)
{
    NSExpression *lhs = [NSExpression expressionForConstantValue:[NSNumber numberWithInt:1]];
    NSExpression *rhs = [NSExpression expressionForConstantValue:[NSNumber numberWithInt:2]];
    NSExpression *nilExpr = nil;

    /* 1. Nil expr and invalid operator type release self */
    gCompDeallocs = 0;
    BOOL threw = NO;
    @try {
        (void)[[TrackedCompPred alloc] initWithLeftExpression:nilExpr rightExpression:rhs
                                                     modifier:NSDirectPredicateModifier
                                                         type:NSEqualToPredicateOperatorType options:0];
    } @catch (NSException *e) {
        threw = [[e name] isEqualToString:NSInvalidArgumentException];
    }
    CHECK(threw && gCompDeallocs == 1, "comparison nil lhs failed (threw=%d deallocs=%d)", threw, gCompDeallocs);

    gCompDeallocs = 0;
    threw = NO;
    @try {
        (void)[[TrackedCompPred alloc] initWithLeftExpression:lhs rightExpression:rhs
                                                     modifier:NSDirectPredicateModifier
                                                         type:(NSPredicateOperatorType)999 options:0];
    } @catch (NSException *e) {
        threw = [[e name] isEqualToString:NSInternalInconsistencyException];
    }
    CHECK(threw && gCompDeallocs == 1, "comparison bad op type failed (threw=%d deallocs=%d)", threw, gCompDeallocs);

    /* 2. copyWithZone: preserves subclass */
    TrackedCompPred *orig = [[TrackedCompPred alloc] initWithLeftExpression:lhs rightExpression:rhs
                                                                   modifier:NSDirectPredicateModifier
                                                                       type:NSEqualToPredicateOperatorType options:0];
    id cp = [orig copy];
    CHECK([cp isMemberOfClass:[TrackedCompPred class]], "comparison copy lost subclass: %s",
          [NSStringFromClass([cp class]) UTF8String]);
    [cp release];
    [orig release];

    /* 3. initWithCoder: non-keyed, throwing mid-decode, and invalid class all release self and _lhs */
    gCompDeallocs = 0;
    threw = NO;
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    @try { (void)[[TrackedCompPred alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    [nkc release];
    CHECK(threw && gCompDeallocs == 1, "comparison non-keyed coder failed (threw=%d deallocs=%d)", threw, gCompDeallocs);

    gCompDeallocs = 0;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        FakeKeyedCoder *fkc = [[[FakeKeyedCoder alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObject:te forKey:@"NSLeftExpression"];
        fkc.throwOnKey = @"NSRightExpression";
        threw = NO;
        @try { (void)[[TrackedCompPred alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
        CHECK(threw, "comparison throwing coder did not propagate");
    }
    CHECK(gCompDeallocs == 1 && gTrackedExprLive == 0,
          "comparison throwing coder leaked (deallocs=%d exprLive=%d)", gCompDeallocs, gTrackedExprLive);

    gCompDeallocs = 0;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        FakeKeyedCoder *fkc = [[[FakeKeyedCoder alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      te, @"NSLeftExpression",
                      @"not-an-expr", @"NSRightExpression",
                      nil];
        threw = NO;
        @try { (void)[[TrackedCompPred alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
        CHECK(threw, "comparison bad rhs class did not throw");
    }
    CHECK(gCompDeallocs == 1 && gTrackedExprLive == 0,
          "comparison bad rhs class leaked (deallocs=%d exprLive=%d)", gCompDeallocs, gTrackedExprLive);

    /* 4. acceptVisitor:flags: all combinations including OperatorsBefore without Operators */
    NSPredicate *vp = [NSComparisonPredicate predicateWithLeftExpression:lhs rightExpression:rhs
                                                                modifier:NSDirectPredicateModifier
                                                                    type:NSEqualToPredicateOperatorType options:0];
    struct {
        TestPredicateVisitorFlags flags;
        const char *expected;
    } cases[] = {
        { 0, "P" },
        { TestVisitOperators, "O,P" },
        { TestVisitOperators | TestVisitOperatorsBefore, "O,P" },
        { TestVisitOperators | TestVisitInternalNodes, "P,O" },
        { TestVisitExpressions | TestVisitOperatorsBefore, "L,R,P" },
        { TestVisitExpressions | TestVisitOperators, "L,R,O,P" },
        { TestVisitExpressions | TestVisitOperators | TestVisitOperatorsBefore, "O,L,R,P" },
        { TestVisitExpressions | TestVisitOperators | TestVisitInternalNodes, "P,L,R,O" },
        { TestVisitExpressions | TestVisitOperators | TestVisitOperatorsBefore | TestVisitInternalNodes, "P,O,L,R" },
    };
    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++)
    {
        RecordingVisitor *vis = [[RecordingVisitor alloc] initWithLeft:lhs right:rhs];
        [vp acceptVisitor:vis flags:cases[i].flags];
        NSString *got = [vis.events componentsJoinedByString:@","];
        NSString *want = [NSString stringWithUTF8String:cases[i].expected];
        CHECK([got isEqualToString:want], "acceptVisitor flags=0x%lx got '%s' want '%s'",
              (unsigned long)cases[i].flags, [got UTF8String], cases[i].expected);
        [vis release];
    }
}

static void testCompoundPredicate(void)
{
    NSPredicate *p1 = [NSPredicate predicateWithValue:YES];
    NSPredicate *p2 = [NSPredicate predicateWithValue:NO];

    /* 1. Empty NOT and bad type release self */
    gCompoundDeallocs = 0;
    BOOL threw = NO;
    @try { (void)[[TrackedCompoundPred alloc] initWithType:NSNotPredicateType subpredicates:[NSArray array]]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gCompoundDeallocs == 1, "compound empty NOT failed (threw=%d deallocs=%d)", threw, gCompoundDeallocs);

    gCompoundDeallocs = 0;
    threw = NO;
    @try { (void)[[TrackedCompoundPred alloc] initWithType:(NSCompoundPredicateType)99 subpredicates:[NSArray arrayWithObject:p1]]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    CHECK(threw && gCompoundDeallocs == 1, "compound bad type failed (threw=%d deallocs=%d)", threw, gCompoundDeallocs);

    /* 2. copyWithZone: preserves subclass */
    TrackedCompoundPred *orig = [[TrackedCompoundPred alloc] initWithType:NSAndPredicateType
                                                            subpredicates:[NSArray arrayWithObjects:p1, p2, nil]];
    id cp = [orig copy];
    CHECK([cp isMemberOfClass:[TrackedCompoundPred class]], "compound copy lost subclass: %s",
          [NSStringFromClass([cp class]) UTF8String]);
    [cp release];
    [orig release];

    /* 3. initWithCoder: non-keyed, invalid type, empty NOT, throwing, bad collection, bad element */
    gCompoundDeallocs = 0;
    threw = NO;
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    @try { (void)[[TrackedCompoundPred alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    [nkc release];
    CHECK(threw && gCompoundDeallocs == 1, "compound non-keyed coder failed (threw=%d deallocs=%d)", threw, gCompoundDeallocs);

    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    struct {
        NSInteger typeVal;
        id subs;
        NSString *throwKey;
        NSString *wantExc;
        const char *label;
    } badCases[] = {
        { 99, [NSArray arrayWithObject:p1], nil, NSInvalidUnarchiveOperationException, "invalid type" },
        { NSNotPredicateType, [NSArray array], nil, NSInvalidUnarchiveOperationException, "empty NOT" },
        { NSAndPredicateType, nil, @"NSSubpredicates", @"TestCoderBoom", "throwing coder" },
        { NSAndPredicateType, @"not-a-collection", nil, NSInvalidUnarchiveOperationException, "bad collection" },
        { NSAndPredicateType, [NSArray arrayWithObject:@"not-a-pred"], nil, NSInvalidUnarchiveOperationException, "bad element" },
    };
    for (size_t i = 0; i < sizeof(badCases) / sizeof(badCases[0]); i++)
    {
        gCompoundDeallocs = 0;
        threw = NO;
        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:[NSNumber numberWithInteger:badCases[i].typeVal]
                                                                    forKey:@"NSCompoundPredicateType"];
        if (badCases[i].subs != nil) [d setObject:badCases[i].subs forKey:@"NSSubpredicates"];
        fkc.values = d;
        fkc.throwOnKey = badCases[i].throwKey;
        @try { (void)[[TrackedCompoundPred alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:badCases[i].wantExc]; }
        CHECK(threw && gCompoundDeallocs == 1, "compound coder %s failed (threw=%d deallocs=%d)",
              badCases[i].label, threw, gCompoundDeallocs);
    }
    fkc.throwOnKey = nil;

    /* 4. initWithCoder: NSSet / NSMutableOrderedSet / NSMutableArray normalized to detached NSArray */
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSNotPredicateType], @"NSCompoundPredicateType",
                  [NSSet setWithObject:p1], @"NSSubpredicates", nil];
    NSCompoundPredicate *fromSet = [[NSCompoundPredicate alloc] initWithCoder:fkc];
    [fromSet allowEvaluation];
    CHECK(fromSet != nil && [[fromSet subpredicates] isKindOfClass:[NSArray class]], "NSSet not normalized");
    CHECK([[fromSet predicateFormat] isEqualToString:@"NOT TRUEPREDICATE"], "fromSet format wrong");
    CHECK([fromSet evaluateWithObject:nil] == NO, "fromSet eval wrong");
    [fromSet release];

    NSMutableOrderedSet *mutOrd = [NSMutableOrderedSet orderedSetWithObject:p1];
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSAndPredicateType], @"NSCompoundPredicateType",
                  mutOrd, @"NSSubpredicates", nil];
    NSCompoundPredicate *fromOrd = [[NSCompoundPredicate alloc] initWithCoder:fkc];
    [mutOrd addObject:p2];
    CHECK(fromOrd != nil && [[fromOrd subpredicates] isKindOfClass:[NSArray class]] && [[fromOrd subpredicates] count] == 1,
          "NSMutableOrderedSet aliased caller collection");
    [fromOrd release];

    NSMutableArray *mutSubs = [NSMutableArray arrayWithObject:p1];
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSAndPredicateType], @"NSCompoundPredicateType",
                  mutSubs, @"NSSubpredicates", nil];
    NSCompoundPredicate *fromMut = [[NSCompoundPredicate alloc] initWithCoder:fkc];
    [mutSubs addObject:p2];
    CHECK([[fromMut subpredicates] count] == 1, "NSMutableArray aliased caller array");
    [fromMut release];
    [fkc release];

    /* 5. predicateFormat for NOT with 2 subpredicates */
    NSCompoundPredicate *notTwo = [[NSCompoundPredicate alloc] initWithType:NSNotPredicateType
                                                              subpredicates:[NSArray arrayWithObjects:p1, p2, nil]];
    CHECK([[notTwo predicateFormat] isEqualToString:@"TRUEPREDICATE NOT FALSEPREDICATE"],
          "NOT with 2 subpredicates format='%s'", [[notTwo predicateFormat] UTF8String]);
    [notTwo release];
}

int main(void)
{
    @autoreleasepool {
        testComparisonPredicate();
        testCompoundPredicate();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
