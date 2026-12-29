// Copyright (C) 2026 Darling Developers
//
// Guest test for private -[NSOperationQueue overcommitsOperations] and
// -[NSOperationQueue setOvercommitsOperations:] SPI (MRC).
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <string.h>

#if __has_feature(objc_arc)
#error "nsoperationqueue-overcommits.m must be compiled with MRC (-fno-objc-arc)"
#endif

@interface NSOperationQueue (DarlingOvercommitsTest)
- (BOOL)overcommitsOperations;
- (void)setOvercommitsOperations:(BOOL)overcommits;
@end

static int failures;

static void expect(BOOL ok, const char *what)
{
    if (!ok) {
        fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

int main(void)
{
    @autoreleasepool {
        Class cls = [NSOperationQueue class];
        expect([cls instancesRespondToSelector:@selector(overcommitsOperations)],
               "respondsToSelector overcommitsOperations");
        expect([cls instancesRespondToSelector:@selector(setOvercommitsOperations:)],
               "respondsToSelector setOvercommitsOperations:");

        NSMethodSignature *getSig = [cls instanceMethodSignatureForSelector:@selector(overcommitsOperations)];
        NSMethodSignature *setSig = [cls instanceMethodSignatureForSelector:@selector(setOvercommitsOperations:)];
        expect(getSig != nil && [getSig numberOfArguments] == 2 &&
               strcmp([getSig methodReturnType], @encode(BOOL)) == 0,
               "getter signature returns BOOL");
        expect(setSig != nil && [setSig numberOfArguments] == 3 &&
               strcmp([setSig methodReturnType], @encode(void)) == 0 &&
               strcmp([setSig getArgumentTypeAtIndex:2], @encode(BOOL)) == 0,
               "setter signature takes BOOL");

        if (failures) {
            return 1;
        }

        NSOperationQueue *q1 = [[NSOperationQueue alloc] init];
        NSOperationQueue *q2 = [[NSOperationQueue alloc] init];
        expect([q1 overcommitsOperations] == YES, "default YES on q1");
        expect([q2 overcommitsOperations] == YES, "default YES on q2");

        [q1 setOvercommitsOperations:NO];
        expect([q1 overcommitsOperations] == NO, "q1 set NO");
        expect([q2 overcommitsOperations] == YES, "q2 unaffected by q1");

        // Non-canonical non-zero BOOL normalizes to YES (1).
        [q1 setOvercommitsOperations:(BOOL)42];
        expect([q1 overcommitsOperations] == YES, "q1 normalizes non-zero BOOL to YES");

        [q1 setOvercommitsOperations:NO];
        __block int ran = 0;
        [q1 addOperationWithBlock:^{
            __sync_fetch_and_add(&ran, 1);
        }];
        [q1 waitUntilAllOperationsAreFinished];
        expect(ran == 1, "operation runs after setOvercommitsOperations:NO");

        // Concurrent toggle/read stress under _queuelock.
        dispatch_apply(64, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t i) {
            [q2 setOvercommitsOperations:(i & 1) ? YES : NO];
            BOOL v = [q2 overcommitsOperations];
            if (v != YES && v != NO) {
                __sync_fetch_and_add(&failures, 1);
            }
        });
        [q2 setOvercommitsOperations:YES];
        expect([q2 overcommitsOperations] == YES, "q2 reads YES after concurrent toggles");

        [q1 release];
        [q2 release];
    }
    if (failures) {
        fprintf(stderr, "FAIL: nsoperationqueue-overcommits (%d failure(s))\n", failures);
        return 1;
    }
    printf("PASS: nsoperationqueue-overcommits\n");
    return 0;
}
