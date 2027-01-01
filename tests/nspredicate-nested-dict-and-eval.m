#import <Foundation/Foundation.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

@interface NSMutableDictionary (TestNestedPriv)
- (id)initWithBindings:(id)bindings;
- (id)_recursiveAllValues;
- (id)_recursiveAllKeys;
@end

static int gTrackedObjLive = 0;

@interface TrackedObj : NSObject {
    NSString *_tag;
}
@property (nonatomic, copy) NSString *tag;
@end

@implementation TrackedObj
@synthesize tag = _tag;
- (id)initWithTag:(NSString *)tag
{
    self = [super init];
    if (self != nil)
    {
        _tag = [tag copy];
        gTrackedObjLive++;
    }
    return self;
}
- (void)dealloc
{
    [_tag release];
    gTrackedObjLive--;
    [super dealloc];
}
@end

static id gCapturedContext = nil;
static id gSecondContext = nil;
static id gObservedSharedVal = nil;

@interface CapturingExpression : NSExpression {
    BOOL _shouldThrow;
    BOOL _readShared;
    id _localValue;
}
@property (nonatomic, assign) BOOL shouldThrow;
@property (nonatomic, assign) BOOL readShared;
@property (nonatomic, retain) id localValue;
@end

@implementation CapturingExpression
@synthesize shouldThrow = _shouldThrow;
@synthesize readShared = _readShared;
@synthesize localValue = _localValue;
- (id)initWithLocalValue:(id)val shouldThrow:(BOOL)shouldThrow readShared:(BOOL)readShared
{
    self = [super initWithExpressionType:NSConstantValueExpressionType];
    if (self != nil)
    {
        _localValue = [val retain];
        _shouldThrow = shouldThrow;
        _readShared = readShared;
    }
    return self;
}
- (void)dealloc
{
    [_localValue release];
    [super dealloc];
}
- (id)expressionValueWithObject:(id)object context:(NSMutableDictionary *)context
{
    (void)object;
    if (_readShared)
    {
        [context retain];
        [gSecondContext release];
        gSecondContext = context;
        id val = [[context objectForKey:@"local"] retain];
        [gObservedSharedVal release];
        gObservedSharedVal = val;
    }
    else
    {
        if (context != nil && _localValue != nil)
        {
            [context setObject:_localValue forKey:@"local"];
        }
        [context retain];
        [gCapturedContext release];
        gCapturedContext = context;
    }
    if (_shouldThrow)
    {
        [NSException raise:@"TestEvalBoom" format:@"boom"];
    }
    return [NSNumber numberWithInt:1];
}
- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithLocalValue:_localValue shouldThrow:_shouldThrow readShared:_readShared];
}
@end

static NSPredicate *makeEqPred(NSExpression *lhs)
{
    NSExpression *rhs = [NSExpression expressionForConstantValue:[NSNumber numberWithInt:1]];
    return [NSComparisonPredicate predicateWithLeftExpression:lhs
                                              rightExpression:rhs
                                                     modifier:NSDirectPredicateModifier
                                                         type:NSEqualToPredicateOperatorType
                                                      options:0];
}

static void testNestedDictionary(void)
{
    Class cls = NSClassFromString(@"_NSNestedDictionary");
    CHECK(cls != Nil, "_NSNestedDictionary class lookup failed");
    if (cls == Nil) return;

    @autoreleasepool {
        /* Empty / nil bindings and count with nil _locals or nil _bindings */
        NSMutableDictionary *emptyNd = [[cls alloc] initWithBindings:nil];
        CHECK([emptyNd count] == 0, "nil bindings count=%lu want 0", (unsigned long)[emptyNd count]);
        [emptyNd removeObjectForKey:@"missing"];
        TrackedObj *vSolo = [[[TrackedObj alloc] initWithTag:@"solo"] autorelease];
        [emptyNd setObject:vSolo forKey:@"solo"];
        CHECK([emptyNd count] == 1 && [emptyNd objectForKey:@"solo"] == vSolo, "nil bindings local set failed");
        [emptyNd removeObjectForKey:@"solo"];
        CHECK([emptyNd count] == 0 && [emptyNd objectForKey:@"solo"] == nil, "removeObjectForKey failed");
        [emptyNd release];

        /* Shadowing, duplicate values, removeObjectForKey uncovering binding, nested _NSNestedDictionary */
        TrackedObj *vShadowed = [[[TrackedObj alloc] initWithTag:@"shadowed"] autorelease];
        TrackedObj *vDup = [[[TrackedObj alloc] initWithTag:@"dup"] autorelease];
        TrackedObj *vLocal = [[[TrackedObj alloc] initWithTag:@"local"] autorelease];
        TrackedObj *vInner = [[[TrackedObj alloc] initWithTag:@"inner"] autorelease];
        NSDictionary *bindings = [NSDictionary dictionaryWithObjectsAndKeys:
                                  vShadowed, @"a",
                                  vDup, @"b",
                                  vDup, @"c",
                                  nil];

        NSMutableDictionary *outer = [[cls alloc] initWithBindings:bindings];
        CHECK([outer count] == 3, "outer count before locals=%lu want 3", (unsigned long)[outer count]);
        [outer setObject:vLocal forKey:@"a"];
        [outer setObject:vDup forKey:@"d"];

        CHECK([outer count] == 4, "outer count=%lu want 4", (unsigned long)[outer count]);
        CHECK([outer objectForKey:@"a"] == vLocal, "local did not shadow binding");

        NSArray *vals = [[outer objectEnumerator] allObjects];
        CHECK([vals count] == 4, "objectEnumerator count=%lu want 4", (unsigned long)[vals count]);
        NSUInteger dupHits = 0;
        BOOL sawShadowed = NO, sawLocal = NO;
        for (id v in vals)
        {
            if (v == vDup) dupHits++;
            if (v == vShadowed) sawShadowed = YES;
            if (v == vLocal) sawLocal = YES;
        }
        CHECK(dupHits == 3, "duplicate values collapsed: got %lu want 3", (unsigned long)dupHits);
        CHECK(!sawShadowed, "shadowed binding value leaked into objectEnumerator");
        CHECK(sawLocal, "local value missing from objectEnumerator");

        /* Nested _NSNestedDictionary inside _NSNestedDictionary */
        NSMutableDictionary *inner = [[cls alloc] initWithBindings:outer];
        [inner setObject:vInner forKey:@"b"];
        [inner setObject:vInner forKey:@"e"];
        CHECK([inner count] == 5, "nested-in-nested count=%lu want 5", (unsigned long)[inner count]);
        CHECK([inner objectForKey:@"a"] == vLocal && [inner objectForKey:@"b"] == vInner && [inner objectForKey:@"e"] == vInner,
              "nested-in-nested lookup wrong");
        NSArray *innerVals = [[inner objectEnumerator] allObjects];
        CHECK([innerVals count] == 5, "nested-in-nested values count=%lu want 5", (unsigned long)[innerVals count]);

        /* Removing local uncovers shadowed binding */
        [outer removeObjectForKey:@"a"];
        CHECK([outer objectForKey:@"a"] == vShadowed, "removeObjectForKey did not uncover binding");

        [inner release];
        [outer release];
    }
    CHECK(gTrackedObjLive == 0, "_NSNestedDictionary leaked %d tracked objects", gTrackedObjLive);
}

static void resetGlobals(void)
{
    [gCapturedContext release]; gCapturedContext = nil;
    [gSecondContext release]; gSecondContext = nil;
    [gObservedSharedVal release]; gObservedSharedVal = nil;
}

static void testEvaluateNestedLifetime(void)
{
    /* 1. ComparisonPredicate: captured context survives return; caller mutable dict untouched; nil vars works */
    @autoreleasepool {
        TrackedObj *vBind = [[[TrackedObj alloc] initWithTag:@"bind"] autorelease];
        TrackedObj *vLoc = [[[TrackedObj alloc] initWithTag:@"loc"] autorelease];
        NSMutableDictionary *callerVars = [NSMutableDictionary dictionaryWithObject:vBind forKey:@"k"];
        CapturingExpression *lhs = [[[CapturingExpression alloc] initWithLocalValue:vLoc shouldThrow:NO readShared:NO] autorelease];
        NSPredicate *pred = makeEqPred(lhs);

        CHECK([pred evaluateWithObject:nil substitutionVariables:nil] == YES, "comparison nil vars eval failed");
        CHECK(gCapturedContext == nil, "comparison nil vars should pass nil context");

        CHECK([pred evaluateWithObject:nil substitutionVariables:callerVars] == YES, "comparison eval returned NO");
        CHECK(gCapturedContext != nil, "comparison eval did not pass context");
        CHECK([gCapturedContext objectForKey:@"k"] == vBind, "captured context lost binding after return");
        CHECK([gCapturedContext objectForKey:@"local"] == vLoc, "captured context lost local after return");
        CHECK([callerVars objectForKey:@"local"] == nil, "caller substitutionVariables was mutated");

        /* Reusing an existing _NSNestedDictionary does not re-wrap */
        id existing = gCapturedContext;
        CHECK([pred evaluateWithObject:nil substitutionVariables:existing] == YES, "comparison existing nested eval failed");
        CHECK(gCapturedContext == existing, "comparison re-wrapped existing _NSNestedDictionary");
        resetGlobals();
    }
    CHECK(gTrackedObjLive == 0, "comparison non-throwing eval leaked %d tracked objects", gTrackedObjLive);

    /* 2. ComparisonPredicate: throwing eval releases locals */
    @autoreleasepool {
        TrackedObj *vBind = [[[TrackedObj alloc] initWithTag:@"bindT"] autorelease];
        TrackedObj *vLoc = [[[TrackedObj alloc] initWithTag:@"locT"] autorelease];
        CapturingExpression *lhs = [[[CapturingExpression alloc] initWithLocalValue:vLoc shouldThrow:YES readShared:NO] autorelease];
        NSPredicate *pred = makeEqPred(lhs);
        BOOL threw = NO;
        @try {
            [pred evaluateWithObject:nil substitutionVariables:[NSDictionary dictionaryWithObject:vBind forKey:@"k"]];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:@"TestEvalBoom"];
        }
        CHECK(threw, "comparison throwing eval did not propagate");
        resetGlobals();
    }
    CHECK(gTrackedObjLive == 0, "comparison throwing eval leaked %d tracked objects", gTrackedObjLive);

    /* 3. CompoundPredicate: captured context survives return, siblings share same _NSNestedDictionary, caller untouched */
    @autoreleasepool {
        TrackedObj *vBind = [[[TrackedObj alloc] initWithTag:@"cBind"] autorelease];
        TrackedObj *vLoc = [[[TrackedObj alloc] initWithTag:@"cLoc"] autorelease];
        NSMutableDictionary *callerVars = [NSMutableDictionary dictionaryWithObject:vBind forKey:@"k"];
        CapturingExpression *e1 = [[[CapturingExpression alloc] initWithLocalValue:vLoc shouldThrow:NO readShared:NO] autorelease];
        CapturingExpression *e2 = [[[CapturingExpression alloc] initWithLocalValue:nil shouldThrow:NO readShared:YES] autorelease];
        NSCompoundPredicate *cp = [NSCompoundPredicate andPredicateWithSubpredicates:
                                   [NSArray arrayWithObjects:makeEqPred(e1), makeEqPred(e2), nil]];

        CHECK([cp evaluateWithObject:nil substitutionVariables:callerVars] == YES, "compound non-throwing eval failed");
        CHECK(gCapturedContext != nil && gCapturedContext == gSecondContext,
              "compound sibling subpredicates did not share the same _NSNestedDictionary");
        CHECK(gObservedSharedVal == vLoc, "compound sibling did not observe local binding");
        CHECK([gCapturedContext objectForKey:@"k"] == vBind, "compound captured context lost binding after return");
        CHECK([callerVars objectForKey:@"local"] == nil, "compound mutated caller substitutionVariables");

        /* Passing existing _NSNestedDictionary to compound predicate does not re-wrap */
        id existing = gCapturedContext;
        CHECK([cp evaluateWithObject:nil substitutionVariables:existing] == YES, "compound existing nested eval failed");
        CHECK(gCapturedContext == existing, "compound re-wrapped existing _NSNestedDictionary");
        resetGlobals();
    }
    CHECK(gTrackedObjLive == 0, "compound non-throwing eval leaked %d tracked objects", gTrackedObjLive);

    /* 4. CompoundPredicate: throwing eval releases locals */
    @autoreleasepool {
        TrackedObj *vBind = [[[TrackedObj alloc] initWithTag:@"cBindT"] autorelease];
        TrackedObj *vLoc = [[[TrackedObj alloc] initWithTag:@"cLocT"] autorelease];
        CapturingExpression *lhs = [[[CapturingExpression alloc] initWithLocalValue:vLoc shouldThrow:YES readShared:NO] autorelease];
        NSCompoundPredicate *cp = [NSCompoundPredicate andPredicateWithSubpredicates:[NSArray arrayWithObject:makeEqPred(lhs)]];
        BOOL threw = NO;
        @try {
            [cp evaluateWithObject:nil substitutionVariables:[NSDictionary dictionaryWithObject:vBind forKey:@"k"]];
        } @catch (NSException *e) {
            threw = [[e name] isEqualToString:@"TestEvalBoom"];
        }
        CHECK(threw, "compound throwing eval did not propagate");
        resetGlobals();
    }
    CHECK(gTrackedObjLive == 0, "compound throwing eval leaked %d tracked objects", gTrackedObjLive);
}

int main(void)
{
    @autoreleasepool {
        testNestedDictionary();
        testEvaluateNestedLifetime();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
