#ifndef RUNLOOP_HOST_MOCK_CF_H
#define RUNLOOP_HOST_MOCK_CF_H

struct MockCFRunLoop {
    int id;
    NSRunLoop *nsrl;
    CFStringRef lastBlockMode;
};

static struct MockCFRunLoop g_rl1 = { 1, nil, NULL };
static struct MockCFRunLoop g_rl2 = { 2, nil, NULL };
static CFRunLoopRef g_current_rl = &g_rl1;
static CFRunLoopRef CFRunLoopGetCurrent(void) { return g_current_rl; }
static CFRunLoopRef CFRunLoopGetMain(void) { return &g_rl1; }
static CFTypeRef _CFRunLoopSet2(CFRunLoopRef rl, CFTypeRef (*provider)(CFRunLoopRef)) {
    if (rl->nsrl == nil) rl->nsrl = (NSRunLoop *)provider(rl);
    return (CFTypeRef)rl->nsrl;
}
static Boolean _CFRunLoopFinished(CFRunLoopRef rl, CFStringRef mode) { (void)rl; (void)mode; return g_mode_finished ? 1 : 0; }
static CFStringRef CFRunLoopCopyCurrentMode(CFRunLoopRef rl) { (void)rl; return NULL; }
static CFArrayRef CFRunLoopCopyAllModes(CFRunLoopRef rl) { (void)rl; return NULL; }
static void CFRunLoopStop(CFRunLoopRef rl) { (void)rl; }
static void CFRunLoopWakeUp(CFRunLoopRef rl) { (void)rl; g_wakeup_calls++; }
static void CFRunLoopAddTimer(CFRunLoopRef rl, CFRunLoopTimerRef t, CFStringRef mode) {
    g_add_timer_calls++;
    g_last_add_timer_mode = mode;
    if (t == NULL) { g_add_timer_null++; fprintf(stderr, "ABORT: NULL timer\n"); abort(); }
    ((MockCFTimer *)t)->addedRL = rl;
    g_last_add_timer_rl = rl->id;
}
static SInt32 CFRunLoopRunInMode(CFStringRef mode, CFTimeInterval secs, Boolean ret) {
    (void)ret;
    g_run_in_mode_calls++;
    g_last_run_in_mode_mode = mode;
    g_last_run_in_mode_timeout = secs;
    if (g_throw_in_run_in_mode)
        [NSException raise:@"MockRunExc" format:@"boom"];
    return g_mode_finished ? kCFRunLoopRunFinished : kCFRunLoopRunTimedOut;
}
static CFAbsoluteTime CFRunLoopGetNextTimerFireDate(CFRunLoopRef rl, CFStringRef mode) {
    (void)rl; (void)mode;
    return g_next_timer_fire_zero ? 0.0 : (g_now + 5.0);
}
static CFRunLoopTimerRef CFRunLoopTimerCreate(CFAllocatorRef a, CFAbsoluteTime f, CFTimeInterval i, unsigned long fl, CFIndex ord, CFRunLoopTimerCallBack cb, CFRunLoopTimerContext *ctx) {
    (void)a; (void)f; (void)i; (void)fl;
    g_timer_create_calls++;
    if (g_timer_create_fail) return NULL;
    MockCFTimer *obj = [[MockCFTimer alloc] init];
    obj->valid = 1; obj->cb = cb; obj->order = ord; obj->ctx = *ctx;
    if (obj->ctx.retain && obj->ctx.info) obj->ctx.retain(obj->ctx.info);
    g_last_timer_order = (int)(ord > INT_MAX ? INT_MAX : ord);
    g_live_timers++;
    return (CFRunLoopTimerRef)obj;
}
static void CFRunLoopTimerGetContext(CFRunLoopTimerRef t, CFRunLoopTimerContext *ctx) {
    if (ctx->version != 0) g_timer_ctx_version_bad++;
    *ctx = ((MockCFTimer *)t)->ctx;
}
static void CFRunLoopTimerInvalidate(CFRunLoopTimerRef t) {
    MockCFTimer *m = (MockCFTimer *)t;
    if (m && m->valid) {
        m->valid = 0;
        if (m->ctx.release && m->ctx.info) { m->ctx.release(m->ctx.info); m->ctx.info = NULL; }
    }
}
static CFTypeRef CFRetain(CFTypeRef p) {
    if (!p) return NULL;
    return (CFTypeRef)[(id)p retain];
}
static void CFRelease(CFTypeRef p) {
    if (!p) return;
    [(id)p release];
}
#if __BLOCKS__
static int g_perform_block_first_is_default = 0;
static void CFRunLoopPerformBlock(CFRunLoopRef rl, CFTypeRef mode, void (^blk)(void)) {
    g_perform_block_calls++;
    if (mode == NULL || blk == NULL) { g_perform_block_null++; fprintf(stderr, "ABORT: NULL mode/block\n"); abort(); }
    id m = (id)mode;
    g_perform_block_was_string = (((MockObjHeader *)m)->isa == objc_getClass("MockConstString"));
    g_perform_block_first_is_default = (!g_perform_block_was_string && [(NSArray *)m count] > 0 &&
                                        [(NSArray *)m objectAtIndex:0] == NSDefaultRunLoopMode);
    rl->lastBlockMode = (CFStringRef)mode;
}
#endif

#endif
