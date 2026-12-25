// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

NSString * const NSCocoaErrorDomain = @"NSCocoaErrorDomain";
NSString * const NSLocalizedDescriptionKey = @"NSLocalizedDescriptionKey";
NSString * const NSRangeException = @"NSRangeException";
NSString * const NSInvalidArgumentException = @"NSInvalidArgumentException";

static void mock_die(const char *msg) {
    fprintf(stderr, "MOCK_ABORT: %s\n", msg);
    abort();
}

static id g_autorelease_pool[4096];
static int g_pool_count = 0;
static int g_fail_next_dict_alloc = 0;
static int g_fail_next_dict_mcopy = 0;
static int g_fail_next_nf_alloc = 0;
static int g_array_alloc_calls = 0;
static int g_nf_alloc_calls = 0;

static void mock_drain_pool(void) {
    while (g_pool_count > 0) {
        id obj = g_autorelease_pool[--g_pool_count];
        [obj release];
    }
}

static BOOL str_eq_c(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    if (![a isKindOfClass:[NSString class]] || ![b isKindOfClass:[NSString class]]) return NO;
    const char *sa = [a UTF8String];
    const char *sb = [b UTF8String];
    return sa && sb && strcmp(sa, sb) == 0;
}

static NSUInteger fnv1a(const char *s) {
    NSUInteger h = 1469598103934665603ULL;
    if (!s) return h;
    while (*s) {
        h ^= (unsigned char)*s++;
        h *= 1099511628211ULL;
    }
    return h;
}

static NSString *fmt_vstring(NSString *fmt, va_list ap) {
    const char *f = fmt ? [fmt UTF8String] : "";
    size_t cap = 256, len = 0;
    char *buf = (char *)malloc(cap);
    for (const char *p = f; *p; p++) {
        if (*p == '%' && p[1]) {
            p++;
            const char *ins = "";
            char tmp[64];
            if (*p == '@') {
                id obj = va_arg(ap, id);
                ins = obj ? [obj UTF8String] : "(null)";
            } else if (*p == 'C') {
                int ch = va_arg(ap, int);
                tmp[0] = (char)ch; tmp[1] = '\0'; ins = tmp;
            } else if (*p == 'l' && p[1] == 'u') {
                p++;
                snprintf(tmp, sizeof(tmp), "%lu", va_arg(ap, unsigned long));
                ins = tmp;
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
    if (self == [NSMutableDictionary class] && g_fail_next_dict_alloc) {
        g_fail_next_dict_alloc = 0;
        return nil;
    }
    if (self == [NSNumberFormatter class]) {
        g_nf_alloc_calls++;
        if (g_fail_next_nf_alloc) {
            g_fail_next_nf_alloc = 0;
            return nil;
        }
    }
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
    g_autorelease_pool[g_pool_count++] = self;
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
- (id)mutableCopy { return [self mutableCopyWithZone:NULL]; }
- (id)mutableCopyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
@end

static NSString *substr_c(const char *s, NSRange r) {
    size_t len = s ? strlen(s) : 0;
    if (r.location > len || r.length > len - r.location) mock_die("substring OOB");
    char *b = (char *)malloc(r.length + 1);
    if (r.length) memcpy(b, s + r.location, r.length);
    b[r.length] = '\0';
    NSString *res = [NSString stringWithUTF8String:b];
    free(b);
    return res;
}

@implementation NSString
+ (id)string { return [NSString stringWithUTF8String:""]; }
+ (id)stringWithUTF8String:(const char *)s { return [[[self alloc] initWithUTF8String:s] autorelease]; }
+ (id)stringWithFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); NSString *s = fmt_vstring(fmt, ap); va_end(ap); return s;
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
- (unichar)characterAtIndex:(NSUInteger)idx {
    if (idx >= _len) mock_die("string charAt OOB");
    return (unsigned char)_buf[idx];
}
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (NSString *)substringFromIndex:(NSUInteger)from {
    if (from > _len) mock_die("substringFrom OOB");
    return substr_c(_buf ? _buf : "", NSMakeRange(from, _len - from));
}
- (NSString *)substringWithRange:(NSRange)r { return substr_c(_buf ? _buf : "", r); }
- (NSString *)stringByAppendingString:(NSString *)s {
    return [NSString stringWithFormat:@"%@%@", self, s ? s : @""];
}
- (NSRange)rangeOfString:(NSString *)s {
    const char *needle = s ? [s UTF8String] : "";
    const char *p = strstr(_buf ? _buf : "", needle);
    return p ? NSMakeRange((NSUInteger)(p - (_buf ? _buf : "")), strlen(needle)) : NSMakeRange(NSNotFound, 0);
}
- (BOOL)isEqual:(id)other { return other ? str_eq_c(self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c(self, other) : NO; }
- (NSUInteger)hash { return fnv1a([self UTF8String]); }
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [[NSString alloc] initWithUTF8String:[self UTF8String]]; }
- (id)mutableCopyWithZone:(NSZone *)zone { (void)zone; return [[NSMutableString alloc] initWithUTF8String:[self UTF8String]]; }
@end

@implementation NSMutableString
- (void)setString:(NSString *)s {
    const char *cs = s ? [s UTF8String] : "";
    NSUInteger n = strlen(cs);
    char *nb = (char *)malloc(n + 1);
    memcpy(nb, cs, n + 1);
    free(_buf); _buf = nb; _len = n;
}
- (void)appendString:(NSString *)s {
    if (!s) return;
    const char *cs = [s UTF8String];
    NSUInteger n = strlen(cs);
    _buf = (char *)realloc(_buf, _len + n + 1);
    memcpy(_buf + _len, cs, n + 1);
    _len += n;
}
- (void)appendFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); NSString *s = fmt_vstring(fmt, ap); va_end(ap);
    [self appendString:s];
}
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
- (unichar)characterAtIndex:(NSUInteger)idx {
    if (idx >= _len) mock_die("const string charAt OOB");
    return (unsigned char)_bytes[idx];
}
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (NSString *)substringFromIndex:(NSUInteger)from {
    if (from > _len) mock_die("const substringFrom OOB");
    return substr_c(_bytes ? _bytes : "", NSMakeRange(from, _len - from));
}
- (NSString *)substringWithRange:(NSRange)r { return substr_c(_bytes ? _bytes : "", r); }
- (NSString *)stringByAppendingString:(NSString *)s { return [NSString stringWithFormat:@"%@%@", self, s ? s : @""]; }
- (NSRange)rangeOfString:(NSString *)s {
    const char *needle = s ? [s UTF8String] : "";
    const char *p = strstr(_bytes ? _bytes : "", needle);
    return p ? NSMakeRange((NSUInteger)(p - (_bytes ? _bytes : "")), strlen(needle)) : NSMakeRange(NSNotFound, 0);
}
- (BOOL)isEqual:(id)other { return other ? str_eq_c((id)self, other) : NO; }
- (BOOL)isEqualToString:(NSString *)other { return other ? str_eq_c((id)self, other) : NO; }
- (NSUInteger)hash { return fnv1a(_bytes); }
@end

@implementation NSNumber
+ (NSNumber *)numberWithBool:(BOOL)b { NSNumber *n = [[NSNumber alloc] init]; n->_uval = b ? 1 : 0; n->_isBool = 1; return [n autorelease]; }
+ (NSNumber *)numberWithInt:(int)v { NSNumber *n = [[NSNumber alloc] init]; n->_uval = (NSUInteger)(NSInteger)v; return [n autorelease]; }
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)v { NSNumber *n = [[NSNumber alloc] init]; n->_uval = v; return [n autorelease]; }
+ (NSNumber *)numberWithInteger:(NSInteger)v { NSNumber *n = [[NSNumber alloc] init]; n->_uval = (NSUInteger)v; return [n autorelease]; }
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v { NSNumber *n = [[NSNumber alloc] init]; n->_uval = v; return [n autorelease]; }
+ (NSNumber *)numberWithDouble:(double)v { NSNumber *n = [[NSNumber alloc] init]; n->_dval = v; n->_isDouble = 1; return [n autorelease]; }
- (BOOL)boolValue { return _isDouble ? (_dval != 0.0) : (_uval != 0); }
- (int)intValue { return _isDouble ? (int)_dval : (int)(NSInteger)_uval; }
- (unsigned int)unsignedIntValue { return _isDouble ? (unsigned int)_dval : (unsigned int)_uval; }
- (NSInteger)integerValue { return _isDouble ? (NSInteger)_dval : (NSInteger)_uval; }
- (NSUInteger)unsignedIntegerValue { return _isDouble ? (NSUInteger)_dval : _uval; }
- (double)doubleValue { return _isDouble ? _dval : (double)(NSInteger)_uval; }
- (NSDecimal)decimalValue { NSDecimal d = {0}; return d; }
- (NSComparisonResult)compare:(NSNumber *)other {
    double a = [self doubleValue], b = other ? [other doubleValue] : 0.0;
    return a < b ? NSOrderedAscending : (a > b ? NSOrderedDescending : NSOrderedSame);
}
- (BOOL)isEqual:(id)other {
    if (!other || ![other isKindOfClass:[NSNumber class]]) return NO;
    return [self doubleValue] == [other doubleValue] && _uval == ((NSNumber *)other)->_uval;
}
- (id)copyWithZone:(NSZone *)zone { (void)zone; return [self retain]; }
@end

@implementation MockMutableNumber
- (void)setUnsignedIntegerValue:(NSUInteger)v { _uval = v; _isDouble = 0; }
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSNumber *n = [[NSNumber alloc] init];
    n->_uval = _uval; n->_dval = _dval; n->_isDouble = _isDouble; n->_isBool = _isBool;
    return n;
}
@end

@implementation NSDecimalNumber
+ (id)decimalNumberWithDecimal:(NSDecimal)d { (void)d; return [NSNumber numberWithInt:0]; }
@end

@implementation NSArray
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt {
    g_array_alloc_calls++;
    NSArray *a = [[self alloc] init];
    a->_count = cnt;
    a->_items = cnt ? (id *)malloc(sizeof(id) * cnt) : NULL;
    for (NSUInteger i = 0; i < cnt; i++) a->_items[i] = [objs[i] retain];
    return [a autorelease];
}
- (void)dealloc { for (NSUInteger i = 0; i < _count; i++) [_items[i] release]; free(_items); [super dealloc]; }
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { if (idx >= _count) mock_die("NSArray OOB"); return _items[idx]; }
@end

@implementation NSMutableArray
+ (id)array { g_array_alloc_calls++; return [[[self alloc] init] autorelease]; }
- (void)addObject:(id)obj {
    if (_count >= _cap) {
        NSUInteger ncap = _cap ? _cap * 2 : 4;
        _items = (id *)realloc(_items, sizeof(id) * ncap);
        _cap = ncap;
    }
    _items[_count++] = [obj retain];
}
@end

@implementation NSDictionary
+ (id)dictionary { return [[[self alloc] init] autorelease]; }
+ (id)dictionaryWithObjects:(const id *)objs forKeys:(const id *)keys count:(NSUInteger)cnt {
    NSMutableDictionary *d = [[NSMutableDictionary alloc] init];
    for (NSUInteger i = 0; i < cnt; i++) [d setObject:objs[i] forKey:keys[i]];
    return [d autorelease];
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) { [_keys[i] release]; [_vals[i] release]; }
    free(_keys); free(_vals); [super dealloc];
}
- (id)objectForKey:(id)key {
    if (!key) return nil;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) return _vals[i];
    }
    return nil;
}
- (id)objectForKeyedSubscript:(id)key { return [self objectForKey:key]; }
- (NSUInteger)count { return _count; }
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSDictionary *d = [[NSDictionary alloc] init];
    d->_count = _count; d->_cap = _count;
    if (_count) {
        d->_keys = (id *)malloc(sizeof(id) * _count);
        d->_vals = (id *)malloc(sizeof(id) * _count);
        for (NSUInteger i = 0; i < _count; i++) { d->_keys[i] = [_keys[i] retain]; d->_vals[i] = [_vals[i] retain]; }
    }
    return d;
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    (void)zone;
    if (g_fail_next_dict_mcopy) { g_fail_next_dict_mcopy = 0; return nil; }
    NSMutableDictionary *d = [[NSMutableDictionary alloc] init];
    if (!d) return nil;
    d->_count = _count; d->_cap = _count;
    if (_count) {
        d->_keys = (id *)malloc(sizeof(id) * _count);
        d->_vals = (id *)malloc(sizeof(id) * _count);
        for (NSUInteger i = 0; i < _count; i++) { d->_keys[i] = [_keys[i] retain]; d->_vals[i] = [_vals[i] retain]; }
    }
    return d;
}
- (BOOL)isEqual:(id)other {
    if (other == self) return YES;
    if (!other || ![other isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *o = (NSDictionary *)other;
    if (_count != o->_count) return NO;
    for (NSUInteger i = 0; i < _count; i++) {
        if (![_vals[i] isEqual:[o objectForKey:_keys[i]]]) return NO;
    }
    return YES;
}
- (void)setObject:(id)obj forKey:(id)key { (void)obj; (void)key; mock_die("immutable dict"); }
- (void)setObject:(id)obj forKeyedSubscript:(id)key { (void)obj; (void)key; mock_die("immutable dict"); }
- (void)removeObjectForKey:(id)key { (void)key; mock_die("immutable dict"); }
@end

@implementation NSMutableDictionary
- (void)setObject:(id)obj forKey:(id)key {
    if (!key) mock_die("dict nil key");
    if (!obj) mock_die("dict nil value");
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) {
            id old = _vals[i]; _vals[i] = [obj retain]; [old release]; return;
        }
    }
    if (_count >= _cap) {
        NSUInteger ncap = _cap ? _cap * 2 : 8;
        _keys = (id *)realloc(_keys, sizeof(id) * ncap);
        _vals = (id *)realloc(_vals, sizeof(id) * ncap);
        _cap = ncap;
    }
    _keys[_count] = [key retain];
    _vals[_count] = [obj retain];
    _count++;
}
- (void)setObject:(id)obj forKeyedSubscript:(id)key {
    if (!obj) [self removeObjectForKey:key]; else [self setObject:obj forKey:key];
}
- (void)removeObjectForKey:(id)key {
    if (!key) return;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) {
            [_keys[i] release]; [_vals[i] release]; _count--;
            _keys[i] = _keys[_count]; _vals[i] = _vals[_count]; return;
        }
    }
}
- (void)removeObjectsForKeys:(NSArray *)keys {
    for (NSUInteger i = 0; i < [keys count]; i++) [self removeObjectForKey:[keys objectAtIndex:i]];
}
@end
