// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test for NSLock, NSConditionLock, NSRecursiveLock, and NSCondition:
// timeout/backoff behavior, waitUntilDate: edge cases (nil/past/NaN),
// unbalanced unlock guard, description state, and setName:.
#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>
#include <time.h>

static int failures = 0;

static void check(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static double mono_now(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

int main(void)
{
    @autoreleasepool {
        // 1. NSLock uncontended and contended lockBeforeDate:.
        NSLock *lk = [[NSLock alloc] init];
        check("NSLock uncontended lockBeforeDate:nil succeeds", [lk lockBeforeDate:nil]);
        check("NSLock description reports YES when locked", [[lk description] rangeOfString:@"locked = YES"].location != NSNotFound);
        [lk unlock];

        [lk lock];
        __block BOOL contendedOK = YES;
        __block double contendedDt = 0.0;
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            double t0 = mono_now();
            contendedOK = [lk lockBeforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            contendedDt = mono_now() - t0;
            dispatch_semaphore_signal(done);
        });
        long timedOut = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5LL * NSEC_PER_SEC));
        if (timedOut == 0) {
            check("NSLock contended lockBeforeDate times out cleanly", !contendedOK && contendedDt >= 0.03 && contendedDt < 1.0);
            [lk unlock];
            [lk release];
            dispatch_release(done);
        } else {
            check("NSLock contended lockBeforeDate times out cleanly", NO);
        }

        // 2. NSRecursiveLock balanced & unbalanced unlock + lockBeforeDate:.
        NSRecursiveLock *rlk = [[NSRecursiveLock alloc] init];
        [rlk unlock]; // unbalanced: must not underflow _locks to -1
        check("NSRecursiveLock lockBeforeDate works after unbalanced unlock", [rlk lockBeforeDate:nil]);
        check("NSRecursiveLock _locks is 1 (no underflow)", [[rlk description] rangeOfString:@"locks = 1"].location != NSNotFound);
        [rlk lock];
        [rlk unlock];
        [rlk unlock];
        check("NSRecursiveLock _locks returns to 0", [[rlk description] rangeOfString:@"locks = 0"].location != NSNotFound);
        [rlk setName:@"rec"];
        [rlk setName:@"rec"];
        check("NSRecursiveLock setName works", [[rlk name] isEqualToString:@"rec"]);
        [rlk release];

        // 3. NSCondition waitUntilDate: nil/past/NaN and uninitialized release.
        NSCondition *cond = [[NSCondition alloc] init];
        [cond lock];
        check("NSCondition waitUntilDate:nil returns NO", ![cond waitUntilDate:nil]);
        check("NSCondition waitUntilDate:past returns NO", ![cond waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:-1.0]]);
        check("NSCondition waitUntilDate:NaN returns NO", ![cond waitUntilDate:[NSDate dateWithTimeIntervalSinceReferenceDate:NAN]]);
        [cond unlock];
        [cond release];
        NSCondition *uninit = [NSCondition alloc];
        [uninit release];
        check("NSCondition alloc+release without init safe", YES);

        // 4. NSConditionLock state and description.
        NSConditionLock *clk = [[NSConditionLock alloc] initWithCondition:7];
        check("NSConditionLock condition matches", [clk condition] == 7);
        check("NSConditionLock lockBeforeDate works", [clk lockBeforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]]);
        check("NSConditionLock description reports YES", [[clk description] rangeOfString:@"locked = YES"].location != NSNotFound);
        [clk unlockWithCondition:9];
        check("NSConditionLock unlockWithCondition updates value", [clk condition] == 9);
        [clk release];

        printf("%s\n", failures ? "FAILED" : "ALL-PASS");
        return failures != 0;
    }
}
