// Regression tests for NSIntersectionRect, NSIntersectsRect, NSContainsRect,
// thread-safe NSGeometry string parsing, and unsigned NSRangeFromString.
// Build: clang -framework Foundation tests/nsgeometry-and-nsrange-edge-cases.m -o test

#import <Foundation/Foundation.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>

static int gFailures = 0;

#define EXPECT(cond, fmt, ...)                                                 \
    do {                                                                       \
        if (!(cond)) {                                                         \
            fprintf(stderr, "FAIL line %d: " fmt "\n", __LINE__,               \
                    ##__VA_ARGS__);                                            \
            gFailures++;                                                       \
        }                                                                      \
    } while (0)

typedef struct {
    pthread_mutex_t *mutex;
    pthread_cond_t *cond;
    int *ready;
    int *go;
    int failed;
} ParseWorkerCtx;

static void *parseWorker(void *arg) {
    ParseWorkerCtx *ctx = (ParseWorkerCtx *)arg;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    pthread_mutex_lock(ctx->mutex);
    (*ctx->ready)++;
    pthread_cond_broadcast(ctx->cond);
    while (!(*ctx->go)) {
        pthread_cond_wait(ctx->cond, ctx->mutex);
    }
    pthread_mutex_unlock(ctx->mutex);

    for (int i = 0; i < 64; i++) {
        NSPoint p = NSPointFromString(@"{12.5, -3.25}");
        NSSize s = NSSizeFromString(@"{40, 25.5}");
        NSRect r = NSRectFromString(@"{{1, 2}, {30, 40}}");
        if (!NSEqualPoints(p, NSMakePoint(12.5, -3.25)) ||
            !NSEqualSizes(s, NSMakeSize(40, 25.5)) ||
            !NSEqualRects(r, NSMakeRect(1, 2, 30, 40))) {
            ctx->failed = 1;
            break;
        }
    }

    [pool drain];
    return NULL;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. Concurrent first-use of NS*FromString initializes cache safely.
    {
        enum { kThreads = 8 };
        pthread_t threads[kThreads];
        ParseWorkerCtx ctxs[kThreads];
        pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
        pthread_cond_t cond = PTHREAD_COND_INITIALIZER;
        int ready = 0;
        int go = 0;
        int created = 0;

        for (int i = 0; i < kThreads; i++) {
            ctxs[created].mutex = &mutex;
            ctxs[created].cond = &cond;
            ctxs[created].ready = &ready;
            ctxs[created].go = &go;
            ctxs[created].failed = 0;
            if (pthread_create(&threads[created], NULL, parseWorker, &ctxs[created]) == 0) {
                created++;
            } else {
                EXPECT(0, "pthread_create %d failed", i);
            }
        }
        pthread_mutex_lock(&mutex);
        while (ready < created) {
            pthread_cond_wait(&cond, &mutex);
        }
        go = 1;
        pthread_cond_broadcast(&cond);
        pthread_mutex_unlock(&mutex);

        for (int i = 0; i < created; i++) {
            pthread_join(threads[i], NULL);
            EXPECT(ctxs[i].failed == 0, "concurrent NS*FromString worker %d failed", i);
        }
        pthread_cond_destroy(&cond);
        pthread_mutex_destroy(&mutex);
    }

    // 2. Empty and negative-dimension rects in NSIntersectionRect / NSIntersectsRect.
    {
        NSRect outer = NSMakeRect(0, 0, 100, 100);
        NSRect emptyW = NSMakeRect(10, 10, 0, 50);
        NSRect emptyH = NSMakeRect(10, 10, 50, 0);
        NSRect emptyBoth = NSMakeRect(10, 10, 0, 0);
        NSRect negW = NSMakeRect(20, 10, -5, 50);
        NSRect negH = NSMakeRect(10, 20, 50, -5);
        NSRect negBoth = NSMakeRect(20, 20, -5, -5);
        NSRect nanW = NSMakeRect(10, 10, (CGFloat)NAN, 50);
        NSRect nanX = NSMakeRect((CGFloat)NAN, 10, 20, 50);

        NSRect empties[] = { emptyW, emptyH, emptyBoth, negW, negH, negBoth, nanW, nanX };
        size_t nEmpties = sizeof(empties) / sizeof(empties[0]);
        for (size_t i = 0; i < nEmpties; i++) {
            NSRect r1 = NSIntersectionRect(outer, empties[i]);
            NSRect r2 = NSIntersectionRect(empties[i], outer);
            EXPECT(NSEqualRects(r1, NSZeroRect),
                   "NSIntersectionRect(outer, empty[%zu]) = {%g,%g,%g,%g}",
                   i, r1.origin.x, r1.origin.y, r1.size.width, r1.size.height);
            EXPECT(NSEqualRects(r2, NSZeroRect),
                   "NSIntersectionRect(empty[%zu], outer) = {%g,%g,%g,%g}",
                   i, r2.origin.x, r2.origin.y, r2.size.width, r2.size.height);
            EXPECT(!NSIntersectsRect(outer, empties[i]),
                   "NSIntersectsRect(outer, empty[%zu]) must be NO", i);
            EXPECT(!NSIntersectsRect(empties[i], outer),
                   "NSIntersectsRect(empty[%zu], outer) must be NO", i);
        }

        // Overlapping positive rects, touching edges, and sub-ULP widths.
        NSRect a = NSMakeRect(0, 0, 50, 50);
        NSRect b = NSMakeRect(20, 30, 50, 50);
        NSRect touchX = NSMakeRect(50, 0, 20, 50);
        NSRect touchY = NSMakeRect(0, 50, 50, 20);
        NSRect touchCorner = NSMakeRect(50, 50, 20, 20);
        EXPECT(NSIntersectsRect(a, b), "overlapping rects must intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(a, b), NSMakeRect(20, 30, 30, 20)),
               "overlapping intersection mismatch");
        EXPECT(!NSIntersectsRect(a, touchX), "X-touching rects must not intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(a, touchX), NSZeroRect),
               "X-touching intersection must be NSZeroRect");
        EXPECT(!NSIntersectsRect(a, touchY), "Y-touching rects must not intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(a, touchY), NSZeroRect),
               "Y-touching intersection must be NSZeroRect");
        EXPECT(!NSIntersectsRect(a, touchCorner), "corner-touching rects must not intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(a, touchCorner), NSZeroRect),
               "corner-touching intersection must be NSZeroRect");

        // Sub-ULP width/height where origin + extent == origin in CGFloat.
        CGFloat big = (sizeof(CGFloat) == sizeof(double)) ? (CGFloat)1e17 : (CGFloat)1e8f;
        NSRect bigBox = NSMakeRect(0, 0, big * 2, big * 2);
        NSRect subUlpX = NSMakeRect(big, 0, 1, 10);
        NSRect subUlpY = NSMakeRect(0, big, 10, 1);
        EXPECT(!NSIntersectsRect(bigBox, subUlpX), "sub-ULP X rect must not intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(bigBox, subUlpX), NSZeroRect),
               "sub-ULP X intersection must be NSZeroRect");
        EXPECT(!NSIntersectsRect(bigBox, subUlpY), "sub-ULP Y rect must not intersect");
        EXPECT(NSEqualRects(NSIntersectionRect(bigBox, subUlpY), NSZeroRect),
               "sub-ULP Y intersection must be NSZeroRect");
    }

    // 3. NSContainsRect with empty, negative, NaN, and equal rects.
    {
        NSRect outer = NSMakeRect(0, 0, 100, 100);
        NSRect inner = NSMakeRect(10, 10, 20, 20);
        NSRect emptyInner = NSMakeRect(10, 10, 0, 20);
        NSRect emptyOuter = NSMakeRect(10, 10, 0, 100);
        NSRect negInner = NSMakeRect(10, 10, -5, 20);
        NSRect nanRect = NSMakeRect((CGFloat)NAN, 10, 20, 20);
        EXPECT(NSContainsRect(outer, inner), "outer must contain inner");
        EXPECT(NSContainsRect(outer, outer), "non-empty rect must contain itself");
        EXPECT(!NSContainsRect(outer, emptyInner), "outer must not contain empty rect");
        EXPECT(!NSContainsRect(outer, negInner), "outer must not contain negative rect");
        EXPECT(!NSContainsRect(outer, nanRect), "outer must not contain NaN rect");
        EXPECT(!NSContainsRect(emptyOuter, inner), "empty outer must not contain inner");
        EXPECT(!NSContainsRect(emptyOuter, emptyOuter), "empty rect must not contain itself");
    }

    // 4. NS*FromString with nil, empty, and malformed inputs.
    {
        NSString *nilStr = nil;
        EXPECT(NSEqualPoints(NSPointFromString(nilStr), NSZeroPoint),
               "NSPointFromString(nil) must be NSZeroPoint");
        EXPECT(NSEqualSizes(NSSizeFromString(nilStr), NSZeroSize),
               "NSSizeFromString(nil) must be NSZeroSize");
        EXPECT(NSEqualRects(NSRectFromString(nilStr), NSZeroRect),
               "NSRectFromString(nil) must be NSZeroRect");
        EXPECT(NSEqualPoints(NSPointFromString(@"garbage"), NSZeroPoint),
               "NSPointFromString(garbage) must be NSZeroPoint");
        EXPECT(NSEqualSizes(NSSizeFromString(@""), NSZeroSize),
               "NSSizeFromString(\"\") must be NSZeroSize");
        EXPECT(NSEqualRects(NSRectFromString(@"{1, 2}"), NSZeroRect),
               "NSRectFromString(malformed) must be NSZeroRect");
    }

    // 5. NSRangeFromString: unsigned full range (> LLONG_MAX), nil, single value, overflow clamp.
    {
        NSString *nilStr = nil;
        EXPECT(NSEqualRanges(NSRangeFromString(nilStr), NSMakeRange(0, 0)),
               "NSRangeFromString(nil) must be {0, 0}");
        EXPECT(NSEqualRanges(NSRangeFromString(@""), NSMakeRange(0, 0)),
               "NSRangeFromString(\"\") must be {0, 0}");
        EXPECT(NSEqualRanges(NSRangeFromString(@"no digits"), NSMakeRange(0, 0)),
               "NSRangeFromString(no digits) must be {0, 0}");
        EXPECT(NSEqualRanges(NSRangeFromString(@"{42}"), NSMakeRange(42, 0)),
               "NSRangeFromString(single) must be {42, 0}");
        EXPECT(NSEqualRanges(NSRangeFromString(@"{12, 34}"), NSMakeRange(12, 34)),
               "NSRangeFromString({12, 34}) mismatch");

        // Round-trip NSNotFound and NSUIntegerMax (exceeds LLONG_MAX on 64-bit).
        NSRange notFoundRange = NSMakeRange(NSNotFound, 0);
        EXPECT(NSEqualRanges(NSRangeFromString(NSStringFromRange(notFoundRange)), notFoundRange),
               "NSRangeFromString(NSNotFound) mismatch");

        NSRange maxRange = NSMakeRange(NSUIntegerMax, NSUIntegerMax);
        NSString *maxStr = NSStringFromRange(maxRange);
        NSRange parsedMax = NSRangeFromString(maxStr);
        EXPECT(NSEqualRanges(parsedMax, maxRange),
               "NSRangeFromString(NSUIntegerMax) got {%lu, %lu}, expected {%lu, %lu}",
               (unsigned long)parsedMax.location, (unsigned long)parsedMax.length,
               (unsigned long)maxRange.location, (unsigned long)maxRange.length);

        NSUInteger aboveSignedMax = (NSUInteger)NSIntegerMax + 100U;
        NSRange highRange = NSMakeRange(aboveSignedMax, (NSUInteger)NSIntegerMax + 5U);
        NSRange parsedHigh = NSRangeFromString(NSStringFromRange(highRange));
        EXPECT(NSEqualRanges(parsedHigh, highRange),
               "NSRangeFromString(> NSIntegerMax) got {%lu, %lu}, expected {%lu, %lu}",
               (unsigned long)parsedHigh.location, (unsigned long)parsedHigh.length,
               (unsigned long)highRange.location, (unsigned long)highRange.length);

        // Overflow beyond 64-bit clamps to NSUIntegerMax instead of wrapping.
        NSRange clamped = NSRangeFromString(@"{99999999999999999999999999, 7}");
        EXPECT(NSEqualRanges(clamped, NSMakeRange(NSUIntegerMax, 7)),
               "NSRangeFromString(overflow) got {%lu, %lu}",
               (unsigned long)clamped.location, (unsigned long)clamped.length);
    }

    [pool drain];

    if (gFailures != 0) {
        fprintf(stderr, "TOTAL FAILURES: %d\n", gFailures);
        return 1;
    }
    printf("ALL PASSED\n");
    return 0;
}
