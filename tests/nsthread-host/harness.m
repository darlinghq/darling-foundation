// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_objc.inc"
#include "nsthread_body.inc"

static int g_pass = 0, g_fail = 0;
static void check(int cond, const char *name) {
    if (cond) g_pass++;
    else { g_fail++; fprintf(stderr, "FAIL: %s\n", name); }
}

static int g_target_hits = 0;
@interface MockTarget : NSObject
- (void)run:(id)arg;
@end
@implementation MockTarget
- (void)run:(id)arg { (void)arg; g_target_hits++; }
- (id)performSelector:(SEL)aSelector withObject:(id)arg {
    (void)aSelector; [self run:arg]; return nil;
}
@end

@interface MockSharedObj : NSObject
@end
@implementation MockSharedObj
- (id)init { self = [super init]; if (self) g_shared_live++; return self; }
- (void)dealloc { g_shared_live--; [super dealloc]; }
@end

int main(void) {
    g_shared_cls = [MockSharedObj class];

    /* 1. _performers released in -dealloc */
    int maBefore = g_marray_live;
    NSThread *t0 = [[NSThread alloc] init];
    [t0 release];
    check(g_marray_live == maBefore, "_performers released in -dealloc");

    /* 2. sleepForTimeInterval: <= 0, NaN, and EINTR retry via nanosleep */
    g_nanosleep_calls = 0;
    [NSThread sleepForTimeInterval:0.0];
    [NSThread sleepForTimeInterval:-5.0];
    [NSThread sleepForTimeInterval:NAN];
    check(g_nanosleep_calls == 0, "sleepForTimeInterval ignores <= 0 and NaN");
    g_nanosleep_eintr = 1;
    [NSThread sleepForTimeInterval:1.5];
    check(g_nanosleep_calls == 2, "sleepForTimeInterval retries nanosleep on EINTR");
    [NSThread sleepForTimeInterval:INFINITY];
    check(g_last_req_sec == 2147483647, "sleepForTimeInterval clamps +Inf to INT_MAX seconds");

    /* 3. callStackReturnAddresses / callStackSymbols edge cases */
    g_bt_count = 0;
    check([[NSThread callStackReturnAddresses] count] == 0, "callStackReturnAddresses count==0 safe");
    check([[NSThread callStackSymbols] count] == 0, "callStackSymbols count==0 safe");
    g_bt_count = 1;
    check([[NSThread callStackReturnAddresses] count] == 0, "callStackReturnAddresses count==1 safe");
    g_bt_count = 3;
    g_bt_null_syms = 1;
    check([[NSThread callStackSymbols] count] == 0, "callStackSymbols NULL backtrace_symbols safe");
    g_bt_null_syms = 0;
    check([[NSThread callStackReturnAddresses] count] == 2 && g_cf_live == 0, "callStackReturnAddresses releases CFNumbers");

    /* 4. threadPriority min==max (no NaN) & _setThreadPriority fractional + NaN */
    NSThread *cur = [NSThread currentThread];
    if (NSMainThread == nil) NSMainThread = cur;
    check([NSThread mainThread] != nil, "mainThread is non-nil");
    g_prio_min = 0; g_prio_max = 0;
    check(!isnan([cur threadPriority]) && [cur threadPriority] == 0.5, "threadPriority returns 0.5 when min==max");
    g_prio_min = 10; g_prio_max = 20;
    check([cur _setThreadPriority:NAN] == NO, "_setThreadPriority rejects NaN");
    check([cur _setThreadPriority:0.5] == YES && g_last_set_prio == 15, "_setThreadPriority scales 0.5 -> 15 (no int truncation)");

    /* 5. setName:nil safe & name uses 64-byte buffer */
    [cur setName:nil];
    check(strcmp(g_last_thread_name, "") == 0, "setName:nil passes empty string to pthread_setname_np");
    NSMutableString *mn = [[NSMutableString alloc] initWithUTF8String:"worker-1"];
    [cur setName:mn];
    [mn setString:@"changed"];
    [mn release];
    check([[cur name] isEqualToString:@"worker-1"], "setName copies mutable input");
    strcpy(g_last_thread_name, "012345678901234567890123456789");
    NSThread *tLong = [[NSThread alloc] init];
    tLong->_thread = pthread_self();
    check([[tLong name] length] == 30, "name reads > 16 byte thread name");
    [tLong release];
    g_getname_fail = 1;
    NSThread *tFailName = [[NSThread alloc] init];
    check([[tFailName name] isEqualToString:@""], "name returns empty string on pthread_getname_np failure");
    [tFailName release];
    g_getname_fail = 0;

    /* 6. -start passes &_attr, handles pthread_create failure, atomic notification, & NSThreadEnd object */
    NSThread *tf = [[NSThread alloc] init];
    g_pthread_create_fail = 1;
    g_pthread_create_saw_attr = 0;
    int raised = 0;
    @try { [tf start]; }
    @catch (NSException *e) { raised = [[e name] isEqualToString:NSInternalInconsistencyException]; }
    check(raised && g_pthread_create_saw_attr && g_pthread_detachstate == PTHREAD_CREATE_JOINABLE && tf->_state == NSThreadCreated,
          "start passes joinable &_attr and restores state / raises on pthread_create failure");
    check(g_will_mt_posts == 1, "NSWillBecomeMultiThreadedNotification posted once");
    g_pthread_create_fail = 0;
    [tf release];

    /* 7. -main runs target/selector in both blocks and no-blocks modes */
    MockTarget *tgt = [[MockTarget alloc] init];
    g_target_hits = 0;
    NSThread *tm = [[NSThread alloc] initWithTarget:tgt selector:@selector(run:) object:nil];
    [tm start];
    check(g_target_hits == 1 && [tm isFinished], "-main executes target/selector even in -fno-blocks");
    [tm release];

    NSThread *tc = [[NSThread alloc] initWithTarget:tgt selector:@selector(run:) object:nil];
    [tc cancel];
    [tc start];
    check(g_target_hits == 1 && [tc isFinished] && [tc isCancelled], "a thread cancelled before -start skips -main");
    [tc release];
    [tgt release];

    NSThreadEnd([cur retain]);
    check(g_last_exit_object == cur, "NSThreadEnd posts NSThreadWillExitNotification with object:thread");

    /* 8. performSelector* caches common modes & avoids deadlock on nil/empty/NULL */
    g_rl_null = 1;
    g_last_src_signalled = 0;
    [cur performSelectorOnMainThread:@selector(description) withObject:nil waitUntilDone:YES];
    check(g_last_src_signalled == 1 && [cur->_performers count] == 0, "rl==NULL wakes waiter and clears _performers");
    g_rl_null = 0;
    g_src_null = 1;
    g_last_src_signalled = 0;
    [cur performSelectorOnMainThread:@selector(description) withObject:nil waitUntilDone:YES];
    check(g_last_src_signalled == 1 && [cur->_performers count] == 0, "source==NULL wakes waiter and clears _performers");
    g_src_null = 0;
    [cur performSelector:@selector(description) onThread:nil withObject:nil waitUntilDone:YES modes:[NSArray array]];
    [cur performSelector:@selector(description) onThread:cur withObject:nil waitUntilDone:YES modes:[NSArray array]];
    int arrBefore = g_array_allocs;
    g_rl_null = 1;
    [cur performSelectorOnMainThread:@selector(description) withObject:nil waitUntilDone:NO];
    [cur performSelectorOnMainThread:@selector(description) withObject:nil waitUntilDone:NO];
    g_rl_null = 0;
    check(g_array_allocs == arrBefore, "default commonModes array cached (0 allocs on repeat)");

    /* 9. _NSThreadSharedInstance guards nil/unknown class and preserves singleton */
    check(_NSThreadSharedInstance(cur, nil, YES) == nil, "_NSThreadSharedInstance nil className returns nil");
    check(_NSThreadSharedInstance(cur, @"NoSuchClass", YES) == nil, "_NSThreadSharedInstance unknown class returns nil");
    id sh1 = _NSThreadSharedInstance(cur, @"MockSharedObj", YES);
    id sh2 = _NSThreadSharedInstance(cur, @"MockSharedObj", YES);
    check(sh1 != nil && sh1 == sh2 && g_shared_live == 1, "_NSThreadSharedInstance returns single instance");

    mock_drain_pool();
    check(g_cf_live == 0, "no leaked CF objects");
    printf("PASS=%d FAIL=%d cf_live=%d marray_live=%d\n", g_pass, g_fail, g_cf_live, g_marray_live);
    return g_fail ? 1 : 0;
}
