#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <limits.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

@interface NSObject (TestOpPriv)
- (id)initWithOperatorType:(NSPredicateOperatorType)type modifier:(NSComparisonPredicateModifier)modifier;
- (id)initWithOperatorType:(NSPredicateOperatorType)type modifier:(NSComparisonPredicateModifier)modifier variant:(NSUInteger)variant position:(NSUInteger)position;
- (BOOL)performPrimitiveOperationUsingObject:(id)lhs andObject:(id)rhs;
- (id)stringVersion;
- (NSComparisonPredicateOptions)flags;
- (NSComparisonPredicateOptions)options;
- (NSPredicateOperatorType)variant;
- (BOOL)isNegation;
- (NSString *)symbol;
- (void)_clearContext;
@end

@interface FakeLongString : NSString
@end
@implementation FakeLongString
- (NSUInteger)length { return (NSUInteger)INT32_MAX + 1; }
- (unichar)characterAtIndex:(NSUInteger)idx { (void)idx; return 'a'; }
@end

@interface NonKeyedCoder : NSCoder
@end
@implementation NonKeyedCoder
- (BOOL)allowsKeyedCoding { return NO; }
@end

@interface FakeKeyedCoder : NSCoder {
    NSDictionary *_values;
    NSMutableDictionary *_encoded;
    NSString *_throwOnKey;
}
@property (nonatomic, retain) NSDictionary *values;
@property (nonatomic, readonly) NSMutableDictionary *encoded;
@property (nonatomic, copy) NSString *throwOnKey;
@end
@implementation FakeKeyedCoder
@synthesize values = _values;
@synthesize encoded = _encoded;
@synthesize throwOnKey = _throwOnKey;
- (id)init
{
    self = [super init];
    if (self != nil) _encoded = [[NSMutableDictionary alloc] init];
    return self;
}
- (void)dealloc { [_values release]; [_encoded release]; [_throwOnKey release]; [super dealloc]; }
- (BOOL)allowsKeyedCoding { return YES; }
- (void)encodeInteger:(NSInteger)v forKey:(NSString *)key
{
    [_encoded setObject:[NSNumber numberWithInteger:v] forKey:key];
}
- (void)encodeBool:(BOOL)v forKey:(NSString *)key
{
    [_encoded setObject:[NSNumber numberWithBool:v] forKey:key];
}
- (void)encodeObject:(id)obj forKey:(NSString *)key
{
    if (obj != nil) [_encoded setObject:obj forKey:key];
}
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key
{
    (void)cls;
    if (_throwOnKey != nil && [_throwOnKey isEqualToString:key])
        [NSException raise:@"TestCoderBoom" format:@"boom on %@", key];
    return [_values objectForKey:key];
}
- (id)decodeObjectForKey:(NSString *)key
{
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
- (BOOL)decodeBoolForKey:(NSString *)key
{
    if (_throwOnKey != nil && [_throwOnKey isEqualToString:key])
        [NSException raise:@"TestCoderBoom" format:@"boom on %@", key];
    NSNumber *n = [_values objectForKey:key];
    return n != nil ? [n boolValue] : NO;
}
@end

static int gOpDeallocs = 0;
static void trackedOpDeallocIMP(id self, SEL _cmd)
{
    gOpDeallocs++;
    struct objc_super sup = { self, class_getSuperclass(object_getClass(self)) };
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, _cmd);
}

static Class makeTrackedOpSubclass(NSString *superName, const char *subName)
{
    Class sup = NSClassFromString(superName);
    Class cls = objc_allocateClassPair(sup, subName, 0);
    class_addMethod(cls, @selector(dealloc), (IMP)trackedOpDeallocIMP, "v@:");
    objc_registerClassPair(cls);
    return cls;
}

static void testInAndSubstringOperators(void)
{
    /* 1. NSInPredicateOperator: flags/options masking, mutex init via initWithCoder: & initWithOperatorType:modifier:, symbol, encodeWithCoder: */
    Class inSub = makeTrackedOpSubclass(@"NSInPredicateOperator", "TrackedInOp");
    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSContainsPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithInteger:0xff], @"NSFlags", nil];
    id decMask = [[inSub alloc] initWithCoder:fkc];
    CHECK(decMask != nil && [decMask flags] == 0x1f && [decMask options] == 0x1f,
          "decoded NSInPredicateOperator mask wrong: flags=0x%lx options=0x%lx",
          (unsigned long)[decMask flags], (unsigned long)[decMask options]);
    [decMask release];

    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSContainsPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithInteger:0xe1], @"NSFlags", nil];
    id decIn = [[inSub alloc] initWithCoder:fkc];
    CHECK(decIn != nil && [decIn flags] == NSCaseInsensitivePredicateOption,
          "decoded NSInPredicateOperator 0xe1 mask wrong: 0x%lx", (unsigned long)[decIn flags]);
    CHECK([decIn stringVersion] != nil, "decoded NSInPredicateOperator stringVersion nil");
    CHECK([decIn performPrimitiveOperationUsingObject:@"Hello World" andObject:@"world"] == YES,
          "decoded NSInPredicateOperator string CONTAINS[c] failed");
    [decIn encodeWithCoder:fkc];
    CHECK([[fkc.encoded objectForKey:@"NSFlags"] integerValue] == (NSInteger)NSCaseInsensitivePredicateOption,
          "encodeWithCoder: leaked internal mutex bit: 0x%lx",
          (unsigned long)[[fkc.encoded objectForKey:@"NSFlags"] integerValue]);
    [decIn release];

    /* Inherited initWithOperatorType:modifier: initializes mutex and emits clean symbol for flags==0 */
    id zeroIn = [[inSub alloc] initWithOperatorType:NSContainsPredicateOperatorType modifier:NSDirectPredicateModifier];
    CHECK([[zeroIn symbol] isEqualToString:@"CONTAINS"], "zero-flags IN symbol='%s' want 'CONTAINS'", [[zeroIn symbol] UTF8String]);
    CHECK([zeroIn performPrimitiveOperationUsingObject:@"abc" andObject:@"b"] == YES, "inherited init CONTAINS failed");
    [zeroIn release];

    /* Invalid operatorType in NSInPredicateOperator initWithCoder: rejects and deallocs cleanly */
    gOpDeallocs = 0;
    BOOL threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSEqualToPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier", nil];
    @try { (void)[[inSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gOpDeallocs == 1, "NSInPredicateOperator bad opType failed (threw=%d deallocs=%d)", threw, gOpDeallocs);

    /* 2. NSSubstringPredicateOperator: non-string lhs AND rhs raise NSInvalidArgumentException; bad position raises */
    NSPredicate *bwRhs = [NSPredicate predicateWithFormat:@"SELF BEGINSWITH %@", [NSNumber numberWithInt:123]];
    threw = NO;
    @try { (void)[bwRhs evaluateWithObject:@"hello"]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw, "NSSubstringPredicateOperator non-string rhs did not raise NSInvalidArgumentException");

    NSPredicate *bwLhs = [NSPredicate predicateWithFormat:@"SELF BEGINSWITH 'he'"];
    threw = NO;
    @try { (void)[bwLhs evaluateWithObject:[NSNumber numberWithInt:123]]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    CHECK(threw, "NSSubstringPredicateOperator non-string lhs did not raise NSInvalidArgumentException");

    id badPosOp = [[NSClassFromString(@"NSSubstringPredicateOperator") alloc]
                   initWithOperatorType:NSBeginsWithPredicateOperatorType modifier:NSDirectPredicateModifier variant:0 position:99];
    threw = NO;
    @try { (void)[badPosOp symbol]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    CHECK(threw, "NSSubstringPredicateOperator bad position symbol did not raise");
    [badPosOp release];

    /* Invalid position in NSSubstringPredicateOperator initWithCoder: rejected & dealloced */
    Class subSub = makeTrackedOpSubclass(@"NSSubstringPredicateOperator", "TrackedSubstrOp");
    gOpDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSBeginsWithPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithInteger:99], @"NSPosition", nil];
    @try { (void)[[subSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gOpDeallocs == 1, "NSSubstringPredicateOperator bad position failed (threw=%d deallocs=%d)", threw, gOpDeallocs);
    [fkc release];
}

static void testMatchingLikeAndBetweenOperators(void)
{
    /* 1. NSStringPredicateOperator _modifierString: options == 0 must not emit empty "[]" */
    NSPredicate *likeNoOpt = [NSPredicate predicateWithFormat:@"SELF LIKE 'foo*'"];
    NSString *likeFmt = [likeNoOpt predicateFormat];
    CHECK([likeFmt rangeOfString:@"LIKE[]"].location == NSNotFound,
          "LIKE with no options emitted empty brackets: '%s'", [likeFmt UTF8String]);
    CHECK([likeFmt rangeOfString:@"LIKE "].location != NSNotFound,
          "LIKE format missing 'LIKE ': '%s'", [likeFmt UTF8String]);

    NSPredicate *matchNoOpt = [NSPredicate predicateWithFormat:@"SELF MATCHES 'a.*'"];
    NSString *matchFmt = [matchNoOpt predicateFormat];
    CHECK([matchFmt rangeOfString:@"MATCHES[]"].location == NSNotFound,
          "MATCHES with no options emitted empty brackets: '%s'", [matchFmt UTF8String]);

    NSPredicate *likeC = [NSPredicate predicateWithFormat:@"SELF LIKE[c] 'foo*'"];
    CHECK([[likeC predicateFormat] rangeOfString:@"LIKE[c]"].location != NSNotFound,
          "LIKE[c] format wrong: '%s'", [[likeC predicateFormat] UTF8String]);

    /* 2. NSMatchingPredicateOperator: prime live _regexContext, then throw to verify @catch _clearContext & @finally unlock */
    NSComparisonPredicate *mp = (NSComparisonPredicate *)[NSPredicate predicateWithFormat:@"SELF MATCHES 'abc'"];
    id op = [mp performSelector:@selector(predicateOperator)];
    [op _clearContext]; /* safe when _regexContext == NULL */
    CHECK([op performPrimitiveOperationUsingObject:@"abc" andObject:@"abc"] == YES, "initial MATCHES prime failed");
    FakeLongString *huge = [[FakeLongString alloc] init];
    BOOL threw = NO;
    @try { (void)[op performPrimitiveOperationUsingObject:huge andObject:@"abc"]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    [huge release];
    CHECK(threw, "NSMatchingPredicateOperator swallowed exception in @finally");
    CHECK([op performPrimitiveOperationUsingObject:@"abc" andObject:@"a.c"] == YES,
          "NSMatchingPredicateOperator unusable after exception");

    /* 3. NSBetweenPredicateOperator: an NSNull bound raises */
    for (int side = 0; side < 2; side++)
    {
        NSNumber *ten = [NSNumber numberWithInt:10];
        NSPredicate *betweenNull = [NSPredicate predicateWithFormat:@"SELF BETWEEN %@",
                                    [NSArray arrayWithObjects:side ? (id)ten : (id)[NSNull null],
                                                              side ? (id)[NSNull null] : (id)ten, nil]];
        BOOL raised = NO;
        @try
        {
            [betweenNull evaluateWithObject:[NSNumber numberWithInt:5]];
        }
        @catch (NSException *exception)
        {
            raised = [[exception name] isEqualToString:NSInvalidArgumentException];
        }
        CHECK(raised, "BETWEEN with an NSNull bound did not raise (side %d)", side);
    }
}

static void testOperatorCodersAndCopy(void)
{
    NonKeyedCoder *nkc = [[NonKeyedCoder alloc] init];
    FakeKeyedCoder *fkc = [[FakeKeyedCoder alloc] init];

    struct {
        NSString *clsName;
        const char *subName;
        NSString *throwKey;
    } ops[] = {
        { @"NSPredicateOperator", "TrackedBaseOp", @"NSOperatorType" },
        { @"NSInPredicateOperator", "TrackedInOp2", @"NSFlags" },
        { @"NSStringPredicateOperator", "TrackedStrOp", @"NSFlags" },
        { @"NSSubstringPredicateOperator", "TrackedSubstrOp2", @"NSPosition" },
        { @"NSComparisonPredicateOperator", "TrackedCmpOp", @"NSOptions" },
        { @"NSEqualityPredicateOperator", "TrackedEqOp", @"NSOptions" },
        { @"NSCustomPredicateOperator", "TrackedCustOp", @"NSSelectorName" },
    };

    for (size_t i = 0; i < sizeof(ops) / sizeof(ops[0]); i++)
    {
        Class sub = makeTrackedOpSubclass(ops[i].clsName, ops[i].subName);
        gOpDeallocs = 0;
        BOOL threw = NO;
        @try { (void)[[sub alloc] initWithCoder:nkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
        CHECK(threw && gOpDeallocs == 1, "%s non-keyed coder leaked (threw=%d deallocs=%d)",
              ops[i].subName, threw, gOpDeallocs);

        gOpDeallocs = 0;
        threw = NO;
        fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                      [NSNumber numberWithInteger:NSInPredicateOperatorType], @"NSOperatorType",
                      [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier", nil];
        fkc.throwOnKey = ops[i].throwKey;
        @try { (void)[[sub alloc] initWithCoder:fkc]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestCoderBoom"]; }
        fkc.throwOnKey = nil;
        CHECK(threw && gOpDeallocs == 1, "%s throwing coder leaked (threw=%d deallocs=%d)",
              ops[i].subName, threw, gOpDeallocs);
    }

    /* NSCustomPredicateOperator: non-NSString & empty selector rejected, copyWithZone: preserves subclasses */
    Class custSub = NSClassFromString(@"TrackedCustOp");
    gOpDeallocs = 0;
    BOOL threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSCustomSelectorPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithInt:42], @"NSSelectorName", nil];
    @try { (void)[[custSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gOpDeallocs == 1, "NSCustomPredicateOperator non-NSString selector failed");

    gOpDeallocs = 0; threw = NO;
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSCustomSelectorPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  @"", @"NSSelectorName", nil];
    @try { (void)[[custSub alloc] initWithCoder:fkc]; }
    @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidUnarchiveOperationException]; }
    CHECK(threw && gOpDeallocs == 1, "NSCustomPredicateOperator empty selector failed");

    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSCustomSelectorPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  @"isEqual:", @"NSSelectorName", nil];
    id cust = [[custSub alloc] initWithCoder:fkc];
    id custCopy = [cust copy];
    CHECK([custCopy isMemberOfClass:custSub], "NSCustomPredicateOperator copyWithZone: lost subclass");
    [custCopy release];
    [cust release];

    /* NSComparisonPredicateOperator & NSEqualityPredicateOperator copyWithZone: preserve subclass & ivars */
    Class cmpSub = NSClassFromString(@"TrackedCmpOp");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSLessThanPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithInteger:NSLessThanPredicateOperatorType], @"NSVariant",
                  [NSNumber numberWithInteger:NSCaseInsensitivePredicateOption], @"NSOptions", nil];
    id cmp = [[cmpSub alloc] initWithCoder:fkc];
    id cmpCopy = [cmp copy];
    CHECK([cmpCopy isMemberOfClass:cmpSub] && [cmpCopy variant] == NSLessThanPredicateOperatorType &&
          (NSComparisonPredicateOptions)[cmpCopy options] == NSCaseInsensitivePredicateOption, "NSComparisonPredicateOperator copy wrong");
    [cmpCopy release];
    [cmp release];

    Class eqSub = NSClassFromString(@"TrackedEqOp");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSNotEqualToPredicateOperatorType], @"NSOperatorType",
                  [NSNumber numberWithInteger:NSDirectPredicateModifier], @"NSModifier",
                  [NSNumber numberWithBool:YES], @"NSNegate",
                  [NSNumber numberWithInteger:NSCaseInsensitivePredicateOption], @"NSOptions", nil];
    id eq = [[eqSub alloc] initWithCoder:fkc];
    id eqCopy = [eq copy];
    CHECK([eqCopy isMemberOfClass:eqSub] && [eqCopy isNegation] == YES &&
          (NSComparisonPredicateOptions)[eqCopy options] == NSCaseInsensitivePredicateOption, "NSEqualityPredicateOperator copy wrong");
    [eqCopy release];
    [eq release];

    [nkc release];
    [fkc release];
}

int main(void)
{
    @autoreleasepool {
        testInAndSubstringOperators();
        testMatchingLikeAndBetweenOperators();
        testOperatorCodersAndCopy();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
