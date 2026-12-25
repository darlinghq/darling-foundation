// Copyright (C) 2026 Darling Team
//
// KVO: NSKeyValueNestedProperty must remove observers from the exact child objects it registered on,
// even when the relationship getter returns fresh/transient objects (e.g. a computed array of fresh
// NSDictionary instances) or when overlapping willChange/didChange pairs occur.
//
// macOS 26.1 (25B78, arm64) black-box probes:
// - X75: direct addObserver:forKeyPath: across an NSArray (plain NSArray, computed NSArray of fresh
//   NSDictionary, and +keyPathsForValuesAffecting... crossing an NSArray) raises NSInvalidArgumentException.
// - P20: NSPopUpButton displayValues.title bindings succeed and element dicts have observationInfo != NULL,
//   while Foundation raises NSInternalInconsistencyException on non-KVO-compliant to-one computed getters.
// The collection tests below cover Darling's existing #209/#279 collection member-forwarding path;
// testComputedToOneStillRaises covers macOS to-one raise parity.
#import <Foundation/Foundation.h>

static int failures;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: line %d: ", __LINE__); printf(__VA_ARGS__); printf("\n"); failures++; } } while (0)

@interface KVOTraceObserver : NSObject {
@public
    int hits;
    NSMutableArray *observedValues;
}
@end

@implementation KVOTraceObserver
- (id)init
{
    if ((self = [super init]))
    {
        observedValues = [NSMutableArray new];
    }
    return self;
}
- (void)dealloc
{
    [observedValues release];
    [super dealloc];
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    hits++;
    id val = [change objectForKey:NSKeyValueChangeNewKey];
    if (val != nil)
    {
        [observedValues addObject:val];
    }
}
@end

@interface TransientOption : NSObject {
    NSString *_selectedTitle;
    int _generation;
}
@property (copy) NSString *selectedTitle;
@end

@implementation TransientOption
@synthesize selectedTitle = _selectedTitle;
- (void)dealloc
{
    [_selectedTitle release];
    [super dealloc];
}
- (NSArray *)displayValues
{
    // Intentionally return a brand-new NSDictionary instance on every KVC read.
    _generation++;
    NSDictionary *dict = [NSDictionary dictionaryWithObjectsAndKeys:
        (_selectedTitle ?: @"Swift"), @"title",
        [NSNumber numberWithInt:_generation], @"gen",
        nil];
    return [NSArray arrayWithObject:dict];
}
@end

@interface KVOMember : NSObject {
    NSString *_name;
}
@property (copy) NSString *name;
@end

@implementation KVOMember
@synthesize name = _name;
- (void)dealloc
{
    [_name release];
    [super dealloc];
}
@end

@interface KVOContainer : NSObject {
    NSArray *_items;
    KVOMember *_child;
    KVOMember *_alt;
    KVOContainer *_mid;
    KVOMember *_leaf;
}
@property (retain) NSArray *items;
@property (retain) KVOMember *child;
@property (retain) KVOMember *alt;
@property (retain) KVOContainer *mid;
@property (retain) KVOMember *leaf;
@property (readonly) NSString *summary;
@property (readonly) NSString *combined;
- (void)setAltUnnotified:(KVOMember *)m;
@end

@implementation KVOContainer
@synthesize items = _items;
@synthesize child = _child;
@synthesize alt = _alt;
@synthesize mid = _mid;
@synthesize leaf = _leaf;
- (void)dealloc
{
    [_items release];
    [_child release];
    [_alt release];
    [_mid release];
    [_leaf release];
    [super dealloc];
}
- (void)setAltUnnotified:(KVOMember *)m
{
    [_alt autorelease];
    _alt = [m retain];
}
- (NSString *)summary
{
    NSMutableArray *names = [NSMutableArray array];
    for (KVOMember *m in _items)
    {
        [names addObject:(m.name ?: @"")];
    }
    return [names componentsJoinedByString:@","];
}
+ (NSSet *)keyPathsForValuesAffectingSummary
{
    return [NSSet setWithObject:@"items.name"];
}
- (NSString *)combined
{
    return [NSString stringWithFormat:@"%@:%@", (_child.name ?: @""), (_alt.name ?: @"")];
}
+ (NSSet *)keyPathsForValuesAffectingCombined
{
    return [NSSet setWithObjects:@"child.name", @"alt.name", nil];
}
@end

static void testComputedCollectionSamePool(void)
{
    @autoreleasepool {
        TransientOption *opt = [[TransientOption new] autorelease];
        opt.selectedTitle = @"Swift";
        KVOTraceObserver *obs = [[KVOTraceObserver new] autorelease];

        [opt addObserver:obs forKeyPath:@"displayValues.title" options:NSKeyValueObservingOptionNew context:NULL];

        BOOL threw = NO;
        @try {
            [opt willChangeValueForKey:@"displayValues"];
            opt.selectedTitle = @"Objective-C";
            [opt didChangeValueForKey:@"displayValues"];

            [opt willChangeValueForKey:@"displayValues"];
            opt.selectedTitle = @"None";
            [opt didChangeValueForKey:@"displayValues"];
        } @catch (NSException *e) {
            printf("FAIL: testComputedCollectionSamePool threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "computed fresh NSDictionary array change threw NSRangeException");
        CHECK(obs->hits == 2, "samePool hits=%d, want 2", obs->hits);

        threw = NO;
        @try {
            [opt removeObserver:obs forKeyPath:@"displayValues.title"];
        } @catch (NSException *e) {
            printf("FAIL: testComputedCollectionSamePool remove threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "removeObserver on computed collection threw");
    }
}

static void testComputedCollectionAfterPoolDrain(void)
{
    @autoreleasepool {
        TransientOption *opt = [TransientOption new];
        opt.selectedTitle = @"Swift";
        KVOTraceObserver *obs = [KVOTraceObserver new];

        @autoreleasepool {
            [opt addObserver:obs forKeyPath:@"displayValues.title" options:NSKeyValueObservingOptionNew context:NULL];
        }
        // The NSDictionary observed during addObserver may already be deallocated here.
        BOOL threw = NO;
        @try {
            [opt willChangeValueForKey:@"displayValues"];
            opt.selectedTitle = @"Metal";
            [opt didChangeValueForKey:@"displayValues"];
        } @catch (NSException *e) {
            printf("FAIL: testComputedCollectionAfterPoolDrain change threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "computed change after pool drain threw");
        CHECK(obs->hits == 1, "afterPoolDrain change hits=%d, want 1", obs->hits);

        @autoreleasepool {
            [opt willChangeValueForKey:@"displayValues"];
            opt.selectedTitle = @"Swift";
            [opt didChangeValueForKey:@"displayValues"];
        }
        threw = NO;
        @try {
            [opt removeObserver:obs forKeyPath:@"displayValues.title"];
        } @catch (NSException *e) {
            printf("FAIL: testComputedCollectionAfterPoolDrain remove threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "removeObserver after pool drain threw");

        [obs release];
        [opt release];
    }
}

@interface ComputedToOne : NSObject {
    NSString *_label;
}
@property (copy) NSString *label;
@end

@implementation ComputedToOne
@synthesize label = _label;
- (void)dealloc
{
    [_label release];
    [super dealloc];
}
- (NSDictionary *)child
{
    // A new dictionary on every read, as macOS sees for a computed to-one value.
    return [NSDictionary dictionaryWithObject:(_label ?: @"A") forKey:@"title"];
}
@end

// A to-one value (not a collection) keeps raising when its getter returns fresh objects. macOS 26.1 raises
// NSInternalInconsistencyException ("Cannot update/remove ... most likely because"); Darling raises NSRangeException
// from its unregistered-observer check, a known difference outside this PR, so any NSException is accepted.
static void testComputedToOneStillRaises(void)
{
    @autoreleasepool {
        ComputedToOne *s = [[ComputedToOne new] autorelease];
        KVOTraceObserver *obs = [[KVOTraceObserver new] autorelease];
        [s addObserver:obs forKeyPath:@"child.title" options:0 context:NULL];

        BOOL changeRaised = NO;
        @try {
            [s willChangeValueForKey:@"child"];
            s.label = @"B";
            [s didChangeValueForKey:@"child"];
        } @catch (NSException *e) {
            changeRaised = YES;
        }
        CHECK(changeRaised, "to-one change did not raise");

        BOOL removeRaised = NO;
        @try {
            [s removeObserver:obs forKeyPath:@"child.title"];
        } @catch (NSException *e) {
            removeRaised = YES;
        }
        CHECK(removeRaised, "to-one removeObserver did not raise");
    }
}

static void testOverlappingWillDidChange(void)
{
    @autoreleasepool {
        KVOMember *m1 = [[KVOMember new] autorelease]; m1.name = @"m1";
        KVOMember *m2 = [[KVOMember new] autorelease]; m2.name = @"m2";
        KVOMember *m3 = [[KVOMember new] autorelease]; m3.name = @"m3";
        KVOContainer *c = [[KVOContainer new] autorelease];
        c.items = [NSArray arrayWithObject:m1];
        KVOTraceObserver *obs = [[KVOTraceObserver new] autorelease];
        [c addObserver:obs forKeyPath:@"items.name" options:NSKeyValueObservingOptionNew context:NULL];

        BOOL threw = NO;
        @try {
            [c willChangeValueForKey:@"items"];
            c.items = [NSArray arrayWithObject:m2]; // nested will/did moves registration m1 -> m2
            [c willChangeValueForKey:@"items"];
            // Manual nested replacement between outer willChange and outer didChange:
            [c willChangeValueForKey:@"items"];
            // swap underlying array via ivar/setItems without skipping outer
            c.items = [NSArray arrayWithObject:m3];
            [c didChangeValueForKey:@"items"];
            [c didChangeValueForKey:@"items"];
            [c didChangeValueForKey:@"items"];
        } @catch (NSException *e) {
            printf("FAIL: testOverlappingWillDidChange threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "overlapping will/did threw");

        obs->hits = 0;
        m1.name = @"m1-updated";
        CHECK(obs->hits == 0, "m1 still observed after overlapping change: hits=%d", obs->hits);
        m2.name = @"m2-updated";
        CHECK(obs->hits == 0, "m2 still observed after overlapping change: hits=%d", obs->hits);
        m3.name = @"m3-updated";
        CHECK(obs->hits == 1, "m3 not observed after overlapping change: hits=%d", obs->hits);

        @try {
            [c removeObserver:obs forKeyPath:@"items.name"];
        } @catch (NSException *e) {
            printf("FAIL: overlapping removeObserver threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
            failures++;
        }
    }
}

static void testRetainedAndDuplicatePaths(void)
{
    @autoreleasepool {
        // 1. To-one child.name
        KVOMember *c1 = [[KVOMember new] autorelease]; c1.name = @"c1";
        KVOMember *c2 = [[KVOMember new] autorelease]; c2.name = @"c2";
        KVOContainer *owner = [[KVOContainer new] autorelease];
        owner.child = c1;
        KVOTraceObserver *obs1 = [[KVOTraceObserver new] autorelease];
        [owner addObserver:obs1 forKeyPath:@"child.name" options:NSKeyValueObservingOptionNew context:NULL];
        c1.name = @"c1b";
        CHECK(obs1->hits == 1, "child.name c1b hits=%d, want 1", obs1->hits);
        owner.child = c2;
        CHECK(obs1->hits == 2, "child.name replace hits=%d, want 2", obs1->hits);
        obs1->hits = 0;
        c1.name = @"c1c";
        CHECK(obs1->hits == 0, "old child still observed: hits=%d", obs1->hits);
        c2.name = @"c2b";
        CHECK(obs1->hits == 1, "new child not observed: hits=%d", obs1->hits);
        [owner removeObserver:obs1 forKeyPath:@"child.name"];
        obs1->hits = 0;
        c2.name = @"c2c";
        CHECK(obs1->hits == 0, "child.name after remove hits=%d, want 0", obs1->hits);

        // 2. 3-level nested path mid.leaf.name
        KVOMember *l1 = [[KVOMember new] autorelease]; l1.name = @"l1";
        KVOMember *l2 = [[KVOMember new] autorelease]; l2.name = @"l2";
        KVOContainer *mid1 = [[KVOContainer new] autorelease]; mid1.leaf = l1;
        KVOContainer *mid2 = [[KVOContainer new] autorelease]; mid2.leaf = l2;
        KVOContainer *root = [[KVOContainer new] autorelease]; root.mid = mid1;
        KVOTraceObserver *obs3 = [[KVOTraceObserver new] autorelease];
        [root addObserver:obs3 forKeyPath:@"mid.leaf.name" options:NSKeyValueObservingOptionNew context:NULL];
        l1.name = @"l1b";
        CHECK(obs3->hits == 1, "3-level l1b hits=%d, want 1", obs3->hits);
        root.mid = mid2;
        obs3->hits = 0;
        l1.name = @"l1c";
        CHECK(obs3->hits == 0, "3-level old l1 still observed: hits=%d", obs3->hits);
        l2.name = @"l2b";
        CHECK(obs3->hits == 1, "3-level l2b hits=%d, want 1", obs3->hits);
        [root removeObserver:obs3 forKeyPath:@"mid.leaf.name"];
        obs3->hits = 0;
        l2.name = @"l2c";
        CHECK(obs3->hits == 0, "3-level after remove hits=%d, want 0", obs3->hits);

        // 3. Dependent key summary depending on items.name + duplicate array member @[d, d]
        KVOMember *d = [[KVOMember new] autorelease]; d.name = @"d0";
        KVOMember *e = [[KVOMember new] autorelease]; e.name = @"e0";
        KVOContainer *depOwner = [[KVOContainer new] autorelease];
        depOwner.items = [NSArray arrayWithObjects:d, d, nil];
        KVOTraceObserver *obsDep = [[KVOTraceObserver new] autorelease];
        KVOTraceObserver *obsDup = [[KVOTraceObserver new] autorelease];
        [depOwner addObserver:obsDep forKeyPath:@"summary" options:NSKeyValueObservingOptionNew context:NULL];
        [depOwner addObserver:obsDup forKeyPath:@"items.name" options:NSKeyValueObservingOptionNew context:NULL];

        d.name = @"d1";
        CHECK(obsDep->hits >= 1, "dependent items.name member update hits=%d", obsDep->hits);
        CHECK(obsDup->hits >= 1, "duplicate items.name member update hits=%d", obsDup->hits);

        BOOL threw = NO;
        @try {
            depOwner.items = [NSArray arrayWithObject:e];
        } @catch (NSException *ex) {
            printf("FAIL: duplicate replace threw %s: %s\n", [[ex name] UTF8String], [[ex reason] UTF8String]);
            threw = YES;
        }
        CHECK(!threw, "replacing duplicate array threw");
        obsDep->hits = 0;
        obsDup->hits = 0;
        d.name = @"d2";
        CHECK(obsDep->hits == 0 && obsDup->hits == 0, "duplicate member still observed after replace: dep=%d dup=%d", obsDep->hits, obsDup->hits);
        e.name = @"e1";
        CHECK(obsDep->hits >= 1 && obsDup->hits == 1, "new member after duplicate replace: dep=%d dup=%d", obsDep->hits, obsDup->hits);

        [depOwner removeObserver:obsDep forKeyPath:@"summary"];
        [depOwner removeObserver:obsDup forKeyPath:@"items.name"];
        obsDep->hits = 0;
        obsDup->hits = 0;
        e.name = @"e2";
        CHECK(obsDep->hits == 0 && obsDup->hits == 0, "after remove both: dep=%d dup=%d", obsDep->hits, obsDup->hits);
    }
}

static int gNoWeakLiveCount;
static int gLiveNoWeakArrayCount;
static id gLiveNoWeaks[32];

@interface NoWeakMember : NSObject {
    NSString *_title;
}
@property (copy) NSString *title;
@end

@implementation NoWeakMember
@synthesize title = _title;
- (id)init
{
    if ((self = [super init]))
    {
        if (gLiveNoWeakArrayCount < 32)
        {
            gLiveNoWeaks[gLiveNoWeakArrayCount++] = self;
        }
        gNoWeakLiveCount++;
    }
    return self;
}
- (void)dealloc
{
    int i;
    for (i = 0; i < gLiveNoWeakArrayCount; i++)
    {
        if (gLiveNoWeaks[i] == self)
        {
            int j;
            for (j = i; j < gLiveNoWeakArrayCount - 1; j++)
            {
                gLiveNoWeaks[j] = gLiveNoWeaks[j + 1];
            }
            gLiveNoWeaks[--gLiveNoWeakArrayCount] = nil;
            break;
        }
    }
    [_title release];
    gNoWeakLiveCount--;
    [super dealloc];
}
- (BOOL)allowsWeakReference
{
    return NO;
}
@end

@interface NoWeakOwner : NSObject
@end

@implementation NoWeakOwner
- (NSArray *)noWeakValues
{
    NoWeakMember *m = [[NoWeakMember new] autorelease];
    m.title = @"v";
    return [NSArray arrayWithObject:m];
}
@end

static void testNonWeakCollectionMember(void)
{
    gNoWeakLiveCount = 0;
    @autoreleasepool {
        NoWeakOwner *owner = [NoWeakOwner new];
        KVOTraceObserver *obs = [KVOTraceObserver new];

        @autoreleasepool {
            [owner addObserver:obs forKeyPath:@"noWeakValues.title" options:NSKeyValueObservingOptionNew context:NULL];
        }
        CHECK(gNoWeakLiveCount == 1, "non-weak member live count after add=%d, want 1", gNoWeakLiveCount);
        obs->hits = 0;
        if (gNoWeakLiveCount == 1)
        {
            ((NoWeakMember *)gLiveNoWeaks[0]).title = @"changed";
            CHECK(obs->hits == 1, "non-weak member title change hits=%d, want 1", obs->hits);
        }

        BOOL threw = NO;
        @autoreleasepool {
            @try {
                [owner willChangeValueForKey:@"noWeakValues"];
                [owner didChangeValueForKey:@"noWeakValues"];
            } @catch (NSException *e) {
                printf("FAIL: testNonWeakCollectionMember change threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
                threw = YES;
            }
        }
        CHECK(!threw, "non-weak member change threw");
        CHECK(gNoWeakLiveCount == 1, "non-weak member live count after change=%d, want 1", gNoWeakLiveCount);
        obs->hits = 0;
        if (gNoWeakLiveCount == 1)
        {
            ((NoWeakMember *)gLiveNoWeaks[0]).title = @"changed2";
            CHECK(obs->hits == 1, "non-weak member second title change hits=%d, want 1", obs->hits);
        }

        threw = NO;
        @autoreleasepool {
            @try {
                [owner removeObserver:obs forKeyPath:@"noWeakValues.title"];
            } @catch (NSException *e) {
                printf("FAIL: testNonWeakCollectionMember remove threw %s: %s\n", [[e name] UTF8String], [[e reason] UTF8String]);
                threw = YES;
            }
        }
        CHECK(!threw, "non-weak member remove threw");
        CHECK(gNoWeakLiveCount == 0, "non-weak member live count after remove=%d, want 0", gNoWeakLiveCount);

        [obs release];
        [owner release];
    }
}

static void testRemovalContextMatching(void)
{
    @autoreleasepool {
        KVOMember *m1 = [[KVOMember new] autorelease]; m1.name = @"m1";
        KVOMember *m2 = [[KVOMember new] autorelease]; m2.name = @"m2";
        KVOContainer *c = [[KVOContainer new] autorelease];
        c.child = m1;
        c.alt = m2;
        KVOTraceObserver *obs = [[KVOTraceObserver new] autorelease];
        [c addObserver:obs forKeyPath:@"combined" options:NSKeyValueObservingOptionNew context:NULL];

        // m1 is registered only under child's property context (propChild), not alt's (propAlt).
        [c setAltUnnotified:m1];
        BOOL raised = NO;
        NSString *exName = nil;
        @try {
            [c willChangeValueForKey:@"alt"];
            [c didChangeValueForKey:@"alt"];
        } @catch (NSException *e) {
            raised = YES;
            exName = [e name];
        }
        CHECK(raised && [exName isEqualToString:NSRangeException], "alt didChange raised=%d name=%s, want NSRangeException", raised, [exName UTF8String]);

        obs->hits = 0;
        m1.name = @"still-observed";
        CHECK(obs->hits >= 1, "child.name observer on m1 was stolen by alt removal: hits=%d", obs->hits);
    }
}

int main(void)
{
    testComputedCollectionSamePool();
    testComputedCollectionAfterPoolDrain();
    testOverlappingWillDidChange();
    testRetainedAndDuplicatePaths();
    testNonWeakCollectionMember();
    // Last: raises mid-notification leave stale recursion/observationInfo state that could disturb later tests.
    testComputedToOneStillRaises();
    testRemovalContextMatching();

    if (failures) return 1;
    printf("PASS: kvo_nested_computed_collection_change\n");
    return 0;
}
