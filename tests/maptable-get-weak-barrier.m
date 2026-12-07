// Copyright (C) 2026 Darling Team
//
// Reading a weakly held value from a map table (NSMapGet and -objectForKey:) goes through the weak read
// barrier: the caller gets a strong reference that lives until its autorelease pool drains, so the value cannot be
// freed under a reader that is still using it. A raw read of the slot returns an unretained pointer. The test
// drops the last strong reference while such a read is in flight: the value must survive until the pool of the
// reader drains and then be gone from the table. No ARC.
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;
static int liveObjects;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL line %d: %s\n", __LINE__, #cond); failures++; } } while (0)

@interface Tracked : NSObject
@end
@implementation Tracked
- (instancetype)init { if ((self = [super init])) liveObjects++; return self; }
- (void)dealloc { liveObjects--; [super dealloc]; }
@end

static void checkRead(const char *kind, NSPointerFunctionsOptions memory, BOOL viaFunction)
{
    printf("-- %s values, %s\n", kind, viaFunction ? "NSMapGet" : "-objectForKey:");
    NSMapTable *table = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPersonality
                                                  valueOptions:memory | NSPointerFunctionsObjectPersonality
                                                      capacity:0];
    id key = @"key";
    id value = [[Tracked alloc] init];
    NSMapInsert(table, key, value);
    CHECK(liveObjects == 1);

    @autoreleasepool
    {
        void *got = viaFunction ? NSMapGet(table, key) : [table objectForKey:key];
        CHECK(got == value);
        // The caller's only strong reference goes away while the read result is still in use.
        [value release];
        CHECK(liveObjects == 1);
    }
    // The pool drained: the value is gone and the table no longer finds it.
    CHECK(liveObjects == 0);
    CHECK((viaFunction ? NSMapGet(table, key) : [table objectForKey:key]) == NULL);
    [table release];
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool
    {
        for (int viaFunction = 0; viaFunction < 2; viaFunction++)
        {
            checkRead("weak", NSPointerFunctionsWeakMemory, viaFunction);
            checkRead("zeroing weak", NSPointerFunctionsZeroingWeakMemory, viaFunction);
        }
    }
    printf("%s\n", failures ? "FAILED" : "PASS");
    return failures != 0;
}
