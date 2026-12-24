// SPDX-License-Identifier: GPL-3.0-or-later
// Guest test for NSRunLoop bug fixes: acceptInputForMode: timeout,
// limitDateForMode: with no timers, addTimer:nil, empty/nil modes leak,
// cross-thread ordered perform targeting self, order clamping, and port
// lifecycle/invalidation cleanup.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <time.h>

static int failures = 0;
static int target_deallocs = 0;
static int target_hits = 0;
static NSRunLoop *hit_rl = nil;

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

@interface RLTestTarget : NSObject
@end

@implementation RLTestTarget
- (void)dealloc
{
    target_deallocs++;
    [super dealloc];
}
- (void)hit:(id)arg
{
    (void)arg;
    hit_rl = [NSRunLoop currentRunLoop];
    __sync_fetch_and_add(&target_hits, 1);
}
@end

@interface RLTestPort : NSPort {
@public
    int schedules;
    int removes;
    BOOL valid;
}
@end

@implementation RLTestPort
- (id)init
{
    if ((self = [super init]) != nil)
        valid = YES;
    return self;
}
- (BOOL)isValid { return valid; }
- (void)scheduleInRunLoop:(NSRunLoop *)rl forMode:(NSRunLoopMode)mode
{
    (void)rl; (void)mode;
    schedules++;
}
- (void)removeFromRunLoop:(NSRunLoop *)rl forMode:(NSRunLoopMode)mode
{
    (void)rl; (void)mode;
    removes++;
}
- (void)invalidate
{
    if (valid) {
        valid = NO;
        [[NSNotificationCenter defaultCenter] postNotificationName:NSPortDidBecomeInvalidNotification object:self];
    }
}
@end

static void dummy_perform(void *info) { (void)info; }

int main(void)
{
    @autoreleasepool {
        NSRunLoop *rl = [NSRunLoop currentRunLoop];

        // 1. acceptInputForMode:beforeDate: uses relative timeout, not epoch 2001.
        CFRunLoopSourceContext sctx = { 0 };
        sctx.perform = dummy_perform;
        CFRunLoopSourceRef src = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sctx);
        CFRunLoopAddSource([rl getCFRunLoop], src, (CFStringRef)@"RLTestNoTimerMode");
        double t0 = mono_now();
        [rl acceptInputForMode:@"RLTestNoTimerMode" beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        double dt = mono_now() - t0;
        check("acceptInputForMode respects relative timeout", dt < 1.0);

        // 2. limitDateForMode: returns distantFuture when sources exist without timers.
        NSDate *lim = [rl limitDateForMode:@"RLTestNoTimerMode"];
        check("limitDateForMode returns distantFuture without timers",
              lim != nil && [lim timeIntervalSinceReferenceDate] > 1e10);
        CFRunLoopRemoveSource([rl getCFRunLoop], src, (CFStringRef)@"RLTestNoTimerMode");
        CFRelease(src);

        // 3. addTimer:nil is a no-op and does not crash.
        [rl addTimer:nil forMode:NSDefaultRunLoopMode];
        check("addTimer:nil does not crash", YES);

        // 4. Empty/nil modes do not leak target or argument.
        target_deallocs = 0;
        @autoreleasepool {
            RLTestTarget *t = [[RLTestTarget alloc] init];
            RLTestTarget *arg = [[RLTestTarget alloc] init];
            [t performSelector:@selector(hit:) withObject:arg afterDelay:0.1 inModes:[NSArray array]];
            [t performSelector:@selector(hit:) withObject:arg afterDelay:0.1 inModes:nil];
            [arg release];
            [t release];
        }
        check("empty/nil modes release target and argument", target_deallocs == 2);

        // 5. Ordered perform targets self, not currentRunLoop.
        __block NSRunLoop *bgRL = nil;
        dispatch_semaphore_t ready = dispatch_semaphore_create(0);
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __sync_lock_test_and_set(&target_hits, 0);
        hit_rl = nil;
        dispatch_async(dispatch_get_global_queue(0, 0), ^{
            @autoreleasepool {
                bgRL = [[NSRunLoop currentRunLoop] retain];
                CFRunLoopSourceRef s = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sctx);
                CFRunLoopAddSource([bgRL getCFRunLoop], s, (CFStringRef)NSDefaultRunLoopMode);
                dispatch_semaphore_signal(ready);
                double end = mono_now() + 2.0;
                while (__sync_fetch_and_add(&target_hits, 0) == 0 && mono_now() < end)
                    [bgRL runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
                CFRunLoopRemoveSource([bgRL getCFRunLoop], s, (CFStringRef)NSDefaultRunLoopMode);
                CFRelease(s);
                dispatch_semaphore_signal(done);
            }
        });
        dispatch_semaphore_wait(ready, DISPATCH_TIME_FOREVER);
        RLTestTarget *bgTarget = [[RLTestTarget alloc] init];
        [bgRL performSelector:@selector(hit:) target:bgTarget argument:nil order:0 modes:[NSArray arrayWithObject:NSDefaultRunLoopMode]];
        dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
        check("ordered perform executes on target run loop",
              __sync_fetch_and_add(&target_hits, 0) == 1 && hit_rl == bgRL);
        [bgTarget release];
        [bgRL release];
        dispatch_release(ready);
        dispatch_release(done);

        // 6. Port duplicate add/remove and invalidation do not double-schedule or call remove on invalidation.
        RLTestPort *port = [[RLTestPort alloc] init];
        [rl addPort:port forMode:NSDefaultRunLoopMode];
        [rl addPort:port forMode:NSDefaultRunLoopMode];
        check("duplicate addPort schedules once", port->schedules == 1);
        [rl removePort:port forMode:NSDefaultRunLoopMode];
        check("removePort calls removeFromRunLoop", port->removes == 1);
        [rl addPort:port forMode:NSDefaultRunLoopMode];
        int remBefore = port->removes;
        [port invalidate];
        check("port invalidation skips removeFromRunLoop", port->removes == remBefore);
        [port release];

        // 7. performInModes:block: nil/empty guards.
        [rl performInModes:[NSArray array] block:^{}];
        [rl performInModes:[NSArray arrayWithObject:NSDefaultRunLoopMode] block:nil];
        check("performInModes guards nil block and empty modes", YES);

        printf("%s\n", failures ? "FAILED" : "ALL-PASS");
        return failures != 0;
    }
}
