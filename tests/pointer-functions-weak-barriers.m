// Copyright (C) 2026 Darling Team
//
// -[NSPointerFunctions usesWeakReadAndWriteBarriers] and -usesStrongWriteBarrier report the memory option an object
// was made with: YES for weak on both the older NSPointerFunctionsZeroingWeakMemory and NSPointerFunctionsWeakMemory,
// YES for strong on NSPointerFunctionsStrongMemory, and NO for both on opaque, malloc and Mach virtual memory. The
// pointer functions that the collections hand out (and the ones of the factory methods) report the same.
// The two flags are one state: each setter replaces it, YES selects that flag and NO leaves both flags off.
//
// Observed on macOS 10.14.4 (x86_64 and i386) and 26.7.3 (x86_64) through the public API. QUIRK: macOS 26.7.3
// answers NO for the strong flag of strong memory, 10.14.4 answers YES; the older answer is followed here. The flags
// only report the configuration: they do not change whether the stored pointers are zeroed (see
// pointer-functions-weak-memory.m).
#import <Foundation/Foundation.h>
#include <stdio.h>

static int failures;

static void expectFlags(const char *name, NSPointerFunctions *pf, int weak, int strong)
{
    if (!pf) { printf("FAIL: %s: nil\n", name); failures++; return; }
    int w = [pf usesWeakReadAndWriteBarriers], s = [pf usesStrongWriteBarrier];
    BOOL ok = w == weak && s == strong;
    printf("%s: %s (weak=%d strong=%d, expected %d %d)\n", ok ? "PASS" : "FAIL", name, w, s, weak, strong);
    if (!ok) failures++;
}

int main(void)
{
    @autoreleasepool {
        NSPointerFunctionsOptions obj = NSPointerFunctionsObjectPersonality, opq = NSPointerFunctionsOpaquePersonality;
        expectFlags("strong", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsStrongMemory | obj], 0, 1);
        expectFlags("strong, opaque personality", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsStrongMemory | opq], 0, 1);
        expectFlags("default options", [NSPointerFunctions pointerFunctionsWithOptions:0], 0, 1);
        expectFlags("ZeroingWeak", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsZeroingWeakMemory | obj], 1, 0);
        expectFlags("ZeroingWeak, opaque personality", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsZeroingWeakMemory | opq], 1, 0);
        expectFlags("Weak", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsWeakMemory | obj], 1, 0);
        expectFlags("Weak, opaque personality", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsWeakMemory | opq], 1, 0);
        expectFlags("Opaque", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsOpaqueMemory | opq], 0, 0);
        expectFlags("Opaque, object personality", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsOpaqueMemory | obj], 0, 0);
        expectFlags("Malloc", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsMallocMemory | opq], 0, 0);
        expectFlags("MachVirtual", [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsMachVirtualMemory | opq], 0, 0);
        expectFlags("alloc/initWithOptions Weak", [[[NSPointerFunctions alloc] initWithOptions:NSPointerFunctionsWeakMemory | obj] autorelease], 1, 0);

        expectFlags("pointer array strong", [[NSPointerArray strongObjectsPointerArray] pointerFunctions], 0, 1);
        expectFlags("pointer array weak", [[NSPointerArray weakObjectsPointerArray] pointerFunctions], 1, 0);
        expectFlags("hash table strong", [[NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory] pointerFunctions], 0, 1);
        expectFlags("hash table weak", [[NSHashTable weakObjectsHashTable] pointerFunctions], 1, 0);
        expectFlags("hash table ZeroingWeak", [[NSHashTable hashTableWithOptions:NSPointerFunctionsZeroingWeakMemory | obj] pointerFunctions], 1, 0);
        expectFlags("map table strong key", [[NSMapTable strongToStrongObjectsMapTable] keyPointerFunctions], 0, 1);
        expectFlags("map table strong value", [[NSMapTable strongToStrongObjectsMapTable] valuePointerFunctions], 0, 1);
        expectFlags("map table strongToWeak key", [[NSMapTable strongToWeakObjectsMapTable] keyPointerFunctions], 0, 1);
        expectFlags("map table strongToWeak value", [[NSMapTable strongToWeakObjectsMapTable] valuePointerFunctions], 1, 0);
        expectFlags("map table weakToStrong key", [[NSMapTable weakToStrongObjectsMapTable] keyPointerFunctions], 1, 0);
        expectFlags("map table weakToStrong value", [[NSMapTable weakToStrongObjectsMapTable] valuePointerFunctions], 0, 1);
        expectFlags("map table weakToWeak key", [[NSMapTable weakToWeakObjectsMapTable] keyPointerFunctions], 1, 0);
        expectFlags("map table weakToWeak value", [[NSMapTable weakToWeakObjectsMapTable] valuePointerFunctions], 1, 0);
        expectFlags("pointer array ZeroingWeak (option)", [[NSPointerArray pointerArrayWithOptions:NSPointerFunctionsZeroingWeakMemory | obj] pointerFunctions], 1, 0);

        // Setters.
        NSPointerFunctions *p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsWeakMemory | obj];
        [p setUsesStrongWriteBarrier:YES];
        expectFlags("weak, setStrong:YES", p, 0, 1);
        [p setUsesWeakReadAndWriteBarriers:YES];
        expectFlags("then setWeak:YES", p, 1, 0);
        [p setUsesWeakReadAndWriteBarriers:NO];
        expectFlags("then setWeak:NO", p, 0, 0);
        p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsStrongMemory | obj];
        [p setUsesStrongWriteBarrier:NO];
        expectFlags("strong, setStrong:NO", p, 0, 0);
        [p setUsesWeakReadAndWriteBarriers:NO];
        expectFlags("then setWeak:NO", p, 0, 0);
        [p setUsesStrongWriteBarrier:YES];
        expectFlags("then setStrong:YES", p, 0, 1);
        p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsOpaqueMemory | opq];
        [p setUsesWeakReadAndWriteBarriers:YES];
        [p setUsesStrongWriteBarrier:YES];
        expectFlags("opaque, setWeak:YES setStrong:YES", p, 0, 1);
        [p setUsesWeakReadAndWriteBarriers:YES];
        p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsWeakMemory | obj];
        [p setUsesStrongWriteBarrier:NO];
        expectFlags("weak, setStrong:NO clears the weak flag too", p, 0, 0);
        p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsStrongMemory | obj];
        [p setUsesWeakReadAndWriteBarriers:NO];
        expectFlags("strong, setWeak:NO clears the strong flag too", p, 0, 0);
        p = [NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsOpaqueMemory | opq];
        [p setUsesWeakReadAndWriteBarriers:YES];
        NSPointerFunctions *c = [[p copy] autorelease];
        expectFlags("copy keeps the flags", c, 1, 0);

        // Invalid combinations are rejected (no object).
        if ([NSPointerFunctions pointerFunctionsWithOptions:NSPointerFunctionsMallocMemory | obj] != nil) {
            printf("FAIL: malloc memory with object personality should not be accepted\n"); failures++;
        } else printf("PASS: malloc memory with object personality is rejected\n");
    }
    printf(failures ? "%d failure(s)\n" : "all passed\n", failures);
    return failures ? 1 : 0;
}
