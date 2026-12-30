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

@interface NSExpression (TestSubqVarPriv)
+ (NSExpression *)expressionForVariableNameAssignment:(NSString *)name expression:(NSExpression *)expression;
- (NSExpression *)variableExpression;
- (void)allowEvaluation;
@end

static int gTrackedLive = 0;
@interface TrackedVal : NSObject {
    int _v;
}
@property (nonatomic, assign) int v;
@end
@implementation TrackedVal
@synthesize v = _v;
- (id)initWithV:(int)v
{
    self = [super init];
    if (self != nil) { _v = v; gTrackedLive++; }
    return self;
}
- (void)dealloc { gTrackedLive--; [super dealloc]; }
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
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key
{
    (void)cls;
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

@interface ThrowingSubPred : NSPredicate {
    NSInteger _throwAt;
    NSInteger _calls;
}
@property (nonatomic, assign) NSInteger throwAt;
@end
@implementation ThrowingSubPred
@synthesize throwAt = _throwAt;
- (BOOL)evaluateWithObject:(id)obj substitutionVariables:(NSDictionary *)vars
{
    (void)obj; (void)vars;
    _calls++;
    if (_throwAt > 0 && _calls == _throwAt)
        [NSException raise:@"TestSubBoom" format:@"subquery boom"];
    return YES;
}
@end

static void testSubqueryExpression(void)
{
    /* 1. context:nil with subpredicate reading $x */
    NSArray *nums = [NSArray arrayWithObjects:[NSNumber numberWithInt:1], [NSNumber numberWithInt:3], [NSNumber numberWithInt:5], nil];
    NSExpression *numColl = [NSExpression expressionForConstantValue:nums];
    NSPredicate *gt2 = [NSPredicate predicateWithFormat:@"$x > 2"];
    NSExpression *sqNil = [NSExpression expressionForSubquery:numColl usingIteratorVariable:@"x" predicate:gt2];
    NSArray *gtRes = [sqNil expressionValueWithObject:nil context:nil];
    NSArray *wantGt = [NSArray arrayWithObjects:[NSNumber numberWithInt:3], [NSNumber numberWithInt:5], nil];
    CHECK([gtRes isEqual:wantGt], "subquery context:nil filtering wrong");

    /* 2. Shadowing context-only TrackedVal (RC == 1) with dotted key retains & restores (no UAF) */
    @autoreleasepool {
        NSMutableDictionary *ctx = [NSMutableDictionary dictionary];
        TrackedVal *orig = [[TrackedVal alloc] initWithV:42];
        [ctx setObject:orig forKey:@"x.dot"];
        [orig release];
        NSExpression *coll = [NSExpression expressionForConstantValue:[NSArray arrayWithObjects:@"a", @"b", nil]];
        NSExpression *sq = [NSExpression expressionForSubquery:coll usingIteratorVariable:@"x.dot" predicate:[NSPredicate predicateWithValue:YES]];
        NSArray *res = [sq expressionValueWithObject:nil context:ctx];
        CHECK([res count] == 2, "subquery result count=%lu", (unsigned long)[res count]);
        TrackedVal *restored = [ctx objectForKey:@"x.dot"];
        CHECK(restored != nil && restored.v == 42, "subquery lost/corrupted shadowed binding");
        [ctx removeAllObjects];
    }
    CHECK(gTrackedLive == 0, "subquery normal path leaked %d", gTrackedLive);

    /* 3. Throwing subpredicate restores prior binding and removes unshadowed iterator key */
    @autoreleasepool {
        NSMutableDictionary *ctx = [NSMutableDictionary dictionary];
        TrackedVal *orig = [[TrackedVal alloc] initWithV:99];
        [ctx setObject:orig forKey:@"item"];
        [orig release];
        NSExpression *coll = [NSExpression expressionForConstantValue:[NSArray arrayWithObjects:@"a", @"b", nil]];
        ThrowingSubPred *tp = [[[ThrowingSubPred alloc] init] autorelease];
        tp.throwAt = 2;
        NSExpression *sq = [NSExpression expressionForSubquery:coll usingIteratorVariable:@"item" predicate:tp];
        BOOL threw = NO;
        @try { (void)[sq expressionValueWithObject:nil context:ctx]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestSubBoom"]; }
        CHECK(threw && ((TrackedVal *)[ctx objectForKey:@"item"]).v == 99, "subquery throw failed restore");
        [ctx removeAllObjects];
    }
    CHECK(gTrackedLive == 0, "subquery throw leaked %d", gTrackedLive);

    @autoreleasepool {
        NSMutableDictionary *ctx = [NSMutableDictionary dictionary];
        NSExpression *coll = [NSExpression expressionForConstantValue:[NSArray arrayWithObject:@"a"]];
        ThrowingSubPred *tp = [[[ThrowingSubPred alloc] init] autorelease];
        tp.throwAt = 1;
        NSExpression *sq = [NSExpression expressionForSubquery:coll usingIteratorVariable:@"tmp" predicate:tp];
        BOOL threw = NO;
        @try { (void)[sq expressionValueWithObject:nil context:ctx]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestSubBoom"]; }
        CHECK(threw && [ctx objectForKey:@"tmp"] == nil, "subquery throw left stale iterator key");
    }

    /* 4. Subclass copyWithZone: & initWithCoder: (non-keyed, non-NSString var, nil var, throw) */
    Class sqSub = makeTrackedSubclass(@"NSSubqueryExpression", "TrackedSubqExpr");
    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSSubqueryExpressionType], @"NSExpressionType",
                  numColl, @"NSExpression", @"x", @"NSVariable", gt2, @"NSSubpredicate", nil];
    NSExpression *decSq = [[sqSub alloc] initWithCoder:fkc];
    id decCopy = [decSq copy];
    CHECK([decCopy isMemberOfClass:sqSub], "NSSubqueryExpression copyWithZone: lost subclass");
    CHECK([[decSq expressionValueWithObject:nil context:nil] isEqual:wantGt],
          "non-secure decoded NSSubqueryExpression should allow evaluation");
    NSMutableDictionary *vCtx = [NSMutableDictionary dictionaryWithObject:@"ok" forKey:@"x"];
    CHECK([[[decSq variableExpression] expressionValueWithObject:nil context:vCtx] isEqual:@"ok"],
          "non-secure decoded _variableExpression should allow evaluation");
    [decCopy release];
    [decSq release];

    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    gSubDeallocs = 0; BOOL threw = NO;
    @try { (void)[[sqSub alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gSubDeallocs == 1, "subquery non-keyed leaked (threw=%d deallocs=%d)", threw, gSubDeallocs);
    [nkc release];

    gSubDeallocs = 0; threw = NO;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSSubqueryExpressionType], @"NSExpressionType",
                      te, @"NSExpression", [NSNumber numberWithInt:123], @"NSVariable", gt2, @"NSSubpredicate", nil];
        @try { (void)[[sqSub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
        fkc.values = nil;
    }
    CHECK(threw && gSubDeallocs == 1 && gTrackedExprLive == 0,
          "subquery non-NSString var failed (threw=%d deallocs=%d live=%d)", threw, gSubDeallocs, gTrackedExprLive);

    gSubDeallocs = 0; threw = NO;
    @autoreleasepool {
        TrackedExpr *te = [[[TrackedExpr alloc] init] autorelease];
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSSubqueryExpressionType], @"NSExpressionType",
                      te, @"NSExpression", @"x", @"NSVariable", nil];
        fkc.throwOnKey = @"NSSubpredicate";
        @try { (void)[[sqSub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
        fkc.throwOnKey = nil;
        fkc.values = nil;
    }
    CHECK(threw && gSubDeallocs == 1 && gTrackedExprLive == 0,
          "subquery throwing coder leaked (threw=%d deallocs=%d live=%d)", threw, gSubDeallocs, gTrackedExprLive);
    [fkc release];
}

static void testVariableAssignmentAndBaseCoder(void)
{
    NSExpression *v7 = [NSExpression expressionForConstantValue:[NSNumber numberWithInt:7]];
    NSExpression *v8 = [NSExpression expressionForConstantValue:[NSNumber numberWithInt:8]];
    NSExpression *va1 = [NSExpression expressionForVariableNameAssignment:@"v" expression:v7];
    NSExpression *va2 = [va1 copy];
    NSExpression *vaDiffVar = [NSExpression expressionForVariableNameAssignment:@"w" expression:v7];
    NSExpression *vaDiffSub = [NSExpression expressionForVariableNameAssignment:@"v" expression:v8];

    CHECK(va1 != va2 && [va1 isEqual:va2] && [va1 hash] == [va2 hash], "varAssign copy isEqual/hash failed");
    CHECK(![va1 isEqual:vaDiffVar] && ![va1 isEqual:vaDiffSub], "varAssign negative isEqual failed");
    CHECK(![va1 isEqual:[NSExpression expressionForVariable:@"v"]], "varAssign equal to NSVariableExpression");
    [va2 release];

    /* NSVariableAssignmentExpression initWithCoder: non-keyed, non-NSString var, throwing */
    Class vaSub = makeTrackedSubclass(@"NSVariableAssignmentExpression", "TrackedVarAssignExpr");
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    gSubDeallocs = 0; BOOL threw = NO;
    @try { (void)[[vaSub alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gSubDeallocs == 1, "varAssign non-keyed leaked (threw=%d deallocs=%d)", threw, gSubDeallocs);

    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    gSubDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSVariableExpressionType], @"NSExpressionType",
                  [NSNumber numberWithInt:9], @"NSAssignmentVariable", v7, @"NSSubexpression", nil];
    @try { (void)[[vaSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gSubDeallocs == 1, "varAssign non-NSString var failed (threw=%d deallocs=%d)", threw, gSubDeallocs);

    gSubDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSVariableExpressionType], @"NSExpressionType",
                  @"v", @"NSAssignmentVariable", nil];
    fkc.throwOnKey = @"NSSubexpression";
    @try { (void)[[vaSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
    CHECK(threw && gSubDeallocs == 1, "varAssign throwing coder leaked (threw=%d deallocs=%d)", threw, gSubDeallocs);

    /* Base NSExpression initWithCoder: non-keyed & throwing */
    Class baseSub = makeTrackedSubclass(@"NSExpression", "TrackedBaseExpr");
    gSubDeallocs = 0; threw = NO;
    @try { (void)[[baseSub alloc] initWithCoder:nkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw && gSubDeallocs == 1, "NSExpression non-keyed leaked");

    gSubDeallocs = 0; threw = NO;
    fkc.throwOnKey = @"NSExpressionType";
    @try { (void)[[baseSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
    CHECK(threw && gSubDeallocs == 1, "NSExpression throwing coder leaked");

    [nkc release];
    [fkc release];
}

int main(void)
{
    @autoreleasepool {
        testSubqueryExpression();
        testVariableAssignmentAndBaseCoder();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
