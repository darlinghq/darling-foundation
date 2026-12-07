// Copyright (C) 2026 Darling Team
//
// -[NSMapTable setObject:forKey:] replacing the value of a key in a table that holds its values strongly: the new
// value is retained before the old one is released, as NSMapInsert and the legacy callbacks do. A new value that
// only the old value keeps alive (here a payload owned by the value being replaced) must survive the replacement.
// A table that releases the old value first frees the payload and then stores and retains the freed object (undefined
// behaviour): the payload's dealloc records that it ran during a replacement, and the test stops at once with that
// failure instead of using the poisoned table again. No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

static int failures;
static int liveObjects;
static int replacing;
static int diedWhileReplacing;
#define CHECK(cond) do { @autoreleasepool { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } } while (0)

@interface Payload : NSObject
@end
@implementation Payload
- (instancetype)init { if ((self = [super init])) liveObjects++; return self; }
- (void)dealloc
{
    liveObjects--;
    if (replacing)
    {
        diedWhileReplacing++;
    }
    [super dealloc];
}
@end

// Owns a payload for as long as it lives, and nothing else keeps the payload alive.
@interface Holder : NSObject
{
@public
    Payload *payload;
}
@end
@implementation Holder
- (instancetype)init { if ((self = [super init])) payload = [[Payload alloc] init]; return self; }
- (void)dealloc { [payload release]; [super dealloc]; }
@end

// Puts a holder in the table, drops every other reference to it, then replaces it by its own payload.
// replace is called with the table, the key and the borrowed payload.
static void checkReplace(const char *kind, NSMapTable *table, void (^replace)(NSMapTable *, id, id))
{
    printf("-- %s\n", kind);
    liveObjects = 0;
    diedWhileReplacing = 0;
    id key = @"key";
    Holder *holder = [[Holder alloc] init];
    Payload *borrowed = holder->payload;
    [table setObject:holder forKey:key];
    [holder release];
    CHECK(liveObjects == 1);

    replacing = 1;
    replace(table, key, borrowed);
    replacing = 0;
    CHECK(diedWhileReplacing == 0);
    if (diedWhileReplacing != 0)
    {
        // The payload is gone and the table holds a dangling pointer: never use the table again.
        printf("FAILED\n");
        exit(1);
    }
    CHECK(liveObjects == 1);
    CHECK([table objectForKey:key] == borrowed);
    CHECK([table count] == 1);

    // The table owns the payload now: emptying it frees the payload.
    [table removeAllObjects];
    CHECK(liveObjects == 0);
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool
    {
        NSMapTable *strong = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                       valueOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                           capacity:0];
        checkReplace("strong values, -setObject:forKey:", strong, ^(NSMapTable *t, id k, id v) { [t setObject:v forKey:k]; });
        checkReplace("strong values, NSMapInsert", strong, ^(NSMapTable *t, id k, id v) { NSMapInsert(t, k, v); });
        [strong release];

        NSMapTable *legacy = NSCreateMapTable(NSObjectMapKeyCallBacks, NSObjectMapValueCallBacks, 0);
        checkReplace("legacy callbacks, -setObject:forKey:", legacy, ^(NSMapTable *t, id k, id v) { [t setObject:v forKey:k]; });
        checkReplace("legacy callbacks, NSMapInsert", legacy, ^(NSMapTable *t, id k, id v) { NSMapInsert(t, k, v); });
        NSFreeMapTable(legacy);
    }
    printf("%s\n", failures ? "FAILED" : "PASS");
    return failures != 0;
}
