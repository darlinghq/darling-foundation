#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdio.h>

static int gFailures = 0;

#define CHECK(cond, msg, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL: " msg "\n", ##__VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

@interface NSExpression (TestInternal)
+ (NSExpression *)expressionForSymbolicString:(NSString *)string;
- (void)allowEvaluation;
- (NSString *)predicateFormat;
- (NSExpression *)_expressionWithSubstitutionVariables:(NSDictionary *)variables;
- (id)initWithCollection:(id)collection;
- (id)initWithObject:(id)object;
#if __BLOCKS__
- (id)initWithType:(NSExpressionType)type block:(id (^)(id, NSArray *, NSMutableDictionary *))block arguments:(NSArray *)arguments;
#endif
@end

@interface TestNonKeyedCoder : NSCoder
@end
@implementation TestNonKeyedCoder
- (BOOL)allowsKeyedCoding { return NO; }
@end

@interface TestFakeKeyedCoder : NSCoder {
    NSDictionary *_values;
    NSString *_throwKey;
    BOOL _secure;
}
@property (nonatomic, retain) NSDictionary *values;
@property (nonatomic, copy) NSString *throwKey;
@property (nonatomic, assign) BOOL secure;
@end
@implementation TestFakeKeyedCoder
@synthesize values = _values, throwKey = _throwKey, secure = _secure;
- (void)dealloc { [_values release]; [_throwKey release]; [super dealloc]; }
- (BOOL)allowsKeyedCoding { return YES; }
- (BOOL)requiresSecureCoding { return _secure; }
- (NSInteger)decodeIntegerForKey:(NSString *)key { return [[_values objectForKey:key] integerValue]; }
- (id)decodeObjectForKey:(NSString *)key
{
    if (_throwKey != nil && [key isEqualToString:_throwKey])
        [NSException raise:@"TestDecodeBoom" format:@"boom %@", key];
    return [_values objectForKey:key];
}
- (id)decodeObjectOfClass:(Class)aClass forKey:(NSString *)key
{
    (void)aClass;
    return [self decodeObjectForKey:key];
}
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key
{
    (void)classes;
    return [self decodeObjectForKey:key];
}
@end

@interface ThrowingCopyArray : NSArray
@end
@implementation ThrowingCopyArray
- (NSUInteger)count { return 0; }
- (id)objectAtIndex:(NSUInteger)index { (void)index; return nil; }
- (id)copyWithZone:(NSZone *)zone
{
    (void)zone;
    [NSException raise:@"TestArrayCopyBoom" format:@"array copy boom"];
    return nil;
}
@end

static int gSubDeallocs = 0;

static void checkCoderError(Class cls, NSCoder *coder, NSString *expectedExc, const char *label)
{
    gSubDeallocs = 0;
    BOOL threw = NO;
    @autoreleasepool {
        @try { (void)[[cls alloc] initWithCoder:coder]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:expectedExc]; }
    }
    CHECK(threw && gSubDeallocs == 1, "%s: threw=%d deallocs=%d", label, threw, gSubDeallocs);
}

static void trackedDealloc(id self, SEL _cmd)
{
    (void)_cmd;
    gSubDeallocs++;
    struct objc_super sup = { self, class_getSuperclass(object_getClass(self)) };
    ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&sup, @selector(dealloc));
}

static Class makeTrackedSubclass(const char *superName, const char *subName)
{
    Class existing = objc_lookUpClass(subName);
    if (existing != Nil) return existing;
    Class sup = objc_lookUpClass(superName);
    if (sup == Nil) return Nil;
    Class sub = objc_allocateClassPair(sup, subName, 0);
    if (sub == Nil) return Nil;
    class_addMethod(sub, @selector(dealloc), (IMP)trackedDealloc, "v@:");
    objc_registerClassPair(sub);
    return sub;
}

static id secureRoundTrip(id obj)
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:obj requiringSecureCoding:YES error:NULL];
    if (data == nil) return nil;
    NSKeyedUnarchiver *un = [[[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL] autorelease];
    [un setRequiresSecureCoding:YES];
    id out = [un decodeObjectOfClass:[NSExpression class] forKey:NSKeyedArchiveRootObjectKey];
    [un finishDecoding];
    return out;
}

static void testBlockExpression(void)
{
#if __BLOCKS__
    /* 1. Basic evaluation + nil argument -> NSNull + nil arguments array + NULL block */
    NSExpression *e1 = [NSExpression expressionForKeyPath:@"x"];
    NSExpression *eNil = [NSExpression expressionForConstantValue:nil];
    __block id gotObj = nil;
    __block NSUInteger gotCount = 99;
    __block BOOL gotNull = NO;
    NSExpression *blk = [NSExpression expressionForBlock:^id(id obj, NSArray *args, NSMutableDictionary *ctx) {
        (void)ctx;
        gotObj = obj;
        gotCount = [args count];
        gotNull = ([args count] == 2 && [args objectAtIndex:1] == [NSNull null]);
        return [NSNumber numberWithInteger:[[args objectAtIndex:0] integerValue] + 10];
    } arguments:[NSArray arrayWithObjects:e1, eNil, nil]];
    NSDictionary *target = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:5] forKey:@"x"];
    id val = [blk expressionValueWithObject:target context:nil];
    CHECK([val isEqual:[NSNumber numberWithInteger:15]] && gotObj == target && gotCount == 2 && gotNull,
          "NSBlockExpression eval failed: val=%s count=%lu null=%d",
          [[val description] UTF8String], (unsigned long)gotCount, gotNull);

    NSExpression *blkNilArgs = [NSExpression expressionForBlock:^id(id obj, NSArray *args, NSMutableDictionary *ctx) {
        (void)obj; (void)ctx;
        return [NSNumber numberWithUnsignedInteger:(args != nil ? [args count] : 999)];
    } arguments:nil];
    CHECK([[blkNilArgs expressionValueWithObject:target context:nil] isEqual:[NSNumber numberWithInteger:0]],
          "NSBlockExpression nil arguments failed");

    id (^nullBlk)(id, NSArray *, NSMutableDictionary *) = nil;
    NSExpression *blkNull = [NSExpression expressionForBlock:nullBlk arguments:nil];
    CHECK([blkNull expressionValueWithObject:target context:nil] == nil, "NULL block did not return nil");

    /* 2. allowEvaluation propagates to securely decoded argument expression */
    NSExpression *decodedArg = secureRoundTrip([NSExpression expressionForConstantValue:@"ok"]);
    NSExpression *blkWithDecoded = [NSExpression expressionForBlock:^id(id obj, NSArray *args, NSMutableDictionary *ctx) {
        (void)obj; (void)ctx;
        return [args objectAtIndex:0];
    } arguments:[NSArray arrayWithObject:decodedArg]];
    BOOL blocked = NO;
    @try { (void)[blkWithDecoded expressionValueWithObject:nil context:nil]; }
    @catch (NSException *e) { blocked = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    CHECK(blocked, "decoded arg inside block expression was not blocked before allowEvaluation");
    [blkWithDecoded allowEvaluation];
    CHECK([[blkWithDecoded expressionValueWithObject:nil context:nil] isEqual:@"ok"],
          "NSBlockExpression allowEvaluation did not propagate to arguments");

    /* 3. Substitution preserves nil arguments, unbound variables, and subclass; copy preserves subclass */
    Class subBlkCls = makeTrackedSubclass("NSBlockExpression", "TrackedBlockSub");
    CHECK(subBlkCls != Nil && ![subBlkCls supportsSecureCoding], "NSBlockExpression supportsSecureCoding should be NO");
    id subBlkNil = [[[subBlkCls alloc] initWithType:NSBlockExpressionType block:^id(id o, NSArray *a, NSMutableDictionary *c) {
        (void)o; (void)a; (void)c; return @"hi";
    } arguments:nil] autorelease];
    NSExpression *subBlkSubst = [subBlkNil _expressionWithSubstitutionVariables:[NSDictionary dictionary]];
    CHECK([subBlkSubst isMemberOfClass:subBlkCls] && [subBlkSubst arguments] == nil,
          "NSBlockExpression substitution lost subclass or turned nil args into array");
    NSExpression *subBlkCopy = [[subBlkNil copy] autorelease];
    CHECK([subBlkCopy isMemberOfClass:subBlkCls], "NSBlockExpression copy lost subclass");

    NSExpression *vx = [NSExpression expressionForVariable:@"x"];
    NSExpression *vy = [NSExpression expressionForVariable:@"y"];
    NSExpression *blkVars = [NSExpression expressionForBlock:^id(id o, NSArray *a, NSMutableDictionary *c) {
        (void)o; (void)c; return a;
    } arguments:[NSArray arrayWithObjects:vx, vy, nil]];
    NSExpression *blkPart = [blkVars _expressionWithSubstitutionVariables:
        [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:7] forKey:@"x"]];
    CHECK([[blkPart arguments] count] == 2 && [[blkPart arguments] objectAtIndex:1] == vy,
          "NSBlockExpression partial substitution dropped unbound variable");

    /* 4. initWithCoder: and throwing [arguments copy] release self without leaking */
    TestFakeKeyedCoder *fkc = [[[TestFakeKeyedCoder alloc] init] autorelease];
    checkCoderError(subBlkCls, fkc, NSInvalidArgumentException, "NSBlockExpression initWithCoder");

    gSubDeallocs = 0;
    BOOL threw = NO;
    @autoreleasepool {
        ThrowingCopyArray *badArgs = [[[ThrowingCopyArray alloc] init] autorelease];
        @try {
            (void)[[[subBlkCls alloc] initWithType:NSBlockExpressionType block:^id(id o, NSArray *a, NSMutableDictionary *c) {
                (void)o; (void)a; (void)c; return nil;
            } arguments:badArgs] autorelease];
        } @catch (NSException *e) { threw = [[e name] isEqualToString:@"TestArrayCopyBoom"]; }
    }
    CHECK(threw && gSubDeallocs == 1, "NSBlockExpression initWithType leaked on copy throw (threw=%d deallocs=%d)",
          threw, gSubDeallocs);
#endif
}

static void testVariableSymbolicAggregateKeyPath(void)
{
    TestNonKeyedCoder *nkc = [[[TestNonKeyedCoder alloc] init] autorelease];
    TestFakeKeyedCoder *fkc = [[[TestFakeKeyedCoder alloc] init] autorelease];

    /* 1. NSVariableExpression: partial substitution returns self, NSSecureCoding works, nil isEqual, coder errors */
    NSExpression *vx = [NSExpression expressionForVariable:@"x"];
    NSExpression *vy = [NSExpression expressionForVariable:@"y"];
    NSDictionary *partial = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:7] forKey:@"x"];
    NSExpression *sy = [vy _expressionWithSubstitutionVariables:partial];
    CHECK(sy == vy, "unbound NSVariableExpression substitution returned nil instead of self");
    NSPredicate *p = [NSPredicate predicateWithFormat:@"a == $x AND b == $y"];
    NSPredicate *pPart = [p predicateWithSubstitutionVariables:partial];
    NSDictionary *row = [NSDictionary dictionaryWithObjectsAndKeys:
                         [NSNumber numberWithInteger:7], @"a",
                         [NSNumber numberWithInteger:9], @"b", nil];
    CHECK([pPart evaluateWithObject:row substitutionVariables:[NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:9] forKey:@"y"]],
          "partial predicate variable substitution failed");

    NSExpression *vxDec = secureRoundTrip(vx);
    CHECK(vxDec != nil && [vxDec isEqual:vx] && [[vxDec variable] isEqualToString:@"x"],
          "NSVariableExpression NSSecureCoding round-trip failed");
    NSString *nilStr = nil;
    NSExpression *vNil1 = [NSExpression expressionForVariable:nilStr];
    NSExpression *vNil2 = [NSExpression expressionForVariable:nilStr];
    CHECK([vNil1 isEqual:vNil2] && ![vNil1 isEqual:vx] && ![vx isEqual:vNil1], "NSVariableExpression nil isEqual failed");

    NSMutableString *mutVar = [NSMutableString stringWithString:@"orig"];
    NSExpression *vMut = [NSExpression expressionForVariable:mutVar];
    [mutVar appendString:@"_mut"];
    CHECK([[vMut variable] isEqualToString:@"orig"], "NSVariableExpression aliased mutable string");

    Class subVarCls = makeTrackedSubclass("NSVariableExpression", "TrackedVarSub");
    checkCoderError(subVarCls, nkc, NSInvalidArgumentException, "NSVariableExpression unkeyed");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSConstantValueExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subVarCls, fkc, NSInvalidUnarchiveOperationException, "NSVariableExpression bad type");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSVariableExpressionType], @"NSExpressionType",
                  [NSNumber numberWithInteger:123], @"NSVariable", nil];
    checkCoderError(subVarCls, fkc, NSInvalidUnarchiveOperationException, "NSVariableExpression non-string");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSVariableExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subVarCls, fkc, NSInvalidUnarchiveOperationException, "NSVariableExpression missing var");
    fkc.throwKey = @"NSVariable";
    checkCoderError(subVarCls, fkc, @"TestDecodeBoom", "NSVariableExpression throwing decode");
    fkc.throwKey = nil;
    fkc.values = nil;

    /* 2. NSSymbolicExpression: initWithCoder retains _token (no UAF/double-free), nil isEqual, coder errors */
    NSExpression *symDec = nil;
    @autoreleasepool {
        NSMutableString *heapTok = [NSMutableString stringWithFormat:@"CUSTOM_HEAP_TOKEN_%d", 12345];
        NSExpression *sym = [NSExpression expressionForSymbolicString:heapTok];
        [heapTok appendString:@"_MUT"];
        CHECK([[sym constantValue] isEqualToString:@"CUSTOM_HEAP_TOKEN_12345"], "NSSymbolicExpression aliased mutable string");
        symDec = [secureRoundTrip(sym) retain];
    }
    CHECK(symDec != nil && [[symDec constantValue] isEqualToString:@"CUSTOM_HEAP_TOKEN_12345"] &&
          [[symDec predicateFormat] isEqualToString:@"CUSTOM_HEAP_TOKEN_12345"],
          "NSSymbolicExpression initWithCoder failed to retain _token");
    [symDec release];

    NSExpression *sNil1 = [NSExpression expressionForSymbolicString:nil];
    NSExpression *sNil2 = [NSExpression expressionForSymbolicString:nil];
    CHECK([sNil1 isEqual:sNil2], "NSSymbolicExpression nil isEqual failed");

    Class subSymCls = makeTrackedSubclass("NSSymbolicExpression", "TrackedSymSub");
    checkCoderError(subSymCls, nkc, NSInvalidArgumentException, "NSSymbolicExpression unkeyed");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSConstantValueExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subSymCls, fkc, NSInvalidUnarchiveOperationException, "NSSymbolicExpression bad type");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:11], @"NSExpressionType",
                  [NSNumber numberWithInteger:42], @"NSToken", nil];
    checkCoderError(subSymCls, fkc, NSInvalidUnarchiveOperationException, "NSSymbolicExpression non-string");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:11] forKey:@"NSExpressionType"];
    checkCoderError(subSymCls, fkc, NSInvalidUnarchiveOperationException, "NSSymbolicExpression missing token");
    fkc.throwKey = @"NSToken";
    checkCoderError(subSymCls, fkc, @"TestDecodeBoom", "NSSymbolicExpression throwing decode");
    fkc.throwKey = nil;
    fkc.values = nil;

    /* 3. NSAggregateExpression: initWithCollection leak, NSDictionary/non-expr/nil decode, partial subst */
    Class subAggCls = makeTrackedSubclass("NSAggregateExpression", "TrackedAggSub");
    gSubDeallocs = 0;
    BOOL threw = NO;
    @autoreleasepool {
        @try { (void)[[[subAggCls alloc] initWithCollection:@"not-a-collection"] autorelease]; }
        @catch (NSException *e) { threw = [[e name] isEqualToString:NSInvalidArgumentException]; }
    }
    CHECK(threw && gSubDeallocs == 1, "NSAggregateExpression initWithCollection leaked on invalid arg (threw=%d deallocs=%d)",
          threw, gSubDeallocs);

    NSMutableArray *mutAggArr = [NSMutableArray arrayWithObjects:vx, vy, nil];
    NSExpression *agg = [NSExpression expressionForAggregate:mutAggArr];
    [mutAggArr addObject:[NSExpression expressionForConstantValue:@"extra"]];
    CHECK([[agg collection] count] == 2, "NSAggregateExpression aliased mutable collection");
    NSExpression *aggSubst = [agg _expressionWithSubstitutionVariables:partial];
    CHECK([[aggSubst collection] count] == 2 && [[aggSubst collection] objectAtIndex:1] == vy,
          "NSAggregateExpression partial substitution failed");
    NSExpression *aggDec = secureRoundTrip(agg);
    CHECK(aggDec != nil && [aggDec isEqual:agg], "NSAggregateExpression array secure coding round-trip failed");

    Class aggCls = objc_lookUpClass("NSAggregateExpression");
    NSExpression *aggSet = [[[aggCls alloc] initWithCollection:[NSSet setWithObject:[NSExpression expressionForConstantValue:@"s"]]] autorelease];
    NSExpression *aggSetDec = secureRoundTrip(aggSet);
    CHECK(aggSetDec != nil && [aggSetDec isEqual:aggSet], "NSAggregateExpression NSSet secure coding round-trip failed");
    [aggSetDec allowEvaluation];
    CHECK([[aggSetDec expressionValueWithObject:nil context:nil] isEqual:[NSArray arrayWithObject:@"s"]],
          "NSAggregateExpression NSSet eval failed");

    NSExpression *aggOrd = [[[aggCls alloc] initWithCollection:[NSOrderedSet orderedSetWithObject:[NSExpression expressionForConstantValue:@"o"]]] autorelease];
    NSExpression *aggOrdDec = secureRoundTrip(aggOrd);
    CHECK(aggOrdDec != nil && [aggOrdDec isEqual:aggOrd], "NSAggregateExpression NSOrderedSet secure coding round-trip failed");
    [aggOrdDec allowEvaluation];
    CHECK([[aggOrdDec expressionValueWithObject:nil context:nil] isEqual:[NSArray arrayWithObject:@"o"]],
          "NSAggregateExpression NSOrderedSet eval failed");

    checkCoderError(subAggCls, nkc, NSInvalidArgumentException, "NSAggregateExpression unkeyed");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSConstantValueExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subAggCls, fkc, NSInvalidUnarchiveOperationException, "NSAggregateExpression bad type");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSAggregateExpressionType], @"NSExpressionType",
                  [NSDictionary dictionaryWithObject:vx forKey:@"k"], @"NSCollection", nil];
    checkCoderError(subAggCls, fkc, NSInvalidUnarchiveOperationException, "NSAggregateExpression NSDictionary collection");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSAggregateExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subAggCls, fkc, NSInvalidUnarchiveOperationException, "NSAggregateExpression nil collection");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:NSAggregateExpressionType], @"NSExpressionType",
                  [NSArray arrayWithObject:@"not-an-expr"], @"NSCollection", nil];
    checkCoderError(subAggCls, fkc, NSInvalidUnarchiveOperationException, "NSAggregateExpression non-NSExpression element");
    fkc.throwKey = @"NSCollection";
    checkCoderError(subAggCls, fkc, @"TestDecodeBoom", "NSAggregateExpression throwing decode");
    fkc.throwKey = nil;
    fkc.values = nil;

    /* 4. NSKeyPathSpecifierExpression: subclass copy, nil isEqual, coder validation */
    Class subKpCls = makeTrackedSubclass("NSKeyPathSpecifierExpression", "TrackedKpSub");
    id kp1 = [[[subKpCls alloc] initWithObject:@"a.b"] autorelease];
    id kpCopy = [[kp1 copy] autorelease];
    CHECK([kpCopy isMemberOfClass:subKpCls] && [kpCopy isEqual:kp1], "NSKeyPathSpecifierExpression copy lost subclass");
    id kpNil1 = [[[subKpCls alloc] initWithObject:nil] autorelease];
    id kpNil2 = [[[subKpCls alloc] initWithObject:nil] autorelease];
    CHECK([kpNil1 isEqual:kpNil2], "NSKeyPathSpecifierExpression nil isEqual failed");

    checkCoderError(subKpCls, nkc, NSInvalidArgumentException, "NSKeyPathSpecifierExpression unkeyed");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:NSConstantValueExpressionType] forKey:@"NSExpressionType"];
    checkCoderError(subKpCls, fkc, NSInvalidUnarchiveOperationException, "NSKeyPathSpecifierExpression bad type");
    fkc.values = [NSDictionary dictionaryWithObjectsAndKeys:
                  [NSNumber numberWithInteger:10], @"NSExpressionType",
                  [NSNumber numberWithInteger:5], @"NSKeyPath", nil];
    checkCoderError(subKpCls, fkc, NSInvalidUnarchiveOperationException, "NSKeyPathSpecifierExpression non-string");
    fkc.values = [NSDictionary dictionaryWithObject:[NSNumber numberWithInteger:10] forKey:@"NSExpressionType"];
    checkCoderError(subKpCls, fkc, NSInvalidUnarchiveOperationException, "NSKeyPathSpecifierExpression missing keyPath");
    fkc.throwKey = @"NSKeyPath";
    checkCoderError(subKpCls, fkc, @"TestDecodeBoom", "NSKeyPathSpecifierExpression throwing decode");
    fkc.throwKey = nil;
    fkc.values = nil;
}

int main(void)
{
    @autoreleasepool {
        testBlockExpression();
        testVariableSymbolicAggregateKeyPath();
    }
    if (gFailures != 0)
    {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    puts("ALL PASSED");
    return 0;
}
