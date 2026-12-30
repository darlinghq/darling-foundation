// Regression tests for NSPointerArray:
// 1. -compact removes zeroed weak pointers even when no explicit NULL was ever added.
// 2. -compact bumps mutation counter when shrinking so fast enumeration detects mutation.
// 3. -replacePointerAtIndex:withPointer: with the same object does not UAF (acquires before relinquishing)
//    and updates the slot before invoking old object's -dealloc (reentrancy-safe).
// 4. Growth past initial capacity (16) preserves weak zeroing and compacts cleanly.
// 5. +allocWithZone: allows custom NSPointerArray subclasses.
// 6. -initWithOptions: with invalid options raises without crashing in -dealloc or leaking.
// Compiled with -fno-objc-arc and without Blocks.

#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

static int g_failures = 0;

static void expect(BOOL cond, const char *what)
{
    if (!cond)
    {
        fprintf(stderr, "FAIL: %s\n", what);
        g_failures++;
    }
}

@interface ProbeObj : NSObject {
    int *_deallocCount;
    NSPointerArray *_probeArray;
    NSUInteger _probeIndex;
    void **_seenInDealloc;
}
- (id)initWithDeallocCount:(int *)count
                probeArray:(NSPointerArray *)arr
                probeIndex:(NSUInteger)idx
             seenInDealloc:(void **)seenOut;
@end

@implementation ProbeObj

- (id)initWithDeallocCount:(int *)count
                probeArray:(NSPointerArray *)arr
                probeIndex:(NSUInteger)idx
             seenInDealloc:(void **)seenOut
{
    self = [super init];
    if (self != nil)
    {
        _deallocCount = count;
        _probeArray = arr;
        _probeIndex = idx;
        _seenInDealloc = seenOut;
    }
    return self;
}

- (void)dealloc
{
    if (_deallocCount != NULL)
    {
        (*_deallocCount)++;
    }
    if (_probeArray != nil && _seenInDealloc != NULL)
    {
        *_seenInDealloc = [_probeArray pointerAtIndex:_probeIndex];
    }
    [super dealloc];
}

@end

@interface CustomPointerArraySubclass : NSPointerArray {
    int _marker;
}
- (int)marker;
@end

@implementation CustomPointerArraySubclass
- (id)init
{
    self = [super init];
    if (self != nil)
    {
        _marker = 42;
    }
    return self;
}
- (int)marker { return _marker; }
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    // 1. Weak NSPointerArray -compact removes zeroed weak pointers without any explicit NULL add.
    NSPointerArray *weakArr = [NSPointerArray weakObjectsPointerArray];
    int d1 = 0, d2 = 0, d3 = 0;
    ProbeObj *keep = [[ProbeObj alloc] initWithDeallocCount:&d1 probeArray:nil probeIndex:0 seenInDealloc:NULL];
    ProbeObj *drop1 = [[ProbeObj alloc] initWithDeallocCount:&d2 probeArray:nil probeIndex:0 seenInDealloc:NULL];
    ProbeObj *drop2 = [[ProbeObj alloc] initWithDeallocCount:&d3 probeArray:nil probeIndex:0 seenInDealloc:NULL];
    [weakArr addPointer:drop1];
    [weakArr addPointer:keep];
    [weakArr addPointer:drop2];
    expect([weakArr count] == 3, "weak array starts with count 3");

    [drop1 release];
    [drop2 release];
    expect(d2 == 1 && d3 == 1 && d1 == 0, "dropped weak objects deallocated while kept object stayed alive");

    [weakArr compact];
    expect([weakArr count] == 1, "compact removes zeroed weak slots even without explicit NULL insertion");
    {
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        expect([weakArr pointerAtIndex:0] == keep, "compact preserves live weak object at index 0");
        [inner drain];
    }

    [keep release];
    expect(d1 == 1, "kept weak object deallocates cleanly after compact");
    [weakArr compact];
    expect([weakArr count] == 0, "second compact removes newly zeroed weak slot");

    // 2. -compact updates mutation counter when shrinking so fast enumeration detects mutation.
    NSPointerArray *mutArr = [NSPointerArray strongObjectsPointerArray];
    [mutArr addPointer:NULL];
    [mutArr addPointer:@"one"];
    [mutArr addPointer:NULL];
    [mutArr addPointer:@"two"];
    NSFastEnumerationState state;
    memset(&state, 0, sizeof(state));
    id buf[2];
    NSUInteger n = [mutArr countByEnumeratingWithState:&state objects:buf count:2];
    expect(n == 2 && state.mutationsPtr != NULL, "fast enumeration returned first batch and mutationsPtr");
    unsigned long mutBefore = (state.mutationsPtr != NULL) ? *state.mutationsPtr : 0;
    [mutArr compact];
    expect([mutArr count] == 2, "strong array compact removes explicit NULLs");
    expect(state.mutationsPtr != NULL && *state.mutationsPtr != mutBefore,
           "compact increments mutation counter when count changes");

    // 3. Self-replace and dealloc-time reentrancy in -replacePointerAtIndex:withPointer:.
    NSPointerArray *strongArr = [NSPointerArray strongObjectsPointerArray];
    int sDealloc1 = 0, sDealloc2 = 0;
    void *seen1 = (void *)(uintptr_t)1;
    ProbeObj *s1 = [[ProbeObj alloc] initWithDeallocCount:&sDealloc1 probeArray:strongArr probeIndex:0 seenInDealloc:&seen1];
    [strongArr addPointer:s1];
    [s1 release];
    expect(sDealloc1 == 0, "strong array retains s1");

    // Self-replace must not UAF when array holds the sole reference.
    [strongArr replacePointerAtIndex:0 withPointer:s1];
    expect(sDealloc1 == 0 && [strongArr pointerAtIndex:0] == s1,
           "self-replace does not deallocate sole-retained object");

    ProbeObj *s2 = [[ProbeObj alloc] initWithDeallocCount:&sDealloc2 probeArray:nil probeIndex:0 seenInDealloc:NULL];
    [strongArr replacePointerAtIndex:0 withPointer:s2];
    [s2 release];
    expect(sDealloc1 == 1, "replacing s1 with s2 releases s1");
    expect(seen1 == s2, "slot already holds s2 when s1 deallocates");
    expect(sDealloc2 == 0 && [strongArr pointerAtIndex:0] == s2, "strong array retains s2");

    [strongArr replacePointerAtIndex:0 withPointer:NULL];
    expect(sDealloc2 == 1 && [strongArr pointerAtIndex:0] == NULL, "replacing with NULL releases s2");

    // 4. Growth past default capacity (16) on weak array preserves live objects and compacts dead ones.
    NSPointerArray *bigWeak = [NSPointerArray weakObjectsPointerArray];
    NSMutableArray *liveHolders = [[NSMutableArray alloc] init];
    NSMutableArray *deadHolders = [[NSMutableArray alloc] init];
    for (int i = 0; i < 40; i++)
    {
        ProbeObj *o = [[ProbeObj alloc] initWithDeallocCount:NULL probeArray:nil probeIndex:0 seenInDealloc:NULL];
        [bigWeak addPointer:o];
        if ((i % 2) == 0)
        {
            [liveHolders addObject:o];
        }
        else
        {
            [deadHolders addObject:o];
        }
        [o release];
    }
    expect([bigWeak count] == 40, "weak array grew past initial capacity to 40");
    [deadHolders removeAllObjects];
    [deadHolders release];
    [bigWeak compact];
    expect([bigWeak count] == 20, "grown weak array compacts 20 dead entries down to 20 live entries");
    {
        NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
        BOOL allMatch = ([bigWeak count] == 20);
        for (NSUInteger i = 0; allMatch && i < 20; i++)
        {
            if ([bigWeak pointerAtIndex:i] != [liveHolders objectAtIndex:i])
            {
                allMatch = NO;
            }
        }
        expect(allMatch, "grown weak array preserved all 20 live objects in order after compact");
        [inner drain];
    }
    [liveHolders release];

    // 5. +allocWithZone: supports custom NSPointerArray subclasses.
    CustomPointerArraySubclass *sub = [[CustomPointerArraySubclass alloc] init];
    expect([sub isKindOfClass:[CustomPointerArraySubclass class]] && [sub marker] == 42,
           "NSPointerArray +allocWithZone: allocates custom subclass instead of NSConcretePointerArray");
    [sub release];

    // 6. Invalid options raise cleanly without crashing in -dealloc.
    BOOL invalidRaised = NO;
    @try {
        id bad = [[NSPointerArray alloc] initWithOptions:(NSPointerFunctionsOptions)(NSPointerFunctionsMallocMemory | NSPointerFunctionsObjectPersonality)];
        (void)bad;
    } @catch (NSException *exc) {
        invalidRaised = [[exc name] isEqualToString:NSInternalInconsistencyException];
    }
    expect(invalidRaised, "invalid options raise NSInternalInconsistencyException without crashing in dealloc");

    // 7. Malloc + CString personality accepts NULL pointers without SIGSEGV in acquire().
    NSPointerArray *cstrArr = [NSPointerArray pointerArrayWithOptions:(NSPointerFunctionsMallocMemory | NSPointerFunctionsCStringPersonality)];
    [cstrArr addPointer:(void *)"alpha"];
    [cstrArr addPointer:NULL];
    [cstrArr insertPointer:NULL atIndex:0];
    [cstrArr replacePointerAtIndex:1 withPointer:NULL];
    expect([cstrArr count] == 3, "malloc CString array stores NULL pointers without crashing");
    [cstrArr compact];
    expect([cstrArr count] == 0, "malloc CString array compacts NULL slots down to 0");
    [cstrArr addPointer:(void *)"beta"];
    expect([cstrArr count] == 1 && strcmp((const char *)[cstrArr pointerAtIndex:0], "beta") == 0,
           "malloc CString array stores non-NULL C string cleanly");

    [pool drain];

    if (g_failures == 0)
    {
        puts("ALL PASSED");
        return 0;
    }
    fprintf(stderr, "FAILED: %d checks\n", g_failures);
    return 1;
}
