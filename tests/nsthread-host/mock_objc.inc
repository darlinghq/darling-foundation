// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

NSString * const NSInvalidArgumentException = @"NSInvalidArgumentException";
NSString * const NSInternalInconsistencyException = @"NSInternalInconsistencyException";
CFStringRef kCFRunLoopCommonModes = (CFStringRef)@"kCFRunLoopCommonModes";

static void mock_die(const char *msg) { fprintf(stderr, "MOCK_ABORT: %s\n", msg); abort(); }

static id g_pool[4096];
static int g_pool_count = 0;
static int g_array_allocs = 0;
static int g_marray_live = 0;
static int g_cf_live = 0;
static int g_nanosleep_calls = 0;
static int g_nanosleep_eintr = 0;
static time_t g_last_req_sec = 0;
static int g_pthread_detachstate = -1;
static int g_bt_count = 2;
static int g_bt_null_syms = 0;
static int g_prio_min = 0, g_prio_max = 10, g_last_set_prio = -1;
static int g_pthread_create_saw_attr = 0;
static int g_pthread_create_fail = 0;
static int g_will_mt_posts = 0;
static id g_last_exit_object = nil;
static int g_rl_null = 0, g_src_null = 0;
static int g_last_src_signalled = 0;
static char g_last_thread_name[64];
static int g_getname_fail = 0;
static int g_shared_live = 0;
static id g_shared_cls = nil;

static void mock_drain_pool(void) {
    while (g_pool_count > 0) [g_pool[--g_pool_count] release];
}

static BOOL str_eq_c(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    return strcmp([a UTF8String], [b UTF8String]) == 0;
}

static NSUInteger fnv1a(const char *s) {
    NSUInteger h = 1469598103934665603ULL;
    if (!s) return h;
    while (*s) { h ^= (unsigned char)*s++; h *= 1099511628211ULL; }
    return h;
}

@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)zone {
    (void)zone;
    id o = class_createInstance(self, 0);
    if (o) ((NSObject *)o)->_rc = 1;
    return o;
}
+ (id)new { return [[self alloc] init]; }
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease {
    if (g_pool_count >= 4096) mock_die("pool overflow");
    g_pool[g_pool_count++] = self;
    return self;
}
- (void)dealloc { object_dispose(self); }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    for (Class c = isa; c; c = class_getSuperclass(c)) {
        if (c == cls) return YES;
    }
    return NO;
}
- (BOOL)isEqual:(id)other { return self == other; }
- (NSUInteger)hash { return (NSUInteger)(uintptr_t)self; }
- (id)copy { return [self copyWithZone:NULL]; }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
- (id)performSelector:(SEL)aSelector withObject:(id)arg {
    (void)aSelector; (void)arg; return nil;
}
@end

@implementation NSString
+ (id)stringWithUTF8String:(const char *)s { return [[[self alloc] initWithUTF8String:s] autorelease]; }
+ (id)stringWithFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    const char *f = fmt ? [fmt UTF8String] : "";
    char buf[256];
    if (strcmp(f, "%s") == 0) {
        const char *s = va_arg(ap, const char *);
        snprintf(buf, sizeof(buf), "%s", s ? s : "(null)");
    } else {
        snprintf(buf, sizeof(buf), "%s", f);
    }
    va_end(ap);
    return [NSString stringWithUTF8String:buf];
}
- (id)initWithUTF8String:(const char *)s {
    self = [super init];
    if (self && s) {
        _len = strlen(s);
        _buf = (char *)malloc(_len + 1);
        memcpy(_buf, s, _len + 1);
    }
    return self;
}
- (void)dealloc { free(_buf); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (BOOL)isEqual:(id)other { return other ? str_eq_c(self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c(self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_buf); }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [[NSString alloc] initWithUTF8String:[self UTF8String]]; }
@end

@implementation NSMutableString
- (void)setString:(NSString *)s {
    const char *cs = s ? [s UTF8String] : "";
    NSUInteger n = strlen(cs);
    char *nb = (char *)malloc(n + 1);
    memcpy(nb, cs, n + 1);
    free(_buf); _buf = nb; _len = n;
}
@end

@implementation MockConstString
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == [MockConstString class] || cls == [NSObject class]; }
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (id)copy { return self; }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return self; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqual:(id)other { return other ? str_eq_c((id)self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c((id)self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_bytes); }
@end

@implementation NSArray
+ (id)array { g_array_allocs++; return [[[self alloc] init] autorelease]; }
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt {
    g_array_allocs++;
    return [[[self alloc] initWithObjects:objs count:cnt] autorelease];
}
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt {
    self = [super init];
    if (self) {
        _count = cnt;
        _items = cnt ? (id *)malloc(sizeof(id) * cnt) : NULL;
        for (NSUInteger i = 0; i < cnt; i++) _items[i] = [objs[i] retain];
    }
    return self;
}
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { if (idx >= _count) mock_die("NSArray OOB"); return _items[idx]; }
- (id)lastObject { return _count ? _items[_count - 1] : nil; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id *)buf count:(NSUInteger)len {
    (void)state; (void)buf; (void)len; return 0;
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    /* Immutable NSArray copy returns self retained, matching CFArrayCreateCopy. */
    return [self retain];
}
@end

@implementation NSMutableArray
+ (id)array { return [[[self alloc] init] autorelease]; }
- (id)init { self = [super init]; if (self) g_marray_live++; return self; }
- (void)dealloc { g_marray_live--; [super dealloc]; }
- (void)addObject:(id)obj {
    if (!obj) mock_die("NSMutableArray addObject:nil");
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 4; _items = (id *)realloc(_items, sizeof(id) * _cap); }
    _items[_count++] = [obj retain];
}
- (void)removeObject:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) {
        if (_items[i] == obj) {
            [_items[i] release]; _count--;
            for (NSUInteger j = i; j < _count; j++) _items[j] = _items[j + 1];
            return;
        }
    }
}
@end

@implementation NSDictionary
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) { [_keys[i] release]; [_vals[i] release]; }
    free(_keys); free(_vals); [super dealloc];
}
- (id)objectForKey:(id)key {
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) return _vals[i];
    }
    return nil;
}
- (NSUInteger)count { return _count; }
@end

@implementation NSMutableDictionary
- (void)setObject:(id)obj forKey:(id)key {
    if (!key || !obj) mock_die("dict nil key/obj");
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) { id old = _vals[i]; _vals[i] = [obj retain]; [old release]; return; }
    }
    if (_count >= _cap) {
        _cap = _cap ? _cap * 2 : 8;
        _keys = (id *)realloc(_keys, sizeof(id) * _cap);
        _vals = (id *)realloc(_vals, sizeof(id) * _cap);
    }
    _keys[_count] = [key retain]; _vals[_count] = [obj retain]; _count++;
}
- (void)removeObjectForKey:(id)key {
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) {
            [_keys[i] release]; [_vals[i] release]; _count--;
            _keys[i] = _keys[_count]; _vals[i] = _vals[_count]; return;
        }
    }
}
@end

@implementation NSDate
- (NSTimeInterval)timeIntervalSinceNow { return 0.0; }
@end

@implementation NSLock
- (id)init { self = [super init]; if (self) pthread_mutex_init(&_m, NULL); return self; }
- (void)dealloc { pthread_mutex_destroy(&_m); [super dealloc]; }
- (void)lock { pthread_mutex_lock(&_m); }
- (void)unlock { pthread_mutex_unlock(&_m); }
@end

@implementation NSCondition
- (void)lock {}
- (void)unlock {}
- (void)wait { g_last_src_signalled = -1; }
- (void)signal { _signalled = 1; g_last_src_signalled = 1; }
@end

@implementation NSNotificationCenter
+ (id)defaultCenter { static NSNotificationCenter *nc = nil; if (!nc) nc = [[NSNotificationCenter alloc] init]; return nc; }
- (void)postNotificationName:(NSString *)name object:(id)obj userInfo:(NSDictionary *)info {
    (void)info;
    if ([name isEqualToString:@"NSWillBecomeMultiThreadedNotification"]) g_will_mt_posts++;
    if ([name isEqualToString:@"NSThreadWillExitNotification"]) g_last_exit_object = obj;
}
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt; NSException *e = [[NSException alloc] init]; e->_name = [name copy]; @throw [e autorelease];
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (NSString *)name { return _name; }
@end

static int g_dummy_rl = 1, g_dummy_src = 1;
static CFNumberRef CFNumberCreate(CFAllocatorRef alloc, int type, const void *val) {
    (void)alloc; (void)type; (void)val; g_cf_live++; return (CFNumberRef)[@"addr" retain];
}
static void CFRelease(CFTypeRef cf) {
    if (!cf) mock_die("CFRelease(NULL)");
    g_cf_live--;
    if (cf != &g_dummy_src && cf != &g_dummy_rl) [(id)cf release];
}
static CFRunLoopRef _CFRunLoopGet0(pthread_t t) { (void)t; return g_rl_null ? NULL : (CFRunLoopRef)&g_dummy_rl; }
static CFRunLoopRef CFRunLoopGetCurrent(void) { return (CFRunLoopRef)&g_dummy_rl; }
static CFRunLoopSourceRef CFRunLoopSourceCreate(CFAllocatorRef alloc, long order, CFRunLoopSourceContext *ctx) {
    (void)alloc; (void)order; (void)ctx;
    if (g_src_null) return NULL;
    g_cf_live++; return (CFRunLoopSourceRef)&g_dummy_src;
}
static void CFRunLoopAddSource(CFRunLoopRef rl, CFRunLoopSourceRef src, CFStringRef mode) { (void)rl; (void)src; (void)mode; }
static void CFRunLoopRemoveSource(CFRunLoopRef rl, CFRunLoopSourceRef src, CFStringRef mode) { (void)rl; (void)src; (void)mode; }
static void CFRunLoopSourceSignal(CFRunLoopSourceRef src) { (void)src; }
static void CFRunLoopWakeUp(CFRunLoopRef rl) { (void)rl; }
static Class NSClassFromString(NSString *name) {
    if (name && [name isEqualToString:@"MockSharedObj"]) return [g_shared_cls class];
    return Nil;
}
static int mock_backtrace(void **buf, int sz) {
    int n = g_bt_count < sz ? g_bt_count : sz;
    for (int i = 0; i < n; i++) buf[i] = (void *)(uintptr_t)(0x1000 + i);
    return n;
}
static char **mock_backtrace_symbols(void *const *buf, int sz) {
    (void)buf;
    if (g_bt_null_syms) return NULL;
    char **s = (char **)calloc((size_t)sz, sizeof(char *));
    for (int i = 0; i < sz; i++) s[i] = (char *)"frame";
    return s;
}
static int mock_nanosleep(const struct timespec *req, struct timespec *rem) {
    if (req) g_last_req_sec = req->tv_sec;
    g_nanosleep_calls++;
    if (g_nanosleep_eintr) {
        g_nanosleep_eintr = 0;
        if (rem) { rem->tv_sec = 0; rem->tv_nsec = 100; }
        errno = EINTR;
        return -1;
    }
    return 0;
}
static int mock_usleep(useconds_t usec) { (void)usec; return 0; }
static int mock_pthread_getschedparam(pthread_t t, int *pol, struct sched_param *sp) {
    (void)t; *pol = SCHED_FIFO; sp->sched_priority = g_prio_min; return 0;
}
static int mock_pthread_setschedparam(pthread_t t, int pol, const struct sched_param *sp) {
    (void)t; (void)pol; g_last_set_prio = sp->sched_priority; return 0;
}
static int mock_sched_get_priority_min(int pol) { (void)pol; return g_prio_min; }
static int mock_sched_get_priority_max(int pol) { (void)pol; return g_prio_max; }
static int mock_pthread_setname_np(const char *name) {
    if (!name) mock_die("pthread_setname_np(NULL)");
    strncpy(g_last_thread_name, name, sizeof(g_last_thread_name) - 1);
    g_last_thread_name[sizeof(g_last_thread_name) - 1] = '\0';
    return 0;
}
static int mock_pthread_getname_np(pthread_t t, char *buf, size_t len) {
    (void)t;
    if (g_getname_fail) return ERANGE;
    strncpy(buf, g_last_thread_name, len - 1); buf[len - 1] = '\0';
    return 0;
}
static void mock_msgSend(id self, SEL sel, id arg) {
    (void)[self performSelector:sel withObject:arg];
}

static int mock_pthread_create(pthread_t *t, const pthread_attr_t *attr, void *(*fn)(void *), void *arg) {
    (void)t;
    g_pthread_create_saw_attr = (attr != NULL);
    if (attr) pthread_attr_getdetachstate(attr, &g_pthread_detachstate);
    if (g_pthread_create_fail) return EAGAIN;
    fn(arg);
    return 0;
}
