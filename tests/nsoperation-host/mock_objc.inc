// SPDX-License-Identifier: GPL-3.0-or-later
#include "mock_runtime.inc"

static BOOL str_eq_c(id a, id b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    return strcmp([a UTF8String], [b UTF8String]) == 0;
}

static struct { id obj; id obs; char key[32]; } g_obs[128];
static int g_obs_count = 0;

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
+ (BOOL)automaticallyNotifiesObserversForKey:(id)key { (void)key; return YES; }
- (id)init { return self; }
- (id)retain {
#if defined(__BLOCKS__)
    struct MockBlockLayout *b = (struct MockBlockLayout *)self;
    if (b->isa == _NSConcreteStackBlock || b->isa == (void *)0xDEAD0001) return mock_block_copy_raw(self);
    if (b->isa == _NSConcreteGlobalBlock) return self;
#endif
    _rc++; return self;
}
- (oneway void)release {
#if defined(__BLOCKS__)
    struct MockBlockLayout *b = (struct MockBlockLayout *)self;
    if (b->isa == (void *)0xDEAD0001) { mock_block_release_raw(self); return; }
    if (b->isa == _NSConcreteGlobalBlock) return;
#endif
    if (--_rc <= 0) [self dealloc];
}
- (id)autorelease {
    if (g_pool_count >= 4096) mock_die("pool overflow");
    g_pool[g_pool_count++] = self;
    return self;
}
- (void)dealloc { object_dispose(self); }
- (Class)class { return isa; }
- (BOOL)isKindOfClass:(Class)cls {
    for (Class c = isa; c; c = class_getSuperclass(c)) if (c == cls) return YES;
    return NO;
}
- (BOOL)isEqual:(id)other { return self == other; }
- (id)copy { return [self retain]; }
- (void)addObserver:(id)obs forKeyPath:(id)kp options:(NSUInteger)opts context:(void *)ctx {
    (void)opts; (void)ctx;
    if (g_obs_count < 128 && kp) {
        g_obs[g_obs_count].obj = self;
        g_obs[g_obs_count].obs = obs;
        strncpy(g_obs[g_obs_count].key, [kp UTF8String], 31);
        g_obs[g_obs_count].key[31] = '\0';
        g_obs_count++;
    }
}
- (void)removeObserver:(id)obs forKeyPath:(id)kp {
    const char *k = kp ? [kp UTF8String] : "";
    for (int i = 0; i < g_obs_count; ) {
        if (g_obs[i].obj == self && g_obs[i].obs == obs && strcmp(g_obs[i].key, k) == 0) {
            g_obs[i] = g_obs[--g_obs_count];
        } else i++;
    }
}
- (void)willChangeValueForKey:(id)key {
    if (g_kvo_count < 64) {
        strcpy(g_kvo_log[g_kvo_count].kind, "will");
        strncpy(g_kvo_log[g_kvo_count].key, [key UTF8String], 31);
        g_kvo_log[g_kvo_count].key[31] = '\0';
        g_kvo_count++;
    }
}
- (void)didChangeValueForKey:(id)key {
    const char *k = key ? [key UTF8String] : "";
    if (g_kvo_count < 64) {
        strcpy(g_kvo_log[g_kvo_count].kind, "did");
        strncpy(g_kvo_log[g_kvo_count].key, k, 31);
        g_kvo_log[g_kvo_count].key[31] = '\0';
        g_kvo_count++;
    }
    id snap[16];
    int n = 0;
    for (int i = 0; i < g_obs_count && n < 16; i++)
        if (g_obs[i].obj == self && strcmp(g_obs[i].key, k) == 0) snap[n++] = g_obs[i].obs;
    for (int i = 0; i < n; i++)
        [snap[i] observeValueForKeyPath:key ofObject:self change:nil context:NULL];
}
- (void)observeValueForKeyPath:(id)kp ofObject:(id)obj change:(id)ch context:(void *)ctx {
    (void)kp; (void)obj; (void)ch; (void)ctx;
}
- (id)methodSignatureForSelector:(SEL)sel { (void)sel; return nil; }
@end

@implementation NSString
+ (id)stringWithUTF8String:(const char *)c {
    NSString *s = [[[NSString alloc] init] autorelease];
    s->_utf8 = c ? strdup(c) : strdup("");
    return s;
}
+ (id)stringWithFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); (void)fmt; va_end(ap);
    return [NSString stringWithUTF8String:"fmt"];
}
- (id)initWithFormat:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); (void)fmt; va_end(ap);
    _utf8 = strdup("fmt"); return self;
}
- (void)dealloc { (free)(_utf8); [super dealloc]; }
- (const char *)UTF8String { return _utf8 ? _utf8 : ""; }
- (BOOL)isEqualToString:(NSString *)other { return str_eq_c(self, other); }
- (BOOL)isEqual:(id)other { return str_eq_c(self, other); }
- (id)copy { return [self retain]; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (oneway void)release {}
- (id)autorelease { return self; }
- (id)copy { return self; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqualToString:(NSString *)other { return str_eq_c((id)self, other); }
- (BOOL)isEqual:(id)other { return str_eq_c((id)self, other); }
@end

@implementation NSArray
+ (id)array { return [[[NSArray alloc] init] autorelease]; }
+ (id)arrayWithArray:(NSArray *)arr {
    NSMutableArray *m = [[[NSMutableArray alloc] initWithCapacity:arr ? arr->_count : 0] autorelease];
    if (arr) for (NSUInteger i = 0; i < arr->_count; i++) [m addObject:arr->_items[i]];
    return m;
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) mock_release(_items[i]);
    (free)(_items);
    [super dealloc];
}
- (NSUInteger)count { return _count; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (NSUInteger)indexOfObjectIdenticalTo:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) if (_items[i] == obj) return i;
    return NSNotFound;
}
- (void)getObjects:(id *)buf range:(NSRange)r {
    for (NSUInteger i = 0; i < r.length; i++) buf[i] = _items[r.location + i];
}
- (NSArray *)allObjects { return [NSArray arrayWithArray:self]; }
- (id)copy {
    NSMutableArray *m = [[NSMutableArray alloc] initWithCapacity:_count];
    for (NSUInteger i = 0; i < _count; i++) [m addObject:_items[i]];
    return m;
}
- (NSUInteger)countByEnumeratingWithState:(void *)state objects:(id *)buf count:(NSUInteger)len {
    struct NSFastEnumerationState *st = (struct NSFastEnumerationState *)state;
    if (st->state >= _count) return 0;
    NSUInteger n = _count - st->state;
    if (n > len) n = len;
    for (NSUInteger i = 0; i < n; i++) buf[i] = _items[st->state + i];
    st->state += n;
    st->itemsPtr = buf;
    st->mutationsPtr = &st->extra[0];
    return n;
}
- (void)makeObjectsPerformSelector:(SEL)sel withObject:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) {
        void (*fn)(id, SEL, id) = (void (*)(id, SEL, id))objc_msg_lookup(_items[i], sel);
        if (fn) fn(_items[i], sel, obj);
    }
}
@end

@implementation NSMutableArray
+ (id)arrayWithArray:(NSArray *)arr { return [NSArray arrayWithArray:arr]; }
- (id)initWithCapacity:(NSUInteger)cap {
    self = [super init];
    if (self) { _cap = cap ? cap : 4; _items = (id *)(calloc)(_cap, sizeof(id)); }
    return self;
}
- (void)addObject:(id)obj {
    if (_count >= _cap) {
        _cap = _cap ? _cap * 2 : 4;
        _items = (id *)(realloc)(_items, _cap * sizeof(id));
    }
    _items[_count++] = mock_retain(obj);
}
- (void)addObjectsFromArray:(NSArray *)arr {
    if (arr) for (NSUInteger i = 0; i < arr->_count; i++) [self addObject:arr->_items[i]];
}
- (void)removeObjectIdenticalTo:(id)obj {
    for (NSUInteger i = 0; i < _count; ) {
        if (_items[i] == obj) {
            mock_release(_items[i]);
            for (NSUInteger j = i + 1; j < _count; j++) _items[j - 1] = _items[j];
            _count--;
        } else i++;
    }
}
- (void)removeAllObjects {
    for (NSUInteger i = 0; i < _count; i++) mock_release(_items[i]);
    _count = 0;
}
- (void)replaceObjectsInRange:(NSRange)r withObjects:(id *)objs count:(NSUInteger)cnt {
    if (r.length != cnt) mock_die("replaceObjectsInRange size mismatch");
    for (NSUInteger i = 0; i < cnt; i++) {
        id n = mock_retain(objs[i]);
        mock_release(_items[r.location + i]);
        _items[r.location + i] = n;
    }
}
- (void)sortUsingFunction:(NSComparisonResult (*)(id, id, void *))cmp context:(void *)ctx {
    g_sort_func_calls++;
    for (NSUInteger i = 0; i < _count; i++) {
        for (NSUInteger j = i + 1; j < _count; j++) {
            if (cmp(_items[i], _items[j], ctx) > 0) {
                id t = _items[i]; _items[i] = _items[j]; _items[j] = t;
            }
        }
    }
}
- (void)_mutate {}
@end
