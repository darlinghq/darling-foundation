#include "mock.h"
#include "mock_impl.inc"

#define malloc mock_malloc
#define free mock_free
#include "nsrunloop_body.inc"
#undef malloc
#undef free

#if __BLOCKS__
static int caught_nil_mode(void (^fn)(void)) {
    @try { fn(); } @catch (id e) { return e == NSInvalidArgumentException; }
    return 0;
}
#endif

int main(void) {
    memcpy(_NSConcreteStackBlock, [NSObject class], sizeof(void *) * 10);
    memcpy(_NSConcreteGlobalBlock, [NSObject class], sizeof(void *) * 10);

    NSRunLoop *rl1 = [NSRunLoop currentRunLoop];
    g_current_rl = &g_rl2;
    NSRunLoop *rl2 = [NSRunLoop currentRunLoop];
    g_current_rl = &g_rl1;

    /* 1. acceptInputForMode: uses relative timeout (~1.0s), not epoch 2001 (~8e8s). */
    NSDate *d1 = [NSDate dateWithTimeIntervalSinceNow:1.0];
    [rl1 acceptInputForMode:NSDefaultRunLoopMode beforeDate:d1];
    check("acceptInput relative timeout", fabs(g_last_run_in_mode_timeout - 1.0) < 0.01);
    [d1 release];

    /* 2. limitDateForMode: returns distantFuture when no timers exist. */
    g_next_timer_fire_zero = 1;
    check("limitDate distantFuture on 0.0", [rl1 limitDateForMode:NSDefaultRunLoopMode] == [NSDate distantFuture]);
    g_next_timer_fire_zero = 0;

    /* 3. addTimer:nil is safe. */
    [rl1 addTimer:nil forMode:NSDefaultRunLoopMode];
    check("addTimer:nil safe", g_add_timer_null == 0);

    /* 4. runMode: on non-current RL returns NO. */
    check("runMode non-current returns NO", ![rl2 runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]]);

    /* 5. runUntilDate: nil safe and exception does not leak date. */
    [rl1 runUntilDate:nil];
    int objs_before = g_live_objs;
    NSDate *dthrow = [NSDate dateWithTimeIntervalSinceNow:5.0];
    g_throw_in_run_in_mode = 1;
    int caught = 0;
    @try { [rl1 runUntilDate:dthrow]; } @catch (id e) { (void)e; caught = 1; }
    g_throw_in_run_in_mode = 0;
    check("runUntilDate exception releases date", caught && [dthrow retainCount] == 1);
    [dthrow release];
    check("runUntilDate no leak", g_live_objs == objs_before);

    /* 6. Delayed perform zero-alloc default mode + OSAtomic race + ctx.version==0. */
    {
        NSDelayedPerformer raceP;
        memset(&raceP, 0, sizeof(raceP));
        raceP.retainCount = 2;
        g_race_on_inc = 1;
        NSDelayedPerformerRetain(&raceP);
        g_race_on_inc = 0;
        check("OSAtomic race does not clobber concurrent decrement", raceP.retainCount == 2);
    }
    g_target_deallocs = 0;
    MockTarget *t = [[MockTarget alloc] init];
    int arr0 = g_array_allocs;
    [t performSelector:@selector(fire:) withObject:nil afterDelay:1.0];
    int arr1 = g_array_allocs;
    [t performSelector:@selector(fire:) withObject:nil afterDelay:1.0];
    int arr2 = g_array_allocs;
    check("delayed perform defaultMode caches array", arr2 == arr1 && (arr1 - arr0) <= 2);
    [NSObject cancelPreviousPerformRequestsWithTarget:t];
    [t release];
    check("delayed perform cancel releases all", g_live_mallocs == 0 && g_live_timers == 0 && g_target_deallocs == 1);
    check("CFRunLoopTimerGetContext version==0", g_timer_ctx_version_bad == 0);

    /* 7. Cancel zero-alloc (<= 8 timers) and overflow (12 timers). */
    MockTarget *tc = [[MockTarget alloc] init];
    NSArray *mc = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    for (int i = 0; i < 6; i++)
        [tc performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:mc];
    int ac0 = g_array_allocs;
    [NSObject cancelPreviousPerformRequestsWithTarget:tc];
    check("cancel <= 8 timers does zero array allocs", g_array_allocs == ac0 && g_live_mallocs == 0 && g_live_timers == 0);
    for (int i = 0; i < 12; i++)
        [tc performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:mc];
    [NSObject cancelPreviousPerformRequestsWithTarget:tc];
    [tc release]; [mc release];
    check("cancel 12 timers overflow releases all", g_live_mallocs == 0 && g_live_timers == 0);

    /* 8. Empty/nil modes and CFRunLoopTimerCreate NULL do not leak. */
    g_target_deallocs = 0;
    MockTarget *t2 = [[MockTarget alloc] init];
    NSArray *empty = [NSArray array];
    [t2 performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:empty];
    [t2 performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:nil];
    g_timer_create_fail = 1;
    NSArray *one = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    [t2 performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:one];
    g_timer_create_fail = 0;
    [t2 release]; [empty release]; [one release];
    check("empty/nil modes and timer NULL no leak", g_live_mallocs == 0 && g_live_timers == 0 && g_target_deallocs == 1);

    /* 9. Ordered perform targets self, wakes non-current RL, clamps order. */
    g_wakeup_calls = 0; g_last_add_timer_rl = 0; g_last_timer_order = -1;
    MockTarget *t3 = [[MockTarget alloc] init];
    NSArray *mdef = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    [rl2 performSelector:@selector(fire:) target:t3 argument:nil order:(NSUInteger)NSIntegerMax + 10 modes:mdef];
    check("ordered perform targets self (rl2)", g_last_add_timer_rl == 2);
    check("ordered perform wakes non-current RL", g_wakeup_calls >= 1);
    check("ordered perform clamps order", g_last_timer_order == INT_MAX);
    [rl2 cancelPerformSelectorsWithTarget:t3];
    [t3 release]; [mdef release];
    check("ordered perform cancel releases all", g_live_mallocs == 0 && g_live_timers == 0);

    /* 10. Cancel exception safety: already-removed timers invalidated. */
    MockTarget *t4 = [[MockTarget alloc] init];
    MockBadArg *bad = [[MockBadArg alloc] init];
    NSArray *m2 = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    [t4 performSelector:@selector(fire:) withObject:bad afterDelay:1.0 inModes:m2];
    [t4 performSelector:@selector(fire:) withObject:t4 afterDelay:1.0 inModes:m2];
    caught = 0;
    @try {
        [NSObject cancelPreviousPerformRequestsWithTarget:t4 selector:@selector(fire:) object:t4];
    } @catch (id e) { (void)e; caught = 1; }
    check("cancel exception caught", caught);
    [NSObject cancelPreviousPerformRequestsWithTarget:t4];
    [t4 release]; [bad release]; [m2 release];
    check("cancel exception leaves no leaks", g_live_mallocs == 0 && g_live_timers == 0);

    /* 10b. Schedule exception while iterating modes cleans up timer and performer. */
    MockTarget *ts = [[MockTarget alloc] init];
    MockBadArg *badMode = [[MockBadArg alloc] init];
    NSArray *mbad = [NSArray arrayWithObject:badMode];
    caught = 0;
    @try {
        [ts performSelector:@selector(fire:) withObject:nil afterDelay:1.0 inModes:mbad];
    } @catch (id e) { (void)e; caught = 1; }
    [ts release]; [badMode release]; [mbad release];
    check("schedule modes exception rolls back cleanly", caught && g_live_mallocs == 0 && g_live_timers == 0 && [rl1->_perft count] == 0);

    /* 11. Port lifecycle: duplicate add, remove, invalidation, throw rollback. */
    g_obs_live = 0; g_obs_rem_nil = 0; g_port_deallocs = 0;
    MockPort *p = [[MockPort alloc] init];
    [rl1 addPort:p forMode:NSDefaultRunLoopMode];
    [rl1 addPort:p forMode:NSDefaultRunLoopMode];
    check("port duplicate add schedules once", p->scheds == 1 && g_obs_live == 1);
    [rl1 removePort:nil forMode:NSDefaultRunLoopMode];
    check("removePort:nil does not remove all observers", g_obs_rem_nil == 0 && g_obs_live == 1);
    [rl1 addPort:p forMode:@"CustomMode"];
    check("port second mode keeps 1 observer", p->scheds == 2 && g_obs_live == 1);
    [rl1 removePort:p forMode:NSDefaultRunLoopMode];
    check("port remove 1 mode keeps observer", p->rems == 1 && g_obs_live == 1);
    [[NSNotificationCenter defaultCenter] postNotificationName:NSPortDidBecomeInvalidNotification object:p];
    check("port invalidation cleans up without removeFromRunLoop", p->rems == 1 && g_obs_live == 0);
    [p release];
    check("port deallocates cleanly", g_port_deallocs == 1);

    MockPort *pt = [[MockPort alloc] init];
    pt->throw_sched = 1;
    caught = 0;
    @try { [rl1 addPort:pt forMode:NSDefaultRunLoopMode]; } @catch (id e) { (void)e; caught = 1; }
    check("port schedule throw rolls back", caught && g_obs_live == 0 && [rl1->_info count] == 0 && [rl1->_ports countForObject:pt] == 0);
    g_obs_throw_on_add = 1;
    caught = 0;
    @try { [rl1 addPort:pt forMode:NSDefaultRunLoopMode]; } @catch (id e) { (void)e; caught = 1; }
    g_obs_throw_on_add = 0;
    check("port addObserver throw rolls back", caught && g_obs_live == 0 && [rl1->_info count] == 0 && [rl1->_ports countForObject:pt] == 0);
    [pt release];

    /* 12. Alias normalization across all mode-taking APIs. */
    NSRunLoopMode alias = (NSRunLoopMode)@"NSDefaultRunLoopMode";
    NSTimer *tm = [[NSTimer alloc] init];
    g_last_add_timer_mode = NULL;
    [rl1 addTimer:tm forMode:alias];
    check("addTimer normalizes alias", g_last_add_timer_mode == (CFStringRef)NSDefaultRunLoopMode);
    [tm release];
    MockPort *pa = [[MockPort alloc] init];
    g_last_port_sched_mode = nil; g_last_port_rem_mode = nil;
    [rl1 addPort:pa forMode:alias];
    [rl1 removePort:pa forMode:alias];
    check("add/removePort normalize alias", g_last_port_sched_mode == NSDefaultRunLoopMode && g_last_port_rem_mode == NSDefaultRunLoopMode);
    [pa release];
    g_last_run_in_mode_mode = NULL;
    [rl1 limitDateForMode:alias];
    check("limitDate normalizes alias", g_last_run_in_mode_mode == (CFStringRef)NSDefaultRunLoopMode);
    g_last_run_in_mode_mode = NULL;
    [rl1 acceptInputForMode:alias beforeDate:[NSDate distantFuture]];
    check("acceptInput normalizes alias", g_last_run_in_mode_mode == (CFStringRef)NSDefaultRunLoopMode);
    g_last_run_in_mode_mode = NULL;
    [rl1 runMode:alias beforeDate:[NSDate distantFuture]];
    check("runMode normalizes alias", g_last_run_in_mode_mode == (CFStringRef)NSDefaultRunLoopMode);

#if __BLOCKS__
    /* 13. mode == nil raises NSInvalidArgumentException across methods. */
    check("addTimer nil mode throws", caught_nil_mode(^{ [rl1 addTimer:nil forMode:nil]; }));
    check("addPort nil mode throws", caught_nil_mode(^{ [rl1 addPort:nil forMode:nil]; }));
    check("removePort nil mode throws", caught_nil_mode(^{ [rl1 removePort:nil forMode:nil]; }));
    check("limitDate nil mode throws", caught_nil_mode(^{ [rl1 limitDateForMode:nil]; }));
    check("acceptInput nil mode throws", caught_nil_mode(^{ [rl1 acceptInputForMode:nil beforeDate:nil]; }));
    check("runMode nil mode throws", caught_nil_mode(^{ [rl1 runMode:nil beforeDate:nil]; }));

    /* 14. performBlock / performInModes fast path, multi-mode alias, & nil/empty guards. */
    int pb0 = g_perform_block_calls;
    NSArray *ea = [NSArray array];
    NSArray *mb = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    [rl1 performInModes:ea block:^{}];
    [rl1 performInModes:mb block:nil];
    [ea release];
    [mb release];
    check("performInModes guards empty/nil", g_perform_block_calls == pb0);
    g_perform_block_was_string = 0;
    [rl1 performBlock:^{}];
    check("performBlock passes CFString directly", g_perform_block_was_string == 1 && g_perform_block_null == 0);
    NSMutableArray *noAlias = [[NSMutableArray alloc] initWithCapacity:2];
    [noAlias addObject:NSDefaultRunLoopMode]; [noAlias addObject:NSRunLoopCommonModes];
    int pa0 = g_array_allocs;
    [rl1 performInModes:noAlias block:^{}];
    check("performInModes multi-mode no alias zero-alloc", g_array_allocs == pa0 && g_rl1.lastBlockMode == (CFStringRef)noAlias);
    [noAlias release];
    NSMutableArray *withAlias = [[NSMutableArray alloc] initWithCapacity:2];
    [withAlias addObject:alias]; [withAlias addObject:NSRunLoopCommonModes];
    g_perform_block_first_is_default = 0;
    [rl1 performInModes:withAlias block:^{}];
    check("performInModes multi-mode normalizes alias", g_rl1.lastBlockMode != (CFStringRef)withAlias && g_perform_block_first_is_default == 1);
    [withAlias release];
#endif

    /* 15. NSRunLoop -dealloc invalidates leftover timers. */
    NSRunLoop *rlTmp = [NSRunLoop _new:&g_rl2];
    MockTarget *t5 = [[MockTarget alloc] init];
    NSArray *m5 = [NSArray arrayWithObject:NSDefaultRunLoopMode];
    [rlTmp performSelector:@selector(fire:) target:t5 argument:nil order:0 modes:m5];
    [t5 release]; [m5 release];
    [rlTmp release];
    check("NSRunLoop dealloc invalidates leftover timers", g_live_mallocs == 0 && g_live_timers == 0);

    printf("PASS=%d FAIL=%d live_mallocs=%d live_timers=%d obs_live=%d\n",
           g_pass, g_fail, g_live_mallocs, g_live_timers, g_obs_live);
    return g_fail != 0;
}
