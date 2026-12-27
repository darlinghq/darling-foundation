/* Host test harness for NSUserDefaults.m leak fix and fast reads. */
#include "mock.h"

static void init_blocks(void) {
    memcpy(_NSConcreteStackBlock, [NSObject class], sizeof(void *) * 10);
    memcpy(_NSConcreteGlobalBlock, [NSObject class], sizeof(void *) * 10);
}

#define malloc track_malloc
#define free track_free
@implementation NSUserDefaults
- (id)init {
    self = [super init];
    _volatileDomains = [[NSMutableDictionary alloc] initWithCapacity:4];
    return self;
}
- (void)dealloc { [_suiteName release]; [_volatileDomains release]; [super dealloc]; }
- (NSDictionary *)volatileDomainForName:(NSString *)domainName {
    NSDictionary *d = [_volatileDomains objectForKey:domainName];
    return d ? [[d mutableCopy] autorelease] : nil;
}
#include "ud-methods.inc"
@end
#undef malloc
#undef free

@interface StrVal : NSObject @end
@implementation StrVal
- (BOOL)isNSString__ { return YES; }
@end

@interface NumVal : NSObject @end
@implementation NumVal
- (BOOL)isNSString__ { return NO; }
@end

@interface ThrowGetObjectsArray : NSArray @end
@implementation ThrowGetObjectsArray
- (void)getObjects:(id __unsafe_unretained [])objs range:(NSRange)r {
    (void)objs; (void)r;
    [NSException raise:NSMallocException format:@"getObjects throw"];
}
@end

static int g_fails = 0;
static void ck(int ok, const char *msg) {
    printf("%s %s\n", ok ? "PASS" : "FAIL", msg);
    if (!ok) g_fails++;
}
static void reset(void) {
    g_mallocs = g_frees = g_live_allocs = 0;
    g_fail_malloc_after = -1;
    g_fail_malloc_at = -1;
    g_alloc_seq = 0;
    g_dispatch_sync_calls = g_deadlocks = 0;
    g_cf_copy_app_calls = g_cf_copy_mult_calls = 0;
    g_cf_set_mult_calls = g_cf_last_removed_count = 0;
    g_allkeys_calls = 0;
    g_in_sync_queue = 0;
    g_cf_mult_returns_null = 0;
}

int main(void) {
    init_blocks();
    g_cf_store = [[NSMutableDictionary alloc] initWithCapacity:8];
    NSUserDefaults *ud = [[NSUserDefaults alloc] init];

    /* 1. objectForKey: zero leak, zero dispatch_sync, deadlock-free. */
    StrVal *sv = [[StrVal alloc] init];
    [g_cf_store setObject:sv forKeyedSubscript:(id)@"k_pref"];
    [sv release];
    NSUInteger rc_before = [sv retainCount];
    reset();
    for (int i = 0; i < 10; i++) {
        id v = [ud objectForKey:(id)@"k_pref"];
        ck(v == sv, "objectForKey: returns persisted value");
        drain_pool();
        if (i != 9) continue;
        ck([sv retainCount] == rc_before, "objectForKey: does not leak retain count");
    }
    ck(g_dispatch_sync_calls == 0 && g_cf_copy_app_calls == 10,
       "objectForKey: bypasses dispatch_sync");

    reset();
    g_in_sync_queue = 1;
    id dl = [ud objectForKey:(id)@"k_pref"];
    drain_pool();
    ck(dl == sv && g_deadlocks == 0, "objectForKey: inside synchronizeQueue does not deadlock");

    /* 2. nil key returns nil without calling CFPreferencesCopyAppValue. */
    reset();
    id nk = [ud objectForKey:nil];
    ck(nk == nil && g_cf_copy_app_calls == 0, "objectForKey:nil returns nil without CF call");

    /* 3. Domain precedence + setVolatileDomain: avoids allKeys and replaces. */
    StrVal *argV = [[StrVal alloc] init];
    StrVal *regV = [[StrVal alloc] init];
    NSMutableDictionary *argD = [[NSMutableDictionary alloc] initWithCapacity:2];
    [argD setObject:argV forKeyedSubscript:(id)@"k_pref"];
    NSMutableDictionary *regD = [[NSMutableDictionary alloc] initWithCapacity:2];
    [regD setObject:regV forKeyedSubscript:(id)@"k_reg"];
    reset();
    [ud setVolatileDomain:argD forName:NSArgumentDomain];
    [ud setVolatileDomain:regD forName:NSRegistrationDomain];
    ck(g_allkeys_calls == 0, "setVolatileDomain: avoids allKeys");
    id p1 = [ud objectForKey:(id)@"k_pref"];
    id p2 = [ud objectForKey:(id)@"k_reg"];
    drain_pool();
    ck(p1 == argV && p2 == regV, "domain precedence Argument > Persistent > Registration");
    StrVal *regV2 = [[StrVal alloc] init];
    NSMutableDictionary *regD2 = [[NSMutableDictionary alloc] initWithCapacity:2];
    [regD2 setObject:regV2 forKeyedSubscript:(id)@"k_reg2"];
    [ud setVolatileDomain:regD2 forName:NSRegistrationDomain];
    ck([ud objectForKey:(id)@"k_reg"] == nil && [ud objectForKey:(id)@"k_reg2"] == regV2,
       "setVolatileDomain: replaces the existing domain");
    [ud _addValues:regD toVolatileDomain:NSRegistrationDomain replacing:NO];
    ck([ud objectForKey:(id)@"k_reg"] == regV && [ud objectForKey:(id)@"k_reg2"] == regV2,
       "registered values are added to the existing domain");
    drain_pool();
    [argD release]; [regD release]; [regD2 release]; [argV release]; [regV release]; [regV2 release];

    /* 4. stringArrayForKey: stack (0 malloc), >256 heap, OOM, exception, non-array. */
    id smallBuf[6];
    for (int i = 0; i < 6; i++) smallBuf[i] = (i % 2 == 0) ? (id)[[StrVal alloc] init] : (id)[[NumVal alloc] init];
    NSArray *smallArr = [[NSArray alloc] initWithObjects:smallBuf count:6];
    for (int i = 0; i < 6; i++) [smallBuf[i] release];
    [g_cf_store setObject:smallArr forKeyedSubscript:(id)@"k_sa_small"];
    reset();
    NSArray *saSmall = [ud stringArrayForKey:(id)@"k_sa_small"];
    ck(g_mallocs == 0 && g_live_allocs == 0 && [saSmall count] == 3 &&
       [saSmall objectAtIndex:0] == smallBuf[0] && [saSmall objectAtIndex:1] == smallBuf[2] &&
       [saSmall objectAtIndex:2] == smallBuf[4],
       "stringArrayForKey: <=256 uses stack buffers (0 malloc) and exact order");
    drain_pool();

    id emptyArr = [NSArray array];
    [g_cf_store setObject:emptyArr forKeyedSubscript:(id)@"k_sa_empty"];
    reset();
    ck([[ud stringArrayForKey:(id)@"k_sa_empty"] count] == 0 && g_mallocs == 0,
       "stringArrayForKey: empty returns empty array");
    drain_pool();

    id bigBuf[300];
    for (int i = 0; i < 300; i++) bigBuf[i] = (i % 2 == 0) ? (id)[[StrVal alloc] init] : (id)[[NumVal alloc] init];
    NSArray *bigArr = [[NSArray alloc] initWithObjects:bigBuf count:300];
    for (int i = 0; i < 300; i++) [bigBuf[i] release];
    [g_cf_store setObject:bigArr forKeyedSubscript:(id)@"k_sa_big"];
    reset();
    NSArray *saBig = [ud stringArrayForKey:(id)@"k_sa_big"];
    ck(g_mallocs == 2 && g_live_allocs == 0 && [saBig count] == 150 &&
       [saBig objectAtIndex:0] == bigBuf[0] && [saBig objectAtIndex:149] == bigBuf[298],
       "stringArrayForKey: >256 allocates and frees heap buffers with exact order");
    drain_pool();

    reset();
    g_fail_malloc_at = 0;
    int oom1 = 0;
    @try { (void)[ud stringArrayForKey:(id)@"k_sa_big"]; }
    @catch (NSException *e) { oom1 = ([e name] == NSMallocException); }
    ck(oom1 && g_mallocs == 0 && g_live_allocs == 0, "stringArrayForKey: 1st-alloc OOM skips 2nd malloc");

    reset();
    g_fail_malloc_after = 1;
    int oom = 0;
    @try { (void)[ud stringArrayForKey:(id)@"k_sa_big"]; }
    @catch (NSException *e) { oom = ([e name] == NSMallocException); }
    ck(oom && g_live_allocs == 0, "stringArrayForKey: 2nd-alloc OOM frees 1st buffer");

    ThrowGetObjectsArray *tarr = [[ThrowGetObjectsArray alloc] initWithObjects:bigBuf count:300];
    [g_cf_store setObject:tarr forKeyedSubscript:(id)@"k_sa_throw"];
    reset();
    int threw = 0;
    @try { (void)[ud stringArrayForKey:(id)@"k_sa_throw"]; }
    @catch (NSException *e) { threw = 1; }
    ck(threw && g_live_allocs == 0, "stringArrayForKey: getObjects throw frees heap buffers");
    drain_pool();

    [g_cf_store setObject:sv forKeyedSubscript:(id)@"k_not_arr"];
    ck([ud stringArrayForKey:(id)@"k_not_arr"] == nil, "stringArrayForKey: non-array returns nil");
    [smallArr release]; [bigArr release]; [tarr release];

    /* 5. dictionaryRepresentation (NULL and non-NULL CFPrefs) + exact pointer checks. */
    long dicts_before = g_live_dicts;
    reset();
    g_cf_mult_returns_null = 1;
    NSDictionary *rep = [ud dictionaryRepresentation];
    ck(rep != nil && [rep objectForKey:(id)@"k_pref"] == argV && [rep objectForKey:(id)@"k_reg"] == regV,
       "dictionaryRepresentation preserves volatile domains when CFPrefs returns NULL");
    drain_pool();
    reset();
    NSDictionary *rep2 = [ud dictionaryRepresentation];
    ck(rep2 != nil && [rep2 objectForKey:(id)@"k_not_arr"] == sv && [rep2 objectForKey:(id)@"k_reg"] == regV,
       "dictionaryRepresentation merges non-NULL CFPrefs without leaking");
    drain_pool();
    ck(g_live_dicts == dicts_before, "dictionaryRepresentation leaks zero dicts");

    /* 6. setVolatileDomain: nil domainName raises and frees created dict. */
    long dicts_v = g_live_dicts;
    NSMutableDictionary *vd = [[NSMutableDictionary alloc] initWithCapacity:1];
    [vd setObject:sv forKeyedSubscript:(id)@"x"];
    int nil_dn_threw = 0;
    @try { [ud setVolatileDomain:vd forName:nil]; }
    @catch (NSException *e) { nil_dn_threw = 1; }
    [vd release];
    ck(nil_dn_threw && g_live_dicts == dicts_v, "setVolatileDomain:nil name throws without leaking dict");

    /* 7. setPersistentDomain: single CFPreferencesSetMultiple keeping overlapping keys. */
    NSMutableDictionary *pd = [[NSMutableDictionary alloc] initWithCapacity:2];
    [pd setObject:sv forKeyedSubscript:(id)@"k_pref"];
    [pd setObject:sv forKeyedSubscript:(id)@"k_new"];
    reset();
    [ud setPersistentDomain:pd forName:(id)@"suite"];
    ck(g_cf_set_mult_calls == 1 && g_cf_last_removed_count == 5 &&
       [g_cf_store objectForKey:(id)@"k_pref"] == sv && [g_cf_store objectForKey:(id)@"k_new"] == sv &&
       [g_cf_store objectForKey:(id)@"k_not_arr"] == nil,
       "setPersistentDomain: applies additions and removals in one call");
    [pd release];

    [ud release];
    [g_cf_store release];
    ck(g_live_dicts == 0 && g_live_cfarrays == 0, "zero leaked dictionaries and CFArrays");
    ck(!g_table_overflow, "mock object table did not overflow");
    ck(g_dead_messages == 0, "zero dead messages");
    return g_fails != 0;
}
