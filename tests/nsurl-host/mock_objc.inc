// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

NSString * const NSInvalidArgumentException = @"NSInvalidArgumentException";
NSString * const NSMallocException = @"NSMallocException";
NSString * const NSURLIsDirectoryKey = @"NSURLIsDirectoryKey";

static void mock_die(const char *msg) {
    fprintf(stderr, "MOCK_ABORT: %s\n", msg);
    abort();
}

static id g_pool[4096];
static int g_pool_count = 0;
static int g_fail_marray_init = 0;
static int g_subclass_deallocs = 0;

static void mock_drain_pool(void) {
    while (g_pool_count > 0) {
        id obj = g_pool[--g_pool_count];
        [obj release];
    }
}

/* GNU libobjc.so.4 has no object_getClass; use direct isa read. */
Class object_getClass(id obj) {
    return obj ? ((NSObject *)obj)->isa : Nil;
}

static BOOL str_eq_c(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    const char *sa = [a UTF8String], *sb = [b UTF8String];
    return sa && sb && strcmp(sa, sb) == 0;
}

static NSUInteger fnv1a(const char *s) {
    NSUInteger h = 1469598103934665603ULL;
    if (!s) return h;
    while (*s) { h ^= (unsigned char)*s++; h *= 1099511628211ULL; }
    return h;
}

static NSString *fmt_vstring(NSString *fmt, va_list ap) {
    const char *f = fmt ? [fmt UTF8String] : "";
    size_t cap = 256, len = 0;
    char *buf = (char *)malloc(cap);
    for (const char *p = f; *p; p++) {
        if (*p == '%' && p[1]) {
            p++;
            const char *ins = "(null)";
            char tmp[64];
            if (*p == '@') {
                id obj = va_arg(ap, id);
                ins = obj ? [obj UTF8String] : "(null)";
            } else if (*p == 's') {
                const char *cs = va_arg(ap, const char *);
                ins = cs ? cs : "(null)";
            } else {
                tmp[0] = '%'; tmp[1] = *p; tmp[2] = '\0'; ins = tmp;
            }
            size_t n = strlen(ins);
            while (len + n + 1 > cap) { cap *= 2; buf = (char *)realloc(buf, cap); }
            memcpy(buf + len, ins, n);
            len += n;
        } else {
            if (len + 2 > cap) { cap *= 2; buf = (char *)realloc(buf, cap); }
            buf[len++] = *p;
        }
    }
    buf[len] = '\0';
    NSString *res = [NSString stringWithUTF8String:buf];
    free(buf);
    return res;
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
    if (g_pool_count >= 4096) mock_die("autorelease pool overflow");
    g_pool[g_pool_count++] = self;
    return self;
}
- (NSUInteger)retainCount { return (NSUInteger)_rc; }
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
- (BOOL)_isDeallocating { return NO; }
- (BOOL)_tryRetain { _rc++; return YES; }
- (id)copy { return [self copyWithZone:NULL]; }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
@end

static BOOL cstr_has_suffix(const char *s, const char *suf) {
    if (!s || !suf) return NO;
    size_t sl = strlen(s), tl = strlen(suf);
    return sl >= tl && strcmp(s + sl - tl, suf) == 0;
}

static NSString *cstr_append_comp(const char *a, const char *b) {
    if (!a || !*a) return [NSString stringWithUTF8String:b ? b : ""];
    if (!b || !*b) return [NSString stringWithUTF8String:a];
    if (a[strlen(a) - 1] == '/') return [NSString stringWithFormat:@"%s%s", a, b];
    return [NSString stringWithFormat:@"%@/%@", [NSString stringWithUTF8String:a], [NSString stringWithUTF8String:b]];
}

@implementation NSString
+ (id)stringWithUTF8String:(const char *)s { return [[[self alloc] initWithUTF8String:s] autorelease]; }
+ (id)stringWithFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); NSString *s = fmt_vstring(fmt, ap); va_end(ap); return s;
}
- (id)initWithUTF8String:(const char *)s {
    self = [super init];
    if (self && s) { _len = strlen(s); _buf = (char *)malloc(_len + 1); memcpy(_buf, s, _len + 1); }
    return self;
}
- (void)dealloc { free(_buf); [super dealloc]; }
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (BOOL)isAbsolutePath { return _buf && _buf[0] == '/'; }
- (BOOL)hasSuffix:(NSString *)suffix { return cstr_has_suffix(_buf, [suffix UTF8String]); }
- (NSString *)stringByStandardizingPath { return self; }
- (NSString *)stringByResolvingSymlinksInPath { return self; }
- (NSString *)stringByAppendingPathComponent:(NSString *)s { return cstr_append_comp(_buf, [s UTF8String]); }
- (NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc { (void)enc; return self; }
- (NSArray *)pathComponents { return nil; }
- (NSString *)lastPathComponent { return self; }
- (NSString *)pathExtension { return @""; }
- (NSString *)componentsJoinedByString:(NSString *)sep { (void)sep; return self; }
- (BOOL)isEqual:(id)other { return other ? str_eq_c(self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c(self, other) : NO; }
- (NSUInteger)hash { return fnv1a([self UTF8String]); }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [[NSString alloc] initWithUTF8String:[self UTF8String]]; }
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
- (BOOL)isAbsolutePath { return _bytes && _bytes[0] == '/'; }
- (BOOL)hasSuffix:(NSString *)suffix { return cstr_has_suffix(_bytes, [suffix UTF8String]); }
- (NSString *)stringByStandardizingPath { return (NSString *)self; }
- (NSString *)stringByResolvingSymlinksInPath { return (NSString *)self; }
- (NSString *)stringByAppendingPathComponent:(NSString *)s { return cstr_append_comp(_bytes, [s UTF8String]); }
- (NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc { (void)enc; return (NSString *)self; }
- (BOOL)isEqual:(id)other { return other ? str_eq_c((id)self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c((id)self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_bytes); }
@end

@implementation NSArray
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { if (idx >= _count) mock_die("NSArray OOB"); return _items[idx]; }
- (id)lastObject { return _count ? _items[_count - 1] : nil; }
- (NSUInteger)indexOfObject:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) {
        if (_items[i] == obj || [_items[i] isEqual:obj]) return i;
    }
    return NSNotFound;
}
- (NSString *)componentsJoinedByString:(NSString *)sep {
    size_t sl = sep ? strlen([sep UTF8String]) : 0, cap = 64, len = 0;
    char *buf = (char *)malloc(cap);
    buf[0] = '\0';
    for (NSUInteger i = 0; i < _count; i++) {
        const char *s = [_items[i] UTF8String];
        size_t n = strlen(s);
        while (len + sl + n + 1 > cap) { cap *= 2; buf = (char *)realloc(buf, cap); }
        if (i > 0 && sl) { memcpy(buf + len, [sep UTF8String], sl); len += sl; }
        memcpy(buf + len, s, n); len += n;
    }
    buf[len] = '\0';
    NSString *res = [NSString stringWithUTF8String:buf];
    free(buf);
    return res;
}
@end

@implementation NSMutableArray
- (id)initWithCapacity:(NSUInteger)cap {
    if (g_fail_marray_init) { g_fail_marray_init = 0; [self release]; return nil; }
    self = [super init];
    if (self) { _cap = cap ? cap : 4; _items = (id *)malloc(sizeof(id) * _cap); }
    return self;
}
- (void)addObject:(id)obj {
    if (_count >= _cap) { _cap = _cap ? _cap * 2 : 4; _items = (id *)realloc(_items, sizeof(id) * _cap); }
    _items[_count++] = [obj retain];
}
- (void)removeLastObject {
    if (!_count) mock_die("removeLastObject empty");
    [_items[--_count] release];
}
- (void)removeObjectAtIndex:(NSUInteger)idx {
    if (idx >= _count) mock_die("removeObjectAtIndex OOB");
    [_items[idx] release];
    _count--;
    for (NSUInteger i = idx; i < _count; i++) _items[i] = _items[i + 1];
}
@end

@implementation NSData
+ (id)dataWithBytesNoCopy:(void *)bytes length:(NSUInteger)len {
    NSData *d = [[NSData alloc] init]; d->_bytes = bytes; d->_len = len; d->_freeOnDealloc = 1; return [d autorelease];
}
+ (id)dataWithBytes:(const void *)bytes length:(NSUInteger)len {
    void *cp = len ? malloc(len) : NULL;
    if (len && bytes) memcpy(cp, bytes, len);
    return [self dataWithBytesNoCopy:cp length:len];
}
- (void)dealloc { if (_freeOnDealloc) free(_bytes); [super dealloc]; }
- (const void *)bytes { return _bytes; }
- (NSUInteger)length { return _len; }
@end

@implementation NSNumber
+ (id)numberWithBool:(BOOL)b { NSNumber *n = [[NSNumber alloc] init]; n->_val = b ? 1 : 0; return [n autorelease]; }
- (BOOL)boolValue { return _val != 0; }
@end

@implementation NSError
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt;
    NSException *e = [[NSException alloc] init];
    e->_name = [name copy];
    @throw [e autorelease];
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (NSString *)name { return _name; }
@end

static id g_coder_objs[16];
static int g_coder_obj_w = 0, g_coder_obj_r = 0;
static BOOL g_coder_bool = NO;

@implementation NSCoder
- (BOOL)allowsKeyedCoding { return NO; }
- (id)decodeObjectOfClass:(Class)cls forKey:(NSString *)key { (void)cls; (void)key; return nil; }
- (void)encodeObject:(id)obj forKey:(NSString *)key { (void)obj; (void)key; }
- (void)decodeValueOfObjCType:(const char *)type at:(void *)data {
    (void)type;
    *(BOOL *)data = g_coder_bool;
}
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)data {
    (void)type;
    g_coder_bool = *(const BOOL *)data;
}
- (id)decodeObject {
    if (g_coder_obj_r >= g_coder_obj_w) return nil;
    return g_coder_objs[g_coder_obj_r++];
}
- (void)encodeObject:(id)obj {
    if (g_coder_obj_w >= 16) mock_die("coder overflow");
    g_coder_objs[g_coder_obj_w++] = [obj retain];
}
@end

static void coder_reset(void) {
    for (int i = 0; i < g_coder_obj_w; i++) [g_coder_objs[i] release];
    g_coder_obj_w = 0; g_coder_obj_r = 0; g_coder_bool = NO;
}

@implementation NSFileManager
+ (id)defaultManager { static NSFileManager *fm = nil; if (!fm) fm = [[NSFileManager alloc] init]; return fm; }
- (BOOL)fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)isDir {
    (void)path;
    if (isDir) *isDir = NO;
    return NO;
}
@end

@implementation NSURL
- (BOOL)isFileReferenceURL { return NO; }
- (NSURL *)filePathURL { return self; }
- (BOOL)getResourceValue:(out id *)value forKey:(NSString *)key error:(out NSError **)error {
    (void)key; (void)error;
    if (value) *value = [NSNumber numberWithBool:NO];
    return YES;
}
@end
