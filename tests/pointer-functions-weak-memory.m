// Copyright (C) 2026 Darling Team
//
// NSPointerFunctionsWeakMemory holds an object without retaining it and the pointer turns to NULL when the object is
// deallocated, in NSPointerArray, NSHashTable and NSMapTable (keys and values): the table must not retain a weakly held
// object and must not hand out the dangling pointer after the object died.
//
// NSPointerFunctionsZeroingWeakMemory is the older name of the option for garbage collection. Without it, black-box
// observation shows that it holds an object without retaining it but does not zero the pointer (NSPointerArray and the
// values of an NSMapTable still answer the old address after the object died), and the collections that take the
// option explicitly (+pointerArrayWithWeakObjects, +hashTableWithWeakObjects, +mapTableWithStrongToWeakObjects, the
// older and deprecated factories) behave the same. Observed on macOS 26.7.3 and 10.14.4 (x86_64 and i386, with and
// without ARC); not documented, so only the not-retained part and the address are checked. The factories that are
// not deprecated (+weakObjectsHashTable, +weakObjectsPointerArray, the weak map table factories) use WeakMemory and
// do zero. No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static int liveObjects;

@interface Tracked : NSObject
@end
@implementation Tracked
- (instancetype)init { if ((self = [super init])) liveObjects++; return self; }
- (void)dealloc { liveObjects--; [super dealloc]; }
@end

static void expect(const char *name, BOOL ok)
{
    printf("%s: %s\n", ok ? "PASS" : "FAIL", name);
    if (!ok) failures++;
}

static void checkArray(const char *kind, NSPointerFunctionsOptions memory, BOOL zeroes)
{
    char name[128];
    liveObjects = 0;
    NSPointerArray *array = [NSPointerArray pointerArrayWithOptions:memory | NSPointerFunctionsObjectPersonality];
    id object = [[Tracked alloc] init];
    void *address = object;

    [array addPointer:object];
    snprintf(name, sizeof name, "%s array: the pointer reads back while the object lives", kind);
    BOOL foundWhileAlive = NO;
    @autoreleasepool {
        foundWhileAlive = ([array pointerAtIndex:0] == object);
    }
    expect(name, foundWhileAlive);
    [object release];
    snprintf(name, sizeof name, "%s array: the array did not keep the object alive", kind);
    expect(name, liveObjects == 0);
    void *after = [array pointerAtIndex:0];
    snprintf(name, sizeof name, zeroes ? "%s array: the pointer is NULL after the object died"
                                       : "%s array: the pointer is not zeroed after the object died", kind);
    expect(name, zeroes ? after == NULL : after == address);
    snprintf(name, sizeof name, "%s array: replacing the dead slot and clearing it works", kind);
    id other = [[Tracked alloc] init];
    [array replacePointerAtIndex:0 withPointer:other];
    BOOL stored = NO;
    @autoreleasepool {
        stored = ([array pointerAtIndex:0] == other);
        [array replacePointerAtIndex:0 withPointer:NULL];
    }
    expect(name, stored && [array pointerAtIndex:0] == NULL);
    [other release];
    snprintf(name, sizeof name, "%s array: clearing the slot did not keep the replacement alive", kind);
    expect(name, liveObjects == 0);
}

static void checkHashTable(const char *kind, NSPointerFunctionsOptions memory, BOOL zeroes)
{
    char name[128];
    liveObjects = 0;
    NSHashTable *table = [NSHashTable hashTableWithOptions:memory | NSPointerFunctionsObjectPersonality];
    id object = [[Tracked alloc] init];

    [table addObject:object];
    snprintf(name, sizeof name, "%s hash table: the member is found while the object lives", kind);
    BOOL foundWhileAlive = NO;
    @autoreleasepool {
        foundWhileAlive = ([table member:object] == object && [[table allObjects] count] == 1);
    }
    expect(name, foundWhileAlive);
    [object release];
    snprintf(name, sizeof name, "%s hash table: the table did not keep the object alive", kind);
    expect(name, liveObjects == 0);
    if (zeroes)
    {
        snprintf(name, sizeof name, "%s hash table: no object is left after it died", kind);
        expect(name, [[table allObjects] count] == 0);
    }
}

static void checkMapTable(const char *kind, NSPointerFunctionsOptions memory, BOOL zeroes)
{
    char name[128];
    liveObjects = 0;
    NSMapTable *table = [NSMapTable mapTableWithKeyOptions:memory | NSPointerFunctionsObjectPersonality
                                              valueOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality];
    id object = [[Tracked alloc] init];

    [table setObject:@"value" forKey:object];
    snprintf(name, sizeof name, "%s map table: the value is found while the key lives", kind);
    BOOL foundWhileAlive = NO;
    @autoreleasepool {
        foundWhileAlive = [[table objectForKey:object] isEqual:@"value"];
    }
    expect(name, foundWhileAlive);
    [object release];
    snprintf(name, sizeof name, "%s map table: the table did not keep the key alive", kind);
    expect(name, liveObjects == 0);
    if (zeroes)
    {
        snprintf(name, sizeof name, "%s map table: no key is left after it died", kind);
        expect(name, [[[table keyEnumerator] allObjects] count] == 0);
    }

    liveObjects = 0;
    NSMapTable *valTable = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                 valueOptions:memory | NSPointerFunctionsObjectPersonality];
    id value = [[Tracked alloc] init];
    void *address = value;

    [valTable setObject:value forKey:@"key"];
    snprintf(name, sizeof name, "%s map table: the weak value is found while it lives", kind);
    BOOL valueFoundWhileAlive = NO;
    @autoreleasepool {
        valueFoundWhileAlive = ([valTable objectForKey:@"key"] == value);
    }
    expect(name, valueFoundWhileAlive);
    [value release];
    snprintf(name, sizeof name, "%s map table: the table did not keep the weak value alive", kind);
    expect(name, liveObjects == 0);
    void *after = [valTable objectForKey:@"key"];
    snprintf(name, sizeof name, zeroes ? "%s map table: the weak value is NULL after it died"
                                       : "%s map table: the weak value is not zeroed after it died", kind);
    expect(name, zeroes ? after == nil : after == address);
}

int main(void)
{
    @autoreleasepool { checkArray("weak", NSPointerFunctionsWeakMemory, YES); }
    @autoreleasepool { checkArray("zeroing weak", NSPointerFunctionsZeroingWeakMemory, NO); }
    @autoreleasepool { checkHashTable("weak", NSPointerFunctionsWeakMemory, YES); }
    @autoreleasepool { checkHashTable("zeroing weak", NSPointerFunctionsZeroingWeakMemory, NO); }
    @autoreleasepool { checkMapTable("weak", NSPointerFunctionsWeakMemory, YES); }
    @autoreleasepool { checkMapTable("zeroing weak", NSPointerFunctionsZeroingWeakMemory, NO); }

    @autoreleasepool {
        liveObjects = 0;
        id object = [[Tracked alloc] init];
        NSHashTable *factory = [NSHashTable weakObjectsHashTable];
        [factory addObject:object];
        [object release];
        expect("weakObjectsHashTable: no object is left after it died", liveObjects == 0 && [[factory allObjects] count] == 0);
    }
    @autoreleasepool {
        liveObjects = 0;
        id object = [[Tracked alloc] init];
        NSPointerArray *factory = [NSPointerArray weakObjectsPointerArray];
        [factory addPointer:object];
        [object release];
        expect("weakObjectsPointerArray: the pointer is NULL after the object died", liveObjects == 0 && [factory pointerAtIndex:0] == NULL);
    }
    @autoreleasepool {
        liveObjects = 0;
        id value = [[Tracked alloc] init];
        NSMapTable *factory = [NSMapTable strongToWeakObjectsMapTable];
        [factory setObject:value forKey:@"key"];
        [value release];
        expect("strongToWeakObjectsMapTable: the value is nil after it died", liveObjects == 0 && [factory objectForKey:@"key"] == nil);
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
