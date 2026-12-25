// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

static void mock_die(const char *msg) {
    fprintf(stderr, "MOCK_ABORT: %s\n", msg);
    abort();
}

static id g_pool[4096];
static int g_pool_count = 0;
static int g_live_strings = 0;
static int g_array_copies = 0;
static int g_strndup_calls = 0;
static int g_argv_calls = 0;
static int g_env_calls = 0;
static int g_gethostname_calls = 0;
static int g_uname_calls = 0;
static int g_sysctl_ncpu_calls = 0;
static int g_sysctl_availcpu_calls = 0;
static int g_timebase_calls = 0;
static int g_cf_live = 0;
static int g_fail_uuid = 0;
static int g_fail_uuid_str = 0;
static int g_full_hostname = 0;
static int g_bad_ncpu = 0;
static int g_bad_availcpu = 0;
static char **g_mock_argv = NULL;
static char **g_mock_env = NULL;
static int g_env_null_outer = 0;
static const char *g_mock_sysname = "Darwin";

static void mock_drain_pool(void) {
    while (g_pool_count > 0) {
        id obj = g_pool[--g_pool_count];
        [obj release];
    }
}

static BOOL is_valid_utf8(const unsigned char *s, size_t len) {
    for (size_t i = 0; i < len; i++) {
        if (s[i] >= 0x80) return NO;
    }
    return YES;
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

static NSString *last_component_c(const char *s) {
    if (!s) return @"";
    const char *sl = strrchr(s, '/');
    return [NSString stringWithUTF8String:sl ? sl + 1 : s];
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
@end

@implementation NSString
+ (id)stringWithUTF8String:(const char *)s {
    return [[[self alloc] initWithUTF8String:s] autorelease];
}
- (id)initWithUTF8String:(const char *)s {
    if (!s || !is_valid_utf8((const unsigned char *)s, strlen(s))) {
        [self release];
        return nil;
    }
    return [self initWithBytes:s length:strlen(s) encoding:NSUTF8StringEncoding];
}
- (id)initWithBytes:(const void *)bytes length:(NSUInteger)len encoding:(NSStringEncoding)enc {
    self = [super init];
    if (!self) return nil;
    if (enc == NSUTF8StringEncoding && !is_valid_utf8((const unsigned char *)bytes, len)) {
        [self release];
        return nil;
    }
    _buf = (char *)malloc(len + 1);
    if (len && bytes) memcpy(_buf, bytes, len);
    _buf[len] = '\0';
    _len = len;
    g_live_strings++;
    return self;
}
- (id)initWithCString:(const char *)s encoding:(NSStringEncoding)enc {
    if (!s) { [self release]; return nil; }
    return [self initWithBytes:s length:strlen(s) encoding:enc];
}
- (void)dealloc { free(_buf); g_live_strings--; [super dealloc]; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (NSString *)lastPathComponent { return last_component_c(_buf); }
- (BOOL)isEqual:(id)other { return other ? str_eq_c(self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c(self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_buf); }
- (NSInteger)integerValue { return _buf ? strtol(_buf, NULL, 10) : 0; }
- (NSArray *)componentsSeparatedByString:(NSString *)sep {
    (void)sep;
    return [[[NSArray alloc] init] autorelease];
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return [[NSString alloc] initWithBytes:_buf length:_len encoding:NSISOLatin1StringEncoding];
}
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
- (NSString *)lastPathComponent { return last_component_c(_bytes); }
- (BOOL)isEqual:(id)other { return other ? str_eq_c((id)self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c((id)self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_bytes); }
@end

@implementation NSArray
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { if (idx >= _count) mock_die("NSArray OOB"); return _items[idx]; }
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    g_array_copies++;
    NSArray *a = [[NSArray alloc] init];
    a->_count = _count;
    a->_items = _count ? (id *)malloc(sizeof(id) * _count) : NULL;
    for (NSUInteger i = 0; i < _count; i++) a->_items[i] = [_items[i] retain];
    return a;
}
@end

@implementation NSMutableArray
- (void)addObject:(id)obj {
    if (!obj) mock_die("NSMutableArray addObject:nil");
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 4; _items = (id *)realloc(_items, sizeof(id) * _cap); }
    _items[_count++] = [obj retain];
}
@end

@implementation NSDictionary
+ (id)dictionary { return [[[self alloc] init] autorelease]; }
- (id)initWithObjects:(NSArray *)objs forKeys:(NSArray *)keys {
    self = [super init];
    if (self) {
        NSUInteger n = [keys count];
        _count = n; _cap = n;
        if (n) {
            _keys = (id *)malloc(sizeof(id) * n);
            _vals = (id *)malloc(sizeof(id) * n);
            for (NSUInteger i = 0; i < n; i++) {
                _keys[i] = [[keys objectAtIndex:i] retain];
                _vals[i] = [[objs objectAtIndex:i] retain];
            }
        }
    }
    return self;
}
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
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSDictionary *d = [[NSDictionary alloc] init];
    d->_count = _count; d->_cap = _count;
    if (_count) {
        d->_keys = (id *)malloc(sizeof(id) * _count);
        d->_vals = (id *)malloc(sizeof(id) * _count);
        for (NSUInteger i = 0; i < _count; i++) {
            d->_keys[i] = [_keys[i] retain];
            d->_vals[i] = [_vals[i] retain];
        }
    }
    return d;
}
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
    _keys[_count] = [key retain];
    _vals[_count] = [obj retain];
    _count++;
}
@end

static int mock_gethostname(char *name, size_t len) {
    g_gethostname_calls++;
    if (g_full_hostname) {
        memset(name, 'a', len);
        return 0;
    }
    strncpy(name, "test-host", len);
    return 0;
}
static int mock_uname(struct utsname *n) {
    g_uname_calls++;
    memset(n, 0, sizeof(*n));
    strncpy(n->sysname, g_mock_sysname, sizeof(n->sysname) - 1);
    return 0;
}
static int mock_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    (void)newp; (void)newlen;
    if (strcmp(name, "hw.ncpu") == 0) {
        g_sysctl_ncpu_calls++;
        *(int *)oldp = g_bad_ncpu ? -2 : 8;
        *oldlenp = sizeof(int);
        return 0;
    }
    if (strcmp(name, "hw.availcpu") == 0) {
        g_sysctl_availcpu_calls++;
        *(int *)oldp = g_bad_availcpu ? 0 : 4;
        *oldlenp = sizeof(int);
        return 0;
    }
    return -1;
}
static int mock_mach_timebase_info(mach_timebase_info_data_t *info) {
    g_timebase_calls++;
    info->numer = 1; info->denom = 1;
    return KERN_SUCCESS;
}
static unsigned long long mock_mach_absolute_time(void) { return 1234567890ULL; }
static char ***mock_NSGetArgv(void) { g_argv_calls++; return &g_mock_argv; }
static char ***mock_NSGetEnviron(void) { g_env_calls++; return g_env_null_outer ? NULL : &g_mock_env; }
static char *mock_strndup(const char *s, size_t n) {
    g_strndup_calls++;
    size_t sl = strlen(s);
    if (sl < n) n = sl;
    char *p = (char *)malloc(n + 1);
    if (p) { memcpy(p, s, n); p[n] = '\0'; }
    return p;
}
static int g_dummy_uuid = 1;
static CFUUIDRef CFUUIDCreate(CFAllocatorRef alloc) {
    (void)alloc;
    if (g_fail_uuid) return NULL;
    g_cf_live++;
    return (CFUUIDRef)&g_dummy_uuid;
}
static CFStringRef CFUUIDCreateString(CFAllocatorRef alloc, CFUUIDRef uuid) {
    (void)alloc;
    if (!uuid) mock_die("CFUUIDCreateString(NULL)");
    if (g_fail_uuid_str) return NULL;
    g_cf_live++;
    return (CFStringRef)[@"11111111-2222-3333-4444-555555555555" retain];
}
static int CFStringGetCString(CFStringRef str, char *buf, long bufSize, unsigned long enc) {
    (void)enc;
    if (!str) mock_die("CFStringGetCString(NULL)");
    strncpy(buf, [(id)str UTF8String], (size_t)bufSize - 1);
    buf[bufSize - 1] = '\0';
    return 1;
}
static void CFRelease(CFTypeRef cf) {
    if (!cf) mock_die("CFRelease(NULL)");
    g_cf_live--;
    if (cf != &g_dummy_uuid) [(id)cf release];
}
static void *_CFCopySystemVersionDictionary(void) { return [[NSDictionary alloc] init]; }
