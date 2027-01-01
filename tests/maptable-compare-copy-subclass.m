// Copyright (C) 2026 Darling Team
//
// Regression test for NSMapTable equality comparison (NSCompareMapTables / -isEqual:),
// subclass copy (NSCopyMapTableWithZone / NSCopyHashTableWithZone), NSMapMember on
// subclasses, and base -[NSMapTable removeAllObjects].
// No ARC; ppc-GCC compatible.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures = 0;

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) {
        failures++;
    }
}

@interface CustomMapTable : NSMapTable {
    NSMutableDictionary *_dict;
}
@end

@implementation CustomMapTable
- (id)init
{
    self = [super init];
    if (self != nil) {
        _dict = [[NSMutableDictionary alloc] init];
    }
    return self;
}
- (void)dealloc
{
    [_dict release];
    [super dealloc];
}
- (NSUInteger)count { return [_dict count]; }
- (id)objectForKey:(id)aKey { return [_dict objectForKey:aKey]; }
- (void)setObject:(id)anObject forKey:(id)aKey
{
    if (aKey != nil && anObject != nil) {
        [_dict setObject:anObject forKey:aKey];
    }
}
- (void)removeObjectForKey:(id)aKey
{
    if (aKey != nil) {
        [_dict removeObjectForKey:aKey];
    }
}
- (NSEnumerator *)keyEnumerator { return [_dict keyEnumerator]; }
- (NSEnumerator *)objectEnumerator { return [_dict objectEnumerator]; }
- (NSPointerFunctions *)keyPointerFunctions
{
    return [NSPointerFunctions pointerFunctionsWithOptions:
        NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
}
- (NSPointerFunctions *)valuePointerFunctions
{
    return [NSPointerFunctions pointerFunctionsWithOptions:
        NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
}
@end

@interface CustomHashTable : NSHashTable {
    NSMutableSet *_set;
}
@end

@implementation CustomHashTable
- (id)init
{
    self = [super init];
    if (self != nil) {
        _set = [[NSMutableSet alloc] init];
    }
    return self;
}
- (void)dealloc
{
    [_set release];
    [super dealloc];
}
- (NSUInteger)count { return [_set count]; }
- (id)member:(id)object { return [_set member:object]; }
- (void)addObject:(id)object
{
    if (object != nil) {
        [_set addObject:object];
    }
}
- (void)removeObject:(id)object
{
    if (object != nil) {
        [_set removeObject:object];
    }
}
- (NSEnumerator *)objectEnumerator { return [_set objectEnumerator]; }
- (NSPointerFunctions *)pointerFunctions
{
    return [NSPointerFunctions pointerFunctionsWithOptions:
        NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
}
@end

static void testCompareMapTables(void)
{
    NSMapTable *m1 = [NSMapTable strongToStrongObjectsMapTable];
    NSMapTable *m2 = [NSMapTable strongToStrongObjectsMapTable];
    [m1 setObject:@"one" forKey:@"k"];
    [m2 setObject:@"two" forKey:@"k"];
    expect("NSCompareMapTables returns NO for same keys with different values",
           !NSCompareMapTables(m1, m2) && ![m1 isEqual:m2]);

    [m2 setObject:[NSString stringWithFormat:@"%s", "one"] forKey:@"k"];
    expect("NSCompareMapTables returns YES for equal keys and values",
           NSCompareMapTables(m1, m2) && [m1 isEqual:m2]);
    // measured on macOS 26.7.3: strong tables compare by content
    expect("equal strong map tables have equal hashes", [m1 hash] == [m2 hash]);
    NSHashTable *h1 = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];
    NSHashTable *h2 = [NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];
    [h1 addObject:@"one"];
    [h2 addObject:[NSString stringWithFormat:@"%s", "one"]];
    expect("equal strong hash tables are equal with equal hashes",
           [h1 isEqual:h2] && NSCompareHashTables(h1, h2) && [h1 hash] == [h2 hash]);

    NSMapTable *nullA = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                              valueOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
    NSMapTable *nullB = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                              valueOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
    NSMapInsert(nullA, @"k", NULL);
    NSMapInsert(nullB, @"k", NULL);
    expect("NSCompareMapTables returns YES for equal keys mapped to NULL values",
           NSCompareMapTables(nullA, nullB));
    NSMapInsert(nullB, @"k", @"nonnull");
    expect("NSCompareMapTables returns NO for NULL vs non-NULL value",
           !NSCompareMapTables(nullA, nullB));

    CustomMapTable *sub = [[CustomMapTable alloc] init];
    [sub setObject:@"one" forKey:@"k"];
    void *outVal = NULL;
    expect("NSMapMember populates value for NSMapTable subclass",
           NSMapMember(sub, @"k", NULL, &outVal) && [(id)outVal isEqual:@"one"]);
    expect("NSCompareMapTables concrete vs subclass matches equal entries",
           NSCompareMapTables(m1, sub) && NSCompareMapTables(sub, m1));
    expect("-[NSConcreteMapTable isEqual:] returns NO for non-NSMapTable without crashing",
           ![m1 isEqual:@"not-a-map"] && ![m1 isEqual:[NSArray arrayWithObject:@"x"]]);
    [sub setObject:@"other" forKey:@"k"];
    expect("NSCompareMapTables concrete vs subclass rejects unequal values",
           !NSCompareMapTables(m1, sub) && !NSCompareMapTables(sub, m1));

    CustomMapTable *sub2 = [[CustomMapTable alloc] init];
    [sub2 setObject:@"other" forKey:@"k"];
    expect("NSCompareMapTables subclass vs subclass matches equal entries",
           NSCompareMapTables(sub, sub2));
    [sub2 removeObjectForKey:@"k"];
    [sub2 setObject:@"other" forKey:@"differentKey"];
    expect("NSCompareMapTables subclass vs subclass rejects different keys",
           !NSCompareMapTables(sub, sub2));
    [sub2 release];
    [sub release];
}

static void testSubclassRemoveAllAndCopy(void)
{
    CustomMapTable *sub = [[CustomMapTable alloc] init];
    [sub setObject:@"valA" forKey:@"keyA"];
    [sub setObject:@"valB" forKey:@"keyB"];

    NSMapTable *copiedMap = NSCopyMapTableWithZone(sub, NULL);
    expect("NSCopyMapTableWithZone copies custom NSMapTable subclass safely",
           copiedMap != nil && [copiedMap count] == 2 &&
           [[copiedMap objectForKey:@"keyA"] isEqual:@"valA"] &&
           [[copiedMap objectForKey:@"keyB"] isEqual:@"valB"]);
    [copiedMap release];

    [sub removeAllObjects];
    expect("-[NSMapTable removeAllObjects] removes by key on subclass",
           [sub count] == 0);
    [sub release];

    CustomHashTable *hsub = [[CustomHashTable alloc] init];
    [hsub addObject:@"elem1"];
    [hsub addObject:@"elem2"];
    NSHashTable *copiedHash = NSCopyHashTableWithZone(hsub, NULL);
    expect("NSCopyHashTableWithZone copies custom NSHashTable subclass safely",
           copiedHash != nil && [copiedHash count] == 2 &&
           [copiedHash containsObject:@"elem1"] && [copiedHash containsObject:@"elem2"]);
    [copiedHash release];
    [hsub release];
}

static void testLegacyCompareDoesNotCrash(void)
{
    NSMapTable *l1 = NSCreateMapTable(NSObjectMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    NSMapTable *l2 = NSCreateMapTable(NSObjectMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    NSMapInsert(l1, @"a", (const void *)1);
    NSMapInsert(l2, @"a", (const void *)1);
    expect("legacy NSCompareMapTables with object keys and integer values matches equal ints",
           NSCompareMapTables(l1, l2));
    NSMapInsert(l2, @"a", (const void *)2);
    expect("legacy NSCompareMapTables with object keys and integer values rejects different ints",
           !NSCompareMapTables(l1, l2));
    NSFreeMapTable(l1);
    NSFreeMapTable(l2);

    NSMapTable *o1 = NSCreateMapTable(NSObjectMapKeyCallBacks, NSObjectMapValueCallBacks, 0);
    NSMapTable *o2 = NSCreateMapTable(NSObjectMapKeyCallBacks, NSObjectMapValueCallBacks, 0);
    NSMapInsert(o1, @"k", [NSString stringWithFormat:@"%s", "hello"]);
    NSMapInsert(o2, @"k", [NSString stringWithFormat:@"%s", "hello"]);
    expect("legacy NSCompareMapTables with NSObjectMapValueCallBacks compares values with isEqual:",
           NSCompareMapTables(o1, o2));
    NSMapInsert(o2, @"k", [NSString stringWithFormat:@"%s", "world"]);
    expect("legacy NSCompareMapTables with NSObjectMapValueCallBacks rejects unequal strings",
           !NSCompareMapTables(o1, o2));
    NSFreeMapTable(o1);
    NSFreeMapTable(o2);
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    testCompareMapTables();
    testSubclassRemoveAllAndCopy();
    testLegacyCompareDoesNotCrash();
    [pool drain];
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
