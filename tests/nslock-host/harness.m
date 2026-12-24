#include "mock.h"
#include <stdarg.h>

static int g_pass = 0, g_fail = 0;
static void check(const char *name, int ok) {
    if (ok) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

@implementation NSObject
+ (id)alloc {
    id o = class_createInstance(self, 0);
    ((NSObject *)o)->_rc = 1;
    return o;
}
+ (Class)class { return self; }
- (Class)class { return isa; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease { return self; }
- (void)dealloc { object_dispose(self); }
- (id)description { return (id)@"<obj>"; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (id)copy { g_nsstr_copies++; return self; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqualToString:(id)other {
    if ((id)self == other) return YES;
    return other && strcmp([self UTF8String], [(NSString *)other UTF8String]) == 0;
}
@end

@implementation NSString
+ (id)stringWithUTF8String:(const char *)s {
    NSString *o = [[NSString alloc] init];
    o->_buf = strdup(s ? s : "");
    return o;
}
+ (id)stringWithFormat:(NSString *)fmt, ... {
    (void)fmt;
    return [NSString stringWithUTF8String:"desc"];
}
- (void)dealloc { free(_buf); [super dealloc]; }
- (id)copy { g_nsstr_copies++; return [NSString stringWithUTF8String:[self UTF8String]]; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (BOOL)isEqualToString:(NSString *)other {
    if (self == other) return YES;
    return other && strcmp([self UTF8String], [other UTF8String]) == 0;
}
@end

@implementation NSDate
+ (NSDate *)dateWithTimeIntervalSinceReferenceDate:(CFAbsoluteTime)t {
    NSDate *d = [[NSDate alloc] init]; d->_t = t; return d;
}
+ (NSDate *)dateWithTimeIntervalSinceNow:(NSTimeInterval)t {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:g_mock_now + t];
}
+ (NSDate *)distantFuture {
    static NSDate *df = nil;
    if (!df) { df = [[NSDate alloc] init]; df->_t = 63113904000.0; }
    return df;
}
- (CFAbsoluteTime)timeIntervalSinceReferenceDate { g_nsdate_calls++; return _t; }
- (NSTimeInterval)timeIntervalSinceNow { g_nsdate_calls++; return _t - g_mock_now; }
@end

static void NSLog(NSString *fmt, ...) {
    g_nslog_calls++;
    if (g_call_desc_on_log) {
        va_list ap;
        va_start(ap, fmt);
        (void)va_arg(ap, id);
        (void)va_arg(ap, id);
        id lock = va_arg(ap, id);
        va_end(ap);
        if (lock) {
            g_desc_reentered++;
            [lock description];
        }
    }
}

#define CFAbsoluteTimeGetCurrent mock_CFAbsoluteTimeGetCurrent
#define sched_yield mock_sched_yield
#define nanosleep mock_nanosleep
#define pthread_self mock_pthread_self
#define pthread_mutexattr_init mock_pthread_mutexattr_init
#define pthread_mutexattr_settype mock_pthread_mutexattr_settype
#define pthread_mutexattr_destroy mock_pthread_mutexattr_destroy
#define pthread_mutex_init mock_pthread_mutex_init
#define pthread_mutex_destroy mock_pthread_mutex_destroy
#define pthread_mutex_trylock mock_pthread_mutex_trylock
#define pthread_mutex_unlock mock_pthread_mutex_unlock
#define pthread_condattr_init mock_pthread_condattr_init
#define pthread_condattr_destroy mock_pthread_condattr_destroy
#define pthread_cond_init mock_pthread_cond_init
#define pthread_cond_destroy mock_pthread_cond_destroy
#include "nslock_body.inc"
#undef CFAbsoluteTimeGetCurrent
#undef sched_yield
#undef nanosleep
#undef pthread_self
#undef pthread_mutexattr_init
#undef pthread_mutexattr_settype
#undef pthread_mutexattr_destroy
#undef pthread_mutex_init
#undef pthread_mutex_destroy
#undef pthread_mutex_trylock
#undef pthread_mutex_unlock
#undef pthread_condattr_init
#undef pthread_condattr_destroy
#undef pthread_cond_init
#undef pthread_cond_destroy

static void reset_counts(void) {
    g_sched_yield_calls = 0; g_nanosleep_calls = 0; g_nsdate_calls = 0;
    g_nsstr_copies = 0; g_nslog_calls = 0; g_timedwait_calls = 0;
    g_trylock_calls = 0; g_desc_reentered = 0;
}

int main(void) {
    /* 1. NSLock uncontended lockBeforeDate: fast path (0 yield/sleep/NSDate). */
    NSLock *lk = [[NSLock alloc] init];
    NSDate *fut = [NSDate dateWithTimeIntervalSinceNow:1.0];
    reset_counts();
    check("NSLock uncontended lockBeforeDate succeeds", [lk lockBeforeDate:fut]);
    check("NSLock uncontended zero yield/sleep/date", g_sched_yield_calls == 0 && g_nanosleep_calls == 0 && g_nsdate_calls == 0);
    [lk unlock];

    /* 2. NSLock contended lockBeforeDate: nil, timeout with backoff, release mid-wait. */
    reset_counts();
    g_force_trylock_busy = 1;
    check("NSLock contended limit:nil returns NO fast", ![lk lockBeforeDate:nil] && g_sched_yield_calls == 0 && g_nanosleep_calls == 0);
    g_force_trylock_busy = 1; g_mock_now = 1000.0;
    NSDate *dl = [NSDate dateWithTimeIntervalSinceReferenceDate:1000.02];
    check("NSLock contended deadline expires NO", ![lk lockBeforeDate:dl]);
    check("NSLock contended uses nanosleep backoff", g_sched_yield_calls == 4 && g_nanosleep_calls > 0 && g_nanosleep_calls < 50);
    reset_counts();
    g_force_trylock_busy = 1;
    NSDate *dlNaN = [NSDate dateWithTimeIntervalSinceReferenceDate:NAN];
    check("NSLock contended NaN returns NO immediately", ![lk lockBeforeDate:dlNaN] && g_sched_yield_calls == 0 && g_nanosleep_calls == 0);
    [dlNaN release];
    NSDate *dlNegInf = [NSDate dateWithTimeIntervalSinceReferenceDate:-INFINITY];
    check("NSLock contended -INFINITY returns NO immediately", ![lk lockBeforeDate:dlNegInf] && g_sched_yield_calls == 0 && g_nanosleep_calls == 0);
    [dlNegInf release];
    g_force_trylock_busy = 0;
    reset_counts();
    g_force_trylock_busy = 1; g_release_busy_after_n = 2; g_mock_now = 1000.0;
    NSDate *dl2 = [NSDate dateWithTimeIntervalSinceReferenceDate:1001.0];
    check("NSLock contended acquires mid-wait", [lk lockBeforeDate:dl2]);
    g_release_busy_after_n = -1;
    [lk unlock];

    /* 3. Wrong-thread unlock does not clobber owner _thread or double-log. */
    [lk lock];
    pthread_t origOwner = lk->_thread;
    reset_counts();
    g_use_fake_tid = 1;
    [lk unlock];
    g_use_fake_tid = 0;
    check("NSLock wrong-thread unlock preserves owner and logs once", pthread_equal(lk->_thread, origOwner) != 0 && g_nslog_calls == 1);
    [lk unlock];

    /* 4. setName: fast path and transitions. */
    [lk setName:nil];
    reset_counts();
    [lk setName:nil];
    check("setName nil->nil zero copy", g_nsstr_copies == 0);
    NSString *nm = (NSString *)@"myLock";
    [lk setName:nm];
    check("setName nil->non-nil copies", strcmp([[lk name] UTF8String], "myLock") == 0);
    reset_counts();
    [lk setName:nm];
    check("setName same pointer zero copy", g_nsstr_copies == 0);
    NSString *nmEq = [NSString stringWithUTF8String:"myLock"];
    reset_counts();
    [lk setName:nmEq];
    check("setName equal distinct pointer zero copy", g_nsstr_copies == 0);
    [nmEq release];
    [lk setName:nil];
    check("setName non-nil->nil clears", [lk name] == nil);
    [lk release];

    /* 5. NSLock init failure does not destroy uninitialized mutex. */
    g_bad_destroy = 0; g_mutex_init_fail = 1;
    NSLock *badLk = [[NSLock alloc] init];
    g_mutex_init_fail = 0;
    check("NSLock init fail returns nil without bad destroy", badLk == nil && g_bad_destroy == 0);

    /* 6. NSRecursiveLock unbalanced/wrong-thread unlock and lockBeforeDate:. */
    NSRecursiveLock *rlk = [[NSRecursiveLock alloc] init];
    [rlk unlock];
    check("NSRecursiveLock unbalanced unlock does not underflow", rlk->_locks == 0);
    reset_counts();
    check("NSRecursiveLock uncontended lockBeforeDate fast", [rlk lockBeforeDate:fut] && g_sched_yield_calls == 0 && g_nanosleep_calls == 0);
    [rlk lock];
    g_use_fake_tid = 1;
    [rlk unlock];
    g_use_fake_tid = 0;
    check("NSRecursiveLock wrong-thread unlock preserves _locks", rlk->_locks == 2);
    [rlk unlock]; [rlk unlock];
    check("NSRecursiveLock balanced unlock reaches 0", rlk->_locks == 0);
    [rlk release];

    /* 7. NSCondition init failure rollback at all 5 steps + uninit alloc release. */
    for (int step = 1; step <= 5; step++) {
        g_bad_destroy = 0; g_fail_step = step;
        int mi = g_mutex_inits, mai = g_mattr_inits, ci = g_cond_inits, cai = g_cattr_inits;
        int md = g_mutex_destroys, mad = g_mattr_destroys, cd = g_cond_destroys, cad = g_cattr_destroys;
        NSCondition *bc = [[NSCondition alloc] init];
        g_fail_step = 0;
        check("NSCondition init fail step rollback",
              bc == nil && g_bad_destroy == 0 &&
              (g_mutex_inits - mi) == (g_mutex_destroys - md) &&
              (g_mattr_inits - mai) == (g_mattr_destroys - mad) &&
              (g_cond_inits - ci) == (g_cond_destroys - cd) &&
              (g_cattr_inits - cai) == (g_cattr_destroys - cad));
    }
    g_bad_destroy = 0;
    NSCondition *uninit = [NSCondition alloc];
    [uninit release];
    check("NSCondition uninit release safe", g_bad_destroy == 0);

    /* 8. NSCondition waitUntilDate: edge cases & clamping. */
    NSCondition *cond = [[NSCondition alloc] init];
    [cond lock];
    reset_counts();
    check("waitUntilDate:nil NO", ![cond waitUntilDate:nil] && g_timedwait_calls == 0);
    check("waitUntilDate:past NO", ![cond waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:-2.0]] && g_timedwait_calls == 0);
    check("waitUntilDate:NaN NO", ![cond waitUntilDate:[NSDate dateWithTimeIntervalSinceReferenceDate:NAN]] && g_timedwait_calls == 0);
    [cond waitUntilDate:[NSDate distantFuture]];
    check("waitUntilDate:distantFuture clamped", g_last_timedwait.tv_sec == INT32_MAX - 1 && g_last_timedwait.tv_nsec == 0);
    [cond waitUntilDate:[NSDate dateWithTimeIntervalSinceReferenceDate:INFINITY]];
    check("waitUntilDate:INFINITY clamped", g_last_timedwait.tv_sec == INT32_MAX - 1 && g_last_timedwait.tv_nsec == 0);
    [cond waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.25]];
    check("waitUntilDate:1.25s exact", g_last_timedwait.tv_sec == 1 && g_last_timedwait.tv_nsec == 250000000L);
    pthread_t cOwner = cond->_thread;
    reset_counts();
    g_use_fake_tid = 1;
    [cond unlock];
    g_use_fake_tid = 0;
    check("NSCondition wrong-thread unlock preserves owner and logs once", pthread_equal(cond->_thread, cOwner) != 0 && g_nslog_calls == 1);
    [cond unlock];
    [cond release];

    /* 9. NSConditionLock init failure & description re-entry. */
    g_fail_step = 5;
    check("NSConditionLock initWithCondition nil on OOM", [[NSConditionLock alloc] initWithCondition:3] == nil);
    g_fail_step = 0;
    NSConditionLock *clk = [[NSConditionLock alloc] initWithCondition:7];
    reset_counts();
    g_call_desc_on_log = 1;
    [clk unlockWithCondition:8];
    g_call_desc_on_log = 0;
    check("NSConditionLock unlockCheck calls description safely", g_desc_reentered == 1 && [clk condition] == 8);
    [clk release];

    [fut release]; [dl release]; [dl2 release];
    printf("PASS=%d FAIL=%d bad_destroy=%d\n", g_pass, g_fail, g_bad_destroy);
    return g_fail != 0;
}
