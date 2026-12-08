// Copyright (C) 2026 Darling Team
//
// -[NSPointerArray setCount:] must give the array exactly `count` slots: growing adds NULL pointers (documented), also past the
// current capacity, and shrinking removes the pointers at the end, releasing the objects a strong array holds. The array must
// keep working afterwards (replace, add, enumerate).
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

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

static BOOL allNull(NSPointerArray *a, NSUInteger from, NSUInteger to)
{
    for (NSUInteger i = from; i < to; i++)
        if ([a pointerAtIndex:i] != NULL) return NO;
    return YES;
}

int main(int argc, char **argv)
{
    setvbuf(stdout, NULL, _IOLBF, 0);
    // Freshly allocated heap memory is filled with a pattern, so a read past the array's buffer sees a bad pointer.
    if (getenv("MallocScribble") == NULL)
    {
        setenv("MallocScribble", "1", 1);
        execv(argv[0], argv);
        perror("execv");
        return 1;
    }

    @autoreleasepool {
        NSPointerArray *a = [NSPointerArray strongObjectsPointerArray];
        a.count = 40; // the default capacity is smaller
        expect("growing past the capacity sets the count", a.count == 40);
        expect("the new slots are NULL", allNull(a, 0, 40));

        id first = [[Tracked alloc] init];
        id last = [[Tracked alloc] init];
        [a replacePointerAtIndex:39 withPointer:last];
        [a replacePointerAtIndex:3 withPointer:first];
        expect("replacing in a grown slot stores the pointer", [a pointerAtIndex:39] == last && [a pointerAtIndex:3] == first);
        expect("the other slots stay NULL", allNull(a, 0, 3) && allNull(a, 4, 39));
        [first release];
        [last release];
        expect("the array keeps the objects alive", liveObjects == 2);

        [a addPointer:NULL];
        expect("adding after growing appends at the new count", a.count == 41);
        @autoreleasepool { // the returned array retains the objects until its pool drains
            expect("enumeration skips the NULL slots", [[a allObjects] count] == 2);
        }

        a.count = 10;
        expect("shrinking sets the count", a.count == 10);
        expect("shrinking releases the objects removed", liveObjects == 1);
        a.count = 40;
        expect("slots grown again are NULL, not the old values", allNull(a, 4, 40) && [a pointerAtIndex:3] != NULL);
        a.count = 0;
        expect("shrinking to zero releases the rest", a.count == 0 && liveObjects == 0);

        NSPointerArray *b = [NSPointerArray strongObjectsPointerArray];
        id x = [[Tracked alloc] init];
        [b addPointer:x];
        [b addPointer:x];
        [x release];
        b.count = 8; // within the capacity
        expect("growing within the capacity adds NULL slots", b.count == 8 && allNull(b, 2, 8));
        b.count = 1;
        expect("shrinking removes the pointers past the new count", b.count == 1 && [b pointerAtIndex:0] == x);
        b.count = 6;
        expect("slots grown after a shrink are NULL", allNull(b, 1, 6));

        NSPointerArray *w = [NSPointerArray weakObjectsPointerArray];
        w.count = 40;
        id held = [[Tracked alloc] init];
        [w replacePointerAtIndex:35 withPointer:held];
        expect("a weak array grows past the capacity", w.count == 40 && [w pointerAtIndex:35] == held && allNull(w, 0, 35));
        [held release];
        b.count = 0;

        // Integer values must never be released, also when the array grows and shrinks around them.
        NSPointerArray *n = [NSPointerArray pointerArrayWithOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsIntegerPersonality];
        [n addPointer:(void *)(uintptr_t)0xC00000020];
        n.count = 40;
        [n replacePointerAtIndex:33 withPointer:(void *)(uintptr_t)7];
        [n replacePointerAtIndex:0 withPointer:(void *)(uintptr_t)9];
        expect("an integer array grows past the capacity", n.count == 40 && [n pointerAtIndex:33] == (void *)7 && [n pointerAtIndex:0] == (void *)9);
        expect("the other integer slots are zero", allNull(n, 1, 33) && allNull(n, 34, 40));
        n.count = 2;
        n.count = 20;
        expect("an integer array shrinks and regrows with zero slots", n.count == 20 && allNull(n, 1, 20));
    }
    expect("no object leaked", liveObjects == 0);
    printf(failures ? "FAILED %d\n" : "ALL PASS\n", failures);
    return failures != 0;
}
