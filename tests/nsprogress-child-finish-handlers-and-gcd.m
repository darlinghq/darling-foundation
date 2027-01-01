// Regression test for NSProgress bugs:
// 1. Finished child updating completedUnitCount again must not double-count portion
//    into parent.completedUnitCount; lowering it lowers parent.fractionCompleted.
// 2. Self-assigning cancellationHandler / pausingHandler / resumingHandler must not UAF.
// 3. greatestCommonDivisor / fractionSimplified / fractionAddOrSubtract with INT64_MIN
//    and -1 must not SIGFPE or turn indeterminate fractions into finished 1/1.
// 4. addChild:nil raises NSInvalidArgumentException; cycles (self / ancestor) are ignored.
// 5. resignCurrent must pop currentProgress before KVO without freeing sole-owned self.
// 6. Uninitialized alloc+release must not crash in dealloc.

#import <Foundation/Foundation.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>

static int gFailures = 0;

@interface FractionObserver : NSObject {
@public
    int _changes;
}
@end

@implementation FractionObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    (void)keyPath;
    (void)object;
    (void)change;
    (void)context;
    _changes++;
}
@end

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

@interface ResignObserver : NSObject {
@public
    NSProgress *_seenCurrent;
    BOOL _observed;
    BOOL _throwOnObserve;
}
@end

@implementation ResignObserver
- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
    (void)keyPath; (void)object; (void)change; (void)context;
    _observed = YES;
    _seenCurrent = [NSProgress currentProgress];
    if (_throwOnObserve) {
        [NSException raise:@"KVOThrow" format:@"observer threw during resignCurrent"];
    }
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. Updating a finished child past its total (or backwards) must NOT double-count parent units.
    {
        NSProgress *parent = [NSProgress discreteProgressWithTotalUnitCount:100];
        NSProgress *child = [NSProgress discreteProgressWithTotalUnitCount:10];
        [parent addChild:child withPendingUnitCount:40];

        child.completedUnitCount = 5;
        EXPECTF(fabs(parent.fractionCompleted - 0.2) < 1e-9,
                "half-finished child expected parent fraction 0.2 got %f", parent.fractionCompleted);

        child.completedUnitCount = 10;
        EXPECTF(parent.completedUnitCount == 40,
                "finished child expected parent completed 40 got %lld", (long long)parent.completedUnitCount);
        EXPECTF(fabs(parent.fractionCompleted - 0.4) < 1e-9,
                "finished child expected parent fraction 0.4 got %f", parent.fractionCompleted);

        // Overshooting or updating again must not add another 40 or corrupt fractionCompleted.
        child.completedUnitCount = 11;
        child.completedUnitCount = 15;
        child.completedUnitCount = 5;
        EXPECTF(parent.completedUnitCount == 40,
                "post-finish child updates must keep parent completed=40 (got %lld)",
                (long long)parent.completedUnitCount);
        EXPECTF(fabs(parent.fractionCompleted - 0.2) < 1e-9,
                "a lowered finished child must give parent fraction 0.2 (got %f)",
                parent.fractionCompleted);
        child.completedUnitCount = 10;
        EXPECTF(parent.completedUnitCount == 40 && fabs(parent.fractionCompleted - 0.4) < 1e-9,
                "finishing again must restore 40 and 0.4 (got %lld, %f)",
                (long long)parent.completedUnitCount, parent.fractionCompleted);

        // Finished child still cannot be attached to a second parent.
        NSProgress *parent2 = [NSProgress discreteProgressWithTotalUnitCount:100];
        BOOL caught = NO;
        @try {
            [parent2 addChild:child withPendingUnitCount:10];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString:NSInvalidArgumentException];
        }
        EXPECT(caught, "finished child must still reject attachment to another parent");
    }

    // A finished child that turns indeterminate counts for nothing until it is determinate again.
    for (int lowered = 0; lowered < 2; lowered++) {
        NSProgress *parent = [NSProgress discreteProgressWithTotalUnitCount:100];
        NSProgress *child = [NSProgress discreteProgressWithTotalUnitCount:10];
        [parent addChild:child withPendingUnitCount:40];
        child.completedUnitCount = 10;

        FractionObserver *observer = [[FractionObserver alloc] init];
        [parent addObserver:observer forKeyPath:@"fractionCompleted" options:0 context:NULL];
        child.completedUnitCount = 12;
        EXPECT(observer->_changes == 0, "no fractionCompleted KVO when nothing changes");
        [parent removeObserver:observer forKeyPath:@"fractionCompleted"];
        [observer release];

        if (lowered) {
            child.completedUnitCount = 5;
            child.completedUnitCount = -1;
            child.completedUnitCount = 10;
        } else {
            child.completedUnitCount = 10;
            child.totalUnitCount = -1;
            child.totalUnitCount = 20;
            child.completedUnitCount = 20;
        }
        EXPECTF(parent.completedUnitCount == 40 && fabs(parent.fractionCompleted - 0.4) < 1e-9,
                "indeterminate round trip %d must end at 40 and 0.4 (got %lld, %f)", lowered,
                (long long)parent.completedUnitCount, parent.fractionCompleted);
    }

    // 2. Handler self-assignment must not release before copying (UAF on rc=1 heap blocks).
    {
        NSProgress *p = [NSProgress discreteProgressWithTotalUnitCount:10];
        __block int cancelHits = 0;
        __block int pauseHits = 0;
        __block int resumeHits = 0;

        void (^heapC)(void) = [^{ cancelHits += 10; } copy];
        p.cancellationHandler = heapC;
        [heapC release];
        p.cancellationHandler = heapC; // sole ref lives in p; release-before-copy would UAF!

        void (^heapP)(void) = [^{ pauseHits += 10; } copy];
        p.pausingHandler = heapP;
        [heapP release];
        p.pausingHandler = heapP;

        void (^heapR)(void) = [^{ resumeHits += 10; } copy];
        p.resumingHandler = heapR;
        [heapR release];
        p.resumingHandler = heapR;

        EXPECT(p.cancellationHandler != nil && p.pausingHandler != nil && p.resumingHandler != nil,
               "handlers must remain valid after self-assignment");
        if (p.cancellationHandler) p.cancellationHandler();
        if (p.pausingHandler) p.pausingHandler();
        if (p.resumingHandler) p.resumingHandler();
        EXPECTF(cancelHits == 10 && pauseHits == 10 && resumeHits == 10,
                "self-assigned handlers must execute intact (%d,%d,%d)",
                cancelHits, pauseHits, resumeHits);

        p.cancellationHandler = nil;
        p.pausingHandler = nil;
        p.resumingHandler = nil;
    }

    // 3. INT64_MIN / -1 GCD must not SIGFPE, and gcd == 2^63 must preserve indeterminacy.
    {
        // Triggers fractionMultiply((2, 4), (INT64_MIN, -1)) -> attempt 0 overflows 2*INT64_MIN
        // -> attempt 1 calls fractionSimplified((INT64_MIN, -1)) -> greatestCommonDivisor(INT64_MIN, -1).
        NSProgress *negParent = [NSProgress discreteProgressWithTotalUnitCount:-1];
        NSProgress *detChild = [NSProgress discreteProgressWithTotalUnitCount:4];
        detChild.completedUnitCount = 2;
        [negParent addChild:detChild withPendingUnitCount:INT64_MIN];
        (void)negParent.fractionCompleted;

        // Triggers fractionSimplified((INT64_MIN, INT64_MIN)) with gcd == 2^63: must stay indeterminate
        // (-1/-1), NOT flip to finished (1/1) and falsely complete grandparent's portion.
        NSProgress *gp = [NSProgress discreteProgressWithTotalUnitCount:100];
        NSProgress *p2 = [NSProgress discreteProgressWithTotalUnitCount:2];
        NSProgress *c = [NSProgress discreteProgressWithTotalUnitCount:2];
        c.completedUnitCount = 1;
        [p2 addChild:c withPendingUnitCount:1];
        [gp addChild:p2 withPendingUnitCount:50];
        p2.totalUnitCount = INT64_MIN;
        p2.completedUnitCount = INT64_MIN;
        EXPECTF(gp.completedUnitCount == 0,
                "indeterminate (INT64_MIN, INT64_MIN) child must not finish gp (got %lld)",
                (long long)gp.completedUnitCount);

        // Large coprime totals overflowing exact arithmetic into fractionFromDouble.
        NSProgress *bigP = [NSProgress discreteProgressWithTotalUnitCount:INT64_MAX];
        NSProgress *bigC1 = [NSProgress discreteProgressWithTotalUnitCount:INT64_MAX - 1];
        NSProgress *bigC2 = [NSProgress discreteProgressWithTotalUnitCount:INT64_MAX - 2];
        [bigP addChild:bigC1 withPendingUnitCount:INT64_MAX / 2];
        [bigP addChild:bigC2 withPendingUnitCount:INT64_MAX / 2];
        bigC1.completedUnitCount = INT64_MAX / 4;
        bigC2.completedUnitCount = INT64_MAX / 4;
        EXPECT(isfinite(bigP.fractionCompleted), "large fractionCompleted must remain finite");
    }

    // 4. addChild:nil raises; a self-cycle or ancestor-cycle does not.
    {
        NSProgress *a = [NSProgress discreteProgressWithTotalUnitCount:10];
        NSProgress *b = [NSProgress discreteProgressWithTotalUnitCount:10];
        [a addChild:b withPendingUnitCount:5];
        NSProgress *nilChild = nil;

        BOOL caughtNil = NO, caughtSelf = NO, caughtCycle = NO;
        @try { [a addChild:nilChild withPendingUnitCount:1]; }
        @catch (NSException *ex) { caughtNil = [[ex name] isEqualToString:NSInvalidArgumentException]; }
        @try { [a addChild:a withPendingUnitCount:1]; }
        @catch (NSException *ex) { caughtSelf = YES; }
        @try { [b addChild:a withPendingUnitCount:1]; }
        @catch (NSException *ex) { caughtCycle = YES; }

        EXPECT(caughtNil, "addChild:nil must raise NSInvalidArgumentException");
        EXPECT(!caughtSelf, "addChild:self must not raise");
        EXPECT(!caughtCycle, "addChild:ancestor cycle must not raise");
        EXPECT(a.fractionCompleted == 0.0 && b.fractionCompleted == 0.0, "ignored cycles must not move progress");
    }

    // 5. resignCurrent must pop currentProgress BEFORE KVO and survive when entry is sole owner of self.
    {
        NSProgress *outer = [NSProgress discreteProgressWithTotalUnitCount:10];
        NSProgress *inner = [NSProgress discreteProgressWithTotalUnitCount:10];
        ResignObserver *obs = [[ResignObserver alloc] init];
        [inner addObserver:obs forKeyPath:@"completedUnitCount" options:0 context:NULL];

        [outer becomeCurrentWithPendingUnitCount:5];
        [inner becomeCurrentWithPendingUnitCount:3];
        [inner resignCurrent];
        EXPECT(obs->_observed, "resignCurrent without child must trigger completedUnitCount KVO");
        EXPECT(obs->_seenCurrent == outer,
               "currentProgress during resignCurrent KVO must already be popped to outer");
        EXPECT(inner.completedUnitCount == 3, "resignCurrent must add pending units");

        // Even if KVO observer throws, inner must already be popped from currentProgress!
        obs->_observed = NO;
        obs->_throwOnObserve = YES;
        [inner becomeCurrentWithPendingUnitCount:2];
        BOOL caught = NO;
        @try {
            [inner resignCurrent];
        } @catch (NSException *ex) {
            caught = [[ex name] isEqualToString:@"KVOThrow"];
        }
        EXPECT(caught, "KVO observer exception must propagate");
        EXPECT([NSProgress currentProgress] == outer,
               "currentProgress must remain popped to outer even when KVO throws");

        [inner removeObserver:obs forKeyPath:@"completedUnitCount"];
        [obs release];
        [outer resignCurrent];
        EXPECT([NSProgress currentProgress] == nil, "outer resignCurrent must restore nil");

        // Sole-owner resignCurrent: entry holds the ONLY strong reference to sole.
        NSProgress *sole = [[NSProgress alloc] initWithParent:nil userInfo:nil];
        sole.totalUnitCount = 10;
        [sole becomeCurrentWithPendingUnitCount:4];
        [sole release]; // entry is now sole strong owner
        [[NSProgress currentProgress] resignCurrent];
        EXPECT([NSProgress currentProgress] == nil, "sole-owner resignCurrent must complete cleanly");
    }

    // 6. Uninitialized alloc+release must not crash in dealloc.
    {
        NSProgress *uninit = [NSProgress alloc];
        [uninit release];
    }

    [pool drain];
    if (gFailures != 0) {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    printf("ALL PASSED\n");
    return 0;
}
