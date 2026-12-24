// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

NSString * const NSInvalidArgumentException = @"NSInvalidArgumentException";

static id g_pool[4096];
static int g_pool_count = 0;
static int g_mutex_live = 0;
static int g_cond_live = 0;
static int g_block_live = 0;
static int g_malloc_calls = 0;
static int g_malloc_live = 0;
static int g_dispatch_async_calls = 0;
static int g_dispatch_after_calls = 0;
static int g_usleep_calls = 0;
static int g_cfsort_calls = 0;
static int g_sort_func_calls = 0;
static int g_thread_dict_sets = 0;
static int g_op_deallocs = 0;
static int g_run_threads_inline = 1;

typedef struct { char kind[8]; char key[32]; } KVOEvent;
static KVOEvent g_kvo_log[64];
static int g_kvo_count = 0;

static void mock_die(const char *msg) { fprintf(stderr, "MOCK_ABORT: %s\n", msg); abort(); }
#if defined(__BLOCKS__)
static id mock_retain(id obj);
static void mock_release(id obj);
#else
static id mock_retain(id obj) { return [obj retain]; }
static void mock_release(id obj) { [obj release]; }
#endif

static void mock_reset_kvo(void) { g_kvo_count = 0; }
static int mock_count_kvo(const char *kind, const char *key) {
    int n = 0;
    for (int i = 0; i < g_kvo_count; i++)
        if (strcmp(g_kvo_log[i].kind, kind) == 0 && strcmp(g_kvo_log[i].key, key) == 0) n++;
    return n;
}

static void *mock_malloc(size_t sz) {
    g_malloc_calls++;
    void *p = (malloc)(sz);
    if (p) g_malloc_live++;
    return p;
}
static void mock_free(void *p) { if (p) { g_malloc_live--; (free)(p); } }
static int mock_mutex_init(pthread_mutex_t *m, const pthread_mutexattr_t *a) {
    g_mutex_live++;
    return (pthread_mutex_init)(m, a);
}
static int mock_mutex_destroy(pthread_mutex_t *m) {
    g_mutex_live--;
    return (pthread_mutex_destroy)(m);
}
static int mock_cond_init(pthread_cond_t *c, const pthread_condattr_t *a) {
    g_cond_live++;
    return (pthread_cond_init)(c, a);
}
static int mock_cond_destroy(pthread_cond_t *c) {
    g_cond_live--;
    return (pthread_cond_destroy)(c);
}
static struct { int is_fn; void *(*fn)(void *); void *arg; id target; SEL sel; id obj; } g_async_jobs[128];
static int g_async_head = 0, g_async_tail = 0;
static int mock_pthread_create(pthread_t *t, const pthread_attr_t *attr, void *(*fn)(void *), void *arg) {
    (void)attr;
    if (g_run_threads_inline) {
        if (t) memset(t, 0, sizeof(*t));
        if (g_async_tail >= 128) mock_die("async job queue overflow");
        g_async_jobs[g_async_tail].is_fn = 1;
        g_async_jobs[g_async_tail].fn = fn;
        g_async_jobs[g_async_tail].arg = arg;
        g_async_tail++;
        return 0;
    }
    return (pthread_create)(t, attr, fn, arg);
}
static int mock_usleep(useconds_t us) { (void)us; g_usleep_calls++; return 0; }
static int32_t OSAtomicIncrement32(volatile int32_t *val) { return __sync_add_and_fetch(val, 1); }

static struct { id obj; const void *key; id val; } g_assoc[128];
static int g_assoc_count = 0;
static id objc_getAssociatedObject(id obj, const void *key) {
    for (int i = 0; i < g_assoc_count; i++)
        if (g_assoc[i].obj == obj && g_assoc[i].key == key) return g_assoc[i].val;
    return nil;
}
static void objc_setAssociatedObject(id obj, const void *key, id val, int policy) {
    (void)policy;
    for (int i = 0; i < g_assoc_count; i++) {
        if (g_assoc[i].obj == obj && g_assoc[i].key == key) {
            id nv = mock_retain(val);
            mock_release(g_assoc[i].val);
            g_assoc[i].val = nv;
            return;
        }
    }
    if (g_assoc_count < 128) {
        g_assoc[g_assoc_count].obj = obj;
        g_assoc[g_assoc_count].key = key;
        g_assoc[g_assoc_count].val = mock_retain(val);
        g_assoc_count++;
    }
}

#if defined(__BLOCKS__)
extern void *_NSConcreteStackBlock[];
extern void *_NSConcreteGlobalBlock[];

struct MockBlockDesc { unsigned long reserved; unsigned long size; void (*copy)(void *, const void *); void (*dispose)(const void *); };
struct MockBlockLayout {
    void *isa;
    int flags;
    int reserved;
    void (*invoke)(void *, ...);
    struct MockBlockDesc *descriptor;
};

static id mock_block_copy_raw(const void *raw) {
    if (!raw) return NULL;
    const struct MockBlockLayout *b = (const struct MockBlockLayout *)raw;
    if (b->isa == _NSConcreteGlobalBlock) return (id)b;
    if (b->isa == _NSConcreteStackBlock) {
        size_t sz = b->descriptor ? b->descriptor->size : sizeof(struct MockBlockLayout);
        size_t alloc_sz = sz > sizeof(struct MockBlockLayout) ? sz : sizeof(struct MockBlockLayout);
        struct MockBlockLayout *cp = (struct MockBlockLayout *)(malloc)(alloc_sz);
        memcpy(cp, b, alloc_sz);
        cp->isa = (void *)0xDEAD0001;
        cp->reserved = 1;
        if ((b->flags & (1 << 25)) && b->descriptor && b->descriptor->copy)
            b->descriptor->copy(cp, b);
        g_block_live++;
        return (id)cp;
    }
    struct MockBlockLayout *hb = (struct MockBlockLayout *)b;
    if (hb->isa == (void *)0xDEAD0001) { hb->reserved++; }
    return (id)hb;
}
static void mock_block_release_raw(const void *raw) {
    if (!raw) return;
    struct MockBlockLayout *b = (struct MockBlockLayout *)raw;
    if (b->isa == (void *)0xDEAD0001) {
        if (--b->reserved <= 0) {
            if ((b->flags & (1 << 25)) && b->descriptor && b->descriptor->dispose)
                b->descriptor->dispose(b);
            g_block_live--;
            (free)(b);
        }
    }
}
void _Block_object_assign(void *dst, const void *obj, const int flags) {
    int kind = flags & 0x7f;
    if (kind == 7) { *(const void **)dst = mock_block_copy_raw(obj); }
    else if (kind == 3) { *(id *)dst = mock_retain((id)obj); }
    else { *(const void **)dst = obj; }
}
void _Block_object_dispose(const void *obj, const int flags) {
    int kind = flags & 0x7f;
    if (kind == 7) { mock_block_release_raw(obj); }
    else if (kind == 3) { mock_release((id)obj); }
}
static int mock_is_block(id obj) {
    if (!obj) return 0;
    void *isa = *(void **)obj;
    return isa == _NSConcreteStackBlock || isa == _NSConcreteGlobalBlock || isa == (void *)0xDEAD0001;
}
static id mock_retain(id obj) {
    if (mock_is_block(obj)) return mock_block_copy_raw(obj);
    return [obj retain];
}
static void mock_release(id obj) {
    if (mock_is_block(obj)) { mock_block_release_raw(obj); return; }
    [obj release];
}
static void mock_drain_pool(void) { while (g_pool_count > 0) mock_release(g_pool[--g_pool_count]); }
static id Block_copy(const void *b) { return mock_block_copy_raw(b); }
static void Block_release(const void *b) { mock_block_release_raw(b); }

struct MockDispatchQueue { int rc; int isMain; };
static struct MockDispatchQueue g_global_q = { 1, 0 };
static struct MockDispatchQueue g_main_q = { 1, 1 };
static dispatch_block_t g_queued_blocks[128];
static int g_queued_head = 0, g_queued_tail = 0;

static dispatch_queue_t dispatch_get_global_queue(long prio, unsigned long flags) { (void)prio; (void)flags; return &g_global_q; }
static dispatch_queue_t dispatch_get_main_queue(void) { return &g_main_q; }
static dispatch_queue_t dispatch_queue_create(const char *label, const void *attr) {
    (void)label; (void)attr;
    struct MockDispatchQueue *q = (struct MockDispatchQueue *)(malloc)(sizeof(*q));
    q->rc = 1; q->isMain = 0; return q;
}
static void dispatch_retain(dispatch_queue_t q) { if (q && q != &g_global_q && q != &g_main_q) q->rc++; }
static void dispatch_release(dispatch_queue_t q) {
    if (q && q != &g_global_q && q != &g_main_q && --q->rc <= 0) (free)(q);
}
static dispatch_time_t dispatch_time(dispatch_time_t when, int64_t delta) { return when + (uint64_t)delta; }
static void dispatch_async(dispatch_queue_t q, dispatch_block_t block) {
    (void)q;
    g_dispatch_async_calls++;
    if (g_queued_tail >= 128) mock_die("dispatch queue overflow");
    g_queued_blocks[g_queued_tail++] = (dispatch_block_t)mock_block_copy_raw((const void *)block);
}
static void dispatch_after(dispatch_time_t when, dispatch_queue_t q, dispatch_block_t block) {
    (void)when; (void)q;
    g_dispatch_after_calls++;
    if (g_queued_tail >= 128) mock_die("dispatch queue overflow");
    g_queued_blocks[g_queued_tail++] = (dispatch_block_t)mock_block_copy_raw((const void *)block);
}
static void mock_drain_dispatch(void) {
    while (g_queued_head < g_queued_tail) {
        dispatch_block_t b = g_queued_blocks[g_queued_head++];
        b();
        mock_block_release_raw((const void *)b);
    }
    g_queued_head = g_queued_tail = 0;
}
static void CFSortIndexes(CFIndex *indexes, CFIndex count, int opts, CFComparisonResult (^cmp)(CFIndex, CFIndex)) {
    (void)opts;
    g_cfsort_calls++;
    for (CFIndex i = 0; i < count; i++) indexes[i] = i;
    for (CFIndex i = 0; i < count; i++) {
        for (CFIndex j = i + 1; j < count; j++) {
            if (cmp(indexes[i], indexes[j]) > 0) {
                CFIndex t = indexes[i]; indexes[i] = indexes[j]; indexes[j] = t;
            }
        }
    }
}
#else
static void mock_drain_dispatch(void) {
    while (g_async_head < g_async_tail) {
        int idx = g_async_head++;
        if (g_async_jobs[idx].is_fn) {
            g_async_jobs[idx].fn(g_async_jobs[idx].arg);
        } else {
            id t = g_async_jobs[idx].target;
            SEL s = g_async_jobs[idx].sel;
            id o = g_async_jobs[idx].obj;
            void (*m)(id, SEL, id) = (void (*)(id, SEL, id))objc_msg_lookup(t, s);
            if (m) m(t, s, o);
        }
    }
    g_async_head = g_async_tail = 0;
}
static void mock_drain_pool(void) { while (g_pool_count > 0) [g_pool[--g_pool_count] release]; }
#endif
