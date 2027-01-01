// Regression test for NSAffineTransform initWithCoder: self-leak / failWithError: paths,
// nil-argument safety (initWithTransform:, appendTransform:, prependTransform:),
// +transform/+new/-initWithTransform:/-copy invoking subclass -init,
// and subclass transformStruct dispatch in append/prepend/isEqual:/hash.

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int gFailures = 0;

#define EXPECT(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg)); \
        gFailures++; \
    } \
} while (0)

#define EXPECTF(cond, fmt, ...) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: " fmt "\n", __LINE__, __VA_ARGS__); \
        gFailures++; \
    } \
} while (0)

static int gTrackedDeallocs = 0;
static int gSubInitCalls = 0;
static int gTagDeallocs = 0;

@interface TagObj : NSObject
@end

@implementation TagObj
- (void)dealloc
{
    gTagDeallocs++;
    [super dealloc];
}
@end

// Overrides ONLY -init: -initWithTransform: and -copy do not send it, so they leave _tag nil.
@interface TrackedTransform : NSAffineTransform {
    TagObj *_tag;
}
- (TagObj *)tag;
@end

@implementation TrackedTransform

- (id)init
{
    self = [super init];
    if (self != nil) {
        gSubInitCalls++;
        _tag = [[TagObj alloc] init];
    }
    return self;
}

- (TagObj *)tag
{
    return _tag;
}

- (void)dealloc
{
    [_tag release];
    _tag = nil;
    gTrackedDeallocs++;
    [super dealloc];
}

@end

// An -init built on the superclass's -initWithTransform:, which therefore must not send -init.
@interface InitViaTransform : NSAffineTransform
@end

@implementation InitViaTransform
- (id)init
{
    return [super initWithTransform:nil];
}
@end

@interface ThrowingSetterTransform : TrackedTransform
@end

@implementation ThrowingSetterTransform
- (void)setTransformStruct:(NSAffineTransformStruct)val
{
    (void)val;
    [NSException raise:@"SetterThrowException" format:@"setTransformStruct threw"];
}
@end

@interface CustomStructTransform : NSAffineTransform {
    NSAffineTransformStruct _custom;
}
- (id)initWithCustomStruct:(NSAffineTransformStruct)s;
@end

@implementation CustomStructTransform

- (id)initWithCustomStruct:(NSAffineTransformStruct)s
{
    self = [super init];
    if (self != nil) {
        _custom = s;
    }
    return self;
}

- (NSAffineTransformStruct)transformStruct
{
    return _custom;
}

- (void)setTransformStruct:(NSAffineTransformStruct)s
{
    _custom = s;
}

@end

@interface MockBadCoder : NSCoder {
    BOOL _keyed;
    BOOL _hasKey;
    const uint8_t *_bytes;
    NSUInteger _len;
    BOOL _throwOnDecode;
    NSError *_failedError;
}
- (id)initKeyedWithBytes:(const uint8_t *)bytes length:(NSUInteger)len hasKey:(BOOL)hasKey;
- (id)initThrowingKeyed:(BOOL)keyed;
- (NSError *)recordedError;
@end

@implementation MockBadCoder

- (id)initKeyedWithBytes:(const uint8_t *)bytes length:(NSUInteger)len hasKey:(BOOL)hasKey
{
    self = [super init];
    if (self != nil) {
        _keyed = YES;
        _hasKey = hasKey;
        _bytes = bytes;
        _len = len;
    }
    return self;
}

- (id)initThrowingKeyed:(BOOL)keyed
{
    self = [super init];
    if (self != nil) {
        _keyed = keyed;
        _hasKey = keyed;
        _throwOnDecode = YES;
    }
    return self;
}

- (void)dealloc
{
    [_failedError release];
    [super dealloc];
}

- (NSError *)recordedError { return _failedError; }
- (BOOL)allowsKeyedCoding { return _keyed; }
- (BOOL)containsValueForKey:(NSString *)key { return _hasKey && [key isEqualToString:@"NSTransformStruct"]; }
- (void)failWithError:(NSError *)error
{
    [_failedError release];
    _failedError = [error retain];
}
- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)lengthp
{
    (void)key;
    if (_throwOnDecode) {
        [NSException raise:@"MockDecodeException" format:@"corrupt keyed stream"];
    }
    if (lengthp != NULL) *lengthp = _len;
    return _bytes;
}
- (void)decodeArrayOfObjCType:(const char *)itemType count:(NSUInteger)count at:(void *)array
{
    (void)itemType; (void)count; (void)array;
    if (_throwOnDecode) {
        [NSException raise:@"MockDecodeException" format:@"corrupt stream"];
    }
}

@end

// Builds a real NSKeyedArchiver archive whose NSTransformStruct payload is replaced with corruptBytes.
static NSData *corruptKeyedArchive(NSData *corruptBytes)
{
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:5 yBy:7];
    NSData *valid = [NSKeyedArchiver archivedDataWithRootObject:t];
    NSMutableDictionary *pl = [NSPropertyListSerialization propertyListWithData:valid
                                                                        options:NSPropertyListMutableContainersAndLeaves
                                                                         format:NULL
                                                                          error:NULL];
    NSMutableArray *objs = pl[@"$objects"];
    for (NSUInteger i = 0; i < [objs count]; i++) {
        id o = objs[i];
        if ([o isKindOfClass:[NSMutableDictionary class]] && o[@"NSTransformStruct"]) {
            o[@"NSTransformStruct"] = corruptBytes;
        }
    }
    return [NSPropertyListSerialization dataWithPropertyList:pl
                                                      format:NSPropertyListBinaryFormat_v1_0
                                                     options:0
                                                       error:NULL];
}

static BOOL eqStruct(NSAffineTransformStruct a, NSAffineTransformStruct b)
{
    return a.m11 == b.m11 && a.m12 == b.m12 && a.m21 == b.m21 && a.m22 == b.m22
        && a.tX == b.tX && a.tY == b.tY;
}

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. initWithCoder: error paths must call failWithError: and release self without leaking.
    {
        gTrackedDeallocs = 0;
        const uint8_t badKind[9] = { 99, 0, 0, 0, 0, 0, 0, 0, 0 };
        const uint8_t badLen[5] = { 1, 2, 3, 4, 5 };

        MockBadCoder *cNull = [[MockBadCoder alloc] initKeyedWithBytes:NULL length:0 hasKey:YES];
        MockBadCoder *cKind = [[MockBadCoder alloc] initKeyedWithBytes:badKind length:9 hasKey:YES];
        MockBadCoder *cLen = [[MockBadCoder alloc] initKeyedWithBytes:badLen length:5 hasKey:YES];
        MockBadCoder *cThrowSeq = [[MockBadCoder alloc] initThrowingKeyed:NO];
        MockBadCoder *cThrowKey = [[MockBadCoder alloc] initThrowingKeyed:YES];
        MockBadCoder *cEmpty = [[MockBadCoder alloc] initKeyedWithBytes:NULL length:0 hasKey:NO];

        EXPECT([[TrackedTransform alloc] initWithCoder:cNull] == nil, "NULL bytes must return nil");
        EXPECT([[cNull recordedError] code] == NSCoderReadCorruptError, "NULL bytes must record NSCoderReadCorruptError");
        EXPECT([[TrackedTransform alloc] initWithCoder:cKind] == nil, "unknown kind byte must return nil");
        EXPECT([[cKind recordedError] code] == NSCoderReadCorruptError, "bad kind must record NSCoderReadCorruptError");
        EXPECT([[TrackedTransform alloc] initWithCoder:cLen] == nil, "invalid length must return nil");
        EXPECT([[cLen recordedError] code] == NSCoderReadCorruptError, "bad length must record NSCoderReadCorruptError");
        EXPECT([[TrackedTransform alloc] initWithCoder:nil] == nil, "nil coder must return nil");

        BOOL caughtSeq = NO, caughtKey = NO, caughtSet = NO;
        @try { (void)[[TrackedTransform alloc] initWithCoder:cThrowSeq]; }
        @catch (NSException *ex) { caughtSeq = [[ex name] isEqualToString:@"MockDecodeException"]; }
        @try { (void)[[TrackedTransform alloc] initWithCoder:cThrowKey]; }
        @catch (NSException *ex) { caughtKey = [[ex name] isEqualToString:@"MockDecodeException"]; }
        @try { (void)[[ThrowingSetterTransform alloc] initWithCoder:cEmpty]; }
        @catch (NSException *ex) { caughtSet = [[ex name] isEqualToString:@"SetterThrowException"]; }

        EXPECT(caughtSeq && caughtKey && caughtSet, "all 3 throwing initWithCoder: paths must propagate");
        EXPECTF(gTrackedDeallocs == 7, "all 7 failed initWithCoder: calls must release self (deallocs=%d)",
                gTrackedDeallocs);

        [cNull release]; [cKind release]; [cLen release];
        [cThrowSeq release]; [cThrowKey release]; [cEmpty release];

        // Real NSKeyedUnarchiver: SetErrorAndReturn vs RaiseException / unarchivedObjectOfClass:.
        NSData *arcBadLen = corruptKeyedArchive([NSData dataWithBytes:badLen length:5]);
        NSData *arcBadKind = corruptKeyedArchive([NSData dataWithBytes:badKind length:9]);
        EXPECT(arcBadLen != nil && arcBadKind != nil, "corruptKeyedArchive failed");
        if (arcBadLen != nil && arcBadKind != nil) {
            NSError *err = nil;
            NSAffineTransform *out = [NSKeyedUnarchiver unarchivedObjectOfClass:[NSAffineTransform class]
                                                                       fromData:arcBadLen
                                                                          error:&err];
            EXPECT(out == nil && err != nil && [err code] == NSCoderReadCorruptError,
                   "unarchivedObjectOfClass: bad length must report NSCoderReadCorruptError");

            NSKeyedUnarchiver *uSet = [[NSKeyedUnarchiver alloc] initForReadingFromData:arcBadKind error:NULL];
            [uSet setDecodingFailurePolicy:NSDecodingFailurePolicySetErrorAndReturn];
            NSAffineTransform *out2 = [uSet decodeObjectOfClass:[NSAffineTransform class] forKey:@"root"];
            EXPECT(out2 == nil && [[uSet error] code] == NSCoderReadCorruptError,
                   "SetErrorAndReturn bad kind must return nil with NSCoderReadCorruptError");
            [uSet finishDecoding];
            [uSet release];

            NSKeyedUnarchiver *uRaise = [[NSKeyedUnarchiver alloc] initForReadingFromData:arcBadKind error:NULL];
            [uRaise setDecodingFailurePolicy:NSDecodingFailurePolicyRaiseException];
            BOOL raised = NO;
            @try {
                (void)[uRaise decodeObjectOfClass:[NSAffineTransform class] forKey:@"root"];
            } @catch (NSException *ex) {
                raised = [[ex name] isEqualToString:NSInvalidUnarchiveOperationException];
            }
            EXPECT(raised, "RaiseException bad kind must raise NSInvalidUnarchiveOperationException");
            [uRaise finishDecoding];
            [uRaise release];
        }
    }

    // 2. +transform and +new invoke subclass -init; -initWithTransform: and -copy do not.
    {
        gSubInitCalls = 0;
        gTagDeallocs = 0;
        gTrackedDeallocs = 0;

        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        TrackedTransform *t1 = (TrackedTransform *)[TrackedTransform transform];
        TrackedTransform *t2 = [TrackedTransform new];
        EXPECT(t1 != nil && [t1 tag] != nil, "+transform must invoke subclass -init");
        EXPECT(t2 != nil && [t2 tag] != nil, "+new must invoke subclass -init");

        [t2 translateXBy:3 yBy:4];
        TrackedTransform *c2 = [t2 copy];
        EXPECT(c2 != nil && [c2 isKindOfClass:[TrackedTransform class]], "copy must preserve subclass");
        EXPECT([c2 tag] == nil, "copy must not invoke subclass -init");
        EXPECT([c2 isEqual:t2], "copied transform must equal original");
        EXPECTF(gSubInitCalls == 2, "expected 2 subclass -init calls (+transform, +new) got %d",
                gSubInitCalls);

        [c2 release];
        [t2 release];
        [inner drain];

        EXPECTF(gTrackedDeallocs == 3, "all 3 TrackedTransform instances must dealloc (got %d)", gTrackedDeallocs);
        EXPECTF(gTagDeallocs == 2, "both TagObj ivars must dealloc once (got %d)", gTagDeallocs);

        NSAffineTransform *viaTransform = [[InitViaTransform alloc] init];
        NSAffineTransform *viaCopy = [viaTransform copy];
        EXPECT(viaTransform != nil && [viaCopy isEqual:viaTransform], "-init through -initWithTransform: must not recurse");
        [viaCopy release];
        [viaTransform release];
    }

    // 3. nil argument safety in initWithTransform:, appendTransform:, prependTransform:.
    {
        NSAffineTransformStruct zero = { 0, 0, 0, 0, 0, 0 };
        NSAffineTransformStruct moved = { 0, 0, 0, 0, 5, 7 };
        NSAffineTransform *nothing = nil;

        NSAffineTransform *fromNil = [[NSAffineTransform alloc] initWithTransform:nothing];
        EXPECT(fromNil != nil && eqStruct([fromNil transformStruct], zero),
               "initWithTransform:nil must give the zero matrix");
        [fromNil release];

        NSAffineTransform *appended = [NSAffineTransform transform];
        [appended translateXBy:5 yBy:7];
        [appended appendTransform:nothing];
        EXPECT(eqStruct([appended transformStruct], zero), "appendTransform:nil must give the zero matrix");

        NSAffineTransform *prepended = [NSAffineTransform transform];
        [prepended translateXBy:5 yBy:7];
        [prepended prependTransform:nothing];
        EXPECT(eqStruct([prepended transformStruct], moved), "prependTransform:nil must keep only the translation");
    }

    // 4. Subclass overriding transformStruct across all 4 base/subclass combinations of append/prepend.
    {
        NSAffineTransformStruct s1 = { 2, 0, 0, 3, 10, 20 };
        NSAffineTransformStruct s2 = { 1, 0, 0, 1, 5, -5 };
        CustomStructTransform *sub1 = [[CustomStructTransform alloc] initWithCustomStruct:s1];
        CustomStructTransform *sub2 = [[CustomStructTransform alloc] initWithCustomStruct:s2];

        NSAffineTransform *base = [[NSAffineTransform alloc] initWithTransform:sub1];
        EXPECT(base != nil && eqStruct([base transformStruct], s1),
               "initWithTransform: must read subclass transformStruct");
        EXPECT([sub1 isEqual:base] && [base isEqual:sub1],
               "isEqual: must be symmetric for transformStruct subclass");
        EXPECT([sub1 hash] == [base hash],
               "hash must match for equal transformStruct subclass");

        // base.append(sub2): s1 * s2 = {2, 0, 0, 3, 15, 15}.
        NSAffineTransformStruct expAppend = { 2, 0, 0, 3, 15, 15 };
        [base appendTransform:sub2];
        EXPECT(eqStruct([base transformStruct], expAppend),
               "base appendTransform: subclass must use transformStruct");

        // sub1.append(base2) where base2 = s2: s1 * s2 = {2, 0, 0, 3, 15, 15}.
        NSAffineTransform *base2 = [[NSAffineTransform alloc] initWithTransform:sub2];
        [sub1 appendTransform:base2];
        EXPECT(eqStruct([sub1 transformStruct], expAppend),
               "subclass appendTransform: base must use subclass transformStruct/setTransformStruct:");

        // base3(=s1).prepend(sub2): s2 * s1 = {2, 0, 0, 3, 20, 5}.
        NSAffineTransformStruct expPrepend = { 2, 0, 0, 3, 20, 5 };
        NSAffineTransform *base3 = [[NSAffineTransform alloc] init];
        [base3 setTransformStruct:s1];
        [base3 prependTransform:sub2];
        EXPECT(eqStruct([base3 transformStruct], expPrepend),
               "base prependTransform: subclass must use transformStruct");

        // sub3(=s1).prepend(sub2): s2 * s1 = {2, 0, 0, 3, 20, 5}.
        CustomStructTransform *sub3 = [[CustomStructTransform alloc] initWithCustomStruct:s1];
        [sub3 prependTransform:sub2];
        EXPECT(eqStruct([sub3 transformStruct], expPrepend),
               "subclass prependTransform: subclass must use transformStruct");

        [sub3 release]; [base3 release]; [base2 release];
        [base release]; [sub1 release]; [sub2 release];
    }

    [pool drain];
    if (gFailures != 0) {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    printf("ALL PASSED\n");
    return 0;
}
