// Copyright (C) 2026 Darling Team
//
// NSPointerFunctionsZeroingWeakMemory: weak read and write barriers, and the pointer turns to NULL when the referent is
// deallocated (NSPointerFunctionsOptions documentation; it is the older name of NSPointerFunctionsWeakMemory). The
// pointer array, hash table and map table must not retain a weakly held object, and must not hand out the dangling
// pointer after the object died (+weakObjectsHashTable and the weak map tables use this option). No ARC.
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

static void checkArray(const char *kind, NSPointerFunctionsOptions memory)
{
    char name[128];
    liveObjects = 0;
    NSPointerArray *array = [NSPointerArray pointerArrayWithOptions:memory | NSPointerFunctionsObjectPersonality];
    id object = [[Tracked alloc] init];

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
    snprintf(name, sizeof name, "%s array: the pointer is NULL after the object died", kind);
    expect(name, [array pointerAtIndex:0] == NULL);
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

static void checkHashTable(const char *kind, NSPointerFunctionsOptions memory)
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
    snprintf(name, sizeof name, "%s hash table: no object is left after it died", kind);
    expect(name, [[table allObjects] count] == 0);
}

static void checkMapTable(const char *kind, NSPointerFunctionsOptions memory)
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
    snprintf(name, sizeof name, "%s map table: no key is left after it died", kind);
    expect(name, [[[table keyEnumerator] allObjects] count] == 0);

    liveObjects = 0;
    NSMapTable *valTable = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                 valueOptions:memory | NSPointerFunctionsObjectPersonality];
    id value = [[Tracked alloc] init];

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
    snprintf(name, sizeof name, "%s map table: the weak value is NULL after it died", kind);
    expect(name, [valTable objectForKey:@"key"] == nil);
}

int main(void)
{
    @autoreleasepool { checkArray("weak", NSPointerFunctionsWeakMemory); }
    @autoreleasepool { checkArray("zeroing weak", NSPointerFunctionsZeroingWeakMemory); }
    @autoreleasepool { checkHashTable("weak", NSPointerFunctionsWeakMemory); }
    @autoreleasepool { checkHashTable("zeroing weak", NSPointerFunctionsZeroingWeakMemory); }
    @autoreleasepool { checkMapTable("weak", NSPointerFunctionsWeakMemory); }
    @autoreleasepool { checkMapTable("zeroing weak", NSPointerFunctionsZeroingWeakMemory); }

    @autoreleasepool {
        liveObjects = 0;
        id object = [[Tracked alloc] init];
        NSHashTable *factory = [NSHashTable weakObjectsHashTable];
        [factory addObject:object];
        [object release];
        expect("weakObjectsHashTable: no object is left after it died", liveObjects == 0 && [[factory allObjects] count] == 0);
    }
    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
