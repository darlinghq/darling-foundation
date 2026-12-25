// Copyright (C) 2026 Lubos Dolezel
//
// Guest test: -performSelector:withObject:afterDelay: fires once, then releases its target and argument; the cancel
// methods release them too and stay cheap however many requests were made before.
#import <Foundation/Foundation.h>
#include <time.h>

static int failures;
static int deallocs, fired;

static void report(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok)
        failures++;
}

static double now(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void spin(double seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

@interface Target : NSObject { int _hits; int _limit; }
- (int)hits; - (void)setHits:(int)h; - (int)limit; - (void)setLimit:(int)l;
@end

@implementation Target
- (int)hits { return _hits; } - (void)setHits:(int)h { _hits = h; } - (int)limit { return _limit; } - (void)setLimit:(int)l { _limit = l; }
- (void)dealloc
{
    deallocs++;
    [super dealloc];
}
- (void)fire:(id)arg
{
    fired++;
    self.hits++;
}
- (void)other:(id)arg
{
    self.hits += 100;
}
- (void)again:(id)arg
{
    fired++;
    self.hits++;
    if (self.hits < self.limit)
        [self performSelector:@selector(again:) withObject:nil afterDelay:0];
}
@end

#define CASE(x) printf("CASE %s start\n", x)

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];

    // cost of 1000 schedule+cancel pairs, timing the cancels only
    #define CANCEL_COST(total, count) do { \
        total = 0; \
        double cap0 = now(); \
        for (int i = 0; i < (count) && now() - cap0 < 15; i++) { \
            NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init]; \
            Target *t = [[Target alloc] init]; \
            NSNumber *arg = [NSNumber numberWithInt:i]; \
            [t performSelector:@selector(fire:) withObject:arg afterDelay:100]; \
            double s0 = now(); \
            [NSObject cancelPreviousPerformRequestsWithTarget:t selector:@selector(fire:) object:arg]; \
            total += now() - s0; \
            [t release]; \
            [p drain]; \
        } \
    } while (0)
    CASE("cancel-cost baseline");
    double baseline, runs[3];
    CANCEL_COST(baseline, 1000); // warm-up
    for (int r = 0; r < 3; r++)
        CANCEL_COST(runs[r], 1000);
    if (runs[0] > runs[1]) { double t = runs[0]; runs[0] = runs[1]; runs[1] = t; }
    if (runs[1] > runs[2]) { double t = runs[1]; runs[1] = runs[2]; runs[2] = t; }
    if (runs[0] > runs[1]) { double t = runs[0]; runs[0] = runs[1]; runs[1] = t; }
    baseline = runs[1]; // median of 3 warm runs

    CASE("a");
    // (a) every fired request (delay > 0, the case that leaked) releases its target
    {
        deallocs = fired = 0;
        for (int i = 0; i < 2000; i++) {
            Target *t = [[Target alloc] init];
            [t performSelector:@selector(fire:) withObject:[NSNumber numberWithInt:i] afterDelay:0.001 + (i % 10) * 0.001];
            [t release];
        }
        double deadline = now() + 15;
        while (fired < 2000 && now() < deadline)
            spin(0.05);
        spin(0.05);
        report("2000 delayed requests fire", fired == 2000);
        report("2000 fired requests release their targets", deallocs == 2000);
    }

    CASE("a2");
    // (a2) many fired requests do not slow later cancels (fired requests leave the run loop's list)
    {
        deallocs = fired = 0;
        for (int i = 0; i < 20000; i++) {
            Target *t = [[Target alloc] init];
            [t performSelector:@selector(fire:) withObject:nil afterDelay:0.001];
            [t release];
        }
        double deadline = now() + 15;
        while (fired < 20000 && now() < deadline)
            spin(0.05);
        spin(0.05);
        report("20000 delayed requests fire and release", fired == 20000 && deallocs == 20000);
        double after;
        CANCEL_COST(after, 1000);
        printf("1000 cancels: %.4f s before, %.4f s after 20000 fired\n", baseline, after);
        report("cancel cost after 20000 fired < 3x the cost before", after < 3 * baseline);
    }

    CASE("b");
    // (b) a delayed request fires exactly once (CF never repeated it in practice, since the fire path removed the timer)
    {
        fired = 0;
        Target *t = [[Target alloc] init];
        [t performSelector:@selector(fire:) withObject:nil afterDelay:0.05];
        spin(0.5);
        report("0.05 s request fires exactly once in 0.5 s", fired == 1);
        [t release];
    }

    CASE("c");
    // (c) cancel cost does not grow with the number of earlier requests
    {
        deallocs = 0;
        enum { N = 30000, W = 2000 };
        double first = 0, last = 0;
        double cap0 = now();
        int done = 0;
        for (int i = 0; i < N && now() - cap0 < 15; i++, done++) {
            NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
            Target *t = [[Target alloc] init];
            NSNumber *arg = [NSNumber numberWithInt:i];
            [t performSelector:@selector(fire:) withObject:arg afterDelay:100];
            double s = now();
            [NSObject cancelPreviousPerformRequestsWithTarget:t selector:@selector(fire:) object:arg];
            double d = now() - s;
            if (i < W)
                first += d;
            else if (i >= N - W)
                last += d;
            [t release];
            [pool drain];
        }
        printf("first %d cancels %.4f s, last %d cancels %.4f s\n", W, first, W, last);
        report("cancel cost ratio last/first < 3", last < 3 * first);
        report("30000 cancel pairs finished within 15 s", done == N);
        report("cancelled targets dealloc", deallocs == done);
    }

    CASE("d");
    // (d) cancel by target only, and by target+selector+object with isEqual:
    {
        deallocs = fired = 0;
        Target *a = [[Target alloc] init], *b = [[Target alloc] init];
        [a performSelector:@selector(fire:) withObject:nil afterDelay:0.05];
        [a performSelector:@selector(other:) withObject:@"x" afterDelay:0.05];
        [b performSelector:@selector(fire:) withObject:nil afterDelay:0.05];
        [NSObject cancelPreviousPerformRequestsWithTarget:a];
        spin(0.3);
        report("cancel by target removes only that target's requests", a.hits == 0 && b.hits == 1);

        NSString *k1 = [NSString stringWithFormat:@"a long request key number %d", 1], *k2 = [NSString stringWithFormat:@"a long request key number %d", 1];
        NSString *k3 = [NSString stringWithFormat:@"a long request key number %d", 3];
        report("k1 and k2 are distinct but equal", k1 != k2 && [k1 isEqual:k2]);
        [a performSelector:@selector(fire:) withObject:k1 afterDelay:0.05];
        [a performSelector:@selector(fire:) withObject:k3 afterDelay:0.05];
        [a performSelector:@selector(other:) withObject:k1 afterDelay:0.05];
        [NSObject cancelPreviousPerformRequestsWithTarget:a selector:@selector(fire:) object:k2];
        spin(0.3);
        report("cancel matches the argument with isEqual: and keeps the rest", a.hits == 101);
        // nil and [NSNull null] are different arguments, in both directions
        a.hits = 0;
        [a performSelector:@selector(fire:) withObject:[NSNull null] afterDelay:0.05];
        [NSObject cancelPreviousPerformRequestsWithTarget:a selector:@selector(fire:) object:nil];
        spin(0.2);
        report("object:nil does not cancel an [NSNull null] request", a.hits == 1);
        a.hits = 0;
        [a performSelector:@selector(fire:) withObject:nil afterDelay:0.05];
        [NSObject cancelPreviousPerformRequestsWithTarget:a selector:@selector(fire:) object:[NSNull null]];
        spin(0.2);
        report("object:[NSNull null] does not cancel a nil request", a.hits == 1);
        deallocs = 0;
        [a release];
        [b release];
        spin(0.05);
        report("cancelled and fired requests release their targets", deallocs == 2);
    }

    CASE("e");
    // (e) a selector may reschedule itself from inside the fire
    {
        fired = 0;
        Target *t = [[Target alloc] init];
        t.limit = 3;
        [t performSelector:@selector(again:) withObject:nil afterDelay:0];
        spin(0.5);
        report("self-rescheduling request runs once per schedule", fired == 3 && t.hits == 3);
        [t release];
    }

    [outer drain];
    printf("%s\n", failures ? "FAILED" : "ALL-PASS");
    return failures != 0;
}
