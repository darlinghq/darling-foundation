// SPDX-License-Identifier: GPL-3.0-or-later
#include <stdarg.h>

static void mock_die(const char *msg) {
    fprintf(stderr, "MOCK_ABORT: %s\n", msg);
    abort();
}

static id g_pool[4096];
static int g_pool_cnt = 0;
int g_obj_live = 0;
static void mock_drain(void) {
    while (g_pool_cnt > 0) [g_pool[--g_pool_cnt] release];
}

int objc_sync_enter(id obj) { (void)obj; return 0; }
int objc_sync_exit(id obj) { (void)obj; return 0; }

#if __BLOCKS__
void *_NSConcreteGlobalBlock[32];
void *_NSConcreteStackBlock[32];
static int g_block_retains = 0;
static int g_block_releases = 0;
@interface MockBlock { Class isa; }
- (id)retain;
- (oneway void)release;
- (id)autorelease;
- (id)copy;
@end
@implementation MockBlock
- (id)retain { g_block_retains++; return self; }
- (oneway void)release { g_block_releases++; }
- (id)autorelease { return self; }
- (id)copy { return self; }
@end
static void init_mock_blocks(void) {
    Class c = objc_getClass("MockBlock");
    memcpy(_NSConcreteGlobalBlock, c, 16 * sizeof(void *));
    memcpy(_NSConcreteStackBlock, c, 16 * sizeof(void *));
}
void _Block_object_assign(void *dst, const void *src, int flags) { (void)dst; (void)src; (void)flags; }
void _Block_object_dispose(const void *obj, int flags) { (void)obj; (void)flags; }
#endif

@implementation NSData
- (NSUInteger)length { return 0; }
- (const void *)bytes { return NULL; }
- (BOOL)isNSData__ { return YES; }
@end

@implementation NSMutableData
@end

static int g_realloc_calls = 0;
static int g_fail_next_realloc = 0;
static int g_live_allocs = 0;
static int g_mmap_live = 0;
static int g_fail_mmap = 0;
static int g_memcpy_null_calls = 0;
static int g_memcmp_null_calls = 0;
static int g_madvise_bad_calls = 0;

typedef struct { void *ptr; size_t size; } AllocRec;
static AllocRec g_allocs[4096];
static int g_alloc_cnt = 0;
static AllocRec g_mmaps[256];
static int g_mmap_cnt = 0;

static void rec_add(void *p, size_t n) {
    if (!p) return;
    if (g_alloc_cnt >= 4096) mock_die("alloc table overflow");
    g_allocs[g_alloc_cnt++] = (AllocRec){ p, n };
    g_live_allocs++;
}
static size_t rec_find_and_del(void *p) {
    for (int i = 0; i < g_alloc_cnt; i++) {
        if (g_allocs[i].ptr == p) {
            size_t sz = g_allocs[i].size;
            g_allocs[i] = g_allocs[--g_alloc_cnt];
            g_live_allocs--;
            return sz;
        }
    }
    mock_die("unknown or double-freed pointer");
    return 0;
}

static void *wrap_malloc(size_t n) {
    void *p = malloc(n);
    if (p) {
        if (n > 0) memset(p, 0xAA, n);
        rec_add(p, n);
    }
    return p;
}
static void *wrap_calloc(size_t cnt, size_t sz) {
    void *p = calloc(cnt, sz);
    if (p) rec_add(p, cnt * sz);
    return p;
}
static void *wrap_realloc(void *oldp, size_t n) {
    g_realloc_calls++;
    if (g_fail_next_realloc > 0) {
        g_fail_next_realloc--;
        return NULL;
    }
    if (!oldp) return wrap_malloc(n);
    size_t oldn = rec_find_and_del(oldp);
    void *np = malloc(n);
    if (!np) {
        rec_add(oldp, oldn);
        return NULL;
    }
    size_t cp = oldn < n ? oldn : n;
    if (cp > 0) memcpy(np, oldp, cp);
    if (n > cp) memset((char *)np + cp, 0xBB, n - cp);
    if (oldn > 0) memset(oldp, 0xDD, oldn);
    free(oldp);
    rec_add(np, n);
    return np;
}
static void wrap_free(void *p) {
    if (!p) return;
    rec_find_and_del(p);
    free(p);
}
static void *wrap_mmap(void *addr, size_t len, int prot, int flags, int fd, off_t off) {
    if (g_fail_mmap) return MAP_FAILED;
    if ((flags & MAP_PRIVATE) == 0) mock_die("mmap missing MAP_PRIVATE");
    void *p = mmap(addr, len, prot, flags, fd, off);
    if (p != MAP_FAILED) {
        if (g_mmap_cnt >= 256) mock_die("mmap table overflow");
        g_mmaps[g_mmap_cnt++] = (AllocRec){ p, len };
        g_mmap_live++;
    }
    return p;
}
static int wrap_munmap(void *addr, size_t len) {
    if (!addr || addr == MAP_FAILED) mock_die("munmap invalid addr");
    int found = 0;
    for (int i = 0; i < g_mmap_cnt; i++) {
        if (g_mmaps[i].ptr == addr && g_mmaps[i].size == len) {
            g_mmaps[i] = g_mmaps[--g_mmap_cnt];
            found = 1;
            break;
        }
    }
    if (!found) mock_die("munmap untracked or mismatched length");
    g_mmap_live--;
    return munmap(addr, len);
}
static int wrap_madvise(void *addr, size_t len, int adv) {
    if (!addr || len == 0) { g_madvise_bad_calls++; mock_die("madvise(NULL or 0)"); }
    return madvise(addr, len, adv);
}
static void *wrap_memcpy(void *dst, const void *src, size_t n) {
    if (n > 0 && (!dst || !src)) { g_memcpy_null_calls++; mock_die("memcpy NULL"); }
    if (n == 0) { if (!dst || !src) g_memcpy_null_calls++; return dst; }
    uintptr_t d = (uintptr_t)dst, s = (uintptr_t)src;
    if (d < s + n && s < d + n) mock_die("memcpy overlapping buffers");
    return memcpy(dst, src, n);
}
static int wrap_memcmp(const void *s1, const void *s2, size_t n) {
    if (!s1 || !s2) { g_memcmp_null_calls++; mock_die("memcmp NULL"); }
    return memcmp(s1, s2, n);
}

id mock_allocate_object(Class cls, NSUInteger extra, NSZone *zone) {
    (void)zone;
    id o = class_createInstance(cls, extra);
    if (o) { ((NSObject *)o)->_rc = 1; g_obj_live++; }
    return o;
}

@implementation NSObject
+ (id)alloc { return [self allocWithZone:NULL]; }
+ (id)allocWithZone:(NSZone *)zone {
    return mock_allocate_object(self, 0, zone);
}
+ (id)new { return [[self alloc] init]; }
+ (id)self { return self; }
+ (Class)class { return self; }
- (id)self { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease {
    if (g_pool_cnt >= 4096) mock_die("pool overflow");
    g_pool[g_pool_cnt++] = self;
    return self;
}
- (NSUInteger)retainCount { return (NSUInteger)_rc; }
- (void)dealloc { g_obj_live--; object_dispose(self); }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    for (Class c = isa; c; c = class_getSuperclass(c)) if (c == cls) return YES;
    return NO;
}
- (BOOL)isEqual:(id)other { return self == other; }
- (BOOL)isNSData__ { return NO; }
- (id)copy { return [self copyWithZone:NULL]; }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
- (id)mutableCopy { return [self mutableCopyWithZone:NULL]; }
- (id)mutableCopyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
- (id)description { return @"<obj>"; }
@end

static BOOL mock_str_eq(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    const char *sa = [a UTF8String], *sb = [b UTF8String];
    return sa && sb && strcmp(sa, sb) == 0;
}

@implementation MockConstString
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls { return cls == [NSString class] || cls == [MockConstString class] || cls == [NSObject class]; }
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (id)copy { return self; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqual:(id)other { return mock_str_eq((id)self, other); }
- (BOOL)isEqualToString:(id)other { return mock_str_eq((id)self, other); }
- (id)dataUsingEncoding:(NSUInteger)enc {
    (void)enc;
    return [NSData dataWithBytes:_bytes length:_len];
}
@end

@implementation NSString
+ (id)stringWithFormat:(id)fmt, ... {
    (void)fmt;
    NSString *s = [[NSString alloc] init];
    s->_buf = strdup("<fmt>");
    s->_len = 5;
    return [s autorelease];
}
- (id)initWithBytesNoCopy:(void *)bytes length:(NSUInteger)len encoding:(NSUInteger)enc freeWhenDone:(BOOL)fwd {
    (void)enc;
    self = [super init];
    if (self) {
        _buf = (char *)malloc(len + 1);
        if (len > 0 && bytes) memcpy(_buf, bytes, len);
        _buf[len] = '\0';
        _len = len;
        if (fwd && bytes) wrap_free(bytes);
    }
    return self;
}
- (id)initWithData:(id)data encoding:(NSUInteger)enc {
    (void)enc;
    self = [super init];
    if (self && data) {
        NSUInteger n = [data length];
        _buf = (char *)malloc(n + 1);
        if (n > 0) memcpy(_buf, [data bytes], n);
        _buf[n] = '\0';
        _len = n;
    }
    return self;
}
- (void)dealloc { free(_buf); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (BOOL)isEqual:(id)other { return mock_str_eq(self, other); }
- (BOOL)isEqualToString:(id)other { return mock_str_eq(self, other); }
- (BOOL)hasSuffix:(id)suffix {
    if (!suffix) return NO;
    const char *s = [self UTF8String], *sf = [suffix UTF8String];
    size_t ls = strlen(s), lsf = strlen(sf);
    return lsf <= ls && strcmp(s + ls - lsf, sf) == 0;
}
- (id)dataUsingEncoding:(NSUInteger)enc {
    (void)enc;
    return [NSData dataWithBytes:[self UTF8String] length:_len];
}
@end

@implementation NSException
+ (id)exceptionWithName:(NSString *)name reason:(NSString *)reason userInfo:(id)info {
    (void)info;
    NSException *e = [[NSException alloc] init];
    e->_name = [name retain];
    e->_reason = [reason retain];
    return [e autorelease];
}
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    @throw [self exceptionWithName:name reason:fmt userInfo:nil];
}
- (void)dealloc { [_name release]; [_reason release]; [super dealloc]; }
- (NSString *)name { return _name; }
@end

@implementation NSError
+ (id)errorWithDomain:(id)d code:(NSInteger)c userInfo:(id)i { (void)d; (void)c; (void)i; return [[[self alloc] init] autorelease]; }
@end
@implementation NSDictionary
+ (id)dictionaryWithObjects:(id *)o forKeys:(id *)k count:(NSUInteger)c { (void)o; (void)k; (void)c; return [[[self alloc] init] autorelease]; }
@end
@implementation NSURL
+ (id)fileURLWithPath:(id)p { (void)p; return [[[self alloc] init] autorelease]; }
- (BOOL)isFileURL { return YES; }
- (id)path { return nil; }
@end
@implementation NSURLRequest - (id)initWithURL:(id)u { (void)u; return [super init]; } @end
@implementation NSHTTPURLResponse
+ (BOOL)isErrorStatusCode:(NSInteger)c { (void)c; return NO; }
+ (id)localizedStringForStatusCode:(NSInteger)c { (void)c; return @""; }
- (NSInteger)statusCode { return 200; }
@end
@implementation NSURLConnection
+ (id)sendSynchronousRequest:(id)r returningResponse:(id *)resp error:(NSError **)e { (void)r; (void)resp; (void)e; return nil; }
@end
@implementation NSCoder
- (BOOL)allowsKeyedCoding { return NO; }
- (BOOL)containsValueForKey:(id)k { (void)k; return NO; }
- (id)_decodePropertyListForKey:(id)k { (void)k; return nil; }
- (const void *)decodeBytesForKey:(id)k returnedLength:(NSUInteger *)l { (void)k; if (l) *l = 0; return NULL; }
- (id)decodeDataObject { return nil; }
- (void)_encodePropertyList:(id)o forKey:(id)k { (void)o; (void)k; }
- (void)encodeBytes:(const void *)b length:(NSUInteger)l forKey:(id)k { (void)b; (void)l; (void)k; }
- (void)encodeDataObject:(id)o { (void)o; }
@end
@implementation NSKeyedArchiver @end
@implementation NSKeyedUnarchiver @end
@implementation NSPortCoder @end
