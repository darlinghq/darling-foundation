#import <Foundation/Foundation.h>
#import <stdio.h>
#import <string.h>

static int gFailures = 0;

#define CHECK(cond, msg) do { \
    if (!(cond)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, (msg)); \
        gFailures++; \
    } \
} while (0)

@interface KeyBox : NSObject {
    NSInteger _tag;
}
- (id)initWithTag:(NSInteger)tag;
- (NSInteger)tag;
@end

@implementation KeyBox
- (id)initWithTag:(NSInteger)tag {
    if ((self = [super init])) _tag = tag;
    return self;
}
- (NSInteger)tag { return _tag; }
- (NSUInteger)hash { return (NSUInteger)(_tag * 2654435761UL); }
- (BOOL)isEqual:(id)other {
    if (self == other) return YES;
    return [other isKindOfClass:[KeyBox class]] && _tag == [(KeyBox *)other tag];
}
@end

typedef struct {
    int key;
    int payload;
} CustomEntry;

static int gCustomHashCalls = 0;

static NSUInteger customEntryHash(const void *item, NSUInteger (*size)(const void *item))
{
    (void)size;
    gCustomHashCalls++;
    return (NSUInteger)(((const CustomEntry *)item)->key * 31 + 7);
}

static BOOL customEntryEqual(const void *a, const void *b, NSUInteger (*size)(const void *item))
{
    (void)size;
    return ((const CustomEntry *)a)->key == ((const CustomEntry *)b)->key;
}

@interface CustomPointerFunctions : NSPointerFunctions {
    NSUInteger (*_hashFn)(const void *item, NSUInteger (*size)(const void *item));
    BOOL (*_isEqualFn)(const void *item1, const void *item2, NSUInteger (*size)(const void *item));
    NSUInteger (*_sizeFn)(const void *item);
    NSString *(*_descFn)(const void *item);
    void *(*_acqFn)(const void *src, NSUInteger (*size)(const void *item), BOOL shouldCopy);
    void (*_relFn)(const void *item, NSUInteger (*size)(const void *item));
}
@end

@implementation CustomPointerFunctions
- (NSUInteger (*)(const void *, NSUInteger (*)(const void *)))hashFunction { return _hashFn; }
- (void)setHashFunction:(NSUInteger (*)(const void *, NSUInteger (*)(const void *)))fn { _hashFn = fn; }
- (BOOL (*)(const void *, const void *, NSUInteger (*)(const void *)))isEqualFunction { return _isEqualFn; }
- (void)setIsEqualFunction:(BOOL (*)(const void *, const void *, NSUInteger (*)(const void *)))fn { _isEqualFn = fn; }
- (NSUInteger (*)(const void *))sizeFunction { return _sizeFn; }
- (void)setSizeFunction:(NSUInteger (*)(const void *))fn { _sizeFn = fn; }
- (NSString *(*)(const void *))descriptionFunction { return _descFn; }
- (void)setDescriptionFunction:(NSString *(*)(const void *))fn { _descFn = fn; }
- (void *(*)(const void *, NSUInteger (*)(const void *), BOOL))acquireFunction { return _acqFn; }
- (void)setAcquireFunction:(void *(*)(const void *, NSUInteger (*)(const void *), BOOL))fn { _acqFn = fn; }
- (void (*)(const void *, NSUInteger (*)(const void *)))relinquishFunction { return _relFn; }
- (void)setRelinquishFunction:(void (*)(const void *, NSUInteger (*)(const void *)))fn { _relFn = fn; }
- (BOOL)usesStrongWriteBarrier { return NO; }
- (void)setUsesStrongWriteBarrier:(BOOL)flag { (void)flag; }
- (BOOL)usesWeakReadAndWriteBarriers { return NO; }
- (void)setUsesWeakReadAndWriteBarriers:(BOOL)flag { (void)flag; }
- (id)copyWithZone:(NSZone *)zone
{
    CustomPointerFunctions *copy = [[[self class] allocWithZone:zone] init];
    copy->_hashFn = _hashFn;
    copy->_isEqualFn = _isEqualFn;
    copy->_sizeFn = _sizeFn;
    copy->_descFn = _descFn;
    copy->_acqFn = _acqFn;
    copy->_relFn = _relFn;
    return copy;
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    /* 1. Object personality with capacity > 1: equal distinct objects must hash
     * to the same bucket across member:, containsObject:, NSHashGet,
     * NSHashInsertIfAbsent, NSHashInsertKnownAbsent, and removeObject:. */
    {
        NSHashTable *t = [[NSHashTable alloc]
            initWithOptions:(NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality)
                   capacity:32];
        NSMutableArray *originals = [NSMutableArray array];
        int i;
        for (i = 0; i < 64; i++) {
            KeyBox *orig = [[[KeyBox alloc] initWithTag:i] autorelease];
            [originals addObject:orig];
            [t addObject:orig];
        }
        CHECK([t count] == 64, "strong table has 64 entries");

        int memberHits = 0, containsHits = 0, hashGetHits = 0, insertIfAbsentHits = 0;
        for (i = 0; i < 64; i++) {
            KeyBox *probe = [[[KeyBox alloc] initWithTag:i] autorelease];
            KeyBox *orig = [originals objectAtIndex:(NSUInteger)i];
            if ([t member:probe] == orig) memberHits++;
            if ([t containsObject:probe]) containsHits++;
            if ((id)NSHashGet(t, probe) == orig) hashGetHits++;
            if ((id)NSHashInsertIfAbsent(t, probe) == orig) insertIfAbsentHits++;
            /* Adding an equal distinct instance must not create a duplicate. */
            [t addObject:probe];
        }
        CHECK(memberHits == 64, "member: finds all 64 equal distinct objects");
        CHECK(containsHits == 64, "containsObject: finds all 64 equal distinct objects");
        CHECK(hashGetHits == 64, "NSHashGet finds all 64 equal distinct objects");
        CHECK(insertIfAbsentHits == 64, "NSHashInsertIfAbsent returns existing for all 64");
        CHECK([t count] == 64, "addObject: with equal distinct objects does not duplicate");

        /* NSHashInsertKnownAbsent must raise when an equal distinct object is present. */
        BOOL raisedDuplicate = NO;
        KeyBox *dup = [[[KeyBox alloc] initWithTag:17] autorelease];
        @try {
            NSHashInsertKnownAbsent(t, dup);
        } @catch (NSException *ex) {
            raisedDuplicate = [[ex name] isEqualToString:NSInvalidArgumentException];
        }
        CHECK(raisedDuplicate, "NSHashInsertKnownAbsent raises on equal distinct object");

        /* Removing by an equal distinct object must remove all 64. */
        for (i = 0; i < 64; i++) {
            KeyBox *probe = [[[KeyBox alloc] initWithTag:i] autorelease];
            [t removeObject:probe];
        }
        CHECK([t count] == 0, "removeObject: removes all 64 by equal distinct objects");
        [t release];
    }

    /* 2. String interning with NSMutableString probes and immutable NSString copies. */
    {
        NSHashTable *t = [[NSHashTable alloc]
            initWithOptions:(NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality)
                   capacity:32];
        NSMutableArray *interned = [NSMutableArray array];
        int i;
        int mismatches = 0;
        for (i = 0; i < 64; i++) {
            NSMutableString *s = [NSMutableString stringWithFormat:@"activity-log-piece-%d", i];
            NSString *existing = (NSString *)NSHashGet(t, s);
            if (existing == nil) {
                NSString *copy = [[s copy] autorelease];
                NSHashInsertKnownAbsent(t, copy);
                [interned addObject:copy];
            } else {
                mismatches++;
            }
        }
        CHECK(mismatches == 0 && [t count] == 64, "initial intern pass inserts 64 unique strings");

        int round2Throws = 0;
        int round2Hits = 0;
        for (i = 0; i < 64; i++) {
            NSMutableString *probe = [NSMutableString stringWithFormat:@"activity-log-piece-%d", i];
            NSString *existing = (NSString *)NSHashGet(t, probe);
            if (existing == [interned objectAtIndex:(NSUInteger)i]) {
                round2Hits++;
            } else {
                NSString *copy = [[probe copy] autorelease];
                @try {
                    NSHashInsertKnownAbsent(t, copy);
                } @catch (NSException *ex) {
                    round2Throws++;
                }
            }
        }
        CHECK(round2Hits == 64, "round 2 NSHashGet hits all 64 equal mutable probes");
        CHECK(round2Throws == 0, "round 2 intern never misses then collides in NSHashInsertKnownAbsent");
        [t release];
    }

    /* 3. Weak-memory NSHashTable with object personality. */
    {
        NSHashTable *wt = [[NSHashTable alloc]
            initWithOptions:(NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPersonality)
                   capacity:32];
        NSMutableArray *keepers = [NSMutableArray array];
        int i;
        for (i = 0; i < 32; i++) {
            KeyBox *box = [[[KeyBox alloc] initWithTag:100 + i] autorelease];
            [keepers addObject:box];
            [wt addObject:box];
        }
        int weakHits = 0;
        for (i = 0; i < 32; i++) {
            KeyBox *probe = [[[KeyBox alloc] initWithTag:100 + i] autorelease];
            if ([wt member:probe] == [keepers objectAtIndex:(NSUInteger)i]) {
                weakHits++;
            }
        }
        CHECK(weakHits == 32, "weakObjects table finds all 32 equal distinct objects");
        [wt release];
    }

    /* 4. Custom NSPointerFunctions hashFunction is invoked and round-trips via -pointerFunctions,
     * including explicit NULL hashFunction override. */
    {
        NSPointerFunctions *pf = [NSPointerFunctions pointerFunctionsWithOptions:
            (NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality)];
        pf.hashFunction = customEntryHash;
        pf.isEqualFunction = customEntryEqual;

        NSHashTable *ct = [[NSHashTable alloc] initWithPointerFunctions:pf capacity:32];
        NSPointerFunctions *roundTrip = [ct pointerFunctions];
        CHECK(roundTrip.hashFunction == customEntryHash,
              "pointerFunctions preserves custom hashFunction");
        CHECK(roundTrip.isEqualFunction == customEntryEqual,
              "pointerFunctions preserves custom isEqualFunction");

        CustomEntry stored[16];
        CustomEntry probes[16];
        int i;
        gCustomHashCalls = 0;
        for (i = 0; i < 16; i++) {
            stored[i].key = i + 1;
            stored[i].payload = (i + 1) * 10;
            probes[i].key = i + 1;
            probes[i].payload = -1;
            NSHashInsertKnownAbsent(ct, &stored[i]);
        }
        CHECK(gCustomHashCalls >= 16, "custom hashFunction invoked on insert");

        int beforeLookup = gCustomHashCalls;
        int customHits = 0;
        for (i = 0; i < 16; i++) {
            CustomEntry *found = (CustomEntry *)NSHashGet(ct, &probes[i]);
            if (found == &stored[i] && found->payload == (i + 1) * 10) {
                customHits++;
            }
        }
        CHECK(gCustomHashCalls > beforeLookup, "custom hashFunction invoked on lookup");
        CHECK(customHits == 16, "custom hashFunction finds all 16 distinct structs");

        /* Copy preserves custom hashFunction. */
        NSHashTable *ctCopy = [ct copy];
        CHECK([ctCopy pointerFunctions].hashFunction == customEntryHash,
              "copy preserves custom hashFunction");
        CHECK((CustomEntry *)NSHashGet(ctCopy, &probes[7]) == &stored[7],
              "copy looks up using preserved custom hashFunction");
        [ctCopy release];
        [ct release];

        /* Explicit NULL hashFunction must round-trip as NULL, not personality default. */
        NSPointerFunctions *nullHashPF = [NSPointerFunctions pointerFunctionsWithOptions:
            (NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality)];
        nullHashPF.hashFunction = NULL;
        NSHashTable *nt = [[NSHashTable alloc] initWithPointerFunctions:nullHashPF capacity:8];
        CHECK([nt pointerFunctions].hashFunction == NULL,
              "pointerFunctions preserves explicit NULL hashFunction");
        [nt release];
    }

    /* 5. CString personality hashes by string content, not pointer address. */
    {
        NSHashTable *st = [[NSHashTable alloc]
            initWithOptions:(NSPointerFunctionsOpaqueMemory | NSPointerFunctionsCStringPersonality)
                   capacity:32];
        char buf1[32];
        char buf2[32];
        strcpy(buf1, "darling-hash-table-cstring");
        strcpy(buf2, "darling-hash-table-cstring");
        NSHashInsert(st, buf1);
        CHECK(NSHashGet(st, buf2) == buf1,
              "CString personality finds equal C string at different address");
        [st release];
    }

    /* 6. ObjectPointer personality keeps identity semantics. */
    {
        NSHashTable *idTable = [[NSHashTable alloc]
            initWithOptions:(NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality)
                   capacity:32];
        KeyBox *a = [[[KeyBox alloc] initWithTag:42] autorelease];
        KeyBox *b = [[[KeyBox alloc] initWithTag:42] autorelease];
        [idTable addObject:a];
        [idTable addObject:b];
        CHECK([idTable count] == 2, "ObjectPointer personality keeps both equal distinct instances");
        CHECK([idTable member:a] == a && [idTable member:b] == b,
              "ObjectPointer personality matches by identity");
        [idTable release];
    }

    /* 7. Default init grows beyond 1 bucket and still finds equal distinct objects. */
    {
        NSHashTable *def = [[NSHashTable alloc] init];
        NSMutableArray *origs = [NSMutableArray array];
        int i;
        for (i = 0; i < 16; i++) {
            KeyBox *box = [[[KeyBox alloc] initWithTag:200 + i] autorelease];
            [origs addObject:box];
            [def addObject:box];
        }
        int defHits = 0;
        for (i = 0; i < 16; i++) {
            KeyBox *probe = [[[KeyBox alloc] initWithTag:200 + i] autorelease];
            if ([def member:probe] == [origs objectAtIndex:(NSUInteger)i]) {
                defHits++;
            }
        }
        CHECK(defHits == 16, "default init table finds all 16 equal distinct objects");
        [def release];
    }

    /* 8. Legacy NSCreateHashTable continues to work and -pointerFunctions does not
     * expose aliased legacy NSHashTableCallBacks pointers. */
    {
        NSPointerFunctions *defaultPF = [NSPointerFunctions pointerFunctionsWithOptions:0];
        NSHashTable *legacy = NSCreateHashTable(NSObjectHashCallBacks, 32);
        KeyBox *a = [[[KeyBox alloc] initWithTag:99] autorelease];
        KeyBox *b = [[[KeyBox alloc] initWithTag:99] autorelease];
        NSHashInsertKnownAbsent(legacy, a);
        CHECK((id)NSHashGet(legacy, b) == a, "legacy NSCreateHashTable finds equal object");
        NSPointerFunctions *lpf = [legacy pointerFunctions];
        CHECK(lpf != nil, "legacy table pointerFunctions returns non-nil");
        CHECK(lpf.hashFunction == defaultPF.hashFunction &&
              lpf.isEqualFunction == defaultPF.isEqualFunction &&
              lpf.acquireFunction == defaultPF.acquireFunction &&
              lpf.relinquishFunction == defaultPF.relinquishFunction,
              "legacy table pointerFunctions does not leak aliased legacy callbacks");
        NSFreeHashTable(legacy);
    }

    /* 9. Custom NSPointerFunctions subclass (non-NSConcretePointerFunctions) works
     * without reading past subclass ivars. */
    {
        CustomPointerFunctions *cpf = [[[CustomPointerFunctions alloc] init] autorelease];
        cpf.hashFunction = customEntryHash;
        cpf.isEqualFunction = customEntryEqual;
        NSHashTable *subTable = [[NSHashTable alloc] initWithPointerFunctions:cpf capacity:32];
        CustomEntry stored[8];
        CustomEntry probes[8];
        int i;
        gCustomHashCalls = 0;
        for (i = 0; i < 8; i++) {
            stored[i].key = 500 + i;
            stored[i].payload = i * 3;
            probes[i].key = 500 + i;
            probes[i].payload = -1;
            NSHashInsertKnownAbsent(subTable, &stored[i]);
        }
        int subHits = 0;
        for (i = 0; i < 8; i++) {
            CustomEntry *found = (CustomEntry *)NSHashGet(subTable, &probes[i]);
            if (found == &stored[i] && found->payload == i * 3) {
                subHits++;
            }
        }
        CHECK(gCustomHashCalls >= 16, "custom NSPointerFunctions subclass hashFunction invoked");
        CHECK(subHits == 8, "custom NSPointerFunctions subclass finds all 8 distinct entries");
        CHECK([subTable pointerFunctions].hashFunction == customEntryHash,
              "custom subclass hashFunction round-trips via pointerFunctions");
        [subTable release];
    }

    [pool release];

    if (gFailures == 0) {
        printf("PASS: hashtable-hash-function\n");
        return 0;
    }
    fprintf(stderr, "FAILED %d checks\n", gFailures);
    return 1;
}
