#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

typedef NS_OPTIONS(NSUInteger, TestExprVisitorFlags) {
    TestVisitExpressions = 1 << 0,
    TestVisitOperators = 1 << 1,
    TestVisitInternalNodes = 1 << 2,
};

@interface NSExpression (TestSetTernPriv)
- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables;
- (void)acceptVisitor:(id)visitor flags:(TestExprVisitorFlags)flags;
- (void)allowEvaluation;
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
    BOOL _secure;
}
@property (nonatomic, retain) NSDictionary *values;
@property (nonatomic, copy) NSString *throwOnKey;
@property (nonatomic, assign) BOOL secure;
@end
@implementation FakeKeyedCoder
@synthesize values = _values;
@synthesize throwOnKey = _throwOnKey;
@synthesize secure = _secure;
- (void)dealloc { [_values release]; [_throwOnKey release]; [super dealloc]; }
- (BOOL)allowsKeyedCoding { return YES; }
- (BOOL)requiresSecureCoding { return _secure; }
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key
{
    (void)classes;
    if (_throwOnKey != nil && [_throwOnKey isEqualToString:key])
        [NSException raise:@"TestCoderBoom" format:@"boom on %@", key];
    return [_values objectForKey:key];
}
- (NSInteger)decodeIntegerForKey:(NSString *)key
{
    if (_throwOnKey != nil && [_throwOnKey isEqualToString:key])
        [NSException raise:@"TestCoderBoom" format:@"boom on %@", key];
    NSNumber *n = [_values objectForKey:key];
    return n != nil ? [n integerValue] : 0;
}
@end

@interface ExprVisitor : NSObject {
    NSMutableArray *_visited;
}
@property (nonatomic, readonly) NSMutableArray *visited;
@end
@implementation ExprVisitor
@synthesize visited = _visited;
- (id)init
{
    self = [super init];
    if (self != nil) _visited = [[NSMutableArray alloc] init];
    return self;
}
- (void)dealloc { [_visited release]; [super dealloc]; }
- (void)visitPredicateExpression:(NSExpression *)expr { [_visited addObject:expr]; }
- (void)visitPredicate:(NSPredicate *)pred { (void)pred; }
- (void)visitPredicateOperator:(id)op { (void)op; }
@end

static int gSubDeallocs = 0;
static void trackedDeallocIMP(id self, SEL _cmd)
{
    gSubDeallocs++;
    struct objc_super sup = { self, class_getSuperclass(object_getClass(self)) };
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, _cmd);
}

static Class makeTrackedSubclass(NSString *superName, const char *subName)
{
    Class sup = NSClassFromString(superName);
    Class cls = objc_allocateClassPair(sup, subName, 0);
    class_addMethod(cls, @selector(dealloc), (IMP)trackedDeallocIMP, "v@:");
    objc_registerClassPair(cls);
    return cls;
}

static void testSetExpression(void)
{
    NSExpression *arrL = [NSExpression expressionForConstantValue:[NSArray arrayWithObjects:@"a", @"b", nil]];
    NSExpression *arrR = [NSExpression expressionForConstantValue:[NSArray arrayWithObjects:@"b", @"c", nil]];
    NSExpression *ordL = [NSExpression expressionForConstantValue:[NSOrderedSet orderedSetWithObjects:@"a", @"b", nil]];

    /* 1. NSArray & NSOrderedSet LHS produce mutable sets (no unrecognized selector crash) */
    NSExpression *uArr = [NSExpression expressionForUnionSet:arrL with:arrR];
    NSSet *wantU = [NSSet setWithObjects:@"a", @"b", @"c", nil];
    CHECK([[uArr expressionValueWithObject:nil context:nil] isEqual:wantU], "array UNION wrong");

    NSExpression *iOrd = [NSExpression expressionForIntersectSet:ordL with:arrR];
    CHECK([[iOrd expressionValueWithObject:nil context:nil] isEqual:[NSSet setWithObject:@"b"]], "orderedSet INTERSECT wrong");

    NSExpression *mArr = [NSExpression expressionForMinusSet:arrL with:arrR];
    CHECK([[mArr expressionValueWithObject:nil context:nil] isEqual:[NSSet setWithObject:@"a"]], "array MINUS wrong");

    /* 2. isEqual: non-NSSetExpression, different expressionType, nil ivars, hash parity */
    CHECK(![uArr isEqual:@"not-an-expr"], "NSSetExpression isEqual: string returned YES");
    CHECK(![uArr isEqual:arrL], "NSSetExpression isEqual: constant expr returned YES");
    NSExpression *iArr = [NSExpression expressionForIntersectSet:arrL with:arrR];
    CHECK(![uArr isEqual:iArr], "UNION equal to INTERSECT");
    NSExpression *uCopy = [uArr copy];
    CHECK([uArr isEqual:uCopy] && [uArr hash] == [uCopy hash], "NSSetExpression copy equality/hash failed");
    [uCopy release];
    NSExpression *nilExpr = nil;
    NSExpression *nilLeftA = [NSExpression expressionForUnionSet:nilExpr with:arrR];
    NSExpression *nilLeftB = [NSExpression expressionForUnionSet:nilExpr with:arrR];
    CHECK([nilLeftA isEqual:nilLeftB] && ![nilLeftA isEqual:uArr], "NSSetExpression nil ivar equality failed");

    /* 3. acceptVisitor:flags: VisitExpressions, 0, and VisitExpressions|VisitInternalNodes */
    ExprVisitor *v1 = [[ExprVisitor alloc] init];
    [uArr acceptVisitor:v1 flags:TestVisitExpressions];
    CHECK([v1.visited count] == 3 && [v1.visited objectAtIndex:0] == arrL && [v1.visited objectAtIndex:1] == arrR && [v1.visited objectAtIndex:2] == uArr,
          "NSSetExpression acceptVisitor(VisitExpressions) count=%lu", (unsigned long)[v1.visited count]);
    [v1 release];

    ExprVisitor *v0 = [[ExprVisitor alloc] init];
    [uArr acceptVisitor:v0 flags:0];
    CHECK([v0.visited count] == 0, "NSSetExpression acceptVisitor(0) count=%lu", (unsigned long)[v0.visited count]);
    [v0 release];

    ExprVisitor *vi = [[ExprVisitor alloc] init];
    [uArr acceptVisitor:vi flags:TestVisitExpressions | TestVisitInternalNodes];
    CHECK([vi.visited count] == 3 && [vi.visited objectAtIndex:0] == uArr && [vi.visited objectAtIndex:1] == arrL && [vi.visited objectAtIndex:2] == arrR,
          "NSSetExpression acceptVisitor(InternalNodes) count=%lu", (unsigned long)[vi.visited count]);
    [vi release];

    /* 4. initWithCoder: dealloc & ivar cleanup on non-keyed, bad type, throw, bad class, secure block */
    Class setSub = makeTrackedSubclass(@"NSSetExpression", "TrackedSetExpr");
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    gSubDeallocs = 0;
    BOOL threw = NO;
    @try { (void)[[setSub alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gSubDeallocs == 1, "NSSetExpression non-keyed leaked (threw=%d deallocs=%d)", threw, gSubDeallocs);
    [nkc release];

    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    gSubDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:999], @"NSExpressionType",
                  arrL, @"NSLeftExpression", arrR, @"NSRightExpression", nil];
    @try { (void)[[setSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gSubDeallocs == 1, "NSSetExpression bad type failed (threw=%d deallocs=%d)", threw, gSubDeallocs);

    gSubDeallocs = 0; threw = NO;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSUnionSetExpressionType], @"NSExpressionType",
                      te, @"NSLeftExpression", @"bad-rhs", @"NSRightExpression", nil];
        @try { (void)[[setSub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
        fkc.values = nil;
    }
    CHECK(threw && gSubDeallocs == 1 && gTrackedExprLive == 0,
          "NSSetExpression bad rhs leaked (threw=%d deallocs=%d live=%d)", threw, gSubDeallocs, gTrackedExprLive);

    gSubDeallocs = 0; threw = NO;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSUnionSetExpressionType], @"NSExpressionType",
                      te, @"NSLeftExpression", nil];
        fkc.throwOnKey = @"NSRightExpression";
        @try { (void)[[setSub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
        fkc.throwOnKey = nil;
        fkc.values = nil;
    }
    CHECK(threw && gSubDeallocs == 1 && gTrackedExprLive == 0,
          "NSSetExpression throwing coder leaked (threw=%d deallocs=%d live=%d)", threw, gSubDeallocs, gTrackedExprLive);

    /* Secure coding blocks evaluation until allowEvaluation */
    fkc.secure = YES;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSUnionSetExpressionType], @"NSExpressionType",
                  arrL, @"NSLeftExpression", arrR, @"NSRightExpression", nil];
    NSExpression *secSet = [[NSClassFromString(@"NSSetExpression") alloc] initWithCoder:fkc];
    threw = NO;
    @try { (void)[secSet expressionValueWithObject:nil context:nil]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    CHECK(threw, "secure-decoded NSSetExpression evaluated without allowEvaluation");
    [secSet allowEvaluation];
    CHECK([[secSet expressionValueWithObject:nil context:nil] isEqual:wantU], "secSet eval after allowEvaluation failed");
    [secSet release];
    [fkc release];
}

static void testTernaryExpression(void)
{
    NSPredicate *p = [NSPredicate predicateWithFormat:@"$FLAG == 1"];
    NSExpression *t = [NSExpression expressionForVariable:@"TVAL"];
    NSExpression *f = [NSExpression expressionForVariable:@"FVAL"];
    NSExpression *tern = [NSExpression expressionForConditional:p trueExpression:t falseExpression:f];

    /* 1. _expressionWithSubstitutionVariables: true, false, and nil-dict exception */
    NSDictionary *vars = [NSDictionary dictionaryWithObjectsAndKeys:
                          [NSNumber numberWithInt:1], @"FLAG", @"yes", @"TVAL", @"no", @"FVAL", nil];
    NSExpression *sub = [tern _expressionWithSubstitutionVariables:vars];
    CHECK(sub != nil && [[sub expressionValueWithObject:nil context:nil] isEqual:@"yes"], "ternary sub true wrong");

    NSDictionary *varsF = [NSDictionary dictionaryWithObjectsAndKeys:
                           [NSNumber numberWithInt:0], @"FLAG", @"yes", @"TVAL", @"no", @"FVAL", nil];
    NSExpression *subF = [tern _expressionWithSubstitutionVariables:varsF];
    CHECK(subF != nil && [[subF expressionValueWithObject:nil context:nil] isEqual:@"no"], "ternary sub false wrong");

    BOOL threw = NO;
    @try { (void)[tern _expressionWithSubstitutionVariables:nil]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw, "ternary nil substitution variables did not throw");

    /* 2. copy, isEqual: (equal, non-ternary, unequal), hash */
    NSExpression *cp = [tern copy];
    NSExpression *other = [NSExpression expressionForConditional:p trueExpression:f falseExpression:t];
    CHECK([tern isEqual:cp] && [tern hash] == [cp hash], "ternary copy equality/hash failed");
    CHECK(![tern isEqual:other] && ![tern isEqual:@"not-ternary"], "ternary negative isEqual failed");
    [cp release];

    /* 3. initWithCoder: non-keyed, bad type, bad class, throwing mid-decode all release self & ivars */
    Class ternSub = makeTrackedSubclass(@"NSTernaryExpression", "TrackedTernaryExpr");
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    gSubDeallocs = 0; threw = NO;
    @try { (void)[[ternSub alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gSubDeallocs == 1, "ternary non-keyed leaked (threw=%d deallocs=%d)", threw, gSubDeallocs);
    [nkc release];

    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    gSubDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:999], @"NSExpressionType",
                  p, @"NSPredicate", t, @"NSTrueExpression", f, @"NSFalseExpression", nil];
    @try { (void)[[ternSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gSubDeallocs == 1, "ternary bad type failed (threw=%d deallocs=%d)", threw, gSubDeallocs);

    gSubDeallocs = 0; threw = NO;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSConditionalExpressionType], @"NSExpressionType",
                      p, @"NSPredicate", te, @"NSTrueExpression", nil];
        fkc.throwOnKey = @"NSFalseExpression";
        @try { (void)[[ternSub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
        fkc.throwOnKey = nil;
        fkc.values = nil;
    }
    CHECK(threw && gSubDeallocs == 1 && gTrackedExprLive == 0,
          "ternary throwing coder leaked (threw=%d deallocs=%d live=%d)", threw, gSubDeallocs, gTrackedExprLive);
    [fkc release];
}

int main(void)
{
    @autoreleasepool {
        testSetExpression();
        testTernaryExpression();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
