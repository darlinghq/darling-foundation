static MockObs g_obs[32];
static int g_obs_count = 0;
static int g_pass = 0, g_fail = 0;

static void check(const char *name, int ok) {
    if (ok) g_pass++;
    else { g_fail++; printf("FAIL: %s\n", name); }
}

@implementation NSObject
+ (id)alloc {
    id o = class_createInstance(self, 0);
    ((NSObject *)o)->_rc = 1;
    g_live_objs++;
    return o;
}
+ (Class)class { return self; }
- (id)init { return self; }
- (id)retain { _rc++; return self; }
- (void)release { if (--_rc <= 0) [self dealloc]; }
- (id)autorelease { return self; }
- (NSUInteger)retainCount { return (NSUInteger)_rc; }
- (void)dealloc { g_live_objs--; object_dispose(self); }
- (BOOL)isEqual:(id)other { return self == other; }
- (id)performSelector:(SEL)sel withObject:(id)arg {
    id (*fn)(id, SEL, id) = (id (*)(id, SEL, id))objc_msg_lookup(self, sel);
    return fn ? fn(self, sel, arg) : nil;
}
@end

@implementation NSString
- (BOOL)isEqualToString:(NSString *)other {
    if (self == other) return YES;
    if (!other) return NO;
    return strcmp([self UTF8String], [other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    if (!other) return NO;
    return [self isEqualToString:(NSString *)other];
}
- (const char *)UTF8String { return ""; }
- (id)copy { return [self retain]; }
- (id)copyWithZone:(void *)zone { (void)zone; return [self retain]; }
@end

@implementation MockConstString
- (id)retain { return self; }
- (void)release {}
- (id)autorelease { return self; }
- (id)copy { return self; }
- (id)copyWithZone:(void *)zone { (void)zone; return self; }
- (const char *)UTF8String { return _bytes ? _bytes : ""; }
- (BOOL)isEqualToString:(NSString *)other {
    if ((id)self == (id)other) return YES;
    if (!other) return NO;
    return strcmp([self UTF8String], [other UTF8String]) == 0;
}
- (BOOL)isEqual:(id)other {
    if ((id)self == other) return YES;
    if (!other) return NO;
    return [self isEqualToString:(NSString *)other];
}
@end

@implementation NSArray
+ (id)alloc { g_array_allocs++; return [super alloc]; }
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt {
    NSMutableArray *m = [[NSMutableArray alloc] initWithCapacity:cnt];
    for (NSUInteger i = 0; i < cnt; i++) [m addObject:objs[i]];
    [self release];
    return m;
}
+ (id)array { return [[NSMutableArray alloc] initWithCapacity:0]; }
+ (id)arrayWithObject:(id)obj { return [[NSMutableArray alloc] initWithObjects:&obj count:1]; }
+ (id)arrayWithObjects:(const id *)objs count:(NSUInteger)cnt { return [[NSMutableArray alloc] initWithObjects:objs count:cnt]; }
- (NSUInteger)count { return 0; }
- (id)objectAtIndex:(NSUInteger)idx { (void)idx; return nil; }
- (NSUInteger)indexOfObjectIdenticalTo:(id)obj { (void)obj; return NSNotFound; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)l { (void)s; (void)b; (void)l; return 0; }
- (id)copy { return [self retain]; }
- (id)copyWithZone:(void *)zone { (void)zone; return [self retain]; }
@end

@implementation NSMutableArray
- (id)init { return [self initWithCapacity:4]; }
- (id)initWithCapacity:(NSUInteger)cap {
    if ((self = [super init]) != nil) {
        _cap = cap ? cap : 4;
        _items = (id *)calloc(_cap, sizeof(id));
    }
    return self;
}
- (id)initWithObjects:(const id *)objs count:(NSUInteger)cnt {
    if ((self = [self initWithCapacity:cnt]) != nil)
        for (NSUInteger i = 0; i < cnt; i++) [self addObject:objs[i]];
    return self;
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _cnt; i++) [_items[i] release];
    free(_items);
    [super dealloc];
}
- (NSUInteger)count { return _cnt; }
- (id)objectAtIndex:(NSUInteger)idx { return _items[idx]; }
- (NSUInteger)indexOfObjectIdenticalTo:(id)obj {
    for (NSUInteger i = 0; i < _cnt; i++) if (_items[i] == obj) return i;
    return NSNotFound;
}
- (void)addObject:(id)obj {
    if (!obj) return;
    if (_cnt == _cap) { _cap *= 2; _items = (id *)realloc(_items, _cap * sizeof(id)); }
    _items[_cnt++] = [obj retain];
    _mut++;
}
- (void)removeObjectAtIndex:(NSUInteger)idx {
    id o = _items[idx];
    for (NSUInteger i = idx + 1; i < _cnt; i++) _items[i - 1] = _items[i];
    _cnt--; _mut++;
    [o release];
}
- (void)removeObject:(id)obj {
    for (NSUInteger i = _cnt; i > 0; i--)
        if (_items[i - 1] == obj) [self removeObjectAtIndex:i - 1];
}
- (void)removeAllObjects {
    for (NSUInteger i = 0; i < _cnt; i++) [_items[i] release];
    _cnt = 0;
    _mut++;
}
- (id)copy {
    NSMutableArray *c = [[NSMutableArray alloc] initWithCapacity:_cnt];
    for (NSUInteger i = 0; i < _cnt; i++) [c addObject:_items[i]];
    return c;
}
- (id)copyWithZone:(void *)zone { (void)zone; return [self copy]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id *)b count:(NSUInteger)l {
    (void)b; (void)l;
    if (s->state != 0) return 0;
    s->state = 1;
    s->itemsPtr = _items;
    s->mutationsPtr = &_mut;
    return _cnt;
}
@end

@implementation NSCountedSet
- (id)init {
    if ((self = [super init]) != nil) {
        _items = (id *)calloc(32, sizeof(id));
        _counts = (NSUInteger *)calloc(32, sizeof(NSUInteger));
    }
    return self;
}
- (void)dealloc {
    for (NSUInteger i = 0; i < _cnt; i++) [_items[i] release];
    free(_items); free(_counts);
    [super dealloc];
}
- (NSUInteger)countForObject:(id)obj {
    for (NSUInteger i = 0; i < _cnt; i++) if (_items[i] == obj) return _counts[i];
    return 0;
}
- (void)addObject:(id)obj {
    for (NSUInteger i = 0; i < _cnt; i++) if (_items[i] == obj) { _counts[i]++; return; }
    _items[_cnt] = [obj retain]; _counts[_cnt++] = 1;
}
- (void)removeObject:(id)obj {
    for (NSUInteger i = 0; i < _cnt; i++) {
        if (_items[i] == obj) {
            if (--_counts[i] == 0) {
                id o = _items[i];
                _items[i] = _items[--_cnt]; _counts[i] = _counts[_cnt];
                [o release];
            }
            return;
        }
    }
}
@end

@implementation NSDate
+ (NSDate *)dateWithTimeIntervalSinceReferenceDate:(CFAbsoluteTime)t {
    NSDate *d = [[NSDate alloc] init]; d->_t = t; return d;
}
+ (NSDate *)dateWithTimeIntervalSinceNow:(NSTimeInterval)t {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:g_now + t];
}
+ (NSDate *)distantFuture {
    static NSDate *df = nil;
    if (!df) { df = [[NSDate alloc] init]; df->_t = 63113904000.0; }
    return df;
}
- (CFAbsoluteTime)timeIntervalSinceReferenceDate { return _t; }
- (NSTimeInterval)timeIntervalSinceNow { return _t - g_now; }
@end

@implementation NSTimer @end
@implementation MockCFTimer
- (void)dealloc { g_live_timers--; [super dealloc]; }
@end
@implementation NSPort
- (void)scheduleInRunLoop:(id)rl forMode:(NSRunLoopMode)m { (void)rl; (void)m; }
- (void)removeFromRunLoop:(id)rl forMode:(NSRunLoopMode)m { (void)rl; (void)m; }
@end

@implementation NSNotification
+ (id)notificationWithObject:(id)obj {
    NSNotification *n = [[NSNotification alloc] init];
    n->_obj = [obj retain];
    return n;
}
- (id)object { return _obj; }
- (void)dealloc { [_obj release]; [super dealloc]; }
@end

@implementation NSNotificationCenter
+ (NSNotificationCenter *)defaultCenter {
    static NSNotificationCenter *c = nil;
    if (!c) c = [[NSNotificationCenter alloc] init];
    return c;
}
- (void)addObserver:(id)obs selector:(SEL)sel name:(NSString *)name object:(id)obj {
    if (g_obs_throw_on_add)
        [NSException raise:@"ObsExc" format:@"boom"];
    g_obs_add_calls++; g_obs_live++;
    g_obs[g_obs_count++] = (MockObs){ obs, sel, name, obj };
}
- (void)removeObserver:(id)obs {
    for (int i = g_obs_count - 1; i >= 0; i--) {
        if (g_obs[i].observer == obs) {
            g_obs[i] = g_obs[--g_obs_count]; g_obs_live--;
        }
    }
}
- (void)removeObserver:(id)obs name:(NSString *)name object:(id)obj {
    g_obs_rem_calls++;
    if (obj == nil) { g_obs_rem_nil++; return; }
    for (int i = g_obs_count - 1; i >= 0; i--) {
        if (g_obs[i].observer == obs && g_obs[i].name == name && g_obs[i].object == obj) {
            g_obs[i] = g_obs[--g_obs_count]; g_obs_live--;
        }
    }
}
- (void)postNotificationName:(NSString *)name object:(id)obj {
    NSNotification *n = [NSNotification notificationWithObject:obj];
    for (int i = g_obs_count - 1; i >= 0; i--) {
        if (g_obs[i].name == name && g_obs[i].object == obj)
            [g_obs[i].observer performSelector:g_obs[i].selector withObject:n];
    }
    [n release];
}
@end

@implementation NSException
+ (void)raise:(NSString *)name format:(NSString *)fmt, ... {
    (void)fmt;
    @throw name;
}
@end

@interface MockTarget : NSObject { @public int deallocs; }
@end
static int g_target_deallocs = 0;
@implementation MockTarget
- (void)dealloc { g_target_deallocs++; [super dealloc]; }
- (void)fire:(id)arg { (void)arg; }
@end

@interface MockBadArg : NSObject
@end
@implementation MockBadArg
- (BOOL)isEqual:(id)other { (void)other; [NSException raise:@"EqExc" format:@"boom"]; return NO; }
@end

@interface MockPort : NSPort { @public int scheds; int rems; int throw_sched; }
@end
static int g_port_deallocs = 0;
@implementation MockPort
- (void)dealloc { g_port_deallocs++; [super dealloc]; }
- (void)scheduleInRunLoop:(id)rl forMode:(NSRunLoopMode)m {
    (void)rl;
    g_last_port_sched_mode = m;
    if (throw_sched) [NSException raise:@"PortExc" format:@"boom"];
    scheds++;
}
- (void)removeFromRunLoop:(id)rl forMode:(NSRunLoopMode)m {
    (void)rl;
    g_last_port_rem_mode = m;
    rems++;
}
@end

@implementation NSRunLoop @end
