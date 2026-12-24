// SPDX-License-Identifier: GPL-3.0-or-later
@implementation NSMutableSet
- (id)initWithCapacity:(NSUInteger)cap {
    self = [super init];
    if (self) { _cap = cap ? cap : 4; _items = (id *)(calloc)(_cap, sizeof(id)); }
    return self;
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) [_items[i] release];
    (free)(_items);
    [super dealloc];
}
- (NSUInteger)count { return _count; }
- (id)member:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) if (_items[i] == obj) return _items[i];
    return nil;
}
- (void)addObject:(id)obj {
    if ([self member:obj]) return;
    if (_count >= _cap) {
        _cap = _cap ? _cap * 2 : 4;
        _items = (id *)(realloc)(_items, _cap * sizeof(id));
    }
    _items[_count++] = [obj retain];
}
- (void)removeObject:(id)obj {
    for (NSUInteger i = 0; i < _count; i++) {
        if (_items[i] == obj) {
            [_items[i] release];
            _items[i] = _items[--_count];
            return;
        }
    }
}
- (void)removeAllObjects {
    for (NSUInteger i = 0; i < _count; i++) [_items[i] release];
    _count = 0;
}
- (NSArray *)allObjects {
    NSMutableArray *a = [[[NSMutableArray alloc] initWithCapacity:_count] autorelease];
    for (NSUInteger i = 0; i < _count; i++) [a addObject:_items[i]];
    return a;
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
@end

@implementation NSMutableDictionary
+ (id)dictionary { return [[[NSMutableDictionary alloc] init] autorelease]; }
- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) { [_keys[i] release]; [_vals[i] release]; }
    [super dealloc];
}
- (id)objectForKey:(id)key {
    for (NSUInteger i = 0; i < _count; i++) if ([_keys[i] isEqual:key]) return _vals[i];
    return nil;
}
- (void)setObject:(id)obj forKey:(id)key {
    g_thread_dict_sets++;
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) {
            [obj retain]; [_vals[i] release]; _vals[i] = obj; return;
        }
    }
    if (_count < 16) { _keys[_count] = [key retain]; _vals[_count] = [obj retain]; _count++; }
}
- (void)removeObjectForKey:(id)key {
    for (NSUInteger i = 0; i < _count; i++) {
        if ([_keys[i] isEqual:key]) {
            [_keys[i] release]; [_vals[i] release];
            _keys[i] = _keys[_count - 1]; _vals[i] = _vals[_count - 1]; _count--; return;
        }
    }
}
@end

@implementation NSDictionary
@end

@implementation NSRecursiveLock
- (void)lock {}
- (void)unlock {}
@end

@implementation NSNumber
+ (id)numberWithBool:(BOOL)b { NSNumber *n = [[[NSNumber alloc] init] autorelease]; n->_b = b; return n; }
@end

@implementation NSProgress
+ (id)discreteProgressWithTotalUnitCount:(NSInteger)total {
    NSProgress *p = [[[NSProgress alloc] init] autorelease]; p->_total = total; return p;
}
- (NSInteger)totalUnitCount { return _total; }
- (NSInteger)completedUnitCount { return _completed; }
- (void)setCompletedUnitCount:(NSInteger)c { _completed = c; }
@end

static NSThread *g_main_thread = nil;
@implementation NSThread
+ (NSThread *)mainThread {
    if (!g_main_thread) {
        g_main_thread = [[NSThread alloc] init];
        g_main_thread->_dict = [[NSMutableDictionary alloc] init];
        g_main_thread->_isMain = YES;
    }
    return g_main_thread;
}
+ (NSThread *)currentThread { return [self mainThread]; }
+ (BOOL)detachNewThreadSelector:(SEL)sel toTarget:(id)target withObject:(id)arg {
    if (g_run_threads_inline) {
        if (g_async_tail >= 128) mock_die("async job queue overflow");
        g_async_jobs[g_async_tail].is_fn = 0;
        g_async_jobs[g_async_tail].target = target;
        g_async_jobs[g_async_tail].sel = sel;
        g_async_jobs[g_async_tail].obj = arg;
        g_async_tail++;
    }
    return YES;
}
- (NSMutableDictionary *)threadDictionary { return _dict; }
- (BOOL)isMainThread { return _isMain; }
@end

@implementation NSMethodSignature
- (NSUInteger)numberOfArguments { return 2; }
@end

@implementation NSInvocation
+ (id)invocationWithMethodSignature:(NSMethodSignature *)sig { (void)sig; return [[[NSInvocation alloc] init] autorelease]; }
- (void)setTarget:(id)t { (void)t; }
- (void)setSelector:(SEL)s { (void)s; }
- (void)setArgument:(void *)arg atIndex:(NSInteger)idx { (void)arg; (void)idx; }
- (void)retainArguments {}
- (void)invoke {}
- (void)getReturnValue:(void *)ret { *(id *)ret = nil; }
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt); (void)fmt; va_end(ap);
    NSException *e = [[[NSException alloc] init] autorelease];
    e->_name = [name retain];
    @throw e;
}
- (void)dealloc { [_name release]; [super dealloc]; }
- (NSString *)name { return _name; }
@end
