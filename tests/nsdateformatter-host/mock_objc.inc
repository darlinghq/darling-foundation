// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock.h"

static void mock_die(const char *msg) {
    fprintf(stderr, "MOCK_ABORT: %s\n", msg);
    abort();
}

static id g_autorelease_pool[4096];
static int g_pool_count = 0;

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
    if (!sa || !sb) return NO;
    return strcmp(sa, sb) == 0;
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

@implementation NSObject
+ (id)alloc {
    return [self allocWithZone:NULL];
}
+ (id)allocWithZone:(NSZone *)zone {
    (void)zone;
    id o = class_createInstance(self, 0);
    if (o) ((NSObject *)o)->_rc = 1;
    return o;
}
+ (id)new {
    return [[self alloc] init];
}
+ (Class)class {
    return self;
}
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (oneway void)release {
    if (--_rc <= 0) [self dealloc];
}
- (id)autorelease {
    if (g_pool_count >= 4096) mock_die("autorelease pool overflow");
    g_autorelease_pool[g_pool_count++] = self;
    return self;
}
- (void)dealloc {
    object_dispose(self);
}
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    Class c = isa;
    while (c) {
        if (c == cls) return YES;
        c = class_getSuperclass(c);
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
+ (id)stringWithCString:(const char *)s {
    return [self stringWithUTF8String:s];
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
- (void)dealloc {
    free(_buf);
    [super dealloc];
}
- (NSUInteger)length { return _len; }
- (const char *)UTF8String { return _buf ? _buf : ""; }
- (BOOL)isEqual:(id)other {
    if (!other) return NO;
    return str_eq_c(self, other);
}
- (BOOL)isEqualToString:(NSString *)other {
    if (!other) return NO;
    return str_eq_c(self, other);
}
- (NSUInteger)hash { return fnv1a([self UTF8String]); }
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return [[NSString alloc] initWithUTF8String:[self UTF8String]];
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    (void)zone;
    return [[NSMutableString alloc] initWithUTF8String:[self UTF8String]];
}
@end

@implementation NSMutableString
- (void)setString:(NSString *)s {
    const char *cs = s ? [s UTF8String] : "";
    NSUInteger n = strlen(cs);
    char *nb = (char *)malloc(n + 1);
    memcpy(nb, cs, n + 1);
    free(_buf);
    _buf = nb;
    _len = n;
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return [[NSString alloc] initWithUTF8String:[self UTF8String]];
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

@implementation NSNumber
+ (NSNumber *)numberWithBool:(BOOL)b {
    NSNumber *n = [[NSNumber alloc] init];
    n->_val = b ? 1 : 0;
    n->_isBool = 1;
    return [n autorelease];
}
+ (NSNumber *)numberWithInt:(int)v {
    NSNumber *n = [[NSNumber alloc] init];
    n->_val = v;
    return [n autorelease];
}
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)v {
    NSNumber *n = [[NSNumber alloc] init];
    n->_val = (long)v;
    return [n autorelease];
}
+ (NSNumber *)numberWithInteger:(NSInteger)v {
    NSNumber *n = [[NSNumber alloc] init];
    n->_val = v;
    return [n autorelease];
}
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)v {
    NSNumber *n = [[NSNumber alloc] init];
    n->_val = (long)v;
    return [n autorelease];
}
- (BOOL)boolValue { return _val != 0; }
- (int)intValue { return (int)_val; }
- (unsigned int)unsignedIntValue { return (unsigned int)_val; }
- (NSInteger)integerValue { return _val; }
- (NSUInteger)unsignedIntegerValue { return (NSUInteger)_val; }
- (BOOL)isEqual:(id)other {
    if (!other || ![other isKindOfClass:[NSNumber class]]) return NO;
    return _val == ((NSNumber *)other)->_val;
}
@end

@implementation NSArray
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt {
    NSArray *a = [[self alloc] init];
    a->_count = cnt;
    a->_items = cnt ? (id *)malloc(sizeof(id) * cnt) : NULL;
    for (NSUInteger i = 0; i < cnt; i++) {
        a->_items[i] = [objs[i] retain];
    }
    return [a autorelease];
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) [_items[i] release];
    free(_items);
    [super dealloc];
}
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx {
    if (idx >= _count) mock_die("NSArray OOB");
    return _items[idx];
}
- (BOOL)isEqual:(id)other {
    if (other == self) return YES;
    if (!other || ![other isKindOfClass:[NSArray class]]) return NO;
    NSArray *o = (NSArray *)other;
    if (_count != o->_count) return NO;
    for (NSUInteger i = 0; i < _count; i++) {
        if (![_items[i] isEqual:o->_items[i]]) return NO;
    }
    return YES;
}
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSArray *a = [[NSArray alloc] init];
    a->_count = _count;
    a->_items = _count ? (id *)malloc(sizeof(id) * _count) : NULL;
    for (NSUInteger i = 0; i < _count; i++) a->_items[i] = [_items[i] retain];
    return a;
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    (void)zone;
    NSMutableArray *a = [[NSMutableArray alloc] init];
    a->_count = _count;
    a->_cap = _count;
    a->_items = _count ? (id *)malloc(sizeof(id) * _count) : NULL;
    for (NSUInteger i = 0; i < _count; i++) a->_items[i] = [_items[i] retain];
    return a;
}
@end

@implementation NSMutableArray
- (void)addObject:(id)obj {
    if (_count >= _cap) {
        NSUInteger ncap = _cap ? _cap * 2 : 4;
        _items = (id *)realloc(_items, sizeof(id) * ncap);
        _cap = ncap;
    }
    _items[_count++] = [obj retain];
}
- (void)replaceObjectAtIndex:(NSUInteger)idx withObject:(id)obj {
    if (idx >= _count) mock_die("NSMutableArray OOB");
    id old = _items[idx];
    _items[idx] = [obj retain];
    [old release];
}
@end

@implementation NSDictionary
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) {
        [_keys[i] release];
        [_vals[i] release];
    }
    free(_keys);
    free(_vals);
    [super dealloc];
}
- (id)objectForKey:(id)key {
    if (!key) return nil;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) return _vals[i];
    }
    return nil;
}
- (id)objectForKeyedSubscript:(id)key {
    return [self objectForKey:key];
}
- (NSUInteger)count { return _count; }
- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    NSDictionary *d = [[NSDictionary alloc] init];
    d->_count = _count;
    d->_cap = _count;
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
- (id)mutableCopyWithZone:(NSZone *)zone {
    (void)zone;
    NSMutableDictionary *d = [[NSMutableDictionary alloc] init];
    d->_count = _count;
    d->_cap = _count;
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
- (void)setObject:(id)obj forKey:(id)key {
    (void)obj; (void)key;
    mock_die("mutation sent to immutable NSDictionary");
}
- (void)setObject:(id)obj forKeyedSubscript:(id)key {
    (void)obj; (void)key;
    mock_die("mutation sent to immutable NSDictionary");
}
- (void)removeObjectForKey:(id)key {
    (void)key;
    mock_die("mutation sent to immutable NSDictionary");
}
@end

@implementation NSMutableDictionary
- (void)setObject:(id)obj forKey:(id)key {
    if (!key) mock_die("NSMutableDictionary nil key");
    if (!obj) mock_die("NSMutableDictionary nil value");
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) {
            id old = _vals[i];
            _vals[i] = [obj retain];
            [old release];
            return;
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
    if (!obj) [self removeObjectForKey:key];
    else [self setObject:obj forKey:key];
}
- (void)removeObjectForKey:(id)key {
    if (!key) return;
    for (NSUInteger i = 0; i < _count; i++) {
        if (_keys[i] == key || [_keys[i] isEqual:key]) {
            [_keys[i] release];
            [_vals[i] release];
            _count--;
            _keys[i] = _keys[_count];
            _vals[i] = _vals[_count];
            return;
        }
    }
}
@end

