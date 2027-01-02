// Copyright (C) 2026 Darling Team
//
// Regression test for NSMapTable / NSHashTable weak zeroing, read barriers,
// dictionaryRepresentation, fast enumeration, count/hash consistency, keyed
// archiving after weak death, and NSHashTable element replacement ordering.
// No ARC; ppc-GCC compatible.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures = 0;
static int liveTracked = 0;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) {
        failures++;
    }
}

@interface TrackedItem : NSObject {
    NSUInteger _tag;
}
- (id)initWithTag:(NSUInteger)tag;
- (NSUInteger)tag;
@end

@implementation TrackedItem
- (id)initWithTag:(NSUInteger)tag
{
    self = [super init];
    if (self != nil) {
        _tag = tag;
        liveTracked++;
    }
    return self;
}
- (NSUInteger)tag { return _tag; }
- (void)dealloc
{
    liveTracked--;
    [super dealloc];
}
@end

@interface ChildHolder : NSObject {
    NSUInteger _ident;
    id _child;
    BOOL *_deallocFlag;
}
- (id)initWithIdent:(NSUInteger)ident child:(id)child deallocFlag:(BOOL *)flag;
- (id)child;
@end

@implementation ChildHolder
- (id)initWithIdent:(NSUInteger)ident child:(id)child deallocFlag:(BOOL *)flag
{
    self = [super init];
    if (self != nil) {
        _ident = ident;
        _child = [child retain];
        _deallocFlag = flag;
    }
    return self;
}
- (id)child { return _child; }
- (NSUInteger)hash { return _ident; }
- (BOOL)isEqual:(id)other
{
    if (![other isKindOfClass:[ChildHolder class]]) {
        return NO;
    }
    return _ident == ((ChildHolder *)other)->_ident;
}
- (void)dealloc
{
    if (_deallocFlag != NULL) {
        *_deallocFlag = YES;
    }
    [_child release];
    [super dealloc];
}
@end

static void testWeakValuesAndZeroedOptions(void)
{
    liveTracked = 0;
    NSMapTable *t = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                              valueOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPersonality
                                                  capacity:0];
    TrackedItem *k1 = [[TrackedItem alloc] initWithTag:1];
    TrackedItem *v1 = [[TrackedItem alloc] initWithTag:10];
    TrackedItem *v2 = [[TrackedItem alloc] initWithTag:20];
    [t setObject:v1 forKey:k1];
    [t setObject:v2 forKey:@"k2"];
    [k1 release];
    [v1 release];
    expect("strong-to-weak map does not retain weak value", liveTracked == 2);

    NSArray *vals = nil;
    NSArray *keys = nil;
    NSDictionary *dict = nil;
    BOOL dictThrew = NO;
    NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
    vals = [[[t objectEnumerator] allObjects] retain];
    keys = [[[t keyEnumerator] allObjects] retain];
    @try {
        dict = [[t dictionaryRepresentation] retain];
    } @catch (NSException *ex) {
        dictThrew = YES;
    }
    [inner drain];

    expect("objectEnumerator skips dead weak value and yields live value",
           [vals count] == 1 && [vals objectAtIndex:0] == v2);
    expect("keyEnumerator skips dead weak value and yields live key",
           [keys count] == 1 && [[keys objectAtIndex:0] isEqual:@"k2"]);
    expect("dictionaryRepresentation does not throw on dead weak value and keeps live entry",
           !dictThrew && dict != nil && [dict count] == 1 && [dict objectForKey:@"k2"] == v2);
    [vals release];
    [keys release];
    [dict release];
    TrackedItem *v3 = [[TrackedItem alloc] initWithTag:30];
    TrackedItem *v4 = [[TrackedItem alloc] initWithTag:40];
    [t setObject:v3 forKey:@"ephemeral"];
    [v3 release];
    expect("NSMapMember returns NO after weak value died",
           !NSMapMember(t, @"ephemeral", NULL, NULL));
    BOOL insertedAfterDeath = NO;
    NSAutoreleasePool *p1 = [[NSAutoreleasePool alloc] init];
    insertedAfterDeath = (NSMapInsertIfAbsent(t, @"ephemeral", v4) == NULL &&
                          [t objectForKey:@"ephemeral"] == v4);
    [p1 drain];
    expect("NSMapInsertIfAbsent inserts after weak value died", insertedAfterDeath);
    [v4 release];

    BOOL knownAbsentThrew = NO;
    BOOL insertedKnownAbsent = NO;
    TrackedItem *v5 = [[TrackedItem alloc] initWithTag:50];
    NSAutoreleasePool *p2 = [[NSAutoreleasePool alloc] init];
    @try {
        NSMapInsertKnownAbsent(t, @"ephemeral", v5);
        insertedKnownAbsent = ([t objectForKey:@"ephemeral"] == v5);
    } @catch (NSException *ex) {
        knownAbsentThrew = YES;
    }
    [p2 drain];
    expect("NSMapInsertKnownAbsent succeeds after weak value died",
           !knownAbsentThrew && insertedKnownAbsent);
    [v5 release];
    [t release];
    [v2 release];
    // Nothing says when a dead entry lets go of its strong key; only that the table does not outlive it.
    expect("a strong key whose weak value died is released with the table at the latest", liveTracked == 0);

    liveTracked = 0;
    NSMapTable *fe = [NSMapTable strongToWeakObjectsMapTable];
    TrackedItem *feDead = [[TrackedItem alloc] initWithTag:60];
    [fe setObject:feDead forKey:@"gone"];
    [feDead release];
    NSMapTable *emptyMap = [NSMapTable strongToWeakObjectsMapTable];
    // measured on macOS 26.7.3: a dead entry counts, and tables compare and hash by identity
    expect("NSCountMapTable counts a dead weak entry", NSCountMapTable(fe) == 1 && [fe count] == 1);
    NSMapTable *otherEmpty = [NSMapTable strongToWeakObjectsMapTable];
    expect("map tables with weak values are equal and hash by identity",
           [fe isEqual:fe] && ![fe isEqual:emptyMap] && [fe hash] != [emptyMap hash]
           && ![emptyMap isEqual:otherEmpty] && !NSCompareMapTables(emptyMap, otherEmpty));
    TrackedItem *feLive = [[TrackedItem alloc] initWithTag:61];
    [fe setObject:feLive forKey:@"aliveKey"];
    TrackedItem *feDead2 = [[TrackedItem alloc] initWithTag:62];
    [fe setObject:feDead2 forKey:@"gone2"];
    [feDead2 release];
    NSMutableArray *feKeys = [NSMutableArray array];
    NSAutoreleasePool *pFe = [[NSAutoreleasePool alloc] init];
    for (id key in fe) {
        [feKeys addObject:key];
    }
    [pFe drain];
    expect("NSMapTable fast enumeration skips dead weak-value entries",
           [feKeys count] == 1 && [[feKeys objectAtIndex:0] isEqual:@"aliveKey"]);
    [feLive release];

    liveTracked = 0;
    NSMapTable *wk = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsWeakMemory | NSPointerFunctionsObjectPersonality
                                               valueOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsIntegerPersonality
                                                   capacity:0];
    TrackedItem *liveKey = [[TrackedItem alloc] initWithTag:99];
    NSMapInsert(wk, liveKey, (const void *)0);
    BOOL memberAlive = NO;
    NSAutoreleasePool *pWk = [[NSAutoreleasePool alloc] init];
    memberAlive = ([wk count] == 1 && NSMapMember(wk, liveKey, NULL, NULL));
    [pWk drain];
    expect("weak-key map keeps live key mapped to opaque 0 value", memberAlive);
    [liveKey release];
    // measured on macOS 26.7.3 with object values only; assumed for opaque integer values
    expect("weak-key map counts the entry of a dead key",
           liveTracked == 0 && [wk count] == 1 && [[[wk keyEnumerator] allObjects] count] == 0);
    [wk release];

    NSMapTable *mm = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsMallocMemory | NSPointerFunctionsCStringPersonality | NSPointerFunctionsCopyIn
                                               valueOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsIntegerPersonality
                                                   capacity:0];
    NSMapInsert(mm, "alpha", (const void *)0);
    expect("MallocMemory map is not treated as zeroing-weak and preserves NULL value",
           [mm count] == 1 && NSMapMember(mm, "alpha", NULL, NULL));
    [mm release];
}

static void testWeakReadBarriersAndArchiving(void)
{
    liveTracked = 0;
    NSHashTable *ht = [NSHashTable weakObjectsHashTable];
    TrackedItem *obj = [[TrackedItem alloc] initWithTag:7];
    [ht addObject:obj];

    NSAutoreleasePool *p = [[NSAutoreleasePool alloc] init];
    id m1 = [ht member:obj];
    id m2 = [ht anyObject];
    void *m3 = NSHashGet(ht, obj);
    id m4 = [[ht objectEnumerator] nextObject];
    expect("NSHashTable weak read methods return live object",
           m1 == obj && m2 == obj && m3 == obj && m4 == obj);
    [obj release];
    expect("NSHashTable weak reads retain object until pool drains", liveTracked == 1);
    [p drain];
    // measured on macOS 26.7.3: the dead member counts until it is reaped
    expect("NSHashTable weak object dies after pool drains",
           liveTracked == 0 && [ht count] == 1 && [[ht allObjects] count] == 0 && [ht anyObject] == nil);

    NSHashTable *emptyHash = [NSHashTable weakObjectsHashTable];
    TrackedItem *hashDead = [[TrackedItem alloc] initWithTag:9];
    [ht addObject:hashDead];
    [hashDead release];
    // measured on macOS 26.7.3
    NSHashTable *otherHash = [NSHashTable weakObjectsHashTable];
    expect("weak hash tables are equal and hash by identity",
           [ht isEqual:ht] && ![ht isEqual:emptyHash] && [ht hash] != [emptyHash hash]
           && ![emptyHash isEqual:otherHash] && !NSCompareHashTables(emptyHash, otherHash));

    NSMapTable *mt = [NSMapTable strongToWeakObjectsMapTable];
    NSString *liveVal = [NSString stringWithFormat:@"%s", "alive"];
    TrackedItem *deadVal = [[TrackedItem alloc] initWithTag:8];
    [mt setObject:deadVal forKey:@"deadKey"];
    [mt setObject:liveVal forKey:@"liveKey"];
    [deadVal release];

    NSHashTable *wht = [NSHashTable weakObjectsHashTable];
    liveTracked = 0;
    TrackedItem *deadElem = [[TrackedItem alloc] initWithTag:11];
    NSAutoreleasePool *pArch = [[NSAutoreleasePool alloc] init];
    [wht addObject:deadElem];
    [wht addObject:liveVal];
    [pArch drain];
    [deadElem release];
    expect("weakObjectsHashTable dead member deallocated before archiving", liveTracked == 0);

    NSKeyedArchiver *arch = [[NSKeyedArchiver alloc] initRequiringSecureCoding:NO];
    NSArray *root = [NSArray arrayWithObjects:liveVal, mt, wht, nil];
    [arch encodeObject:root forKey:NSKeyedArchiveRootObjectKey];
    [arch finishEncoding];
    NSData *data = [arch encodedData];
    NSKeyedUnarchiver *unarch = [[NSKeyedUnarchiver alloc] initForReadingFromData:data error:NULL];
    [unarch setRequiresSecureCoding:NO];
    NSArray *decoded = [unarch decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    NSMapTable *decodedMap = [decoded objectAtIndex:1];
    NSHashTable *decodedHash = [decoded objectAtIndex:2];
    expect("NSMapTable keyed archive skips dead weak entry and preserves live entry",
           decodedMap != nil && [decodedMap count] == 1 &&
           [[decodedMap objectForKey:@"liveKey"] isEqual:@"alive"]);
    expect("NSHashTable keyed archive skips dead weak member and preserves live member",
           decodedHash != nil && [decodedHash count] == 1 &&
           [decodedHash containsObject:@"alive"]);
    [unarch finishDecoding];
    [unarch release];
    [arch release];
}

static void testHashTableReplaceOrder(void)
{
    NSHashTable *ht = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
    BOOL replacementDealloced = NO;
    ChildHolder *replacement = [[ChildHolder alloc] initWithIdent:42 child:nil deallocFlag:&replacementDealloced];
    ChildHolder *outer = [[ChildHolder alloc] initWithIdent:42 child:replacement deallocFlag:NULL];
    [ht addObject:outer];
    [outer release];
    [replacement release];

    [ht addObject:replacement];
    expect("NSHashTable -addObject: retains new equal element before releasing old one",
           !replacementDealloced && [ht count] == 1 && [ht member:replacement] == replacement);

    NSHashTable *wht = [NSHashTable weakObjectsHashTable];
    BOOL w1Dead = NO;
    BOOL w2Dead = NO;
    ChildHolder *w1 = [[ChildHolder alloc] initWithIdent:77 child:nil deallocFlag:&w1Dead];
    ChildHolder *w2 = [[ChildHolder alloc] initWithIdent:77 child:nil deallocFlag:&w2Dead];
    BOOL foundW2 = NO;
    NSAutoreleasePool *pw = [[NSAutoreleasePool alloc] init];
    [wht addObject:w1];
    [wht addObject:w2];
    foundW2 = ([wht member:w2] == w2);
    [pw drain];
    [w1 release];
    NSUInteger countAfterW1 = 0;
    NSAutoreleasePool *pw2 = [[NSAutoreleasePool alloc] init];
    countAfterW1 = [[wht allObjects] count];
    [pw2 drain];
    expect("weak NSHashTable replacement preserves replacement after old equal object dies",
           w1Dead && !w2Dead && foundW2 && countAfterW1 == 1);
    [w2 release];
    expect("weak NSHashTable replacement dies cleanly on release",
           w2Dead && [[wht allObjects] count] == 0);
}

enum { LookupDead, EnumerateAgain, CountEntries, ReadCaseCount };

/* All values but the current one die inside an enumeration, so the entry the
 * enumerator has saved for its next step is dead.  Reading the table then must
 * not free it. */
static void testMapReadsDuringEnumeration(int readCase)
{
    static const char *names[] = { "lookup", "nested enumeration", "count" };
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSMapTable *t = [[NSMapTable strongToWeakObjectsMapTable] retain];
    TrackedItem *values[8];
    NSString *keys[8];
    void *k = NULL, *v = NULL;
    NSUInteger i, visited = 1, kept = 8;
    BOOL ok = YES;
    char name[96];

    for (i = 0; i < 8; i++) {
        keys[i] = [NSString stringWithFormat:@"key%lu", (unsigned long)i];
        values[i] = [[TrackedItem alloc] initWithTag:i];
        [t setObject:values[i] forKey:keys[i]];
    }
    NSMapEnumerator e = NSEnumerateMapTable(t);
    if (NSNextMapEnumeratorPair(&e, &k, &v)) {
        kept = [(TrackedItem *)v tag];
    }
    for (i = 0; i < 8; i++) {
        if (i != kept) {
            [values[i] release];
        }
    }

    if (readCase == LookupDead) {
        for (i = 0; i < 8; i++) {
            if (i != kept && [t objectForKey:keys[i]] != nil) {
                ok = NO;
            }
        }
    } else if (readCase == EnumerateAgain) {
        NSUInteger seen = 0;
        for (id key in t) {
            (void)key;
            seen++;
        }
        ok = (seen == 1);
    } else {
        // measured on macOS 26.7.3: dead entries count, and reading reaps none
        ok = ([t count] == 8 && NSCountMapTable(t) == 8);
    }
    while (NSNextMapEnumeratorPair(&e, &k, &v)) {
        visited++;
    }
    NSEndMapTableEnumeration(&e);
    snprintf(name, sizeof(name), "map %s inside enumeration", names[readCase]);
    expect(name, ok && visited == 1 && kept < 8);

    /* Removal reaps the dead entry it names, and no other. */
    NSUInteger before = [t count];
    [t removeObjectForKey:keys[(kept + 2) % 8]];
    expect("map remove of a dead entry", before == 8 && [t count] == 7);

    /* Insertion reaps a dead entry and takes its key again. */
    i = (kept + 1) % 8;
    TrackedItem *fresh = [[TrackedItem alloc] initWithTag:i];
    [t setObject:fresh forKey:keys[i]];
    snprintf(name, sizeof(name), "map reinsert dead key after %s", names[readCase]);
    expect(name, [t objectForKey:keys[i]] == fresh && [[[t keyEnumerator] allObjects] count] == 2);

    [fresh release];
    if (kept < 8) {
        [values[kept] release];
    }
    [t release];
    [pool drain];
}

static void testHashTableReadsDuringEnumeration(int readCase)
{
    static const char *names[] = { "lookup", "nested enumeration", "count" };
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSHashTable *t = [[NSHashTable weakObjectsHashTable] retain];
    TrackedItem *items[8];
    NSUInteger i, visited = 1, kept = 8;
    BOOL ok = YES;
    char name[96];

    // the resize reads the weak keys, which autoreleases them: drain that before the items are released
    NSAutoreleasePool *adding = [[NSAutoreleasePool alloc] init];
    for (i = 0; i < 8; i++) {
        items[i] = [[TrackedItem alloc] initWithTag:i];
        [t addObject:items[i]];
    }
    [adding drain];
    NSHashEnumerator e = NSEnumerateHashTable(t);
    TrackedItem *first = (TrackedItem *)NSNextHashEnumeratorItem(&e);
    if (first != nil) {
        kept = [first tag];
    }
    TrackedItem *probe = [[TrackedItem alloc] initWithTag:8];
    for (i = 0; i < 8; i++) {
        if (i != kept) {
            [items[i] release];
        }
    }

    if (readCase == LookupDead) {
        /* TrackedItem compares by identity, so this walks a chain and misses. */
        ok = ([t member:probe] == nil && ![t containsObject:probe]);
    } else if (readCase == EnumerateAgain) {
        NSUInteger seen = 0;
        for (id item in t) {
            (void)item;
            seen++;
        }
        ok = (seen == 1 && [t anyObject] != nil);
    } else {
        // measured on macOS 26.7.3: dead members count, and reading reaps none
        ok = ([t count] == 8 && NSCountHashTable(t) == 8);
    }
    while (NSNextHashEnumeratorItem(&e) != NULL) {
        visited++;
    }
    NSEndHashTableEnumeration(&e);
    snprintf(name, sizeof(name), "hash table %s inside enumeration", names[readCase]);
    expect(name, ok && visited == 1 && kept < 8);

    [probe release];
    if (kept < 8) {
        [items[kept] release];
    }
    [t release];
    [pool drain];
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    testWeakValuesAndZeroedOptions();
    testWeakReadBarriersAndArchiving();
    testHashTableReplaceOrder();
    for (int i = 0; i < ReadCaseCount; i++) {
        testMapReadsDuringEnumeration(i);
        testHashTableReadsDuringEnumeration(i);
    }
    [pool drain];
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
